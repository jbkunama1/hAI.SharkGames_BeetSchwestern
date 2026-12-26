class_name ShaderGrass
extends Node3D
## Instanced stylized shader grass & meadow wildflowers with wind waves, cursor/dog bending, distance LOD, and automatic clearing under placed objects.

const GRASS_SHADER: Shader = preload("res://scripts/render/shaders/stylized_grass.gdshader")

var palette: PaletteManager
var _grass_mmi: MultiMeshInstance3D
var _grass_mat: ShaderMaterial
var _flower_mmi: MultiMeshInstance3D
var _wind_time: float = 0.0
var _grass_count: int = 5500
var _flower_count: int = 260
var _sim_ref: GardenSimulation = null
var _grass_mesh: ArrayMesh
var _flower_mesh: SphereMesh


func setup(pal: PaletteManager, preset: Dictionary) -> void:
	palette = pal
	_grass_mesh = _build_grass_tuft_mesh()
	_flower_mesh = SphereMesh.new()
	_flower_mesh.radius = 0.048
	_flower_mesh.height = 0.06
	_flower_mesh.radial_segments = 6
	_flower_mesh.rings = 3

	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = GRASS_SHADER

	_grass_mmi = MultiMeshInstance3D.new()
	_grass_mmi.name = "InstancedShaderGrass"
	_grass_mmi.material_override = _grass_mat
	_grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grass_mmi)

	_flower_mmi = MultiMeshInstance3D.new()
	_flower_mmi.name = "MeadowWildflowers"
	_flower_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fmat := StandardMaterial3D.new()
	fmat.vertex_color_use_as_albedo = true
	fmat.roughness = 0.78
	_flower_mmi.material_override = fmat
	add_child(_flower_mmi)

	apply_quality_preset(preset)
	apply_season(0)


func apply_quality_preset(preset: Dictionary) -> void:
	_grass_count = int(preset.get("grass_count", 5500))
	_flower_count = int(preset.get("wildflower_count", 260))
	if _sim_ref != null:
		rebuild_for_sim(_sim_ref)


func rebuild_for_sim(sim: GardenSimulation) -> void:
	_sim_ref = sim
	if _grass_mmi == null:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 202605

	var half_w := GardenSimulation.GRID_W * 0.5
	var half_h := GardenSimulation.GRID_H * 0.5

	var transforms: Array[Transform3D] = []
	transforms.resize(_grass_count)
	var written := 0

	# 72% of tufts inside the playable plot on free grass tiles, 28% framing the surrounding meadow
	var plot_target := int(float(_grass_count) * 0.72)
	var attempts := 0
	var max_attempts := _grass_count * 3

	while written < plot_target and attempts < max_attempts:
		attempts += 1
		var wx := rng.randf_range(-half_w + 0.12, half_w - 0.12)
		var wz := rng.randf_range(-half_h + 0.12, half_h - 0.12)
		var gx := clampi(int(floor(wx + half_w)), 0, GardenSimulation.GRID_W - 1)
		var gz := clampi(int(floor(wz + half_h)), 0, GardenSimulation.GRID_H - 1)
		var tile := sim.get_tile(gx, gz)
		if str(tile.get("object_id", "")) != "" or str(tile.get("plant_id", "")) != "":
			continue
		var sc := rng.randf_range(0.72, 1.28)
		var sy := rng.randf_range(0.75, 1.35)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08)))
		basis = basis.scaled(Vector3(sc, sy, sc))
		transforms[written] = Transform3D(basis, Vector3(wx, 0.0, wz))
		written += 1

	# Surrounding meadow framing ring
	while written < _grass_count:
		var wx := rng.randf_range(-half_w - 8.5, half_w + 8.5)
		var wz := rng.randf_range(-half_h - 7.5, half_h + 7.5)
		if absf(wx) < half_w + 0.55 and absf(wz) < half_h + 0.55:
			continue
		var y := _sample_surround_height(wx, wz, half_w, half_h)
		var sc := rng.randf_range(0.85, 1.45)
		var sy := rng.randf_range(0.90, 1.50)
		var basis := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sc, sy, sc))
		transforms[written] = Transform3D(basis, Vector3(wx, y, wz))
		written += 1

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _grass_mesh
	mm.instance_count = written
	for i in range(written):
		mm.set_instance_transform(i, transforms[i])
	_grass_mmi.multimesh = mm

	_rebuild_wildflowers(rng, half_w, half_h)


func _rebuild_wildflowers(rng: RandomNumberGenerator, half_w: float, half_h: float) -> void:
	var flower_colors: Array[Color] = [
		palette.get_material_color("blossom_cream"),
		palette.get_material_color("blossom_butter"),
		palette.get_material_color("blossom_rose"),
		palette.get_material_color("blossom_lavender"),
		palette.get_material_color("blossom_peach"),
	]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _flower_mesh
	mm.instance_count = _flower_count

	var placed := 0
	var guard := 0
	while placed < _flower_count and guard < _flower_count * 4:
		guard += 1
		var wx := rng.randf_range(-half_w - 7.5, half_w + 7.5)
		var wz := rng.randf_range(-half_h - 6.5, half_h + 6.5)
		if absf(wx) < half_w + 0.45 and absf(wz) < half_h + 0.45:
			continue
		var y := _sample_surround_height(wx, wz, half_w, half_h) + rng.randf_range(0.11, 0.18)
		var sc := rng.randf_range(0.75, 1.35)
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc * 0.75, sc)), Vector3(wx, y, wz))
		mm.set_instance_transform(placed, xf)
		mm.set_instance_color(placed, flower_colors[placed % flower_colors.size()])
		placed += 1
	mm.visible_instance_count = placed
	_flower_mmi.multimesh = mm


func _sample_surround_height(vx: float, vz: float, half_w: float, half_h: float) -> float:
	var dx := maxf(0.0, absf(vx) - (half_w + 1.4))
	var dz := maxf(0.0, absf(vz) - (half_h + 1.4))
	var outside_dist := Vector2(dx, dz).length()
	if outside_dist <= 0.01:
		return 0.0
	var ramp := smoothstep(0.0, 12.0, outside_dist)
	var hill_a := sin(vx * 0.14 + 0.6) * cos(vz * 0.13 - 0.4) * 1.45
	var hill_b := sin(vx * 0.07 - vz * 0.09) * 1.15
	return (0.35 + maxf(0.0, hill_a + hill_b + 0.9)) * ramp


func step(delta: float, wind_mult: float, cursor_world: Vector3, dog_world: Vector3) -> void:
	_wind_time += delta * wind_mult
	if _grass_mat:
		_grass_mat.set_shader_parameter("wind_time", _wind_time)
		_grass_mat.set_shader_parameter("interactor_a", cursor_world)
		_grass_mat.set_shader_parameter("interactor_b", dog_world)


func apply_season(season_idx: int) -> void:
	if _grass_mat:
		_grass_mat.set_shader_parameter("base_color", palette.get_season_color(season_idx, "grass_base"))
		_grass_mat.set_shader_parameter("tip_color", palette.get_season_color(season_idx, "grass_tip"))
	if _flower_mmi:
		# Hide summer wildflowers in deep winter snow
		_flower_mmi.visible = (season_idx != 3)


func _build_grass_tuft_mesh() -> ArrayMesh:
	# 3 crossed, slightly curved low-poly grass blades per instance (only 9 triangles total!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles := [0.0, 2.094, 4.188]
	for idx in range(3):
		var a: float = angles[idx]
		var ca := cos(a)
		var sa := sin(a)
		var w0 := 0.054
		var w1 := 0.028
		var h1 := 0.115
		var h2 := 0.235
		var lean := 0.036

		var b_l := Vector3(-ca * w0, 0.0, -sa * w0)
		var b_r := Vector3( ca * w0, 0.0,  sa * w0)
		var m_l := Vector3(-ca * w1 + sa * lean * 0.4, h1, -sa * w1 - ca * lean * 0.4)
		var m_r := Vector3( ca * w1 + sa * lean * 0.4, h1,  sa * w1 - ca * lean * 0.4)
		var tip := Vector3(sa * lean, h2, -ca * lean)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b_l)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b_r)
		st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(m_r)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(b_l)
		st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(m_r)
		st.set_uv(Vector2(0.0, 0.5)); st.add_vertex(m_l)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 0.5)); st.add_vertex(m_l)
		st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(m_r)
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(tip)
	return st.commit()
