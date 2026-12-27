class_name StylizedMaterialLibrary
extends RefCounted
## Unified warm pastel PBR material harmonizer and cache for all 3D garden models and procedural fallbacks.

var palette: PaletteManager
var _shared_mats: Dictionary = {}


func _init(pal: PaletteManager) -> void:
	palette = pal


func get_matte_material(key: String, color: Color, roughness: float = 0.86, metallic: float = 0.0) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = palette.harmonize_pastel(color, 0.06, 0.10)
	mat.roughness = roughness
	mat.metallic = metallic
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_shared_mats[key] = mat
	return mat


func harmonize_node_materials(root: Node, seed_val: int, allow_jitter: bool = true, season_foliage_tint: Color = Color(1, 1, 1)) -> void:
	# Walk loaded GLB meshes and gently harmonize roughness & pastel color palette with ±5% per-instance variation.
	var idx := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mesh := mi.mesh
			if mesh != null:
				var surf_count := mesh.get_surface_count()
				for s in range(surf_count):
					var src_mat: Material = mi.get_surface_override_material(s)
					if src_mat == null:
						src_mat = mesh.surface_get_material(s)
					if src_mat is StandardMaterial3D:
						var sm := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						# Soft matte clay/low-poly finish (Townscaper / Tiny Glade feel)
						sm.roughness = clampf(maxf(sm.roughness, 0.72), 0.72, 0.94)
						if sm.metallic > 0.25:
							sm.metallic = minf(sm.metallic, 0.35)
						var col := palette.harmonize_pastel(sm.albedo_color, 0.05, 0.08)
						# Apply gentle seasonal tint to greenish foliage surfaces
						if _is_foliage_color(col) and season_foliage_tint != Color(1, 1, 1):
							col = col.lerp(col * season_foliage_tint, 0.38)
						if allow_jitter:
							col = palette.jitter_color(col, seed_val + idx * 17 + s * 31, 0.045)
						sm.albedo_color = col
						mi.set_surface_override_material(s, sm)
			idx += 1
		for ch in cur.get_children():
			stack.append(ch)


func _is_foliage_color(c: Color) -> bool:
	return c.g > c.r * 1.08 and c.g > c.b * 1.08 and c.s > 0.14
