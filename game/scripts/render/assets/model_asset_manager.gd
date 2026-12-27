class_name ModelAssetManager
extends RefCounted
## Loads data/models.json, caches GLB PackedScenes with lazy loading, harmonizes materials, injects water surfaces, and provides high-quality procedural fallbacks.

var palette: PaletteManager
var mat_lib: StylizedMaterialLibrary
var fallback_factory: ProceduralModelFactory
var water_enhancer: WaterEnhancer

var _registry: Dictionary = {}
var _scene_cache: Dictionary = {}
var _current_season_idx: int = 0


func _init(pal: PaletteManager, lib: StylizedMaterialLibrary, water: WaterEnhancer) -> void:
	palette = pal
	mat_lib = lib
	water_enhancer = water
	fallback_factory = ProceduralModelFactory.new(pal, lib)
	_load_registry("res://data/models.json")


func _load_registry(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_warning("ModelAssetManager: Missing models.json at " + path)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_registry = parsed as Dictionary


func set_season(season_idx: int) -> void:
	_current_season_idx = season_idx


func get_object_entry(object_id: String) -> Dictionary:
	var objs: Variant = _registry.get("objects", {})
	if objs is Dictionary and (objs as Dictionary).has(object_id):
		return (objs as Dictionary)[object_id] as Dictionary
	return {}


func get_plant_entry(plant_id: String) -> Dictionary:
	var plants: Variant = _registry.get("plants", {})
	if plants is Dictionary and (plants as Dictionary).has(plant_id):
		return (plants as Dictionary)[plant_id] as Dictionary
	return {}


func get_prop_entry(prop_id: String) -> Dictionary:
	var props: Variant = _registry.get("props", {})
	if props is Dictionary and (props as Dictionary).has(prop_id):
		return (props as Dictionary)[prop_id] as Dictionary
	return {}


func get_terrain_paint_for_object(object_id: String) -> String:
	var entry := get_object_entry(object_id)
	return str(entry.get("terrain_paint", "none"))


func instantiate_object(object_id: String, fallback_path: String, seed_val: int, is_ghost: bool = false) -> Node3D:
	var entry := get_object_entry(object_id)
	var path := _pick_model_path(entry, fallback_path, seed_val)
	var node := _load_or_fallback(path, str(entry.get("fallback_type", "wood_house")), seed_val, 1.0)
	if node == null:
		return null
	_apply_entry_transform(node, entry, seed_val, false)
	if not is_ghost:
		var foliage_tint := palette.get_season_color(_current_season_idx, "foliage_tint", Color(1, 1, 1))
		mat_lib.harmonize_node_materials(node, seed_val, true, foliage_tint)
		if entry.has("water_surface") and entry["water_surface"] is Dictionary:
			water_enhancer.enhance_water_feature(node, entry["water_surface"] as Dictionary)
	return node


func instantiate_plant(plant_id: String, stage_model_path: String, stage_ratio: float, seed_val: int, is_ghost: bool = false) -> Node3D:
	var entry := get_plant_entry(plant_id)
	var path := stage_model_path
	if path == "":
		path = _pick_model_path(entry, "", seed_val)
	var node := _load_or_fallback(path, str(entry.get("fallback_type", "herb_tuft")), seed_val, stage_ratio)
	if node == null:
		return null
	_apply_entry_transform(node, entry, seed_val, true)
	if not is_ghost:
		var foliage_tint := palette.get_season_color(_current_season_idx, "foliage_tint", Color(1, 1, 1))
		mat_lib.harmonize_node_materials(node, seed_val, true, foliage_tint)
	return node


func instantiate_prop(prop_id: String, fallback_path: String, seed_val: int) -> Node3D:
	var entry := get_prop_entry(prop_id)
	var path := _pick_model_path(entry, fallback_path, seed_val)
	var node := _load_or_fallback(path, str(entry.get("fallback_type", "weed_tuft")), seed_val, 1.0)
	if node == null:
		return null
	_apply_entry_transform(node, entry, seed_val, true)
	var foliage_tint := palette.get_season_color(_current_season_idx, "tree_canopy_tint", Color(1, 1, 1))
	mat_lib.harmonize_node_materials(node, seed_val, true, foliage_tint)
	return node


func instantiate_raw(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path)
	var res: Variant = _scene_cache[path]
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		if inst is Node3D:
			return inst as Node3D
	return null


func _pick_model_path(entry: Dictionary, fallback_path: String, seed_val: int) -> String:
	var variants: Variant = entry.get("varianten", [])
	if variants is Array and (variants as Array).size() > 0:
		var arr := variants as Array
		var candidate := str(arr[absi(seed_val) % arr.size()])
		if candidate != "" and ResourceLoader.exists(candidate):
			return candidate
	var primary := str(entry.get("datei", ""))
	if primary != "" and ResourceLoader.exists(primary):
		return primary
	return fallback_path


func _load_or_fallback(path: String, fallback_type: String, seed_val: int, stage_ratio: float) -> Node3D:
	var inst := instantiate_raw(path)
	if inst != null:
		return inst
	return fallback_factory.create_fallback(fallback_type, seed_val, stage_ratio)


func _apply_entry_transform(node: Node3D, entry: Dictionary, seed_val: int, organic_jitter: bool) -> void:
	var sc_arr: Variant = entry.get("skalierung", [1.0, 1.0, 1.0])
	var base_scale := Vector3.ONE
	if sc_arr is Array and (sc_arr as Array).size() >= 3:
		var a := sc_arr as Array
		base_scale = Vector3(float(a[0]), float(a[1]), float(a[2]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 913
	if organic_jitter:
		var js := rng.randf_range(0.93, 1.08)
		base_scale *= Vector3(js, rng.randf_range(0.92, 1.10), js)
	else:
		var js := rng.randf_range(0.985, 1.015)
		base_scale *= js
	node.scale = base_scale

	var rot_arr: Variant = entry.get("rotation", [0.0, 0.0, 0.0])
	if rot_arr is Array and (rot_arr as Array).size() >= 3:
		var r := rot_arr as Array
		node.rotation_degrees += Vector3(float(r[0]), float(r[1]), float(r[2]))
