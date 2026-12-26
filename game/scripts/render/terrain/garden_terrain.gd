class_name GardenTerrain
extends Node3D
## Smooth contoured 3D garden terrain with organic texture splatting (grass/soil/gravel/path), subtle build-mode grid overlay, and rounded timber border edging.

const TERRAIN_SHADER: Shader = preload("res://scripts/render/shaders/terrain_splat.gdshader")
const GRID_SHADER: Shader = preload("res://scripts/render/shaders/build_grid.gdshader")

const SPLAT_W: int = 80
const SPLAT_H: int = 64

var palette: PaletteManager
var _terrain_mesh_inst: MeshInstance3D
var _terrain_mat: ShaderMaterial
var _grid_overlay_inst: MeshInstance3D
var _grid_mat: ShaderMaterial
var _splat_img: Image
var _splat_tex: ImageTexture
var _target_grid_alpha: float = 0.0
var _current_grid_alpha: float = 0.0
var _border_root: Node3D


func setup(pal: PaletteManager) -> void:
	palette = pal
	_splat_img = Image.create(SPLAT_W, SPLAT_H, false, Image.FORMAT_RGBA8)
	_splat_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_splat_tex = ImageTexture.create_from_image(_splat_img)

	_build_smooth_terrain_mesh()
	_build_grid_overlay()
	_build_rounded_timber_borders()
	apply_season(0)


func _build_smooth_terrain_mesh() -> void:
	# Subdivided 96x96 mesh: completely flat inside the 20x16 plot, smoothly rolling pastel hills outside!
	var pm := PlaneMesh.new()
	pm.size = Vector2(96.0, 96.0)
	pm.subdivide_width = 72
	pm.subdivide_depth = 72

	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.get_mesh_arrays())
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(arr_mesh, 0)

	var half_w := GardenSimulation.GRID_W * 0.5
	var half_h := GardenSimulation.GRID_H * 0.5

	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var dx := maxf(0.0, absf(v.x) - (half_w + 1.4))
		var dz := maxf(0.0, absf(v.z) - (half_h + 1.4))
		var outside_dist := Vector2(dx, dz).length()
		var h := 0.0
		if outside_dist > 0.01:
			var ramp := smoothstep(0.0, 12.0, outside_dist)
			var hill_a := sin(v.x * 0.14 + 0.6) * cos(v.z * 0.13 - 0.4) * 1.45
			var hill_b := sin(v.x * 0.07 - v.z * 0.09) * 1.15
			h = (0.35 + maxf(0.0, hill_a + hill_b + 0.9)) * ramp
		v.y = h - 0.005
		mdt.set_vertex(i, v)

	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)

	# Recalculate smooth normals for soft pastel hill shading
	var st := SurfaceTool.new()
	st.create_from(arr_mesh, 0)
	st.generate_normals()
	var smooth_mesh := st.commit()

	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = TERRAIN_SHADER
	_terrain_mat.set_shader_parameter("splat_map", _splat_tex)
	_terrain_mat.set_shader_parameter("plot_size", Vector2(float(GardenSimulation.GRID_W), float(GardenSimulation.GRID_H)))

	_terrain_mesh_inst = MeshInstance3D.new()
	_terrain_mesh_inst.name = "SmoothGardenTerrain"
	_terrain_mesh_inst.mesh = smooth_mesh
	_terrain_mesh_inst.material_override = _terrain_mat
	_terrain_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_terrain_mesh_inst)


func _build_grid_overlay() -> void:
	_grid_mat = ShaderMaterial.new()
	_grid_mat.shader = GRID_SHADER
	_grid_mat.set_shader_parameter("plot_size", Vector2(float(GardenSimulation.GRID_W), float(GardenSimulation.GRID_H)))
	_grid_mat.set_shader_parameter("grid_alpha", 0.0)

	var pm := PlaneMesh.new()
	pm.size = Vector2(float(GardenSimulation.GRID_W), float(GardenSimulation.GRID_H))
	_grid_overlay_inst = MeshInstance3D.new()
	_grid_overlay_inst.name = "BuildModeGridOverlay"
	_grid_overlay_inst.mesh = pm
	_grid_overlay_inst.material_override = _grid_mat
	_grid_overlay_inst.position = Vector3(0.0, 0.014, 0.0)
	_grid_overlay_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid_overlay_inst)


func _build_rounded_timber_borders() -> void:
	_border_root = Node3D.new()
	_border_root.name = "PlotTimberEdging"
	add_child(_border_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var wood_col := palette.get_material_color("wood_warm")
	var post_col := palette.get_material_color("wood_weathered")

	var half_w := GardenSimulation.GRID_W * 0.5
	var half_h := GardenSimulation.GRID_H * 0.5

	# Segmented rounded timber logs along all 4 sides for a handcrafted Tiny Glade look
	var seg_len := 2.0
	var x_steps := int(GardenSimulation.GRID_W / seg_len)
	for side in [-1.0, 1.0]:
		for i in range(x_steps):
			var cx := -half_w + (float(i) + 0.5) * seg_len
			var log_mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.095
			cap.height = seg_len + 0.08
			cap.radial_segments = 10
			cap.rings = 4
			log_mi.mesh = cap
			log_mi.rotation_degrees = Vector3(0.0, rng.randf_range(-1.2, 1.2), 90.0)
			log_mi.position = Vector3(cx, 0.045, side * (half_h + 0.14))
			var mat := StandardMaterial3D.new()
			mat.albedo_color = palette.jitter_color(wood_col, 100 + i * 13 + int(side * 7), 0.045)
			mat.roughness = 0.88
			log_mi.material_override = mat
			_border_root.add_child(log_mi)

	var z_steps := int(GardenSimulation.GRID_H / seg_len)
	for side in [-1.0, 1.0]:
		for i in range(z_steps):
			var cz := -half_h + (float(i) + 0.5) * seg_len
			var log_mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.095
			cap.height = seg_len + 0.08
			cap.radial_segments = 10
			cap.rings = 4
			log_mi.mesh = cap
			log_mi.rotation_degrees = Vector3(90.0, rng.randf_range(-1.2, 1.2), 0.0)
			log_mi.position = Vector3(side * (half_w + 0.14), 0.045, cz)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = palette.jitter_color(wood_col, 300 + i * 19 + int(side * 11), 0.045)
			mat.roughness = 0.88
			log_mi.material_override = mat
			_border_root.add_child(log_mi)

	# Soft rounded corner posts
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = post_col
	post_mat.roughness = 0.88
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.14
			cap.height = 0.42
			post.mesh = cap
			post.position = Vector3(sx * (half_w + 0.15), 0.12, sz * (half_h + 0.15))
			post.material_override = post_mat
			_border_root.add_child(post)


func rebuild_splatmap(sim: GardenSimulation, asset_mgr: ModelAssetManager) -> void:
	if _splat_img == null:
		return
	_splat_img.fill(Color(0.0, 0.0, 0.0, 1.0))

	var px_per_tile_x := float(SPLAT_W) / float(GardenSimulation.GRID_W)
	var px_per_tile_z := float(SPLAT_H) / float(GardenSimulation.GRID_H)

	for gz in range(GardenSimulation.GRID_H):
		for gx in range(GardenSimulation.GRID_W):
			var tile := sim.get_tile(gx, gz)
			var oid: String = str(tile.get("object_id", ""))
			var pid: String = str(tile.get("plant_id", ""))
			var paint := "none"
			if oid != "":
				paint = asset_mgr.get_terrain_paint_for_object(oid)
			elif pid != "":
				paint = "soil"
			if paint == "none":
				continue

			var cx := (float(gx) + 0.5) * px_per_tile_x
			var cz := (float(gz) + 0.5) * px_per_tile_z
			var rad := 2.9 if paint == "path" else 2.6
			_paint_splat_blob(cx, cz, rad, paint)

	_splat_tex.update(_splat_img)


func _paint_splat_blob(cx: float, cz: float, radius: float, paint_type: String) -> void:
	var min_x := clampi(int(floor(cx - radius)), 0, SPLAT_W - 1)
	var max_x := clampi(int(ceil(cx + radius)), 0, SPLAT_W - 1)
	var min_z := clampi(int(floor(cz - radius)), 0, SPLAT_H - 1)
	var max_z := clampi(int(ceil(cz + radius)), 0, SPLAT_H - 1)

	for pz in range(min_z, max_z + 1):
		for px in range(min_x, max_x + 1):
			var d := Vector2(float(px) + 0.5 - cx, float(pz) + 0.5 - cz).length()
			if d > radius:
				continue
			var strength := clampf(1.0 - smoothstep(radius * 0.32, radius, d), 0.0, 1.0)
			var cur := _splat_img.get_pixel(px, pz)
			if paint_type == "soil":
				cur.r = maxf(cur.r, strength)
			elif paint_type == "gravel":
				cur.g = maxf(cur.g, strength)
			elif paint_type == "path":
				cur.b = maxf(cur.b, strength)
			_splat_img.set_pixel(px, pz, cur)


func set_build_grid_visible(show_grid: bool) -> void:
	_target_grid_alpha = 0.24 if show_grid else 0.0


func update_hover(world_pos: Vector3, has_hit: bool, delta: float) -> void:
	_current_grid_alpha = lerpf(_current_grid_alpha, _target_grid_alpha, clampf(delta * 8.0, 0.0, 1.0))
	if _grid_mat:
		_grid_mat.set_shader_parameter("grid_alpha", _current_grid_alpha)
		if has_hit:
			_grid_mat.set_shader_parameter("hover_world_xz", Vector2(world_pos.x, world_pos.z))
		else:
			_grid_mat.set_shader_parameter("hover_world_xz", Vector2(999.0, 999.0))


func apply_season(season_idx: int) -> void:
	if _terrain_mat == null:
		return
	_terrain_mat.set_shader_parameter("grass_base_color", palette.get_season_color(season_idx, "grass_base"))
	_terrain_mat.set_shader_parameter("grass_patch_color", palette.get_season_color(season_idx, "grass_patch"))
	_terrain_mat.set_shader_parameter("surround_color", palette.get_season_color(season_idx, "surround_meadow"))
	_terrain_mat.set_shader_parameter("soil_color", palette.get_season_color(season_idx, "soil"))
	_terrain_mat.set_shader_parameter("gravel_color", palette.get_season_color(season_idx, "gravel"))
	_terrain_mat.set_shader_parameter("path_color", palette.get_season_color(season_idx, "path"))
