class_name GardenAtmosphere
extends Node3D
## Dynamic time-of-day lighting, ProceduralSkyMaterial with sun/moon, atmospheric fog, drifting stylized pastel clouds, and pooled warm lantern lights + glow halos.

var palette: PaletteManager
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D

var _sky_mat: ProceduralSkyMaterial
var _clouds_root: Node3D
var _clouds: Array[Dictionary] = []
var _cloud_mat: StandardMaterial3D
var _glow_sprite_tex: Texture2D
var _max_point_lights: int = 5
var _last_sky_col: Color = Color(0.75, 0.86, 0.94)

# Photo Mode atmospheric lighting overrides
var photo_lighting_preset: String = "standard" # "standard", "goldene_abendsonne", "morgentau", "sternenklar", "pastelltraum"
var photo_mist_enabled: bool = false


func set_photo_lighting_preset(preset_id: String) -> void:
	photo_lighting_preset = preset_id


func set_photo_mist_enabled(enabled: bool) -> void:
	photo_mist_enabled = enabled


func reset_photo_atmosphere() -> void:
	photo_lighting_preset = "standard"
	photo_mist_enabled = false


func setup(pal: PaletteManager, env_node: WorldEnvironment, light_node: DirectionalLight3D, preset: Dictionary) -> void:
	palette = pal
	world_env = env_node
	sun_light = light_node

	_setup_sky_and_environment()
	_glow_sprite_tex = _create_radial_glow_texture()
	_clouds_root = Node3D.new()
	_clouds_root.name = "StylizedClouds"
	add_child(_clouds_root)

	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.albedo_color = Color(0.98, 0.96, 0.92, 0.88)
	_cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cloud_mat.roughness = 0.95
	_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX

	apply_quality_preset(preset)


func _setup_sky_and_environment() -> void:
	if world_env == null:
		return
	var env := world_env.environment
	if env == null:
		env = Environment.new()
		world_env.environment = env

	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_curve = 0.18
	_sky_mat.ground_curve = 0.12
	_sky_mat.sun_angle_max = 18.0
	_sky_mat.sun_curve = 0.16

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX

	# Soft Islanders / Tiny Glade distance haze
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 28.0
	env.fog_depth_end = 96.0
	env.fog_density = 0.38
	env.fog_sky_affect = 0.25


func apply_quality_preset(preset: Dictionary) -> void:
	_max_point_lights = int(preset.get("max_point_lights", 5))
	if sun_light:
		sun_light.shadow_enabled = bool(preset.get("shadows_enabled", true))
		sun_light.shadow_blur = float(preset.get("shadow_blur", 1.6))
	_rebuild_clouds(int(preset.get("cloud_count", 9)), bool(preset.get("clouds_enabled", true)))


func _rebuild_clouds(count: int, enabled: bool) -> void:
	if _clouds_root == null:
		return
	for ch in _clouds_root.get_children():
		ch.queue_free()
	_clouds.clear()
	if not enabled or count <= 0:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 8842
	for i in range(count):
		var c_node := Node3D.new()
		var puffs := rng.randi_range(3, 5)
		for p in range(puffs):
			var mi := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = rng.randf_range(1.4, 2.6)
			sph.height = sph.radius * 1.15
			sph.radial_segments = 10
			sph.rings = 5
			mi.mesh = sph
			mi.material_override = _cloud_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(-0.35, 0.45), rng.randf_range(-1.1, 1.1))
			c_node.add_child(mi)
		var pos := Vector3(rng.randf_range(-46.0, 46.0), rng.randf_range(16.0, 23.0), rng.randf_range(-44.0, -14.0))
		c_node.position = pos
		_clouds_root.add_child(c_node)
		_clouds.append({
			"node": c_node,
			"speed": rng.randf_range(0.35, 0.85),
		})


func step(delta: float, time_speed: float) -> void:
	var spd_mult := clampf(time_speed, 0.25, 4.0)
	for entry in _clouds:
		var n: Node3D = entry["node"]
		if is_instance_valid(n):
			n.position.x += float(entry["speed"]) * spd_mult * delta
			if n.position.x > 52.0:
				n.position.x = -52.0


func update_atmosphere(sim: GardenSimulation, tile_light_nodes: Dictionary) -> Color:
	var s_idx := sim.get_season_index()
	var h := sim.day_time # 0..24
	var daylight := clampf(sin(((h - 5.5) / 14.5) * PI), 0.0, 1.0)
	var morning_t := clampf(1.0 - absf(h - 6.9) / 1.7, 0.0, 1.0)
	var evening_t := clampf(1.0 - absf(h - 18.8) / 1.8, 0.0, 1.0)
	var golden_t := maxf(morning_t, evening_t)
	var blue_hour_t := clampf(1.0 - absf(h - 20.6) / 1.3, 0.0, 1.0)

	var sky_top := palette.get_season_color(s_idx, "sky_top")
	var sky_hor := palette.get_season_color(s_idx, "sky_horizon")
	var sky_gnd := palette.get_season_color(s_idx, "sky_ground")
	var night_top := Color(0.11, 0.15, 0.27)
	var night_hor := Color(0.19, 0.24, 0.39)

	var cur_top := night_top.lerp(sky_top, daylight)
	var cur_hor := night_hor.lerp(sky_hor, daylight)

	if golden_t > 0.01:
		var gold := palette.get_season_color(s_idx, "sun_golden")
		cur_hor = cur_hor.lerp(gold, golden_t * 0.62)
		cur_top = cur_top.lerp(Color(0.55, 0.54, 0.72), golden_t * 0.30)
	if blue_hour_t > 0.01:
		cur_hor = cur_hor.lerp(Color(0.38, 0.44, 0.68), blue_hour_t * 0.45)

	if sim.weather == "Regen":
		cur_top = cur_top.lerp(Color(0.52, 0.58, 0.64), 0.55)
		cur_hor = cur_hor.lerp(Color(0.68, 0.73, 0.77), 0.55)
	elif sim.weather == "Hitzewelle":
		cur_hor = cur_hor.lerp(Color(0.98, 0.87, 0.68), 0.28)

	var amb_day := palette.get_season_color(s_idx, "ambient_day")
	var amb_night := palette.get_season_color(s_idx, "ambient_night")
	var amb_col := amb_night.lerp(amb_day, daylight)
	var amb_energy := lerpf(0.24, 0.42, daylight)

	var fog_base := palette.get_season_color(s_idx, "fog_color")
	var fog_col := fog_base.lerp(cur_hor, 0.60)
	var fog_begin := 28.0
	var fog_end := 96.0
	var fog_dens := 0.52 if sim.weather == "Regen" else 0.34
	var fog_sky := 0.25

	var cloud_col := palette.get_season_color(s_idx, "cloud_color")
	cloud_col = cloud_col.lerp(Color(0.34, 0.40, 0.56), (1.0 - daylight) * 0.72)
	if golden_t > 0.01:
		cloud_col = cloud_col.lerp(Color(0.99, 0.80, 0.66), golden_t * 0.55)
	if sim.weather == "Regen":
		cloud_col = cloud_col.lerp(Color(0.64, 0.68, 0.72), 0.55)

	var is_night := daylight < 0.06
	var sun_rot := Vector3(-42.0, 28.0, 0.0) if is_night else Vector3(lerpf(-16.0, -56.0, daylight), lerpf(-62.0, 62.0, clampf((h - 6.0) / 14.0, 0.0, 1.0)), 0.0)
	var sun_col := palette.get_season_color(s_idx, "moon_night") if is_night else palette.get_season_color(s_idx, "sun_day")
	if not is_night and golden_t > 0.01:
		sun_col = sun_col.lerp(palette.get_season_color(s_idx, "sun_golden"), golden_t * 0.72)
	var rain_dim := 0.62 if sim.weather == "Regen" else 1.0
	var sun_energy := (0.24 * (0.7 if sim.weather == "Regen" else 1.0)) if is_night else (lerpf(0.24, 0.92, daylight) * rain_dim)
	var night_glow := clampf((0.46 - daylight) * 2.5, 0.0, 1.0)
	var gnd_bottom := sky_gnd.lerp(Color(0.12, 0.15, 0.22), 1.0 - daylight)

	# Photo Mode Atmospheric Lighting Presets
	match photo_lighting_preset:
		"goldene_abendsonne":
			cur_top = Color(0.56, 0.46, 0.64)
			cur_hor = Color(1.0, 0.72, 0.45)
			gnd_bottom = Color(0.58, 0.44, 0.34)
			amb_col = Color(1.0, 0.82, 0.66)
			amb_energy = 0.44
			sun_rot = Vector3(-15.0, 56.0, 0.0)
			sun_col = Color(1.0, 0.70, 0.38)
			sun_energy = 1.08
			cloud_col = Color(1.0, 0.80, 0.60)
			fog_col = Color(0.99, 0.78, 0.56)
			fog_begin = 20.0
			fog_end = 68.0
			fog_dens = 0.44
			fog_sky = 0.35
			night_glow = 0.55
		"morgentau":
			cur_top = Color(0.60, 0.80, 0.94)
			cur_hor = Color(0.96, 0.91, 0.88)
			gnd_bottom = Color(0.64, 0.74, 0.68)
			amb_col = Color(0.90, 0.95, 0.98)
			amb_energy = 0.46
			sun_rot = Vector3(-20.0, -54.0, 0.0)
			sun_col = Color(1.0, 0.92, 0.78)
			sun_energy = 0.88
			cloud_col = Color(0.99, 0.96, 0.94)
			fog_col = Color(0.92, 0.95, 0.96)
			fog_begin = 14.0
			fog_end = 52.0
			fog_dens = 0.48
			fog_sky = 0.42
			night_glow = 0.12
		"sternenklar":
			cur_top = Color(0.06, 0.09, 0.22)
			cur_hor = Color(0.16, 0.23, 0.42)
			gnd_bottom = Color(0.08, 0.11, 0.18)
			amb_col = Color(0.46, 0.58, 0.82)
			amb_energy = 0.28
			sun_rot = Vector3(-38.0, 32.0, 0.0)
			sun_col = Color(0.68, 0.80, 1.0)
			sun_energy = 0.36
			cloud_col = Color(0.24, 0.30, 0.46)
			fog_col = Color(0.18, 0.25, 0.42)
			fog_begin = 22.0
			fog_end = 74.0
			fog_dens = 0.42
			fog_sky = 0.30
			night_glow = 1.0
		"pastelltraum":
			cur_top = Color(0.76, 0.78, 0.95)
			cur_hor = Color(0.99, 0.86, 0.88)
			gnd_bottom = Color(0.76, 0.78, 0.72)
			amb_col = Color(0.98, 0.90, 0.92)
			amb_energy = 0.46
			sun_rot = Vector3(-34.0, 22.0, 0.0)
			sun_col = Color(1.0, 0.91, 0.86)
			sun_energy = 0.94
			cloud_col = Color(1.0, 0.92, 0.94)
			fog_col = Color(0.98, 0.90, 0.92)
			fog_begin = 18.0
			fog_end = 64.0
			fog_dens = 0.42
			fog_sky = 0.34
			night_glow = 0.25

	# Photo Mode "Leichter Nebel" toggleable atmospheric mist overlay
	if photo_mist_enabled:
		fog_begin = 8.5
		fog_end = 36.0
		fog_dens = 0.70
		fog_sky = 0.58
		fog_col = fog_col.lerp(Color(0.95, 0.96, 0.97) if photo_lighting_preset != "sternenklar" else Color(0.32, 0.42, 0.62), 0.38)

	if _sky_mat:
		_sky_mat.sky_top_color = cur_top
		_sky_mat.sky_horizon_color = cur_hor
		_sky_mat.ground_bottom_color = gnd_bottom
		_sky_mat.ground_horizon_color = cur_hor.lerp(sky_gnd, 0.45)

	if world_env and world_env.environment:
		var env := world_env.environment
		env.ambient_light_color = amb_col
		env.ambient_light_energy = amb_energy
		env.fog_enabled = true
		env.fog_depth_begin = fog_begin
		env.fog_depth_end = fog_end
		env.fog_light_color = fog_col
		env.fog_density = fog_dens
		env.fog_sky_affect = fog_sky

	if _cloud_mat:
		cloud_col.a = 0.86
		_cloud_mat.albedo_color = cloud_col

	if sun_light:
		sun_light.rotation_degrees = sun_rot
		sun_light.light_color = sun_col
		sun_light.light_energy = sun_energy

	# Update pooled lantern point lights + fake-glow sprites at dusk/night
	var active_lights := 0
	for k in tile_light_nodes.keys():
		var holder: Node = tile_light_nodes[k]
		if not is_instance_valid(holder):
			continue
		if holder is OmniLight3D:
			var omni := holder as OmniLight3D
			if active_lights < _max_point_lights and night_glow > 0.02:
				omni.visible = true
				omni.light_energy = night_glow * 1.25
				active_lights += 1
			else:
				omni.visible = false
				omni.light_energy = 0.0
		var halo: Node = holder.get_node_or_null("GlowHalo")
		if halo is Sprite3D:
			var sp := halo as Sprite3D
			sp.visible = night_glow > 0.02
			sp.modulate = Color(1.0, 0.86, 0.56, night_glow * 0.78)

	_last_sky_col = cur_hor
	return _last_sky_col


func attach_glow_halo(light_node: Node3D) -> void:
	if _glow_sprite_tex == null or light_node == null:
		return
	var sp := Sprite3D.new()
	sp.name = "GlowHalo"
	sp.texture = _glow_sprite_tex
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.pixel_size = 0.016
	sp.shaded = false
	sp.no_depth_test = false
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _glow_sprite_tex
	mat.albedo_color = Color(1.0, 0.88, 0.58, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sp.material_override = mat
	sp.visible = false
	light_node.add_child(sp)


func _create_radial_glow_texture() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(sz * 0.5, sz * 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(center) / (sz * 0.5)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			img.set_pixel(x, y, Color(1.0, 0.92, 0.70, a))
	return ImageTexture.create_from_image(img)
