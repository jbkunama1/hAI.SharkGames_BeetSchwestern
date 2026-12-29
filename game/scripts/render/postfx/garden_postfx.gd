class_name GardenPostFX
extends CanvasLayer
## Layered Post-Processing pipeline (rendered on layer 1, strictly BEHIND GardenHUD on layer 10):
## Bloom (via WorldEnvironment), Tilt-Shift miniature look, seasonal color grading, soft vignette, and MSAA.

const POSTFX_SHADER: Shader = preload("res://scripts/render/shaders/postfx_miniature.gdshader")

var palette: PaletteManager
var world_env: WorldEnvironment
var _rect: ColorRect
var _mat: ShaderMaterial


func setup(pal: PaletteManager, env_node: WorldEnvironment, preset: Dictionary) -> void:
	palette = pal
	world_env = env_node
	layer = 1 # Behind GardenHUD (layer 10) so UI stays razor-sharp!

	_mat = ShaderMaterial.new()
	_mat.shader = POSTFX_SHADER

	_rect = ColorRect.new()
	_rect.name = "PostFXMiniatureOverlay"
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)

	apply_quality_preset(preset)
	apply_season(0)


func apply_quality_preset(preset: Dictionary) -> void:
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = int(preset.get("msaa", Viewport.MSAA_2X))

	var bloom_on: bool = bool(preset.get("bloom_enabled", true))
	var tilt_on: bool = bool(preset.get("tilt_shift_enabled", true))
	var vig_on: bool = bool(preset.get("vignette_enabled", true))
	var grade_on: bool = bool(preset.get("color_grading_enabled", true))

	if world_env and world_env.environment:
		var env := world_env.environment
		env.glow_enabled = bloom_on
		env.glow_intensity = 0.28
		env.glow_strength = 0.65
		env.glow_bloom = 0.14
		env.glow_hdr_threshold = 1.08
		env.adjustment_enabled = grade_on

	if _mat:
		_mat.set_shader_parameter("tilt_shift_enabled", tilt_on)
		_mat.set_shader_parameter("tilt_shift_strength", 0.48 if tilt_on else 0.0)
		_mat.set_shader_parameter("vignette_enabled", vig_on)
		_mat.set_shader_parameter("vignette_strength", 0.18 if vig_on else 0.0)
		_mat.set_shader_parameter("color_grade_enabled", grade_on)

	if _rect:
		_rect.visible = tilt_on or vig_on or grade_on


func apply_season(season_idx: int) -> void:
	var tint := palette.get_season_color(season_idx, "grade_tint", Color(1.0, 0.99, 0.96))
	var sat := palette.get_season_float(season_idx, "grade_saturation", 1.04)
	var con := palette.get_season_float(season_idx, "grade_contrast", 1.02)
	var bri := palette.get_season_float(season_idx, "grade_brightness", 1.01)

	if _mat:
		_mat.set_shader_parameter("grade_tint", tint)
		_mat.set_shader_parameter("grade_saturation", sat)

	if world_env and world_env.environment:
		var env := world_env.environment
		env.adjustment_brightness = bri
		env.adjustment_contrast = con
		env.adjustment_saturation = sat


func set_photo_lighting_preset(preset_id: String, season_idx: int) -> void:
	apply_season(season_idx)
	var glow_i := 0.28
	var glow_b := 0.14
	var tint := palette.get_season_color(season_idx, "grade_tint", Color(1.0, 0.99, 0.96))
	var sat := palette.get_season_float(season_idx, "grade_saturation", 1.04)

	match preset_id:
		"goldene_abendsonne":
			glow_i = 0.42
			glow_b = 0.22
			tint = Color(1.04, 0.96, 0.86)
			sat = 1.12
		"morgentau":
			glow_i = 0.34
			glow_b = 0.18
			tint = Color(0.96, 1.0, 1.02)
			sat = 1.02
		"sternenklar":
			glow_i = 0.40
			glow_b = 0.20
			tint = Color(0.90, 0.94, 1.04)
			sat = 1.08
		"pastelltraum":
			glow_i = 0.38
			glow_b = 0.20
			tint = Color(1.03, 0.96, 0.99)
			sat = 1.06

	if _mat:
		_mat.set_shader_parameter("grade_tint", tint)
		_mat.set_shader_parameter("grade_saturation", sat)
	if world_env and world_env.environment:
		var env := world_env.environment
		env.glow_intensity = glow_i
		env.glow_bloom = glow_b
		env.adjustment_saturation = sat
