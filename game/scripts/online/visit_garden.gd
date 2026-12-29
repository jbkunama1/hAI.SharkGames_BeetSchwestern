extends Node3D
## Read-only 3D visit scene for inspecting another player's published garden snapshot.
## Same 3D render pipeline as GardenWorld, free camera (mouse/keyboard/gamepad),
## no building or simulation, Flora/Rosa commentary, Like (1/day), Gift, and Favorite.

const TILE_SIZE: float = 1.0

var sim: GardenSimulation
var garden_meta: Dictionary = {}
var garden_code: String = ""
var current_likes: int = 0

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var camera_rig: Node3D = $CameraRig
@onready var terrain_root: Node3D = $TerrainRoot
@onready var entities_root: Node3D = $EntitiesRoot
@onready var fx_root: Node3D = $FxRoot

# Stylized Render Pipeline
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

var _tile_plant_nodes: Dictionary = {}
var _tile_light_nodes: Dictionary = {}
var _perimeter_tree_nodes: Array[Node3D] = []
var _sway_time: float = 0.0

# Visit HUD elements
var _hud_layer: CanvasLayer
var _lbl_likes: Label
var _btn_like: Button
var _btn_fav: Button
var _btn_gift: Button
var _gift_modal: PanelContainer
var _gift_item_option: OptionButton
var _gift_msg_option: OptionButton
var _gift_status_lbl: Label
var _gift_item_ids: Array[String] = []
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween


func _ready() -> void:
	GraphicsSettings.ensure_initialized()
	garden_meta = OnlineService.active_visit_garden.duplicate(true)
	garden_code = str(garden_meta.get("code", "")).to_upper()
	current_likes = int(garden_meta.get("likes", 0))

	var snap: Dictionary = {}
	if garden_meta.get("snapshot") is Dictionary:
		snap = garden_meta["snapshot"]
	sim = GardenSnapshot.import_snapshot(snap)

	_setup_render_pipeline()
	_build_environment_and_terrain()
	_build_all_tile_visuals()
	_update_lighting_and_season()
	_build_visit_hud()
	_configure_touch_gamepad(true)


func _exit_tree() -> void:
	PillowfortGamepad.clear_controls()
	if _quality_listener.is_valid():
		GraphicsSettings.remove_listener(_quality_listener)


func _configure_touch_gamepad(active: bool) -> void:
	if active:
		PillowfortGamepad.set_controls({
			"dpad": "wasd",
			"zoom": true,
			"b": {"label": "Zurück", "key": "Escape"},
		}, func(dx: float, dy: float) -> void:
			if camera_rig != null:
				camera_rig.target_yaw -= dx * 0.0065
				camera_rig.target_pitch = clampf(camera_rig.target_pitch - dy * 0.005, deg_to_rad(-65.0), deg_to_rad(-18.0))
		)
	else:
		PillowfortGamepad.clear_controls()


func _setup_render_pipeline() -> void:
	var preset: Dictionary = GraphicsSettings.get_preset()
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


func _build_environment_and_terrain() -> void:
	_terrain = GardenTerrain.new()
	_terrain.name = "GardenTerrain"
	terrain_root.add_child(_terrain)
	_terrain.setup(_palette)

	_shader_grass = ShaderGrass.new()
	_shader_grass.name = "ShaderGrass"
	terrain_root.add_child(_shader_grass)
	_shader_grass.setup(_palette, GraphicsSettings.get_preset())

	_perimeter_tree_nodes.clear()
	var tree_positions := [
		Vector3(-12.5, 0, -9.5), Vector3(-13.2, 0, -2.5), Vector3(-12.0, 0, 6.0),
		Vector3(12.6, 0, -8.5), Vector3(13.4, 0, 1.0), Vector3(12.2, 0, 8.8),
		Vector3(-5.0, 0, -10.8), Vector3(4.2, 0, -11.2), Vector3(8.5, 0, -10.2),
		Vector3(-7.0, 0, 10.6), Vector3(2.8, 0, 11.0),
	]
	var half_w: float = GardenSimulation.GRID_W * 0.5
	var half_h: float = GardenSimulation.GRID_H * 0.5
	for i in range(tree_positions.size()):
		var tp: Vector3 = tree_positions[i]
		var ty: float = _shader_grass._sample_surround_height(tp.x, tp.z, half_w, half_h)
		var tree_node: Node3D = _asset_mgr.instantiate_prop("perimeter_tree", "res://assets/models/tree_apple.glb", 7000 + i * 37)
		if tree_node:
			tree_node.position = Vector3(tp.x, ty, tp.z)
			var sc: float = 1.15 + float((i * 19) % 30) * 0.01
			tree_node.scale *= Vector3(sc, sc, sc)
			tree_node.rotation.y = float((i * 57) % 360) * PI / 180.0
			terrain_root.add_child(tree_node)
			_perimeter_tree_nodes.append(tree_node)


func grid_to_world(gx: int, gz: int) -> Vector3:
	var wx: float = (float(gx) - GardenSimulation.GRID_W * 0.5 + 0.5) * TILE_SIZE
	var wz: float = (float(gz) - GardenSimulation.GRID_H * 0.5 + 0.5) * TILE_SIZE
	return Vector3(wx, 0.0, wz)


func _build_all_tile_visuals() -> void:
	for gz in range(GardenSimulation.GRID_H):
		for gx in range(GardenSimulation.GRID_W):
			var tile: Dictionary = sim.get_tile(gx, gz)
			if tile.is_empty():
				continue
			var key: String = "%d_%d" % [gx, gz]
			var wp: Vector3 = grid_to_world(gx, gz)
			var tile_seed: int = gx * 73 + gz * 197 + 13

			if bool(tile.get("weed", false)):
				var wn: Node3D = _asset_mgr.instantiate_prop("weed_clump", "res://assets/models/weed_clump.glb", tile_seed)
				if wn:
					wn.position = wp
					wn.rotation.y = float((gx * 37 + gz * 71) % 360) * PI / 180.0
					entities_root.add_child(wn)

			var oid: String = str(tile.get("object_id", ""))
			if oid != "":
				var odef: Dictionary = GameData.get_object(oid)
				var onode: Node3D = _asset_mgr.instantiate_object(oid, str(odef.get("model", "")), tile_seed, false)
				if onode:
					onode.position = Vector3(wp.x + float(tile.get("object_offset_x", 0.0)), 0.0, wp.z + float(tile.get("object_offset_z", 0.0)))
					onode.rotation.y = deg_to_rad(float(tile.get("object_rot", 0.0)))
					entities_root.add_child(onode)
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

			var pid: String = str(tile.get("plant_id", ""))
			if pid != "":
				var pdef: Dictionary = GameData.get_plant(pid)
				var stages: Array = pdef.get("stage_models", [])
				var st_idx: int = clampi(int(tile.get("plant_stage", 0)), 0, maxi(0, stages.size() - 1))
				var stage_ratio: float = float(st_idx + 1) / float(maxi(1, stages.size()))
				var stage_path: String = str(stages[st_idx]) if stages.size() > 0 else ""
				var pnode: Node3D = _asset_mgr.instantiate_plant(pid, stage_path, stage_ratio, tile_seed + 503, false)
				if pnode:
					var y_base: float = float(GameData.get_object(oid).get("plant_y_offset", 0.0)) if oid != "" else 0.0
					pnode.position = Vector3(wp.x, y_base, wp.z)
					if pid != "tomate" and st_idx >= 2:
						var s_val: float = 0.72 if st_idx == 2 else 1.0
						pnode.scale *= Vector3(s_val, s_val, s_val)
					entities_root.add_child(pnode)
					_tile_plant_nodes[key] = pnode

	if _terrain:
		_terrain.rebuild_splatmap(sim, _asset_mgr)
		_terrain.set_build_grid_visible(false)
	if _shader_grass:
		_shader_grass.rebuild_for_sim(sim)


func _update_lighting_and_season() -> void:
	var s_idx: int = sim.get_season_index()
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


func _process(delta: float) -> void:
	# Pure visual ambience (NO simulation step!)
	_sway_time += delta * 0.85
	var wind_amp: float = 1.4 if sim.weather == "Regen" else 1.0
	for k in _tile_plant_nodes.keys():
		var n: Node3D = _tile_plant_nodes[k]
		if is_instance_valid(n):
			var phase: float = n.position.x * 0.65 + n.position.z * 0.48
			n.rotation.z = sin(_sway_time * 1.9 + phase) * 0.042 * wind_amp
			n.rotation.x = cos(_sway_time * 1.3 + phase * 0.7) * 0.022 * wind_amp
	for t_node in _perimeter_tree_nodes:
		if is_instance_valid(t_node):
			var phase: float = t_node.position.x * 0.28 + t_node.position.z * 0.22
			t_node.rotation.z = sin(_sway_time * 1.15 + phase) * 0.018 * wind_amp
			t_node.rotation.x = cos(_sway_time * 0.85 + phase) * 0.012 * wind_amp

	if _water_enhancer:
		_water_enhancer.step(delta * 0.85)
	if _atmosphere:
		_atmosphere.step(delta, 0.5)
	if _particles:
		_particles.step(delta, sim)
	if _shader_grass:
		_shader_grass.step(delta, 1.35 if sim.weather == "Regen" else 1.0, Vector3(999.0, 0.0, 999.0), Vector3(999.0, 0.0, 999.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo and ek.keycode == KEY_ESCAPE:
			if _gift_modal and _gift_modal.visible:
				_set_gift_modal_visible(false)
			else:
				_return_to_own_garden()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_B:
			if _gift_modal and _gift_modal.visible:
				_set_gift_modal_visible(false)
			else:
				_return_to_own_garden()


func _return_to_own_garden() -> void:
	AudioManager.play_sfx("click")
	GameData.load_saved_garden = true
	get_tree().change_scene_to_file("res://scenes/garden_world.tscn")


# ==============================================================================
# VISIT HUD (Glassmorphism matching GameData.cozy_theme)
# ==============================================================================

func _build_visit_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = GameData.cozy_theme
	_hud_layer.add_child(root)

	# Top Bar
	var top_m := MarginContainer.new()
	top_m.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_m.add_theme_constant_override("margin_left", 16)
	top_m.add_theme_constant_override("margin_right", 16)
	top_m.add_theme_constant_override("margin_top", 12)
	root.add_child(top_m)

	var top_p := PanelContainer.new()
	top_p.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.90), Color(0.74, 0.84, 0.72, 0.94), 16, 2, 16, 10))
	top_m.add_child(top_p)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_p.add_child(top_row)

	var gname: String = str(garden_meta.get("name", "Traumgarten"))
	var owner: String = str(garden_meta.get("owner_name", "Gärtner"))
	var style: String = str(garden_meta.get("style", sim.economy.dominant_style))
	var stars: float = float(garden_meta.get("stars", sim.garden_stars))

	var lbl_title := Label.new()
	lbl_title.text = "Besuch: %s (von %s)" % [gname, owner]
	lbl_title.add_theme_font_override("font", GameData.display_font)
	lbl_title.add_theme_font_size_override("font_size", 20)
	lbl_title.add_theme_color_override("font_color", Color(0.22, 0.42, 0.26))
	top_row.add_child(lbl_title)

	var lbl_meta := Label.new()
	lbl_meta.text = "Stil: %s • ★ %.1f" % [style, stars]
	lbl_meta.add_theme_font_size_override("font_size", 14)
	top_row.add_child(lbl_meta)

	_lbl_likes = Label.new()
	_lbl_likes.text = "♥ %d" % current_likes
	_lbl_likes.add_theme_font_override("font", GameData.display_font)
	_lbl_likes.add_theme_font_size_override("font_size", 17)
	_lbl_likes.add_theme_color_override("font_color", Color(0.76, 0.30, 0.34))
	top_row.add_child(_lbl_likes)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(sp)

	if garden_code != "":
		var btn_code := Button.new()
		btn_code.text = "Code: %s" % garden_code
		btn_code.focus_mode = Control.FOCUS_NONE
		btn_code.tooltip_text = "Klicken zum Kopieren"
		btn_code.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(garden_code)
			AudioManager.play_sfx("click")
			_show_toast("Gartencode %s kopiert!" % garden_code)
		)
		top_row.add_child(btn_code)

		_btn_fav = Button.new()
		_btn_fav.focus_mode = Control.FOCUS_NONE
		_sync_fav_button()
		_btn_fav.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			var now_fav: bool = OnlineService.toggle_favorite(garden_code)
			_sync_fav_button()
			_show_toast("Als Favorit gespeichert!" if now_fav else "Aus Favoriten entfernt.")
		)
		top_row.add_child(_btn_fav)

	var btn_back := Button.new()
	btn_back.text = "Zurück in meinen Garten"
	btn_back.focus_mode = Control.FOCUS_NONE
	btn_back.add_theme_font_override("font", GameData.display_font)
	btn_back.add_theme_font_size_override("font_size", 16)
	btn_back.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 14, 6))
	btn_back.add_theme_color_override("font_color", Color(1, 1, 1))
	btn_back.pressed.connect(_return_to_own_garden)
	top_row.add_child(btn_back)

	# Flora / Rosa Commentary Card (top-left below top bar)
	var comment: Dictionary = GardenSnapshot.build_sister_comment(sim, garden_meta)
	var speaker: String = str(comment.get("speaker", "flora"))
	var c_margin := MarginContainer.new()
	c_margin.anchor_left = 0.0
	c_margin.anchor_top = 0.0
	c_margin.offset_left = 16
	c_margin.offset_top = 78
	c_margin.offset_right = 400
	c_margin.offset_bottom = 220
	c_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c_margin)

	var c_panel := PanelContainer.new()
	c_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	c_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.90), Color(0.86, 0.68, 0.60, 0.92), 16, 2, 12, 10))
	c_margin.add_child(c_panel)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 10)
	c_panel.add_child(c_row)

	var portrait_path := "res://assets/ui/rosa_portrait.png" if speaker == "rosa" else "res://assets/ui/flora_portrait.png"
	if ResourceLoader.exists(portrait_path):
		var tr := TextureRect.new()
		tr.texture = load(portrait_path)
		tr.custom_minimum_size = Vector2(56, 56)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c_row.add_child(tr)

	var c_col := VBoxContainer.new()
	c_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_col.add_theme_constant_override("separation", 4)
	c_row.add_child(c_col)

	var lbl_spk := Label.new()
	lbl_spk.text = "Rosa • Gestalterin" if speaker == "rosa" else "Flora • Pflanzen-Expertin"
	lbl_spk.add_theme_font_override("font", GameData.display_font)
	lbl_spk.add_theme_font_size_override("font_size", 15)
	lbl_spk.add_theme_color_override("font_color", Color(0.68, 0.34, 0.30) if speaker == "rosa" else Color(0.24, 0.46, 0.28))
	c_col.add_child(lbl_spk)

	var lbl_txt := Label.new()
	lbl_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_txt.add_theme_font_size_override("font_size", 13)
	lbl_txt.text = str(comment.get("text", ""))
	c_col.add_child(lbl_txt)

	# Bottom Action Bar (Like + Gift + Camera Hint)
	var bot_m := MarginContainer.new()
	bot_m.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_m.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_m.add_theme_constant_override("margin_left", 16)
	bot_m.add_theme_constant_override("margin_right", 16)
	bot_m.add_theme_constant_override("margin_bottom", 16)
	root.add_child(bot_m)

	var bot_c := CenterContainer.new()
	bot_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_m.add_child(bot_c)

	var bot_p := PanelContainer.new()
	bot_p.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.90), Color(0.74, 0.84, 0.72, 0.94), 16, 2, 16, 10))
	bot_c.add_child(bot_p)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 12)
	bot_p.add_child(bot_row)

	var cam_hint := Label.new()
	cam_hint.text = "Schreibgeschützt • WASD/Ziehen = Kamera • Mausrad = Zoom"
	cam_hint.add_theme_font_size_override("font_size", 13)
	cam_hint.add_theme_color_override("font_color", Color(0.32, 0.40, 0.32))
	bot_row.add_child(cam_hint)

	_btn_like = Button.new()
	_btn_like.focus_mode = Control.FOCUS_NONE
	_btn_like.custom_minimum_size = Vector2(142, 38)
	_btn_like.add_theme_font_override("font", GameData.display_font)
	_btn_like.add_theme_font_size_override("font_size", 16)
	_sync_like_button()
	_btn_like.pressed.connect(_on_like_pressed)
	bot_row.add_child(_btn_like)

	_btn_gift = Button.new()
	_btn_gift.text = "Geschenk hinterlassen"
	_btn_gift.focus_mode = Control.FOCUS_NONE
	_btn_gift.custom_minimum_size = Vector2(186, 38)
	_btn_gift.add_theme_font_override("font", GameData.display_font)
	_btn_gift.add_theme_font_size_override("font_size", 16)
	_btn_gift.disabled = not OnlineService.is_online or garden_code == ""
	_btn_gift.tooltip_text = OnlineService.OFFLINE_HINT if not OnlineService.is_online else "Ein Produkt oder Saatgut aus deinem Lager verschenken"
	_btn_gift.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu_open")
		_open_gift_modal()
	)
	bot_row.add_child(_btn_gift)

	_build_gift_modal(root)
	_build_toast(root)


func _sync_fav_button() -> void:
	if _btn_fav == null:
		return
	var is_fav: bool = OnlineService.is_favorite(garden_code)
	_btn_fav.text = "★ Favorit" if is_fav else "☆ Favorit"
	_btn_fav.modulate = Color(1.0, 0.94, 0.72) if is_fav else Color(1, 1, 1)


func _sync_like_button() -> void:
	if _btn_like == null:
		return
	if not OnlineService.is_online or garden_code == "":
		_btn_like.text = "♥ Herz geben"
		_btn_like.disabled = true
		_btn_like.tooltip_text = OnlineService.OFFLINE_HINT
		return
	if OnlineService.has_liked_today(garden_code):
		_btn_like.text = "♥ Geliked!"
		_btn_like.disabled = true
		_btn_like.modulate = Color(1.0, 0.84, 0.86)
	else:
		_btn_like.text = "♥ Herz geben"
		_btn_like.disabled = false
		_btn_like.modulate = Color(1, 1, 1)


func _on_like_pressed() -> void:
	if garden_code == "":
		return
	_btn_like.disabled = true
	var res: Dictionary = await OnlineService.like_garden(garden_code)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		current_likes = int((res["data"] as Dictionary).get("likes", current_likes + 1))
		_lbl_likes.text = "♥ %d" % current_likes
		AudioManager.play_sfx("quest")
		_sync_like_button()
		_show_toast("Du hast diesem Garten ein Herz geschenkt! ♥")
	else:
		AudioManager.play_sfx("error")
		_sync_like_button()
		_show_toast(str(res.get("message", OnlineService.OFFLINE_HINT)))


func _build_gift_modal(root: Control) -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_gift_modal = PanelContainer.new()
	_gift_modal.visible = false
	_gift_modal.custom_minimum_size = Vector2(540, 340)
	_gift_modal.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.98), Color(0.84, 0.64, 0.52, 1.0), 20, 3, 22, 18))
	center.add_child(_gift_modal)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_gift_modal.add_child(vbox)

	var title := Label.new()
	title.text = "Geschenk hinterlassen"
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	var l1 := Label.new()
	l1.text = "Wähle ein Produkt oder Saatgut aus deinem Lager (1 Stück):"
	l1.add_theme_font_size_override("font_size", 14)
	vbox.add_child(l1)

	_gift_item_option = OptionButton.new()
	_gift_item_option.custom_minimum_size = Vector2(0, 36)
	vbox.add_child(_gift_item_option)

	var l2 := Label.new()
	l2.text = "Wähle eine freundliche Grußnachricht:"
	l2.add_theme_font_size_override("font_size", 14)
	vbox.add_child(l2)

	_gift_msg_option = OptionButton.new()
	_gift_msg_option.custom_minimum_size = Vector2(0, 36)
	for m in OnlineService.gift_messages:
		_gift_msg_option.add_item(str(m.get("text", "")))
	vbox.add_child(_gift_msg_option)

	_gift_status_lbl = Label.new()
	_gift_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gift_status_lbl.add_theme_font_size_override("font_size", 13)
	_gift_status_lbl.add_theme_color_override("font_color", Color(0.74, 0.24, 0.20))
	_gift_status_lbl.visible = false
	vbox.add_child(_gift_status_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	var btn_cancel := Button.new()
	btn_cancel.text = "Abbrechen"
	btn_cancel.custom_minimum_size = Vector2(110, 36)
	btn_cancel.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu_close")
		_set_gift_modal_visible(false)
	)
	btn_row.add_child(btn_cancel)

	var btn_send := Button.new()
	btn_send.text = "Geschenk senden"
	btn_send.custom_minimum_size = Vector2(158, 36)
	btn_send.add_theme_font_override("font", GameData.display_font)
	btn_send.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 14, 6))
	btn_send.add_theme_color_override("font_color", Color(1, 1, 1))
	btn_send.pressed.connect(func() -> void: _on_send_gift(btn_send))
	btn_row.add_child(btn_send)


func _set_gift_modal_visible(vis: bool) -> void:
	if _gift_modal:
		_gift_modal.visible = vis
	_configure_touch_gamepad(not vis)


func _open_gift_modal() -> void:
	_gift_item_option.clear()
	_gift_item_ids.clear()
	_gift_status_lbl.visible = false

	var totals: Dictionary = {}
	for b in OnlineService.visit_inventory_snapshot:
		var pid: String = str(b.get("product_id", ""))
		var qty: int = int(b.get("qty", 0))
		if pid != "" and qty > 0:
			totals[pid] = int(totals.get(pid, 0)) + qty

	for pid in totals.keys():
		var count: int = int(totals[pid])
		var prod: Dictionary = GameData.get_product(pid)
		var pname: String = str(prod.get("name", pid)) if not prod.is_empty() else str(GameData.get_plant(pid).get("name", pid))
		_gift_item_option.add_item("%s (Lager: %d)" % [pname, count])
		_gift_item_ids.append(pid)

	if _gift_item_ids.is_empty():
		_gift_status_lbl.text = "Dein Lager ist derzeit leer. Ernte zuerst etwas in deinem Garten, um ein Geschenk zu hinterlassen!"
		_gift_status_lbl.visible = true

	_set_gift_modal_visible(true)


func _on_send_gift(btn_send: Button) -> void:
	if _gift_item_ids.is_empty():
		AudioManager.play_sfx("error")
		return
	var idx: int = _gift_item_option.selected
	if idx < 0 or idx >= _gift_item_ids.size():
		return
	var item_id: String = _gift_item_ids[idx]
	var msg_idx: int = clampi(_gift_msg_option.selected, 0, maxi(0, OnlineService.gift_messages.size() - 1))
	var msg_id: String = str(OnlineService.gift_messages[msg_idx].get("message_id", "msg_01")) if OnlineService.gift_messages.size() > 0 else "msg_01"

	btn_send.disabled = true
	_gift_status_lbl.visible = false

	var res: Dictionary = await OnlineService.send_gift(garden_code, item_id, 1, msg_id)
	if not is_inside_tree():
		return
	btn_send.disabled = false

	if bool(res.get("ok", false)):
		# Deduct 1 from local visit snapshot & record deduction for when returning to own garden
		for b in OnlineService.visit_inventory_snapshot:
			if str(b.get("product_id", "")) == item_id and int(b.get("qty", 0)) > 0:
				b["qty"] = int(b["qty"]) - 1
				break
		OnlineService.pending_gift_deductions.append({"item_id": item_id, "amount": 1})
		AudioManager.play_sfx("quest")
		_set_gift_modal_visible(false)
		_show_toast("Dein Geschenk wurde liebevoll hinterlassen!")
	else:
		AudioManager.play_sfx("error")
		_gift_status_lbl.text = str(res.get("message", OnlineService.OFFLINE_HINT))
		_gift_status_lbl.visible = true


func _build_toast(root: Control) -> void:
	var holder := CenterContainer.new()
	holder.anchor_left = 0.0
	holder.anchor_right = 1.0
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_top = -126
	holder.offset_bottom = -82
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)

	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.28, 0.48, 0.32, 0.94), Color(0.86, 0.94, 0.82, 0.95), 14, 2, 18, 8))
	_toast_label = Label.new()
	_toast_label.add_theme_font_override("font", GameData.display_font)
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.add_theme_color_override("font_color", Color(0.99, 0.98, 0.95))
	_toast_panel.add_child(_toast_label)
	holder.add_child(_toast_panel)


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(func() -> void:
		if is_instance_valid(_toast_panel):
			_toast_panel.visible = false
	)
