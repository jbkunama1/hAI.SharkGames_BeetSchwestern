extends Node3D
## Main 3D garden scene controller: renders the 20x16 plot, objects, plants, overlays, lighting, weather, and handles player interaction.

const TILE_SIZE: float = 1.0

var sim: GardenSimulation = GardenSimulation.new()

# Player tool state
var current_mode: String = "build" # "inspect", "build", "plant", "water", "demolish"
var selected_object_id: String = "hochbeet_holz"
var selected_plant_id: String = "tomate"
var active_overlay: String = "none" # "none", "water", "sun", "nutrients"
var placement_rot_deg: float = 0.0
var grid_snap: bool = true
var photo_mode: bool = false
var _saved_speed_before_pause: float = 1.0

# Hovered tile
var hovered_coord: Vector2i = Vector2i(-1, -1)
var hovered_world_pos: Vector3 = Vector3.ZERO

# Scene references
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var camera_rig: Node3D = $CameraRig
@onready var terrain_root: Node3D = $TerrainRoot
@onready var entities_root: Node3D = $EntitiesRoot
@onready var animal_manager: Node3D = $AnimalsRoot
@onready var overlay_root: Node3D = $OverlayRoot
@onready var fx_root: Node3D = $FxRoot
@onready var hud: CanvasLayer = $GardenHUD

# Modular 3D Stylized Render Pipeline
var _palette: PaletteManager
var _mat_lib: StylizedMaterialLibrary
var _water_enhancer: WaterEnhancer
var _asset_mgr: ModelAssetManager
var _terrain: GardenTerrain
var _shader_grass: ShaderGrass
var _atmosphere: GardenAtmosphere
var _postfx: GardenPostFX
var _particles: GardenParticles
var _quality_listener: Callable
var _last_season_idx: int = -1
var _terrain_dirty: bool = false

# Visual nodes per tile coord "x_z"
var _tile_object_nodes: Dictionary = {}
var _tile_plant_nodes: Dictionary = {}
var _tile_weed_nodes: Dictionary = {}
var _tile_light_nodes: Dictionary = {}
var _perimeter_tree_nodes: Array[Node3D] = []
var _overlay_meshes: Array[MeshInstance3D] = []
var _perimeter_tree_positions: Array[Vector3] = []

# Hover & Ghost preview
var _hover_cursor: MeshInstance3D
var _ghost_holder: Node3D
var _ghost_model_path: String = ""
var _ghost_mat_valid: StandardMaterial3D
var _ghost_mat_invalid: StandardMaterial3D

var _hud_refresh_accum: float = 0.0
var _sway_time: float = 0.0
var _unsub_auto_save: Callable


func _ready() -> void:
	GraphicsSettings.ensure_initialized()
	_setup_render_pipeline()
	_setup_materials()
	_build_environment_and_terrain()
	_build_overlay_grid()
	_build_hover_and_ghost()
	_connect_hud_signals()

	if GameData.load_saved_garden:
		await _load_garden_from_storage()
	else:
		sim.init_new_garden(GameData.selected_mode == "sandbox")
		_rebuild_all_tile_visuals()

	if not is_inside_tree():
		return

	if animal_manager and animal_manager.has_method("initialize"):
		animal_manager.initialize(self, sim, _perimeter_tree_positions)

	_apply_pending_online_gift_deductions()
	_start_auto_save()
	_apply_mode("build" if not sim.sandbox_mode else "inspect")
	hud.update_stats(sim)
	hud.update_quest_card(sim)
	hud.set_active_overlay("none")
	hud.set_grid_snap_label(grid_snap)
	_update_lighting_and_season()
	_check_online_mailbox_on_start()


func _exit_tree() -> void:
	if _unsub_auto_save.is_valid():
		_unsub_auto_save.call()
	if _quality_listener.is_valid():
		GraphicsSettings.remove_listener(_quality_listener)


func _setup_render_pipeline() -> void:
	var preset := GraphicsSettings.get_preset()
	_palette = PaletteManager.new()
	_mat_lib = StylizedMaterialLibrary.new(_palette)
	_water_enhancer = WaterEnhancer.new(_palette)
	_asset_mgr = ModelAssetManager.new(_palette, _mat_lib, _water_enhancer)

	_atmosphere = GardenAtmosphere.new()
	_atmosphere.name = "GardenAtmosphere"
	add_child(_atmosphere)
	_atmosphere.setup(_palette, world_env, sun_light, preset)

	_postfx = GardenPostFX.new()
	_postfx.name = "GardenPostFX"
	add_child(_postfx)
	_postfx.setup(_palette, world_env, preset)

	_particles = GardenParticles.new()
	_particles.name = "GardenParticles"
	fx_root.add_child(_particles)
	_particles.setup(_palette, preset)

	_quality_listener = func(_tier: String, new_preset: Dictionary) -> void:
		if not is_inside_tree():
			return
		if _atmosphere:
			_atmosphere.apply_quality_preset(new_preset)
		if _postfx:
			_postfx.apply_quality_preset(new_preset)
		if _shader_grass:
			_shader_grass.apply_quality_preset(new_preset)
		if _particles:
			_particles.apply_quality_preset(new_preset)
	GraphicsSettings.add_listener(_quality_listener)


func _start_auto_save() -> void:
	_unsub_auto_save = SaveStore.on_auto_save(func(_reason: String) -> Dictionary:
		return {"garden_save_v1": sim.to_save_dict()}
	, {"intervalMs": 12000})


func _load_garden_from_storage() -> void:
	var res: Dictionary = await SaveStore.get_value("garden_save_v1", null)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		sim.from_save_dict(res["data"])
		hud.show_toast("Gespeicherter Garten geladen!")
	else:
		sim.init_new_garden(GameData.selected_mode == "sandbox")
	_rebuild_all_tile_visuals()


func _setup_materials() -> void:
	_ghost_mat_valid = StandardMaterial3D.new()
	_ghost_mat_valid.albedo_color = Color(0.50, 0.86, 0.56, 0.54)
	_ghost_mat_valid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_valid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_ghost_mat_invalid = StandardMaterial3D.new()
	_ghost_mat_invalid.albedo_color = Color(0.90, 0.44, 0.40, 0.54)
	_ghost_mat_invalid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat_invalid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _build_environment_and_terrain() -> void:
	# Smooth contoured terrain with organic grass/soil/gravel/path splatting & subtle build-mode grid
	_terrain = GardenTerrain.new()
	_terrain.name = "GardenTerrain"
	terrain_root.add_child(_terrain)
	_terrain.setup(_palette)

	# Instanced wind-swaying shader grass + surrounding meadow wildflowers
	_shader_grass = ShaderGrass.new()
	_shader_grass.name = "ShaderGrass"
	terrain_root.add_child(_shader_grass)
	_shader_grass.setup(_palette, GraphicsSettings.get_preset())

	# Decorative scenic perimeter trees on gentle pastel hills outside the plot
	_perimeter_tree_positions.clear()
	_perimeter_tree_nodes.clear()
	var tree_positions := [
		Vector3(-12.5, 0, -9.5), Vector3(-13.2, 0, -2.5), Vector3(-12.0, 0, 6.0),
		Vector3(12.6, 0, -8.5), Vector3(13.4, 0, 1.0), Vector3(12.2, 0, 8.8),
		Vector3(-5.0, 0, -10.8), Vector3(4.2, 0, -11.2), Vector3(8.5, 0, -10.2),
		Vector3(-7.0, 0, 10.6), Vector3(2.8, 0, 11.0),
	]
	var half_w := GardenSimulation.GRID_W * 0.5
	var half_h := GardenSimulation.GRID_H * 0.5
	for i in range(tree_positions.size()):
		var tp: Vector3 = tree_positions[i]
		var ty := _shader_grass._sample_surround_height(tp.x, tp.z, half_w, half_h)
		var placed_pos := Vector3(tp.x, ty, tp.z)
		_perimeter_tree_positions.append(placed_pos)
		var tree_node := _asset_mgr.instantiate_prop("perimeter_tree", "res://assets/models/tree_apple.glb", 7000 + i * 37)
		if tree_node:
			tree_node.position = placed_pos
			var sc := randf_range(1.05, 1.48)
			tree_node.scale *= Vector3(sc, sc, sc)
			tree_node.rotation.y = randf_range(0.0, TAU)
			terrain_root.add_child(tree_node)
			_perimeter_tree_nodes.append(tree_node)


func _build_overlay_grid() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(TILE_SIZE * 0.92, TILE_SIZE * 0.92)
	for gz in range(GardenSimulation.GRID_H):
		for gx in range(GardenSimulation.GRID_W):
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			var wp := grid_to_world(gx, gz)
			mi.position = Vector3(wp.x, 0.025, wp.z)
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.4, 0.8, 0.9, 0.0)
			mi.material_override = mat
			mi.visible = false
			overlay_root.add_child(mi)
			_overlay_meshes.append(mi)


func _build_hover_and_ghost() -> void:
	_hover_cursor = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(TILE_SIZE * 0.96, TILE_SIZE * 0.96)
	_hover_cursor.mesh = pm
	var hm := StandardMaterial3D.new()
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.albedo_color = Color(1.0, 0.96, 0.78, 0.26)
	_hover_cursor.material_override = hm
	_hover_cursor.visible = false
	overlay_root.add_child(_hover_cursor)

	_ghost_holder = Node3D.new()
	_ghost_holder.visible = false
	overlay_root.add_child(_ghost_holder)


func _connect_hud_signals() -> void:
	hud.mode_selected.connect(func(m: String) -> void: _apply_mode(m))
	hud.item_selected.connect(func(m: String, id: String) -> void:
		if m == "build":
			selected_object_id = id
		elif m == "plant":
			selected_plant_id = id
		_apply_mode(m)
	)
	hud.overlay_selected.connect(func(ov: String) -> void:
		active_overlay = ov
		hud.set_active_overlay(ov)
		_refresh_overlays()
	)
	hud.speed_selected.connect(func(spd: float) -> void:
		sim.time_speed = spd
		hud.update_stats(sim)
	)
	hud.rotate_requested.connect(func() -> void: _rotate_placement(15.0))
	hud.grid_snap_toggled.connect(func() -> void:
		grid_snap = not grid_snap
		hud.set_grid_snap_label(grid_snap)
		hud.show_toast("Raster-Platzierung: An" if grid_snap else "Freie Platzierung: Aktiv")
	)
	hud.undo_requested.connect(func() -> void: _do_undo())
	hud.redo_requested.connect(func() -> void: _do_redo())
	hud.photo_mode_toggled.connect(func(en: bool) -> void: _set_photo_mode(en))
	hud.photo_time_selected.connect(func(hr: float) -> void:
		sim.day_time = hr
		if _atmosphere:
			_atmosphere.set_photo_lighting_preset("standard")
		if _postfx:
			_postfx.set_photo_lighting_preset("standard", sim.get_season_index())
		if _particles:
			_particles.set_photo_atmosphere_preset("standard")
		hud.set_active_photo_lighting("standard")
		_update_lighting_and_season()
		hud.update_stats(sim)
	)
	hud.photo_weather_selected.connect(func(wn: String) -> void:
		sim.weather = wn
		_update_lighting_and_season()
		hud.update_stats(sim)
	)
	hud.photo_lighting_selected.connect(func(preset_id: String) -> void:
		if _atmosphere:
			_atmosphere.set_photo_lighting_preset(preset_id)
		if _postfx:
			_postfx.set_photo_lighting_preset(preset_id, sim.get_season_index())
		if _particles:
			_particles.set_photo_atmosphere_preset(preset_id)
		hud.set_active_photo_lighting(preset_id)
		_update_lighting_and_season()
	)
	hud.photo_mist_toggled.connect(func(enabled: bool) -> void:
		if _atmosphere:
			_atmosphere.set_photo_mist_enabled(enabled)
		_update_lighting_and_season()
	)
	hud.dog_call_requested.connect(func() -> void: _call_bello_to_camera())
	hud.dog_treat_requested.connect(func() -> void: _give_bello_treat())
	hud.photo_snapshot_requested.connect(func() -> void:
		AudioManager.play_sfx("shutter", 0.02)
		sim.notify_photo_taken()
		hud.show_toast("Schnappschuss gespeichert! Wunderschöner Blick auf deinen Garten!")
		_check_quest_feedback()
	)
	hud.tutorial_skip_requested.connect(func() -> void:
		sim.tutorial_skipped = true
		hud.update_quest_card(sim, "rosa", "Kein Problem! Gestalte ganz frei nach Lust und Laune – wir sind immer im Lexikon für dich da.")
		hud.show_toast("Aufträge ausgeblendet – freies Gestalten aktiv!")
	)
	hud.quest_selected.connect(func(qid: String) -> void:
		sim.set_pinned_quest(qid)
		hud.update_quest_card(sim)
	)
	hud.quest_cycle_requested.connect(func(dir: int) -> void:
		sim.cycle_pinned_quest(dir)
		hud.update_quest_card(sim)
	)
	hud.save_requested.connect(func() -> void:
		_save_garden_now()
	)
	hud.menu_requested.connect(func() -> void:
		_save_garden_now()
		get_tree().change_scene_to_file("res://scenes/title_screen.tscn")
	)
	hud.economy_changed.connect(func() -> void:
		hud.update_stats(sim)
		_rebuild_all_tile_visuals_if_needed()
		_check_quest_feedback()
	)
	hud.jump_to_build_requested.connect(func(oid: String) -> void:
		selected_object_id = oid
		_apply_mode("build")
	)
	hud.visit_garden_requested.connect(func(gdata: Dictionary) -> void:
		_start_garden_visit(gdata)
	)
	hud.gift_claimed_into_inventory.connect(func(item_id: String, amount: int) -> void:
		sim.economy.add_to_inventory(item_id, amount, 1, true, false)
		hud.update_stats(sim)
		SaveStore.set_value("garden_save_v1", sim.to_save_dict())
	)


func _rebuild_all_tile_visuals_if_needed() -> void:
	hud.update_stats(sim)


func _save_garden_now() -> void:
	SaveStore.set_value("garden_save_v1", sim.to_save_dict())
	hud.show_toast("Garten erfolgreich gespeichert!")


func _apply_pending_online_gift_deductions() -> void:
	if OnlineService.pending_gift_deductions.is_empty():
		return
	var deducted_any: bool = false
	for entry in OnlineService.pending_gift_deductions:
		if entry is Dictionary:
			var iid: String = str((entry as Dictionary).get("item_id", ""))
			var amt: int = maxi(1, int((entry as Dictionary).get("amount", 1)))
			if iid != "":
				var r: Dictionary = sim.economy.consume_stock(iid, amt)
				if bool(r.get("ok", false)):
					deducted_any = true
	OnlineService.pending_gift_deductions.clear()
	if deducted_any:
		SaveStore.set_value("garden_save_v1", sim.to_save_dict())


func _check_online_mailbox_on_start() -> void:
	if not OnlineService.is_online or not OnlineService.has_identity():
		return
	var res: Dictionary = await OnlineService.get_gifts()
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Array:
		var count: int = (res["data"] as Array).size()
		if count > 0:
			hud.show_toast("Du hast %d neue %s im Online-Briefkasten!" % [count, "Geschenke" if count > 1 else "Geschenk"])


func _start_garden_visit(gdata: Dictionary) -> void:
	await SaveStore.set_value("garden_save_v1", sim.to_save_dict())
	if not is_inside_tree():
		return
	OnlineService.active_visit_garden = gdata.duplicate(true)
	OnlineService.visit_inventory_snapshot = sim.economy.inventory.duplicate(true)
	get_tree().change_scene_to_file("res://scenes/online/visit_garden.tscn")


func _auto_publish_if_enabled() -> void:
	if not OnlineService.is_online or not OnlineService.has_identity() or not OnlineService.auto_publish_daily:
		return
	var today: int = sim.get_total_days()
	if today == OnlineService.last_auto_publish_day:
		return
	OnlineService.last_auto_publish_day = today
	var snap: Dictionary = GardenSnapshot.export_snapshot(sim)
	var preview_b64: String = GardenSnapshot.capture_preview_png_base64(get_viewport())
	var res: Dictionary = await OnlineService.publish_garden(
		OnlineService.garden_name,
		sim.economy.dominant_style,
		sim.garden_stars,
		snap,
		preview_b64,
		today
	)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)):
		hud.show_toast("Online-Garten automatisch aktualisiert (%s)" % OnlineService.published_garden_code)


func _apply_mode(mode_name: String) -> void:
	current_mode = mode_name
	var item := selected_object_id if mode_name == "build" else (selected_plant_id if mode_name == "plant" else "")
	hud.set_active_mode(mode_name, item)
	_refresh_ghost_mesh()
	if _terrain:
		var show_grid := (not photo_mode) and (mode_name in ["build", "plant", "water", "demolish"])
		_terrain.set_build_grid_visible(show_grid)


func _rotate_placement(deg: float) -> void:
	placement_rot_deg = fmod(placement_rot_deg + deg, 360.0)
	AudioManager.play_sfx("rotate")
	hud.show_toast("Drehung: %d°" % int(round(placement_rot_deg)))


func _set_photo_mode(enabled: bool) -> void:
	photo_mode = enabled
	hud.set_photo_mode_ui(enabled)
	if camera_rig.has_method("set_photo_mode"):
		camera_rig.set_photo_mode(enabled)
	_hover_cursor.visible = false
	_ghost_holder.visible = false
	hud.update_cursor_preview(false, Vector2.ZERO, "", true)
	if _terrain:
		var show_grid := (not enabled) and (current_mode in ["build", "plant", "water", "demolish"])
		_terrain.set_build_grid_visible(show_grid)
	if enabled:
		_saved_speed_before_pause = sim.time_speed
		sim.time_speed = 0.0
	else:
		if _atmosphere:
			_atmosphere.reset_photo_atmosphere()
		if _postfx:
			_postfx.set_photo_lighting_preset("standard", sim.get_season_index())
		if _particles:
			_particles.set_photo_atmosphere_preset("standard")
		_update_lighting_and_season()
		sim.time_speed = _saved_speed_before_pause if _saved_speed_before_pause > 0.0 else 1.0
		hud.update_stats(sim)


func _call_bello_to_camera() -> void:
	if animal_manager == null or not animal_manager.has_method("call_dog_to"):
		return
	var focus_pos: Vector3 = camera_rig.target_pos if camera_rig != null else Vector3.ZERO
	var res: Dictionary = animal_manager.call_dog_to(focus_pos)
	if bool(res.get("ok", false)):
		if bool(res.get("already_near", false)):
			hud.show_toast("Bello ist schon ganz in deiner Nähe! Klicke ihn zum Streicheln an.")
		else:
			hud.show_toast("Du rufst Bello – er kommt schon angelaufen!")


func _give_bello_treat() -> void:
	if animal_manager == null or not animal_manager.has_method("give_dog_treat"):
		return
	var focus_pos: Vector3 = camera_rig.target_pos if camera_rig != null else Vector3.ZERO
	var res: Dictionary = animal_manager.give_dog_treat(focus_pos)
	if bool(res.get("ok", false)):
		if bool(res.get("coming", false)):
			hud.show_toast("Bello hat das Leckerli gerochen und flitzt herbei!")
		else:
			hud.show_toast("Bello freut sich riesig über das Leckerli! ♥")


var _station_sfx_timer: float = 8.0


func _process(delta: float) -> void:
	sim.step(delta)
	if sim.day_changed:
		_auto_publish_if_enabled()

	if not sim.dirty_tiles.is_empty():
		for c in sim.dirty_tiles:
			_refresh_tile_visual(c.x, c.y, true)
			if sim.plant_grew_stage and _particles:
				_particles.spawn_growth_sparkle(grid_to_world(c.x, c.y))
	if sim.plant_grew_stage:
		AudioManager.play_sfx("grow_pling")
	if sim.leveled_up:
		sim.leveled_up = false
		AudioManager.play_sfx("level_up")
		hud.show_toast("Level-Aufstieg! Du hast Level %d erreicht – neue Pflanzen, Stationen & Rezepte freigeschaltet!" % sim.level)
		_apply_mode(current_mode)

	if _terrain_dirty:
		_terrain_dirty = false
		if _terrain:
			_terrain.rebuild_splatmap(sim, _asset_mgr)
		if _shader_grass:
			_shader_grass.rebuild_for_sim(sim)

	# Flush economy notifications, SFX & low-funds advisor warnings
	if not sim.economy.pending_sfx.is_empty():
		for s_id in sim.economy.pending_sfx:
			AudioManager.play_sfx(str(s_id))
		sim.economy.pending_sfx.clear()
	if not sim.economy.pending_toasts.is_empty():
		hud.show_toast(str(sim.economy.pending_toasts[0]))
		sim.economy.pending_toasts.clear()
	if not sim.neighbors.pending_sfx.is_empty():
		for sfx_id in sim.neighbors.pending_sfx:
			AudioManager.play_sfx(str(sfx_id))
		sim.neighbors.pending_sfx.clear()
	if not sim.neighbors.pending_toasts.is_empty():
		hud.show_toast(str(sim.neighbors.pending_toasts[0]))
		sim.neighbors.pending_toasts.clear()
	if not sim.economy.pending_advisor_warning.is_empty():
		var w := sim.economy.pending_advisor_warning.duplicate()
		sim.economy.pending_advisor_warning.clear()
		hud.update_quest_card(sim, str(w.get("speaker", "flora")), str(w.get("text", "")))

	var wind_speed := maxf(0.35, sim.time_speed)
	_sway_time += delta * wind_speed
	_animate_sway()
	if _water_enhancer:
		_water_enhancer.step(delta * wind_speed)
	if _atmosphere:
		_atmosphere.step(delta, sim.time_speed)
	if _particles:
		_particles.step(delta, sim)
	if _shader_grass:
		var cursor_pt := hovered_world_pos if (not photo_mode and hovered_coord.x >= 0) else Vector3(999.0, 0.0, 999.0)
		var dog_pt := Vector3(999.0, 0.0, 999.0)
		if animal_manager and animal_manager.get("dog") is Node3D and is_instance_valid(animal_manager.get("dog")):
			dog_pt = (animal_manager.get("dog") as Node3D).position
		_shader_grass.step(delta, 1.35 if sim.weather == "Regen" else 1.0, cursor_pt, dog_pt)
	if _terrain:
		_terrain.update_hover(hovered_world_pos, (not photo_mode and hovered_coord.x >= 0), delta)

	if animal_manager and animal_manager.has_method("step"):
		animal_manager.step(delta, sim.time_speed)
	_update_lighting_and_season()

	# Ambient animal sounds for placed coop, beehive, pond
	_station_sfx_timer -= delta
	if _station_sfx_timer <= 0.0:
		_station_sfx_timer = randf_range(9.0, 16.0)
		_play_random_garden_ambient_sfx()

	_hud_refresh_accum += delta
	if _hud_refresh_accum >= 0.25:
		_hud_refresh_accum = 0.0
		hud.update_stats(sim)
		var has_vis := sim.economy.open_days.has(sim.get_weekday_index())
		AudioManager.set_context(sim.day_time, sim.weather, sim.get_season_index(), current_mode, has_vis, sim.is_market_day(), false)
		if active_overlay != "none":
			_refresh_overlays()

	if not photo_mode:
		_update_hover_and_ghost()


func _play_random_garden_ambient_sfx() -> void:
	var pool: Array[String] = []
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid == "huehnerstall" and not pool.has("chicken"):
			pool.append("chicken")
		elif oid == "bienenstock" and not pool.has("bee"):
			pool.append("bee")
		elif oid == "gartenteich" and not pool.has("frog"):
			pool.append("frog")
	if not pool.is_empty():
		AudioManager.play_sfx(pool[randi() % pool.size()])


func _animate_sway() -> void:
	var wind_amp := 1.45 if sim.weather == "Regen" else 1.0
	for k in _tile_plant_nodes.keys():
		var n: Node3D = _tile_plant_nodes[k]
		if is_instance_valid(n):
			var phase := n.position.x * 0.65 + n.position.z * 0.48
			n.rotation.z = sin(_sway_time * 1.9 + phase) * 0.042 * wind_amp
			n.rotation.x = cos(_sway_time * 1.3 + phase * 0.7) * 0.022 * wind_amp
	for t_node in _perimeter_tree_nodes:
		if is_instance_valid(t_node):
			var phase := t_node.position.x * 0.28 + t_node.position.z * 0.22
			t_node.rotation.z = sin(_sway_time * 1.15 + phase) * 0.018 * wind_amp
			t_node.rotation.x = cos(_sway_time * 0.85 + phase) * 0.012 * wind_amp


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.ctrl_pressed and ek.keycode == KEY_Z:
				_do_undo()
				get_viewport().set_input_as_handled()
				return
			if ek.ctrl_pressed and ek.keycode == KEY_Y:
				_do_redo()
				get_viewport().set_input_as_handled()
				return
			match ek.keycode:
				KEY_W:
					if not photo_mode:
						hud.toggle_economy_modal()
				KEY_N:
					if not photo_mode:
						hud.toggle_neighbors_modal()
				KEY_O:
					if not photo_mode:
						hud.toggle_online_modal()
				KEY_H:
					if not photo_mode and not hud.is_any_modal_open():
						_call_bello_to_camera()
				KEY_F:
					_set_photo_mode(not photo_mode)
				KEY_B:
					if not photo_mode:
						_apply_mode("build")
				KEY_P:
					if not photo_mode:
						_apply_mode("plant")
				KEY_G:
					if not photo_mode:
						_apply_mode("water")
				KEY_R:
					if not photo_mode:
						_rotate_placement(45.0 if ek.shift_pressed else 15.0)
				KEY_SPACE:
					if not photo_mode:
						if sim.time_speed > 0.0:
							_saved_speed_before_pause = sim.time_speed
							sim.time_speed = 0.0
						else:
							sim.time_speed = _saved_speed_before_pause if _saved_speed_before_pause > 0.0 else 1.0
						hud.update_stats(sim)
				KEY_ESCAPE:
					if photo_mode:
						_set_photo_mode(false)
					elif hud.is_any_modal_open():
						hud.close_all_modals()
					else:
						_apply_mode("inspect")

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not photo_mode and not hud.is_any_modal_open():
			_handle_primary_click(mb.position)


func _raycast_ground(screen_pos: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {"hit": false}
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return {"hit": false}
	var t := -origin.y / dir.y
	if t < 0.0:
		return {"hit": false}
	var pos := origin + dir * t
	var gx := int(floor((pos.x / TILE_SIZE) + GardenSimulation.GRID_W * 0.5))
	var gz := int(floor((pos.z / TILE_SIZE) + GardenSimulation.GRID_H * 0.5))
	return {
		"hit": sim.is_valid_coord(gx, gz),
		"world_pos": pos,
		"coord": Vector2i(gx, gz),
	}


func grid_to_world(gx: int, gz: int) -> Vector3:
	var wx := (float(gx) - GardenSimulation.GRID_W * 0.5 + 0.5) * TILE_SIZE
	var wz := (float(gz) - GardenSimulation.GRID_H * 0.5 + 0.5) * TILE_SIZE
	return Vector3(wx, 0.0, wz)


func _update_hover_and_ghost() -> void:
	var mouse_pos := get_viewport().get_mouse_position()
	var rc := _raycast_ground(mouse_pos)
	if not bool(rc.get("hit", false)):
		hovered_coord = Vector2i(-1, -1)
		_hover_cursor.visible = false
		_ghost_holder.visible = false
		hud.update_cursor_preview(false, mouse_pos, "", true)
		return

	hovered_coord = rc["coord"]
	hovered_world_pos = rc["world_pos"]
	var gx := hovered_coord.x
	var gz := hovered_coord.y
	var wp := grid_to_world(gx, gz)

	_hover_cursor.visible = true
	_hover_cursor.position = Vector3(wp.x, 0.03, wp.z)

	# Update bottom-right tile readout
	var tile := sim.get_tile(gx, gz)
	var status_parts: Array[String] = []
	var oid: String = str(tile.get("object_id", ""))
	var pid: String = str(tile.get("plant_id", ""))
	if oid != "":
		status_parts.append(str(GameData.get_object(oid).get("name", oid)))
	if pid != "":
		var pname: String = str(GameData.get_plant(pid).get("name", pid))
		if bool(tile.get("harvest_ready", false)):
			status_parts.append(pname + " (Erntereif!)")
		else:
			status_parts.append("%s (%d%%)" % [pname, int(round(float(tile.get("plant_growth", 0.0)) * 100.0))])
	elif bool(tile.get("weed", false)):
		status_parts.append("Wildwuchs (Klick zum Jäten)")
	if status_parts.is_empty():
		status_parts.append("Freie Wiese")
	status_parts.append("Wasser %d%%" % int(round(float(tile.get("moisture", 0.5)) * 100.0)))
	status_parts.append("Nährst. %d%%" % int(round(float(tile.get("nutrients", 0.5)) * 100.0)))
	var animal_lbl := ""
	if current_mode == "inspect" and animal_manager and animal_manager.has_method("get_hovered_animal_label"):
		animal_lbl = animal_manager.get_hovered_animal_label(mouse_pos, get_viewport().get_camera_3d())
	if animal_lbl != "":
		hud.update_tile_info(animal_lbl)
	else:
		hud.update_tile_info(" • ".join(status_parts))

	# Ghost preview & floating cost badge
	if current_mode == "build":
		var chk := sim.can_place_object(gx, gz, selected_object_id)
		var valid: bool = bool(chk.get("ok", false))
		var odef := GameData.get_object(selected_object_id)
		var pos_x := wp.x if grid_snap else hovered_world_pos.x
		var pos_z := wp.z if grid_snap else hovered_world_pos.z
		_ghost_holder.visible = true
		_ghost_holder.position = Vector3(pos_x, 0.02, pos_z)
		_ghost_holder.rotation.y = deg_to_rad(placement_rot_deg)
		_tint_ghost(valid)
		var txt := "%s • %d €" % [str(odef.get("name", "")), int(odef.get("price", 0))]
		if not valid:
			txt = str(chk.get("reason", "Nicht möglich"))
		hud.update_cursor_preview(true, mouse_pos, txt, valid)
	elif current_mode == "plant":
		var chk := sim.can_plant(gx, gz, selected_plant_id)
		var valid: bool = bool(chk.get("ok", false))
		var pdef := GameData.get_plant(selected_plant_id)
		var y_off := _get_plant_y_offset(oid)
		_ghost_holder.visible = true
		_ghost_holder.position = Vector3(wp.x, y_off, wp.z)
		_ghost_holder.rotation.y = 0.0
		_tint_ghost(valid)
		var txt := "%s • %d €" % [str(pdef.get("name", "")), int(pdef.get("price", 0))]
		if not valid:
			txt = str(chk.get("reason", "Nicht möglich"))
		hud.update_cursor_preview(true, mouse_pos, txt, valid)
	elif current_mode == "water":
		_ghost_holder.visible = false
		hud.update_cursor_preview(true, mouse_pos, "Gießen • %d €" % sim.get_water_cost(), true)
	else:
		_ghost_holder.visible = false
		hud.update_cursor_preview(false, mouse_pos, "", true)


func _refresh_ghost_mesh() -> void:
	for c in _ghost_holder.get_children():
		c.queue_free()
	_ghost_model_path = ""

	var path := ""
	if current_mode == "build":
		path = str(GameData.get_object(selected_object_id).get("model", ""))
	elif current_mode == "plant":
		var stages: Array = GameData.get_plant(selected_plant_id).get("stage_models", [])
		if stages.size() > 0:
			path = str(stages[stages.size() - 1])
	if path != "":
		var inst := _instantiate_model(path)
		if inst:
			_ghost_holder.add_child(inst)
			_ghost_model_path = path


func _tint_ghost(valid: bool) -> void:
	var mat := _ghost_mat_valid if valid else _ghost_mat_invalid
	_apply_material_recursive(_ghost_holder, mat)


func _apply_material_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material_recursive(child, mat)


func _handle_primary_click(screen_pos: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if current_mode == "inspect" and animal_manager and animal_manager.has_method("try_interact_at_screen_pos"):
		if bool(animal_manager.try_interact_at_screen_pos(screen_pos, cam)):
			return

	var rc := _raycast_ground(screen_pos)
	if not bool(rc.get("hit", false)):
		return
	var coord: Vector2i = rc["coord"]
	var gx := coord.x
	var gz := coord.y
	var wp := grid_to_world(gx, gz)

	if current_mode == "build":
		var offset := Vector2.ZERO
		if not grid_snap:
			var hit_p: Vector3 = rc["world_pos"]
			offset = Vector2(clampf(hit_p.x - wp.x, -0.35, 0.35), clampf(hit_p.z - wp.z, -0.35, 0.35))
		var res := sim.place_object(gx, gz, selected_object_id, placement_rot_deg, offset)
		if bool(res.get("ok", false)):
			AudioManager.play_sfx(AudioManager.get_material_place_sfx(selected_object_id))
			if int(res.get("cost", 0)) > 0:
				AudioManager.play_sfx("money_out")
			_refresh_tile_visual(gx, gz, true)
			if animal_manager and animal_manager.has_method("on_object_placed"):
				animal_manager.on_object_placed(gx, gz, selected_object_id)
			var odef := GameData.get_object(selected_object_id)
			var tip: String = str(odef.get("rosa_tip", ""))
			if tip != "" and sim.get_current_quest_info().is_empty():
				hud.update_quest_card(sim, "rosa", tip)
			hud.update_stats(sim)
			_check_quest_feedback()
		else:
			if animal_manager and animal_manager.has_method("try_interact_at_screen_pos") and bool(animal_manager.try_interact_at_screen_pos(screen_pos, cam)):
				return
			AudioManager.play_sfx("error")
			hud.show_toast(str(res.get("reason", "Hier nicht baubar")))

	elif current_mode == "plant":
		var res := sim.plant_seed(gx, gz, selected_plant_id)
		if bool(res.get("ok", false)):
			AudioManager.play_sfx("plant")
			_refresh_tile_visual(gx, gz, true)
			var pdef := GameData.get_plant(selected_plant_id)
			var tip: String = str(pdef.get("flora_tip", ""))
			if tip != "" and sim.get_current_quest_info().is_empty():
				hud.update_quest_card(sim, "flora", tip)
			hud.update_stats(sim)
			_check_quest_feedback()
		else:
			if animal_manager and animal_manager.has_method("try_interact_at_screen_pos") and bool(animal_manager.try_interact_at_screen_pos(screen_pos, cam)):
				return
			AudioManager.play_sfx("error")
			hud.show_toast(str(res.get("reason", "Hier nicht pflanzbar")))

	elif current_mode == "water":
		var res := sim.water_tile(gx, gz)
		if bool(res.get("ok", false)):
			AudioManager.play_sfx("water")
			_spawn_watering_fx(wp)
			_refresh_tile_visual(gx, gz, true)
			hud.update_stats(sim)
			_check_quest_feedback()
		else:
			if animal_manager and animal_manager.has_method("try_interact_at_screen_pos") and bool(animal_manager.try_interact_at_screen_pos(screen_pos, cam)):
				return
			AudioManager.play_sfx("error")
			hud.show_toast(str(res.get("reason", "Gießen nicht möglich")))

	elif current_mode == "fertilize":
		var res := sim.fertilize_tile(gx, gz)
		if bool(res.get("ok", false)):
			AudioManager.play_sfx("dig")
			if bool(res.get("used_compost", false)):
				hud.show_toast("Mit kostenlosem Bio-Kompost gedüngt! (+45% Nährstoffe, Bio-Siegel aktiv)")
			else:
				hud.show_toast("Mit Kunstdünger gedüngt (-%d €, +45%% Nährstoffe)" % int(res.get("cost", 8)))
			hud.update_stats(sim)
		else:
			AudioManager.play_sfx("error")
			hud.show_toast(str(res.get("reason", "Düngen nicht möglich")))

	elif current_mode == "maintain":
		var res := sim.maintain_tile(gx, gz)
		if bool(res.get("ok", false)):
			AudioManager.play_sfx("place_wood")
			hud.show_toast("Objekt gepflegt & repariert (-%d €) – volle Ästhetik!" % int(res.get("cost", 10)))
			hud.update_stats(sim)
		else:
			AudioManager.play_sfx("error")
			hud.show_toast(str(res.get("reason", "Keine Wartung nötig")))

	elif current_mode == "demolish":
		var res := sim.demolish_tile(gx, gz)
		if bool(res.get("ok", false)):
			AudioManager.play_sfx("demolish")
			_refresh_tile_visual(gx, gz, false)
			hud.show_toast("Entfernt (+%d € Erstattung)" % int(res.get("refund", 0)))
			hud.update_stats(sim)

	else: # inspect / harvest / weed / open station
		var tile := sim.get_tile(gx, gz)
		var res := sim.harvest_or_clear(gx, gz)
		if bool(res.get("ok", false)):
			var act: String = str(res.get("action", ""))
			if act == "harvest":
				AudioManager.play_sfx("harvest")
				var q_str: String = str(res.get("quality_name", "Bronze"))
				var bio_s := " • Bio" if bool(res.get("is_organic", true)) else ""
				var heir_s := " • Alte Sorte" if bool(res.get("is_heirloom", false)) else ""
				hud.show_toast("%s (%s%s%s) ins Lager geerntet! (~%d €)" % [
					str(res.get("name", "Ernte")), q_str, bio_s, heir_s, int(res.get("value", 0))
				])
			else:
				AudioManager.play_sfx("prune")
				hud.show_toast("Wildwuchs entfernt! +%d €" % int(res.get("value", 5)))
			_refresh_tile_visual(gx, gz, false)
			hud.update_stats(sim)
			_check_quest_feedback()
		else:
			var oid: String = str(tile.get("object_id", ""))
			if oid != "":
				var odef := GameData.get_object(oid)
				if bool(odef.get("is_station", false)):
					hud.toggle_economy_modal("processing")
				elif bool(odef.get("is_market_stand", false)):
					hud.toggle_economy_modal("market")
				elif bool(odef.get("is_cafe", false)):
					hud.toggle_neighbors_modal("cafe")


func _check_quest_feedback() -> void:
	if not sim.quest_advanced_message.is_empty():
		var msg := sim.quest_advanced_message.duplicate()
		sim.quest_advanced_message.clear()
		if bool(msg.get("completed", false)):
			AudioManager.play_sfx("quest", 0.02)
			var sb: float = float(msg.get("star_boost", 0.0))
			var star_txt := (" • +%.2f ★" % sb) if sb > 0.0 else ""
			hud.show_toast("Auftrag abgeschlossen: %s! +%d € • +%d XP%s" % [
				str(msg.get("quest_title", "")),
				int(msg.get("reward_money", 0)),
				int(msg.get("reward_xp", 0)),
				star_txt,
			])
			hud.update_quest_card(sim, str(msg.get("speaker", "rosa")), str(msg.get("dialogue", "")))
			_save_garden_now()
		else:
			AudioManager.play_sfx("harvest", 0.03)
			if bool(msg.get("step_done", false)) and str(msg.get("quest_id", "")) != sim.pinned_quest_id:
				hud.show_toast("Teilziel erreicht (%s)!" % str(msg.get("quest_title", "")))
			hud.update_quest_card(sim)
		hud.update_stats(sim)


func _do_undo() -> void:
	var res := sim.undo()
	if bool(res.get("ok", false)):
		var c: Vector2i = res["coord"]
		_refresh_tile_visual(c.x, c.y, false)
		hud.update_stats(sim)
		hud.show_toast("Rückgängig gemacht")
		AudioManager.play_sfx("undo")


func _do_redo() -> void:
	var res := sim.redo()
	if bool(res.get("ok", false)):
		var c: Vector2i = res["coord"]
		_refresh_tile_visual(c.x, c.y, true)
		hud.update_stats(sim)
		hud.show_toast("Wiederhergestellt")
		AudioManager.play_sfx("click")


func _spawn_watering_fx(world_pos: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = world_pos + Vector3(0.0, 0.72, 0.0)
	fx_root.add_child(holder)

	var can := _instantiate_model("res://assets/models/watering_can_3d.glb")
	if can:
		can.position = Vector3(-0.36, 0.12, 0.0)
		holder.add_child(can)
		var tw := create_tween()
		tw.tween_property(can, "rotation_degrees:z", -38.0, 0.22).set_trans(Tween.TRANS_SINE)
		tw.tween_interval(0.35)
		tw.tween_property(can, "scale", Vector3(0.01, 0.01, 0.01), 0.18)

	# Water droplets burst
	var p := CPUParticles3D.new()
	p.amount = 28
	p.one_shot = true
	p.lifetime = 0.55
	p.explosiveness = 0.2
	p.direction = Vector3(0.25, -1.0, 0.0)
	p.spread = 22.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.8
	p.gravity = Vector3(0.0, -7.5, 0.0)
	var sph := SphereMesh.new()
	sph.radius = 0.032
	sph.height = 0.064
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.80, 0.98, 0.9)
	sph.material = mat
	p.mesh = sph
	holder.add_child(p)
	p.emitting = true

	var cleanup := create_tween()
	cleanup.tween_interval(0.95)
	cleanup.tween_callback(func() -> void:
		if is_instance_valid(holder):
			holder.queue_free()
	)


func _rebuild_all_tile_visuals() -> void:
	for k in _tile_object_nodes.keys():
		if is_instance_valid(_tile_object_nodes[k]):
			_tile_object_nodes[k].queue_free()
	for k in _tile_plant_nodes.keys():
		if is_instance_valid(_tile_plant_nodes[k]):
			_tile_plant_nodes[k].queue_free()
	for k in _tile_weed_nodes.keys():
		if is_instance_valid(_tile_weed_nodes[k]):
			_tile_weed_nodes[k].queue_free()
	for k in _tile_light_nodes.keys():
		if is_instance_valid(_tile_light_nodes[k]):
			_tile_light_nodes[k].queue_free()
	_tile_object_nodes.clear()
	_tile_plant_nodes.clear()
	_tile_weed_nodes.clear()
	_tile_light_nodes.clear()

	for gz in range(GardenSimulation.GRID_H):
		for gx in range(GardenSimulation.GRID_W):
			_refresh_tile_visual(gx, gz, false)

	_terrain_dirty = false
	if _terrain:
		_terrain.rebuild_splatmap(sim, _asset_mgr)
	if _shader_grass:
		_shader_grass.rebuild_for_sim(sim)


func _refresh_tile_visual(gx: int, gz: int, pop_anim: bool) -> void:
	var key := "%d_%d" % [gx, gz]
	var tile := sim.get_tile(gx, gz)
	if tile.is_empty():
		return
	var wp := grid_to_world(gx, gz)
	var tile_seed := gx * 73 + gz * 197 + 13

	# Clear old nodes for this tile
	for dict in [_tile_object_nodes, _tile_plant_nodes, _tile_weed_nodes, _tile_light_nodes]:
		if dict.has(key):
			if is_instance_valid(dict[key]):
				dict[key].queue_free()
			dict.erase(key)

	# 1. Weed
	if bool(tile["weed"]):
		var wn := _asset_mgr.instantiate_prop("weed_clump", "res://assets/models/weed_clump.glb", tile_seed)
		if wn:
			wn.position = wp
			wn.rotation.y = float((gx * 37 + gz * 71) % 360) * PI / 180.0
			entities_root.add_child(wn)
			_tile_weed_nodes[key] = wn

	# 2. Object
	var oid: String = str(tile["object_id"])
	if oid != "":
		var odef := GameData.get_object(oid)
		var onode := _asset_mgr.instantiate_object(oid, str(odef.get("model", "")), tile_seed, false)
		if onode:
			onode.position = Vector3(wp.x + float(tile["object_offset_x"]), 0.0, wp.z + float(tile["object_offset_z"]))
			onode.rotation.y = deg_to_rad(float(tile["object_rot"]))
			entities_root.add_child(onode)
			_tile_object_nodes[key] = onode
			if pop_anim:
				_pop_in(onode)
				if _particles:
					_particles.spawn_place_dust(onode.position)

			if bool(odef.get("is_light", false)):
				var light := OmniLight3D.new()
				light.light_color = _palette.get_material_color("lantern_glow", Color(1.0, 0.84, 0.52))
				light.omni_range = 4.8
				light.light_energy = 0.0
				light.position = onode.position + Vector3(0.0, float(odef.get("light_y", 1.1)), 0.0)
				entities_root.add_child(light)
				if _atmosphere:
					_atmosphere.attach_glow_halo(light)
				_tile_light_nodes[key] = light

			# 3D spatial water sound on ponds & water features
			if oid in ["gartenteich", "vogeltraenke", "zisterne"]:
				var wp3d := AudioManager.create_spatial_water_player()
				onode.add_child(wp3d)

			# Warm grill ember glow & cozy rising smoke particles on Außenküche
			if oid == "aussenkueche":
				_attach_outdoor_kitchen_fx(onode)

	# 3. Plant
	var pid: String = str(tile["plant_id"])
	if pid != "":
		var pdef := GameData.get_plant(pid)
		var stages: Array = pdef.get("stage_models", [])
		var st_idx := clampi(int(tile["plant_stage"]), 0, maxi(0, stages.size() - 1))
		var stage_ratio := float(st_idx + 1) / float(maxi(1, stages.size()))
		var stage_path := str(stages[st_idx]) if stages.size() > 0 else ""
		var pnode := _asset_mgr.instantiate_plant(pid, stage_path, stage_ratio, tile_seed + 503, false)
		if pnode:
			var y_base := _get_plant_y_offset(oid)
			pnode.position = Vector3(wp.x, y_base, wp.z)
			# Smooth visual scale progression for plants sharing a mesh across stages
			if pid != "tomate" and st_idx >= 2:
				var s_val := 0.72 if st_idx == 2 else 1.0
				pnode.scale *= Vector3(s_val, s_val, s_val)
			entities_root.add_child(pnode)
			_tile_plant_nodes[key] = pnode
			if pop_anim:
				_pop_in(pnode)
				if _particles:
					_particles.spawn_place_dust(pnode.position)

	_terrain_dirty = true


func _get_plant_y_offset(oid: String) -> float:
	if oid == "":
		return 0.0
	var odef: Dictionary = GameData.get_object(oid)
	return float(odef.get("plant_y_offset", 0.0))


func _attach_outdoor_kitchen_fx(kitchen_node: Node3D) -> void:
	# Soft warm grill ember light above the right-side grate
	var grill_light := OmniLight3D.new()
	grill_light.name = "GrillEmberLight"
	grill_light.light_color = Color(1.0, 0.56, 0.24)
	grill_light.light_energy = 0.65
	grill_light.omni_range = 2.6
	grill_light.position = Vector3(0.22, 0.78, 0.0)
	kitchen_node.add_child(grill_light)

	# Cozy rising grill smoke wisps
	var smoke := CPUParticles3D.new()
	smoke.name = "GrillSmoke"
	smoke.position = Vector3(0.22, 0.68, 0.0)
	smoke.amount = 14
	smoke.lifetime = 2.1
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.13, 0.02, 0.13)
	smoke.direction = Vector3(0.10, 1.0, 0.05)
	smoke.spread = 18.0
	smoke.initial_velocity_min = 0.28
	smoke.initial_velocity_max = 0.55
	smoke.gravity = Vector3(0.04, 0.08, 0.0)
	smoke.scale_amount_min = 0.55
	smoke.scale_amount_max = 1.35
	var sph := SphereMesh.new()
	sph.radius = 0.055
	sph.height = 0.11
	sph.radial_segments = 6
	sph.rings = 4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.95, 0.93, 0.90, 0.36)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sph.material = smat
	smoke.mesh = sph
	smoke.emitting = true
	kitchen_node.add_child(smoke)


func _pop_in(node: Node3D) -> void:
	# Juicy squash-and-stretch pop-in animation (Townscaper / Tiny Glade tactile feel)
	var target_s := node.scale
	node.scale = Vector3(target_s.x * 1.26, target_s.y * 0.22, target_s.z * 1.26)
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(target_s.x * 0.92, target_s.y * 1.15, target_s.z * 0.92), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", target_s, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _instantiate_model(path: String) -> Node3D:
	if _asset_mgr:
		return _asset_mgr.instantiate_raw(path)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var res: Variant = load(path)
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		if inst is Node3D:
			return inst as Node3D
	return null


func _refresh_overlays() -> void:
	var show_ov := active_overlay != "none"
	for gz in range(GardenSimulation.GRID_H):
		for gx in range(GardenSimulation.GRID_W):
			var idx := gz * GardenSimulation.GRID_W + gx
			var mi := _overlay_meshes[idx]
			mi.visible = show_ov
			if not show_ov:
				continue
			var tile := sim.get_tile(gx, gz)
			var mat := mi.material_override as StandardMaterial3D
			if active_overlay == "water":
				var m := float(tile.get("moisture", 0.5))
				mat.albedo_color = Color(0.85, 0.62, 0.35, 0.45).lerp(Color(0.22, 0.68, 0.95, 0.52), m)
			elif active_overlay == "sun":
				var s := float(tile.get("sun", 0.85))
				mat.albedo_color = Color(0.32, 0.40, 0.68, 0.45).lerp(Color(1.0, 0.86, 0.32, 0.50), s)
			elif active_overlay == "nutrients":
				var n := float(tile.get("nutrients", 0.6))
				mat.albedo_color = Color(0.75, 0.48, 0.36, 0.45).lerp(Color(0.34, 0.78, 0.40, 0.50), n)


func _update_lighting_and_season() -> void:
	var s_idx := sim.get_season_index()
	if s_idx != _last_season_idx:
		_last_season_idx = s_idx
		if _asset_mgr:
			_asset_mgr.set_season(s_idx)
		if _terrain:
			_terrain.apply_season(s_idx)
		if _shader_grass:
			_shader_grass.apply_season(s_idx)
		if _postfx:
			_postfx.apply_season(s_idx)

	var sky_hor := Color(0.78, 0.88, 0.94)
	if _atmosphere:
		sky_hor = _atmosphere.update_atmosphere(sim, _tile_light_nodes)
	if _water_enhancer:
		_water_enhancer.update_season_and_sky(s_idx, sky_hor)
