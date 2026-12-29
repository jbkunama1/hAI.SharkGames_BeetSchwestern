class_name OnlineIdentityDialog
extends CenterContainer
## First-time online gardener name dialog (3-20 chars, no real name / PII).

signal identity_ready(gardener_name: String)
signal cancelled()

var _panel: PanelContainer
var _name_input: LineEdit
var _lbl_error: Label
var _lbl_loading: Label
var _btn_confirm: Button
var _btn_cancel: Button
var _busy: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(480, 300)
	_panel.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.98), Color(0.54, 0.74, 0.56, 1.0), 20, 3, 22, 18)
	)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Willkommen im Gärtner-Treff!"
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.22, 0.42, 0.26))
	vbox.add_child(title)

	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 14)
	desc.text = "Wähle deinen Gärtnernamen, um deinen Garten zu teilen, Herzen zu vergeben und kleine Geschenke zu verschicken."
	vbox.add_child(desc)

	var privacy_panel := PanelContainer.new()
	privacy_panel.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.99, 0.94, 0.86, 0.95), Color(0.84, 0.64, 0.42, 0.95), 10, 2, 12, 8)
	)
	var privacy_lbl := Label.new()
	privacy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy_lbl.add_theme_font_size_override("font_size", 13)
	privacy_lbl.add_theme_color_override("font_color", Color(0.46, 0.28, 0.14))
	privacy_lbl.text = "Hinweis: Bitte keinen echten Namen verwenden. Kein Konto und keine E-Mail nötig."
	privacy_panel.add_child(privacy_lbl)
	vbox.add_child(privacy_panel)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "z. B. Sonnenblume_42 (3–20 Zeichen)"
	_name_input.max_length = 20
	_name_input.custom_minimum_size = Vector2(0, 38)
	_name_input.text_changed.connect(_on_text_changed)
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_confirm_pressed())
	vbox.add_child(_name_input)

	var rules_lbl := Label.new()
	rules_lbl.add_theme_font_size_override("font_size", 12)
	rules_lbl.add_theme_color_override("font_color", Color(0.36, 0.44, 0.36))
	rules_lbl.text = "Erlaubt: 3–20 Zeichen (Buchstaben, Zahlen, Leerzeichen, - und _)."
	vbox.add_child(rules_lbl)

	_lbl_error = Label.new()
	_lbl_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_error.add_theme_font_size_override("font_size", 13)
	_lbl_error.add_theme_color_override("font_color", Color(0.76, 0.22, 0.20))
	_lbl_error.visible = false
	vbox.add_child(_lbl_error)

	_lbl_loading = Label.new()
	_lbl_loading.add_theme_font_size_override("font_size", 13)
	_lbl_loading.add_theme_color_override("font_color", Color(0.24, 0.48, 0.30))
	_lbl_loading.text = "Verbinde mit dem Gärtner-Treff …"
	_lbl_loading.visible = false
	vbox.add_child(_lbl_loading)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	_btn_cancel = Button.new()
	_btn_cancel.text = "Abbrechen"
	_btn_cancel.custom_minimum_size = Vector2(116, 36)
	_btn_cancel.pressed.connect(func() -> void:
		if _busy:
			return
		AudioManager.play_sfx("menu_close")
		visible = false
		cancelled.emit()
	)
	btn_row.add_child(_btn_cancel)

	_btn_confirm = Button.new()
	_btn_confirm.text = "Los geht's!"
	_btn_confirm.custom_minimum_size = Vector2(138, 36)
	_btn_confirm.add_theme_font_override("font", GameData.display_font)
	_btn_confirm.add_theme_font_size_override("font_size", 16)
	_btn_confirm.add_theme_stylebox_override(
		"normal",
		GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 14, 6)
	)
	_btn_confirm.add_theme_color_override("font_color", Color(1, 1, 1))
	_btn_confirm.pressed.connect(_on_confirm_pressed)
	btn_row.add_child(_btn_confirm)


func open_dialog() -> void:
	_busy = false
	_lbl_error.visible = false
	_lbl_loading.visible = false
	_btn_confirm.disabled = false
	_btn_cancel.disabled = false
	_name_input.editable = true
	_name_input.text = OnlineService.gardener_name
	visible = true
	_name_input.grab_focus()
	AudioManager.play_sfx("menu_open")


func _on_text_changed(new_text: String) -> void:
	if new_text.strip_edges().is_empty():
		_lbl_error.visible = false
		return
	var chk: Dictionary = OnlineService.validate_gardener_name(new_text)
	if bool(chk.get("ok", false)):
		_lbl_error.visible = false
	else:
		_lbl_error.text = str(chk.get("reason", ""))
		_lbl_error.visible = true


func _on_confirm_pressed() -> void:
	if _busy:
		return
	var chk: Dictionary = OnlineService.validate_gardener_name(_name_input.text)
	if not bool(chk.get("ok", false)):
		AudioManager.play_sfx("error")
		_lbl_error.text = str(chk.get("reason", ""))
		_lbl_error.visible = true
		return

	_busy = true
	_lbl_error.visible = false
	_lbl_loading.visible = true
	_btn_confirm.disabled = true
	_btn_cancel.disabled = true
	_name_input.editable = false

	var res: Dictionary = await OnlineService.register_player(str(chk["name"]))
	if not is_inside_tree():
		return

	_busy = false
	_lbl_loading.visible = false
	_btn_confirm.disabled = false
	_btn_cancel.disabled = false
	_name_input.editable = true

	if bool(res.get("ok", false)):
		AudioManager.play_sfx("quest")
		visible = false
		identity_ready.emit(OnlineService.gardener_name)
	else:
		AudioManager.play_sfx("error")
		_lbl_error.text = str(res.get("message", OnlineService.OFFLINE_HINT))
		_lbl_error.visible = true
