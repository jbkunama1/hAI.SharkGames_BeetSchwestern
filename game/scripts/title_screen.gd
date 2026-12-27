extends Control
## Title screen for "BeetSchwestern: Mein Traumgarten" with Flora & Rosa welcome and mode selection.

@onready var logo_rect: TextureRect = $CenterMargin/MainCard/VBox/HeaderRow/LogoRect
@onready var title_label: Label = $CenterMargin/MainCard/VBox/HeaderRow/TitleVBox/TitleLabel
@onready var subtitle_label: Label = $CenterMargin/MainCard/VBox/HeaderRow/TitleVBox/SubtitleLabel
@onready var flora_portrait: TextureRect = $CenterMargin/MainCard/VBox/SistersRow/FloraBox/FloraPortrait
@onready var rosa_portrait: TextureRect = $CenterMargin/MainCard/VBox/SistersRow/RosaBox/RosaPortrait
@onready var welcome_label: Label = $CenterMargin/MainCard/VBox/WelcomeBubble/WelcomeLabel
@onready var btn_continue: Button = $CenterMargin/MainCard/VBox/ButtonRow/BtnContinue
@onready var btn_campaign: Button = $CenterMargin/MainCard/VBox/ButtonRow/BtnCampaign
@onready var btn_sandbox: Button = $CenterMargin/MainCard/VBox/ButtonRow/BtnSandbox
@onready var btn_mute: Button = $TopRightMargin/BtnMute
@onready var main_card: PanelContainer = $CenterMargin/MainCard
@onready var welcome_bubble: PanelContainer = $CenterMargin/MainCard/VBox/WelcomeBubble

var _has_save: bool = false


func _ready() -> void:
	theme = GameData.cozy_theme
	_style_screen()
	_connect_buttons()
	_check_existing_save()


func _style_screen() -> void:
	if main_card:
		main_card.add_theme_stylebox_override(
			"panel",
			GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.90), Color(0.76, 0.85, 0.72, 0.95), 24, 3, 28, 24)
		)
	if welcome_bubble:
		welcome_bubble.add_theme_stylebox_override(
			"panel",
			GameData.make_glass_style(Color(0.94, 0.97, 0.91, 0.90), Color(0.65, 0.80, 0.62, 0.9), 16, 2, 16, 12)
		)

	if title_label:
		title_label.add_theme_font_override("font", GameData.display_font)
		title_label.add_theme_font_size_override("font_size", 42)
		title_label.add_theme_color_override("font_color", Color(0.24, 0.42, 0.27))
	if subtitle_label:
		subtitle_label.add_theme_font_size_override("font_size", 18)
		subtitle_label.add_theme_color_override("font_color", Color(0.45, 0.36, 0.32))

	if logo_rect and ResourceLoader.exists("res://assets/ui/logo_beetschwestern.png"):
		logo_rect.texture = load("res://assets/ui/logo_beetschwestern.png")
	if flora_portrait and ResourceLoader.exists("res://assets/ui/flora_portrait.png"):
		flora_portrait.texture = load("res://assets/ui/flora_portrait.png")
	if rosa_portrait and ResourceLoader.exists("res://assets/ui/rosa_portrait.png"):
		rosa_portrait.texture = load("res://assets/ui/rosa_portrait.png")

	# Primary campaign button warm sage accent
	if btn_campaign:
		btn_campaign.add_theme_font_override("font", GameData.display_font)
		btn_campaign.add_theme_font_size_override("font_size", 20)
		btn_campaign.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.95), Color(0.32, 0.54, 0.35, 1.0), 14, 2, 18, 11))
		btn_campaign.add_theme_stylebox_override("hover", GameData.make_glass_style(Color(0.54, 0.78, 0.54, 0.98), Color(0.28, 0.50, 0.32, 1.0), 14, 2, 18, 11))
		btn_campaign.add_theme_color_override("font_color", Color(0.99, 0.98, 0.96))
		btn_campaign.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))

	if btn_continue:
		btn_continue.visible = false
		btn_continue.add_theme_font_override("font", GameData.display_font)
		btn_continue.add_theme_font_size_override("font_size", 20)
		btn_continue.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.86, 0.55, 0.46, 0.95), Color(0.70, 0.39, 0.32, 1.0), 14, 2, 18, 11))
		btn_continue.add_theme_stylebox_override("hover", GameData.make_glass_style(Color(0.92, 0.62, 0.52, 0.98), Color(0.66, 0.35, 0.28, 1.0), 14, 2, 18, 11))
		btn_continue.add_theme_color_override("font_color", Color(0.99, 0.98, 0.96))
		btn_continue.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))

	if btn_sandbox:
		btn_sandbox.add_theme_font_override("font", GameData.display_font)
		btn_sandbox.add_theme_font_size_override("font_size", 19)

	_update_mute_label()


func _connect_buttons() -> void:
	if btn_continue:
		btn_continue.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			GameData.load_saved_garden = true
			get_tree().change_scene_to_file("res://scenes/garden_world.tscn")
		)
	if btn_campaign:
		btn_campaign.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			GameData.selected_mode = "campaign"
			GameData.load_saved_garden = false
			get_tree().change_scene_to_file("res://scenes/garden_world.tscn")
		)
	if btn_sandbox:
		btn_sandbox.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			GameData.selected_mode = "sandbox"
			GameData.load_saved_garden = false
			get_tree().change_scene_to_file("res://scenes/garden_world.tscn")
		)
	if btn_mute:
		btn_mute.pressed.connect(func() -> void:
			AudioManager.toggle_mute()
			_update_mute_label()
		)


func _update_mute_label() -> void:
	if btn_mute:
		btn_mute.text = "Ton: Aus" if AudioManager.is_muted else "Ton: An"


func _check_existing_save() -> void:
	var res: Dictionary = await PillowfortStorage.get_value("garden_save_v1", null)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		_has_save = true
		if btn_continue:
			btn_continue.visible = true
		if btn_campaign:
			btn_campaign.text = "Neue Kampagne"
