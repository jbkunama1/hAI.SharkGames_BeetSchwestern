class_name PaletteManager
extends RefCounted
## Central warm pastel color palette loader (data/palette.json) with seasonal interpolation and per-instance variation.

const SEASON_KEYS: Array[String] = ["fruehling", "sommer", "herbst", "winter"]

var _raw: Dictionary = {}
var _materials: Dictionary = {}
var _seasons: Dictionary = {}


func _init() -> void:
	load_palette("res://data/palette.json")


func load_palette(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_warning("PaletteManager: Missing palette file: " + path)
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_raw = parsed as Dictionary
		if _raw.get("materials") is Dictionary:
			_materials = _raw["materials"] as Dictionary
		if _raw.get("seasons") is Dictionary:
			_seasons = _raw["seasons"] as Dictionary


func get_material_color(key: String, fallback: Color = Color(0.75, 0.72, 0.65)) -> Color:
	if _materials.has(key):
		return Color.html(str(_materials[key]))
	return fallback


func get_season_dict(season_idx: int) -> Dictionary:
	var idx := clampi(season_idx, 0, SEASON_KEYS.size() - 1)
	var sk := SEASON_KEYS[idx]
	if _seasons.has(sk) and _seasons[sk] is Dictionary:
		return _seasons[sk] as Dictionary
	return {}


func get_season_color(season_idx: int, key: String, fallback: Color = Color(0.55, 0.72, 0.45)) -> Color:
	var sd := get_season_dict(season_idx)
	if sd.has(key):
		return Color.html(str(sd[key]))
	return fallback


func get_season_float(season_idx: int, key: String, fallback: float = 1.0) -> float:
	var sd := get_season_dict(season_idx)
	if sd.has(key):
		return float(sd[key])
	return fallback


func harmonize_pastel(col: Color, warmth: float = 0.08, desaturate: float = 0.14) -> Color:
	# Soften pure primaries and prevent harsh blacks for a Townscaper / Tiny Glade pastel look.
	var h := col.h
	var s := clampf(col.s * (1.0 - desaturate), 0.0, 0.78)
	var v := clampf(col.v, 0.22, 0.96)
	var soft := Color.from_hsv(h, s, v, col.a)
	var warm_cream := Color(0.96, 0.92, 0.85, col.a)
	return soft.lerp(warm_cream, warmth)


func jitter_color(col: Color, seed_val: int, max_delta: float = 0.05) -> Color:
	# Deterministic ±5% hue/saturation/value variation so repeated instances never look cloned.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var dh := rng.randf_range(-max_delta * 0.6, max_delta * 0.6)
	var ds := rng.randf_range(-max_delta, max_delta)
	var dv := rng.randf_range(-max_delta, max_delta)
	var h := fposmod(col.h + dh, 1.0)
	var s := clampf(col.s + ds, 0.04, 0.80)
	var v := clampf(col.v + dv, 0.20, 0.97)
	return Color.from_hsv(h, s, v, col.a)
