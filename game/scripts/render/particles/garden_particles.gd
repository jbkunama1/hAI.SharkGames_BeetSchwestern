class_name GardenParticles
extends Node3D
## Living garden atmospheric particles (pollen, autumn leaves, snow, rain + splashes, fireflies), placement dust puffs, growth sparkles, and animated butterflies & bees.

var palette: PaletteManager
var _pollen: CPUParticles3D
var _leaves: CPUParticles3D
var _snow: CPUParticles3D
var _rain: CPUParticles3D
var _rain_splashes: CPUParticles3D
var _fireflies: CPUParticles3D

var _critters_root: Node3D
var _critters: Array[Dictionary] = []
var _critter_time: float = 0.0
var _particles_scale: float = 1.0
var photo_atmosphere_preset: String = "standard"


func set_photo_atmosphere_preset(preset_id: String) -> void:
	photo_atmosphere_preset = preset_id


func setup(pal: PaletteManager, preset: Dictionary) -> void:
	palette = pal
	_build_emitters()
	_critters_root = Node3D.new()
	_critters_root.name = "AmbientCritters"
	add_child(_critters_root)
	apply_quality_preset(preset)


func _build_emitters() -> void:
	# 1. Golden floating pollen (Spring/Summer daytime)
	_pollen = _make_area_emitter(48, 5.5, Vector3(11.0, 2.5, 9.0), Vector3(0.0, 2.2, 0.0))
	_pollen.direction = Vector3(1.0, 0.15, 0.4)
	_pollen.spread = 45.0
	_pollen.initial_velocity_min = 0.25
	_pollen.initial_velocity_max = 0.65
	_pollen.gravity = Vector3(0.0, -0.02, 0.0)
	_pollen.mesh = _make_soft_dot_mesh(0.032, Color(0.98, 0.93, 0.68, 0.72), true)
	add_child(_pollen)

	# 2. Warm drifting autumn leaves (Herbst)
	_leaves = _make_area_emitter(42, 4.8, Vector3(11.5, 1.0, 9.5), Vector3(0.0, 6.2, 0.0))
	_leaves.direction = Vector3(0.8, -0.6, 0.35)
	_leaves.spread = 38.0
	_leaves.initial_velocity_min = 0.7
	_leaves.initial_velocity_max = 1.6
	_leaves.gravity = Vector3(0.15, -0.55, 0.08)
	_leaves.angular_velocity_min = -90.0
	_leaves.angular_velocity_max = 90.0
	var leaf_m := BoxMesh.new()
	leaf_m.size = Vector3(0.11, 0.015, 0.075)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.86, 0.56, 0.30, 0.92)
	leaf_mat.roughness = 0.85
	leaf_m.material = leaf_mat
	_leaves.mesh = leaf_m
	add_child(_leaves)

	# 3. Gentle winter snowflakes (Winter)
	_snow = _make_area_emitter(75, 5.2, Vector3(12.0, 1.0, 10.0), Vector3(0.0, 7.2, 0.0))
	_snow.direction = Vector3(0.18, -1.0, 0.1)
	_snow.spread = 22.0
	_snow.initial_velocity_min = 0.75
	_snow.initial_velocity_max = 1.45
	_snow.gravity = Vector3(0.0, -0.25, 0.0)
	_snow.mesh = _make_soft_dot_mesh(0.042, Color(0.96, 0.98, 1.0, 0.86), false)
	add_child(_snow)

	# 4. Raindrops + Ground splashes (Regen)
	_rain = _make_area_emitter(120, 1.15, Vector3(11.0, 0.5, 9.0), Vector3(0.0, 9.0, 0.0))
	_rain.direction = Vector3(0.10, -1.0, 0.0)
	_rain.spread = 4.0
	_rain.initial_velocity_min = 9.0
	_rain.initial_velocity_max = 12.0
	_rain.gravity = Vector3(0.0, -4.0, 0.0)
	var drop := BoxMesh.new()
	drop.size = Vector3(0.025, 0.32, 0.025)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.72, 0.86, 0.96, 0.60)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = dmat
	_rain.mesh = drop
	add_child(_rain)

	_rain_splashes = _make_area_emitter(45, 0.35, Vector3(9.5, 0.02, 7.5), Vector3(0.0, 0.03, 0.0))
	_rain_splashes.direction = Vector3(0.0, 1.0, 0.0)
	_rain_splashes.spread = 35.0
	_rain_splashes.initial_velocity_min = 0.25
	_rain_splashes.initial_velocity_max = 0.6
	_rain_splashes.gravity = Vector3(0.0, -3.5, 0.0)
	_rain_splashes.mesh = _make_soft_dot_mesh(0.036, Color(0.84, 0.93, 0.98, 0.55), false)
	add_child(_rain_splashes)

	# 5. Warm glowing fireflies (Nighttime)
	_fireflies = _make_area_emitter(38, 4.2, Vector3(10.0, 1.4, 8.0), Vector3(0.0, 1.1, 0.0))
	_fireflies.direction = Vector3(0.0, 0.3, 0.0)
	_fireflies.spread = 180.0
	_fireflies.initial_velocity_min = 0.15
	_fireflies.initial_velocity_max = 0.45
	_fireflies.gravity = Vector3(0.0, 0.02, 0.0)
	_fireflies.mesh = _make_soft_dot_mesh(0.045, Color(1.0, 0.92, 0.52, 0.95), true)
	add_child(_fireflies)


func apply_quality_preset(preset: Dictionary) -> void:
	_particles_scale = float(preset.get("particles_scale", 1.0))
	_pollen.amount = maxi(12, int(48 * _particles_scale))
	_leaves.amount = maxi(12, int(42 * _particles_scale))
	_snow.amount = maxi(20, int(75 * _particles_scale))
	_rain.amount = maxi(40, int(120 * _particles_scale))
	_rain_splashes.amount = maxi(16, int(45 * _particles_scale))
	_fireflies.amount = maxi(10, int(38 * _particles_scale))
	_rebuild_critters(int(preset.get("critters_count", 8)))


func _rebuild_critters(count: int) -> void:
	if _critters_root == null:
		return
	for ch in _critters_root.get_children():
		ch.queue_free()
	_critters.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = 6741
	var wing_colors := [
		palette.get_material_color("blossom_butter"),
		palette.get_material_color("blossom_rose"),
		palette.get_material_color("blossom_lavender"),
		palette.get_material_color("blossom_cream"),
	]

	for i in range(count):
		var is_bee := (i % 3 == 0)
		var holder := Node3D.new()
		var wing_l := MeshInstance3D.new()
		var wing_r := MeshInstance3D.new()

		if is_bee:
			var body := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.028
			cap.height = 0.085
			body.mesh = cap
			body.rotation_degrees.x = 90.0
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.92, 0.76, 0.30)
			bmat.roughness = 0.72
			body.material_override = bmat
			holder.add_child(body)

			var wm := BoxMesh.new()
			wm.size = Vector3(0.06, 0.008, 0.04)
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = Color(0.95, 0.97, 1.0, 0.72)
			wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.material = wmat
			wing_l.mesh = wm
			wing_r.mesh = wm
			wing_l.position = Vector3(-0.035, 0.02, 0.0)
			wing_r.position = Vector3( 0.035, 0.02, 0.0)
			holder.add_child(wing_l)
			holder.add_child(wing_r)
		else:
			var wm := BoxMesh.new()
			wm.size = Vector3(0.09, 0.008, 0.075)
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = wing_colors[i % wing_colors.size()]
			wmat.roughness = 0.78
			wm.material = wmat
			wing_l.mesh = wm
			wing_r.mesh = wm
			wing_l.position = Vector3(-0.048, 0.0, 0.0)
			wing_r.position = Vector3( 0.048, 0.0, 0.0)
			holder.add_child(wing_l)
			holder.add_child(wing_r)

		var home := Vector3(rng.randf_range(-8.5, 8.5), rng.randf_range(0.55, 1.45), rng.randf_range(-6.5, 6.5))
		holder.position = home
		_critters_root.add_child(holder)
		_critters.append({
			"node": holder,
			"wing_l": wing_l,
			"wing_r": wing_r,
			"home": home,
			"radius": rng.randf_range(0.75, 2.2),
			"speed": rng.randf_range(0.6, 1.35) * (1.3 if is_bee else 0.85),
			"phase": rng.randf_range(0.0, TAU),
			"flap_speed": 26.0 if is_bee else 11.5,
		})


func step(delta: float, sim: GardenSimulation) -> void:
	var s_idx := sim.get_season_index()
	var h := sim.day_time
	var is_rain := (sim.weather == "Regen")
	var is_night := (h < 5.8 or h > 20.0) or (photo_atmosphere_preset == "sternenklar")
	var is_day := not is_night

	_rain.emitting = is_rain
	_rain_splashes.emitting = is_rain
	_snow.emitting = (s_idx == 3 and not is_rain)
	_leaves.emitting = (s_idx == 2 and not is_rain)
	_pollen.emitting = (((s_idx == 0 or s_idx == 1) and is_day) or photo_atmosphere_preset in ["goldene_abendsonne", "morgentau", "pastelltraum"]) and not is_rain
	_fireflies.emitting = (is_night and (s_idx != 3 or photo_atmosphere_preset == "sternenklar") and not is_rain)

	# Animate butterflies & bees during pleasant daytime weather (not winter or heavy rain)
	var show_critters := is_day and not is_rain and s_idx != 3
	_critters_root.visible = show_critters
	if not show_critters:
		return

	var sim_dt := delta * maxf(0.15, sim.time_speed)
	_critter_time += sim_dt
	for c in _critters:
		var node: Node3D = c["node"]
		if not is_instance_valid(node):
			continue
		var t := _critter_time * float(c["speed"]) + float(c["phase"])
		var home: Vector3 = c["home"]
		var rad: float = float(c["radius"])
		var nx := home.x + cos(t) * rad
		var nz := home.z + sin(t * 1.3) * rad * 0.78
		var ny := home.y + sin(t * 2.4) * 0.22
		var next_pos := Vector3(nx, ny, nz)
		var move_dir := next_pos - node.position
		node.position = next_pos
		if move_dir.length_squared() > 0.00001:
			node.rotation.y = atan2(move_dir.x, move_dir.z)

		var flap := sin(_critter_time * float(c["flap_speed"]) + float(c["phase"])) * 0.72
		var wl: MeshInstance3D = c["wing_l"]
		var wr: MeshInstance3D = c["wing_r"]
		if is_instance_valid(wl):
			wl.rotation.z = flap
		if is_instance_valid(wr):
			wr.rotation.z = -flap


func spawn_place_dust(world_pos: Vector3) -> void:
	# Cozy soft dust puff when placing an object or planting a seed
	var p := CPUParticles3D.new()
	p.position = world_pos + Vector3(0.0, 0.08, 0.0)
	p.amount = maxi(8, int(16 * _particles_scale))
	p.one_shot = true
	p.explosiveness = 0.85
	p.lifetime = 0.55
	p.direction = Vector3(0.0, 0.55, 0.0)
	p.spread = 85.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0.0, -0.8, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.35
	p.mesh = _make_soft_dot_mesh(0.085, Color(0.92, 0.88, 0.78, 0.65), false)
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.75)
	tw.tween_callback(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func spawn_growth_sparkle(world_pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.position = world_pos + Vector3(0.0, 0.32, 0.0)
	p.amount = maxi(6, int(12 * _particles_scale))
	p.one_shot = true
	p.explosiveness = 0.75
	p.lifetime = 0.65
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 45.0
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.5
	p.gravity = Vector3(0.0, -0.5, 0.0)
	p.mesh = _make_soft_dot_mesh(0.045, Color(0.99, 0.94, 0.62, 0.92), true)
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.85)
	tw.tween_callback(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func _make_area_emitter(amount: int, lifetime: float, extents: Vector3, pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	return p


func _make_soft_dot_mesh(radius: float, col: Color, emissive: bool) -> SphereMesh:
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 6
	sph.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if emissive else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	if emissive:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.35
	sph.material = mat
	return sph
