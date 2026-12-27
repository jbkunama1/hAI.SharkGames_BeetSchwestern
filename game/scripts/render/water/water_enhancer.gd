class_name WaterEnhancer
extends RefCounted
## Applies the stylized animated water shader (waves, reflections, shoreline foam, caustics) to ponds and birdbaths.

const WATER_SHADER: Shader = preload("res://scripts/render/shaders/stylized_water.gdshader")

var palette: PaletteManager
var _water_mat: ShaderMaterial
var _time: float = 0.0


func _init(pal: PaletteManager) -> void:
	palette = pal
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER_SHADER
	update_season_and_sky(0, Color(0.84, 0.92, 0.96))


func enhance_water_feature(root: Node3D, water_spec: Dictionary) -> void:
	if water_spec.is_empty():
		return
	var radius: float = float(water_spec.get("radius", 0.36))
	var y_height: float = float(water_spec.get("y", 0.08))

	# Create a subdivided circular disc mesh so vertex ripples animate smoothly
	var disc := MeshInstance3D.new()
	disc.name = "StylizedWaterSurface"
	disc.mesh = _build_water_disc(radius, 18, 4)
	disc.material_override = _water_mat
	disc.position = Vector3(0.0, y_height, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)


func step(delta: float) -> void:
	_time += delta
	if _water_mat:
		_water_mat.set_shader_parameter("water_time", _time)


func update_season_and_sky(season_idx: int, sky_col: Color) -> void:
	if _water_mat == null:
		return
	_water_mat.set_shader_parameter("deep_color", palette.get_season_color(season_idx, "water_deep"))
	_water_mat.set_shader_parameter("shallow_color", palette.get_season_color(season_idx, "water_shallow"))
	_water_mat.set_shader_parameter("foam_color", palette.get_material_color("water_foam"))
	_water_mat.set_shader_parameter("sky_reflect_color", sky_col.lerp(Color(0.95, 0.97, 0.98), 0.25))


func _build_water_disc(radius: float, radial_segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r_idx in range(rings):
		var r0 := radius * float(r_idx) / float(rings)
		var r1 := radius * float(r_idx + 1) / float(rings)
		for s in range(radial_segs):
			var a0 := float(s) / float(radial_segs) * TAU
			var a1 := float(s + 1) / float(radial_segs) * TAU
			var p00 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
			var p10 := Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
			var p01 := Vector3(cos(a0) * r1, 0.0, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, 0.0, sin(a1) * r1)
			var uv00 := Vector2(0.5 + cos(a0) * (r0 / radius) * 0.5, 0.5 + sin(a0) * (r0 / radius) * 0.5)
			var uv10 := Vector2(0.5 + cos(a1) * (r0 / radius) * 0.5, 0.5 + sin(a1) * (r0 / radius) * 0.5)
			var uv01 := Vector2(0.5 + cos(a0) * (r1 / radius) * 0.5, 0.5 + sin(a0) * (r1 / radius) * 0.5)
			var uv11 := Vector2(0.5 + cos(a1) * (r1 / radius) * 0.5, 0.5 + sin(a1) * (r1 / radius) * 0.5)

			st.set_normal(Vector3.UP)
			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv01); st.add_vertex(p01)
			st.set_uv(uv11); st.add_vertex(p11)

			st.set_normal(Vector3.UP)
			st.set_uv(uv00); st.add_vertex(p00)
			st.set_uv(uv11); st.add_vertex(p11)
			st.set_uv(uv10); st.add_vertex(p10)
	return st.commit()
