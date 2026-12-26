class_name GraphicsSettings
extends RefCounted
## Graphics quality tiers (Niedrig / Mittel / Hoch / Ultra) and toggleable post-FX settings for WebGL2 & desktop.

const TIERS: Array[String] = ["niedrig", "mittel", "hoch", "ultra"]
const TIER_LABELS: Dictionary = {
	"niedrig": "Niedrig",
	"mittel": "Mittel",
	"hoch": "Hoch",
	"ultra": "Ultra",
}

const PRESETS: Dictionary = {
	"niedrig": {
		"msaa": Viewport.MSAA_DISABLED,
		"shadows_enabled": true,
		"shadow_blur": 1.0,
		"grass_count": 2200,
		"wildflower_count": 120,
		"clouds_enabled": true,
		"cloud_count": 5,
		"particles_scale": 0.45,
		"max_point_lights": 3,
		"bloom_enabled": false,
		"tilt_shift_enabled": false,
		"vignette_enabled": true,
		"color_grading_enabled": true,
		"critters_count": 4,
	},
	"mittel": {
		"msaa": Viewport.MSAA_2X,
		"shadows_enabled": true,
		"shadow_blur": 1.6,
		"grass_count": 5500,
		"wildflower_count": 260,
		"clouds_enabled": true,
		"cloud_count": 9,
		"particles_scale": 0.75,
		"max_point_lights": 5,
		"bloom_enabled": true,
		"tilt_shift_enabled": true,
		"vignette_enabled": true,
		"color_grading_enabled": true,
		"critters_count": 8,
	},
	"hoch": {
		"msaa": Viewport.MSAA_2X,
		"shadows_enabled": true,
		"shadow_blur": 2.2,
		"grass_count": 10000,
		"wildflower_count": 420,
		"clouds_enabled": true,
		"cloud_count": 13,
		"particles_scale": 1.0,
		"max_point_lights": 6,
		"bloom_enabled": true,
		"tilt_shift_enabled": true,
		"vignette_enabled": true,
		"color_grading_enabled": true,
		"critters_count": 12,
	},
	"ultra": {
		"msaa": Viewport.MSAA_4X,
		"shadows_enabled": true,
		"shadow_blur": 2.8,
		"grass_count": 15000,
		"wildflower_count": 600,
		"clouds_enabled": true,
		"cloud_count": 16,
		"particles_scale": 1.25,
		"max_point_lights": 8,
		"bloom_enabled": true,
		"tilt_shift_enabled": true,
		"vignette_enabled": true,
		"color_grading_enabled": true,
		"critters_count": 16,
	},
}

static var current_tier: String = "mittel"
static var effect_overrides: Dictionary = {}
static var show_debug_fps: bool = false
static var _initialized: bool = false
static var _listeners: Array[Callable] = []


static func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	current_tier = detect_default_tier()


static func detect_default_tier() -> String:
	if OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available():
		return "niedrig"
	if OS.has_feature("web"):
		return "mittel"
	return "hoch"


static func get_preset(tier: String = "") -> Dictionary:
	ensure_initialized()
	var t := tier if tier != "" else current_tier
	if not PRESETS.has(t):
		t = "mittel"
	var base: Dictionary = (PRESETS[t] as Dictionary).duplicate(true)
	for k in effect_overrides.keys():
		base[k] = effect_overrides[k]
	return base


static func get_tier_label(tier: String = "") -> String:
	ensure_initialized()
	var t := tier if tier != "" else current_tier
	return str(TIER_LABELS.get(t, "Mittel"))


static func set_tier(tier: String) -> void:
	ensure_initialized()
	if not PRESETS.has(tier):
		return
	if current_tier == tier and effect_overrides.is_empty():
		return
	current_tier = tier
	effect_overrides.clear()
	_notify_listeners()


static func set_effect_enabled(effect_key: String, enabled: bool) -> void:
	ensure_initialized()
	effect_overrides[effect_key] = enabled
	_notify_listeners()


static func add_listener(cb: Callable) -> void:
	if not _listeners.has(cb):
		_listeners.append(cb)


static func remove_listener(cb: Callable) -> void:
	_listeners.erase(cb)


static func _notify_listeners() -> void:
	var alive: Array[Callable] = []
	for cb in _listeners:
		if cb.is_valid():
			cb.call(current_tier, get_preset())
			alive.append(cb)
	_listeners = alive
