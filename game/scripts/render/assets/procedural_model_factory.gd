class_name ProceduralModelFactory
extends RefCounted
## High-quality stylized low-poly procedural fallback models (rounded geometry, lathe vessels, noise-deformed foliage clusters, crossed leaf/blossom plants).

var palette: PaletteManager
var mat_lib: StylizedMaterialLibrary


func _init(pal: PaletteManager, lib: StylizedMaterialLibrary) -> void:
	palette = pal
	mat_lib = lib


func create_fallback(fallback_type: String, seed_val: int, stage_ratio: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Procedural_" + fallback_type
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	match fallback_type:
		"raised_bed_wood":
			_build_raised_bed(root, palette.get_material_color("wood_warm"), palette.get_material_color("soil_dry"), rng)
		"raised_bed_stone":
			_build_raised_bed(root, palette.get_material_color("stone_sand"), palette.get_material_color("soil_dry"), rng)
		"herb_spiral":
			_build_herb_spiral(root, rng)
		"terracotta_pot":
			_build_lathe_pot(root, palette.get_material_color("terracotta"), 0.30, 0.34, rng)
		"flowerbox":
			_build_raised_bed(root, palette.get_material_color("wood_cream"), palette.get_material_color("soil_moist"), rng, Vector3(0.84, 0.28, 0.56))
		"bench":
			_build_wooden_bench(root, rng)
		"pavilion":
			_build_pavilion(root, rng)
		"arch":
			_build_rose_arch(root, rng)
		"stone_path":
			_build_stone_path(root, rng)
		"fence":
			_build_fence(root, rng)
		"lantern", "fairy_lights":
			_build_lantern(root, rng)
		"bird_bath":
			_build_bird_bath(root, rng)
		"pond":
			_build_pond(root, rng)
		"barrel":
			_build_lathe_pot(root, palette.get_material_color("wood_weathered"), 0.28, 0.62, rng)
		"tree_round":
			_build_stylized_tree(root, rng, stage_ratio)
		"bush_fruit":
			_build_bush_plant(root, rng, stage_ratio, palette.get_material_color("blossom_rose"))
		"flower_cluster", "flower_tall":
			_build_flower_plant(root, rng, stage_ratio, fallback_type == "flower_tall")
		"herb_tuft", "weed_tuft":
			_build_herb_tuft(root, rng, stage_ratio)
		_:
			_build_cozy_station(root, rng)
	return root


func _build_raised_bed(root: Node3D, frame_col: Color, soil_col: Color, rng: RandomNumberGenerator, size: Vector3 = Vector3(0.88, 0.34, 0.88)) -> void:
	var frame_mat := mat_lib.get_matte_material("fb_frame_" + frame_col.to_html(false), palette.jitter_color(frame_col, rng.randi(), 0.04), 0.86)
	var soil_mat := mat_lib.get_matte_material("fb_soil", soil_col, 0.94)

	# Soft beveled wooden/stone rim built from 4 rounded rails + corner posts (no sharp cube!)
	var half_x := size.x * 0.5
	var half_z := size.z * 0.5
	var wall_t := 0.08
	var rails := [
		[Vector3(0, size.y * 0.5, -half_z + wall_t * 0.5), Vector3(size.x, size.y, wall_t)],
		[Vector3(0, size.y * 0.5,  half_z - wall_t * 0.5), Vector3(size.x, size.y, wall_t)],
		[Vector3(-half_x + wall_t * 0.5, size.y * 0.5, 0), Vector3(wall_t, size.y, size.z - wall_t * 1.4)],
		[Vector3( half_x - wall_t * 0.5, size.y * 0.5, 0), Vector3(wall_t, size.y, size.z - wall_t * 1.4)],
	]
	for r in rails:
		var mi := MeshInstance3D.new()
		mi.mesh = _make_rounded_box_mesh(r[1], 0.025, rng)
		mi.material_override = frame_mat
		mi.position = r[0]
		root.add_child(mi)

	# Rounded corner posts
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.055
			cap.height = size.y + 0.08
			post.mesh = cap
			post.material_override = frame_mat
			post.position = Vector3(sx * (half_x - 0.04), (size.y + 0.04) * 0.5, sz * (half_z - 0.04))
			root.add_child(post)

	# Gently mounded soil bed inside
	var soil := MeshInstance3D.new()
	var smesh := SphereMesh.new()
	smesh.radius = minf(size.x, size.z) * 0.44
	smesh.height = 0.16
	smesh.radial_segments = 12
	smesh.rings = 6
	soil.mesh = smesh
	soil.scale = Vector3(size.x / size.z, 1.0, 1.0)
	soil.material_override = soil_mat
	soil.position = Vector3(0.0, size.y - 0.06, 0.0)
	root.add_child(soil)


func _build_herb_spiral(root: Node3D, rng: RandomNumberGenerator) -> void:
	var stone_mat := mat_lib.get_matte_material("fb_stone_spiral", palette.get_material_color("stone_sand"), 0.88)
	var soil_mat := mat_lib.get_matte_material("fb_soil", palette.get_material_color("soil_dry"), 0.94)
	for i in range(14):
		var t := float(i) / 13.0
		var angle := t * TAU * 1.35
		var rad := lerpf(0.42, 0.14, t)
		var h := lerpf(0.10, 0.36, t)
		var st := MeshInstance3D.new()
		st.mesh = _make_deformed_sphere(0.11, 0.025, rng)
		st.scale = Vector3(1.15, 0.72, 0.95)
		st.position = Vector3(cos(angle) * rad, h * 0.6, sin(angle) * rad)
		st.rotation.y = angle
		st.material_override = stone_mat
		root.add_child(st)
	var mound := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.24
	cyl.bottom_radius = 0.38
	cyl.height = 0.28
	mound.mesh = cyl
	mound.position = Vector3(0, 0.14, 0)
	mound.material_override = soil_mat
	root.add_child(mound)


func _build_lathe_pot(root: Node3D, col: Color, radius: float, height: float, rng: RandomNumberGenerator) -> void:
	var mat := mat_lib.get_matte_material("fb_lathe_" + col.to_html(false), col, 0.82)
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(radius * 0.72, 0.0),
		Vector2(radius * 0.96, height * 0.45),
		Vector2(radius * 1.04, height * 0.86),
		Vector2(radius * 1.12, height * 0.94),
		Vector2(radius * 0.98, height),
		Vector2(radius * 0.86, height * 0.94),
		Vector2(0.0, height * 0.88),
	]
	var mi := MeshInstance3D.new()
	mi.mesh = _make_lathe_mesh(profile, 14)
	mi.material_override = mat
	root.add_child(mi)
	var soil := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius * 0.84
	sm.height = 0.08
	soil.mesh = sm
	soil.position = Vector3(0.0, height * 0.90, 0.0)
	soil.material_override = mat_lib.get_matte_material("fb_soil", palette.get_material_color("soil_moist"), 0.94)
	root.add_child(soil)
	var _unused := rng.randf()


func _build_wooden_bench(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wood_mat := mat_lib.get_matte_material("fb_bench_wood", palette.get_material_color("wood_warm"), 0.84)
	var cushion_mat := mat_lib.get_matte_material("fb_bench_cushion", palette.get_material_color("blossom_peach"), 0.90)
	var seat := MeshInstance3D.new()
	seat.mesh = _make_rounded_box_mesh(Vector3(0.84, 0.08, 0.38), 0.02, rng)
	seat.position = Vector3(0.0, 0.30, 0.0)
	seat.material_override = wood_mat
	root.add_child(seat)
	var back := MeshInstance3D.new()
	back.mesh = _make_rounded_box_mesh(Vector3(0.84, 0.28, 0.07), 0.02, rng)
	back.position = Vector3(0.0, 0.50, -0.15)
	back.rotation_degrees.x = -10.0
	back.material_override = wood_mat
	root.add_child(back)
	for lx in [-0.34, 0.34]:
		for lz in [-0.14, 0.14]:
			var leg := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.032
			cyl.bottom_radius = 0.036
			cyl.height = 0.30
			leg.mesh = cyl
			leg.position = Vector3(lx, 0.15, lz)
			leg.material_override = wood_mat
			root.add_child(leg)
	var cushion := MeshInstance3D.new()
	cushion.mesh = _make_deformed_sphere(0.14, 0.015, rng)
	cushion.scale = Vector3(1.1, 0.72, 0.55)
	cushion.position = Vector3(-0.18, 0.42, -0.04)
	cushion.material_override = cushion_mat
	root.add_child(cushion)


func _build_pavilion(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wood_mat := mat_lib.get_matte_material("fb_pav_wood", palette.get_material_color("wood_cream"), 0.84)
	var roof_mat := mat_lib.get_matte_material("fb_pav_roof", palette.get_material_color("blossom_peach"), 0.88)
	for sx in [-0.38, 0.38]:
		for sz in [-0.38, 0.38]:
			var post := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.038
			cyl.bottom_radius = 0.045
			cyl.height = 1.05
			post.mesh = cyl
			post.position = Vector3(sx, 0.525, sz)
			post.material_override = wood_mat
			root.add_child(post)
	var roof := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.04
	cone.bottom_radius = 0.68
	cone.height = 0.42
	cone.radial_segments = 8
	roof.mesh = cone
	roof.position = Vector3(0.0, 1.22, 0.0)
	roof.material_override = roof_mat
	root.add_child(roof)
	var _unused := rng.randf()


func _build_rose_arch(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wood_mat := mat_lib.get_matte_material("fb_arch_wood", palette.get_material_color("wood_cream"), 0.84)
	var leaf_mat := mat_lib.get_matte_material("fb_arch_leaf", palette.get_material_color("foliage_mid"), 0.86)
	var rose_mat := mat_lib.get_matte_material("fb_arch_rose", palette.get_material_color("blossom_rose"), 0.80)
	for sx in [-0.40, 0.40]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.036
		cyl.bottom_radius = 0.042
		cyl.height = 1.25
		post.mesh = cyl
		post.position = Vector3(sx, 0.625, 0.0)
		post.material_override = wood_mat
		root.add_child(post)
	for i in range(7):
		var t := float(i) / 6.0
		var ang := lerpf(0.0, PI, t)
		var pt := Vector3(cos(ang) * 0.40, 1.15 + sin(ang) * 0.36, 0.0)
		var puff := MeshInstance3D.new()
		puff.mesh = _make_deformed_sphere(0.11, 0.02, rng)
		puff.position = pt
		puff.material_override = leaf_mat
		root.add_child(puff)
		if i % 2 == 1:
			var bl := MeshInstance3D.new()
			bl.mesh = _make_deformed_sphere(0.055, 0.01, rng)
			bl.position = pt + Vector3(0.0, 0.04, 0.07)
			bl.material_override = rose_mat
			root.add_child(bl)


func _build_stone_path(root: Node3D, rng: RandomNumberGenerator) -> void:
	var stone_mat := mat_lib.get_matte_material("fb_path_stone", palette.get_material_color("path_stone"), 0.86)
	var offsets := [Vector2(-0.22, -0.18), Vector2(0.20, -0.12), Vector2(-0.14, 0.22), Vector2(0.24, 0.20)]
	for o in offsets:
		var st := MeshInstance3D.new()
		st.mesh = _make_deformed_sphere(0.18, 0.025, rng)
		st.scale = Vector3(rng.randf_range(0.85, 1.15), 0.22, rng.randf_range(0.82, 1.12))
		st.position = Vector3(o.x, 0.02, o.y)
		st.rotation.y = rng.randf_range(0.0, TAU)
		st.material_override = stone_mat
		root.add_child(st)


func _build_fence(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wood_mat := mat_lib.get_matte_material("fb_fence_wood", palette.get_material_color("wood_cream"), 0.86)
	for i in range(5):
		var x := lerpf(-0.40, 0.40, float(i) / 4.0)
		var picket := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.035
		cap.height = 0.56 + rng.randf_range(-0.03, 0.03)
		picket.mesh = cap
		picket.position = Vector3(x, 0.28, 0.0)
		picket.material_override = wood_mat
		root.add_child(picket)
	var rail := MeshInstance3D.new()
	rail.mesh = _make_rounded_box_mesh(Vector3(0.92, 0.06, 0.05), 0.015, rng)
	rail.position = Vector3(0.0, 0.34, -0.02)
	rail.material_override = wood_mat
	root.add_child(rail)


func _build_lantern(root: Node3D, rng: RandomNumberGenerator) -> void:
	var post_mat := mat_lib.get_matte_material("fb_lantern_post", palette.get_material_color("wood_weathered"), 0.85)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = palette.get_material_color("lantern_glow")
	glow_mat.emission_enabled = true
	glow_mat.emission = palette.get_material_color("lantern_glow")
	glow_mat.emission_energy_multiplier = 1.4
	var post := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.032
	cyl.bottom_radius = 0.045
	cyl.height = 0.96
	post.mesh = cyl
	post.position = Vector3(0.0, 0.48, 0.0)
	post.material_override = post_mat
	root.add_child(post)
	var bulb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.11
	sph.height = 0.24
	bulb.mesh = sph
	bulb.position = Vector3(0.0, 1.04, 0.0)
	bulb.material_override = glow_mat
	root.add_child(bulb)
	var _unused := rng.randf()


func _build_bird_bath(root: Node3D, rng: RandomNumberGenerator) -> void:
	var stone_mat := mat_lib.get_matte_material("fb_bath_stone", palette.get_material_color("stone_sand"), 0.84)
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(0.20, 0.0), Vector2(0.14, 0.08),
		Vector2(0.07, 0.22), Vector2(0.065, 0.50), Vector2(0.16, 0.56),
		Vector2(0.30, 0.63), Vector2(0.28, 0.67), Vector2(0.0, 0.61),
	]
	var mi := MeshInstance3D.new()
	mi.mesh = _make_lathe_mesh(profile, 14)
	mi.material_override = stone_mat
	root.add_child(mi)
	var _unused := rng.randf()


func _build_pond(root: Node3D, rng: RandomNumberGenerator) -> void:
	var stone_mat := mat_lib.get_matte_material("fb_pond_stone", palette.get_material_color("stone_warm_grey"), 0.86)
	for i in range(12):
		var a := float(i) / 12.0 * TAU
		var st := MeshInstance3D.new()
		st.mesh = _make_deformed_sphere(0.11, 0.025, rng)
		st.scale = Vector3(1.1, 0.55, 0.9)
		st.position = Vector3(cos(a) * 0.44, 0.04, sin(a) * 0.40)
		st.material_override = stone_mat
		root.add_child(st)


func _build_stylized_tree(root: Node3D, rng: RandomNumberGenerator, stage_ratio: float) -> void:
	var s := lerpf(0.45, 1.0, clampf(stage_ratio, 0.0, 1.0))
	var trunk_mat := mat_lib.get_matte_material("fb_trunk", palette.get_material_color("wood_weathered"), 0.90)
	var canopy_mat := mat_lib.get_matte_material("fb_canopy", palette.get_material_color("foliage_mid"), 0.88)
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(0.14 * s, 0.0), Vector2(0.09 * s, 0.35 * s),
		Vector2(0.075 * s, 0.95 * s), Vector2(0.0, 0.98 * s),
	]
	var trunk := MeshInstance3D.new()
	trunk.mesh = _make_lathe_mesh(profile, 10)
	trunk.material_override = trunk_mat
	root.add_child(trunk)
	# Organic noise-deformed foliage cluster
	var offsets := [
		Vector3(0.0, 1.25 * s, 0.0),
		Vector3(0.28 * s, 1.08 * s, 0.16 * s),
		Vector3(-0.26 * s, 1.10 * s, -0.14 * s),
		Vector3(0.08 * s, 1.06 * s, -0.26 * s),
		Vector3(-0.14 * s, 1.38 * s, 0.12 * s),
	]
	for o in offsets:
		var puff := MeshInstance3D.new()
		puff.mesh = _make_deformed_sphere(0.36 * s, 0.055 * s, rng)
		puff.position = o
		puff.material_override = canopy_mat
		root.add_child(puff)


func _build_bush_plant(root: Node3D, rng: RandomNumberGenerator, stage_ratio: float, fruit_col: Color) -> void:
	var s := lerpf(0.35, 1.0, clampf(stage_ratio, 0.0, 1.0))
	var leaf_mat := mat_lib.get_matte_material("fb_bush_leaf", palette.get_material_color("foliage_mid"), 0.86)
	var fruit_mat := mat_lib.get_matte_material("fb_fruit_" + fruit_col.to_html(false), fruit_col, 0.72)
	for i in range(4):
		var a := float(i) * TAU * 0.25 + rng.randf_range(-0.2, 0.2)
		var puff := MeshInstance3D.new()
		puff.mesh = _make_deformed_sphere(0.18 * s, 0.03 * s, rng)
		puff.position = Vector3(cos(a) * 0.12 * s, 0.16 * s + (0.06 * s if i == 0 else 0.0), sin(a) * 0.12 * s)
		puff.material_override = leaf_mat
		root.add_child(puff)
	if stage_ratio >= 0.75:
		for i in range(5):
			var a := float(i) / 5.0 * TAU
			var berry := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.042 * s
			sph.height = 0.084 * s
			berry.mesh = sph
			berry.position = Vector3(cos(a) * 0.19 * s, 0.18 * s + rng.randf_range(-0.04, 0.06), sin(a) * 0.19 * s)
			berry.material_override = fruit_mat
			root.add_child(berry)


func _build_flower_plant(root: Node3D, rng: RandomNumberGenerator, stage_ratio: float, tall: bool) -> void:
	var s := lerpf(0.40, 1.0, clampf(stage_ratio, 0.0, 1.0))
	var stem_h := (0.65 if tall else 0.32) * s
	var leaf_mat := mat_lib.get_matte_material("fb_flower_leaf", palette.get_material_color("foliage_bright"), 0.86)
	var petal_col := palette.get_material_color("blossom_butter" if tall else "blossom_lavender")
	var petal_mat := mat_lib.get_matte_material("fb_petal_" + petal_col.to_html(false), petal_col, 0.78)
	var count := 2 if tall else 5
	for i in range(count):
		var a := float(i) / float(count) * TAU
		var r := 0.08 if tall else 0.14
		var stem := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.014
		cyl.bottom_radius = 0.020
		cyl.height = stem_h
		stem.mesh = cyl
		stem.position = Vector3(cos(a) * r, stem_h * 0.5, sin(a) * r)
		stem.material_override = leaf_mat
		root.add_child(stem)
		if stage_ratio >= 0.5:
			var head := MeshInstance3D.new()
			head.mesh = _make_deformed_sphere((0.11 if tall else 0.065) * s, 0.015, rng)
			head.scale = Vector3(1.0, 0.65, 1.0)
			head.position = Vector3(cos(a) * r, stem_h + 0.03, sin(a) * r)
			head.material_override = petal_mat
			root.add_child(head)


func _build_herb_tuft(root: Node3D, rng: RandomNumberGenerator, stage_ratio: float) -> void:
	var s := lerpf(0.45, 1.0, clampf(stage_ratio, 0.0, 1.0))
	var leaf_mat := mat_lib.get_matte_material("fb_herb_leaf", palette.get_material_color("foliage_mid"), 0.88)
	for i in range(5):
		var a := float(i) / 5.0 * TAU + rng.randf_range(-0.2, 0.2)
		var blade := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.09 * s, 0.24 * s, 0.02)
		blade.mesh = pm
		blade.position = Vector3(cos(a) * 0.07 * s, 0.10 * s, sin(a) * 0.07 * s)
		blade.rotation = Vector3(rng.randf_range(-0.25, 0.25), a, rng.randf_range(-0.2, 0.2))
		blade.material_override = leaf_mat
		root.add_child(blade)


func _build_cozy_station(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wood_mat := mat_lib.get_matte_material("fb_station_wood", palette.get_material_color("wood_warm"), 0.85)
	var roof_mat := mat_lib.get_matte_material("fb_station_roof", palette.get_material_color("terracotta"), 0.84)
	var body := MeshInstance3D.new()
	body.mesh = _make_rounded_box_mesh(Vector3(0.76, 0.56, 0.68), 0.03, rng)
	body.position = Vector3(0.0, 0.28, 0.0)
	body.material_override = wood_mat
	root.add_child(body)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.86, 0.30, 0.78)
	roof.mesh = pm
	roof.position = Vector3(0.0, 0.71, 0.0)
	roof.material_override = roof_mat
	root.add_child(roof)


func _make_rounded_box_mesh(size: Vector3, bevel: float, rng: RandomNumberGenerator) -> ArrayMesh:
	# Subdivided box with soft chamfered corners and subtle hand-crafted organic irregularity
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = 2
	bm.subdivide_height = 2
	bm.subdivide_depth = 2
	var mdt := MeshDataTool.new()
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
	mdt.create_from_surface(arr_mesh, 0)
	var half := size * 0.5
	var inner := Vector3(maxf(0.01, half.x - bevel), maxf(0.01, half.y - bevel), maxf(0.01, half.z - bevel))
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var clamped := Vector3(clampf(v.x, -inner.x, inner.x), clampf(v.y, -inner.y, inner.y), clampf(v.z, -inner.z, inner.z))
		var diff := v - clamped
		if diff.length() > 0.0001:
			v = clamped + diff.normalized() * minf(diff.length(), bevel)
		# Subtle organic wobble
		v += Vector3(rng.randf_range(-0.004, 0.004), rng.randf_range(-0.003, 0.003), rng.randf_range(-0.004, 0.004))
		mdt.set_vertex(i, v)
	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)
	return arr_mesh


func _make_deformed_sphere(radius: float, noise_amp: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 7
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sm.get_mesh_arrays())
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(arr_mesh, 0)
	var phase := rng.randf_range(0.0, TAU)
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var n := sin(v.x * 9.0 + phase) * cos(v.y * 8.0 - phase) * sin(v.z * 9.0 + phase * 0.5)
		mdt.set_vertex(i, v + v.normalized() * (n * noise_amp))
	arr_mesh.clear_surfaces()
	mdt.commit_to_surface(arr_mesh)
	return arr_mesh


func _make_lathe_mesh(profile: Array[Vector2], radial_segments: int = 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p_idx in range(profile.size() - 1):
		var a := profile[p_idx]
		var b := profile[p_idx + 1]
		for s in range(radial_segments):
			var ang0 := float(s) / float(radial_segments) * TAU
			var ang1 := float(s + 1) / float(radial_segments) * TAU
			var v00 := Vector3(cos(ang0) * a.x, a.y, sin(ang0) * a.x)
			var v10 := Vector3(cos(ang1) * a.x, a.y, sin(ang1) * a.x)
			var v01 := Vector3(cos(ang0) * b.x, b.y, sin(ang0) * b.x)
			var v11 := Vector3(cos(ang1) * b.x, b.y, sin(ang1) * b.x)
			st.add_vertex(v00)
			st.add_vertex(v10)
			st.add_vertex(v11)
			st.add_vertex(v00)
			st.add_vertex(v11)
			st.add_vertex(v01)
	st.generate_normals()
	return st.commit()
