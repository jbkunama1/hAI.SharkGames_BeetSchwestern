class_name AudioSettingsUI
extends CenterContainer
## Glassmorphism Audio Settings modal with 6 volume sliders, M-key mute, and classroom Ruhemodus.

var _panel: PanelContainer
var _sliders: Dictionary = {}
var _val_labels: Dictionary = {}
var _btn_mute: Button
var _btn_quiet: Button
var _gfx_btns: Dictionary = {}
var _server_input: LineEdit
var _lbl_online_status: Label
var _btn_server_check: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	AudioManager.settings_changed.connect(_sync_from_manager)
	OnlineService.online_status_changed.connect(func(_ok: bool) -> void: _sync_online_status())


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(540, 560)
	_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.97), Color(0.64, 0.78, 0.60, 1.0), 20, 3, 20, 16))
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	var title := Label.new()
	title.text = "Audio-Einstellungen"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 24)
	hdr.add_child(title)

	var btn_close := Button.new()
	btn_close.text = "Schließen"
	btn_close.focus_mode = Control.FOCUS_NONE
	btn_close.custom_minimum_size = Vector2(100, 32)
	btn_close.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu_close")
		visible = false
	)
	hdr.add_child(btn_close)
	vbox.add_child(hdr)

	var channels := [
		["master", "Gesamtlautstärke"],
		["music", "Musik (Cozy & Adaptiv)"],
		["ambient", "Umgebung (Wetter, Vögel, Besucher)"],
		["sfx", "Garten- & Tier-Effekte"],
		["ui", "Benutzeroberfläche (UI)"],
		["voice", "Stimmen (Flora & Rosa)"],
	]
	for pair in channels:
		var key: String = pair[0]
		var lbl_txt: String = pair[1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vbox.add_child(row)

		var l := Label.new()
		l.text = lbl_txt
		l.custom_minimum_size = Vector2(230, 0)
		l.add_theme_font_size_override("font_size", 14)
		row.add_child(l)

		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.value = float(AudioManager.volumes.get(key, 0.75))
		var k_copy: String = key
		sl.value_changed.connect(func(v: float) -> void:
			AudioManager.set_volume(k_copy, v)
		)
		row.add_child(sl)
		_sliders[key] = sl

		var vl := Label.new()
		vl.custom_minimum_size = Vector2(46, 0)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vl.text = "%d%%" % int(round(sl.value * 100.0))
		row.add_child(vl)
		_val_labels[key] = vl

	# Toggles row
	var t_row := HBoxContainer.new()
	t_row.add_theme_constant_override("separation", 10)
	vbox.add_child(t_row)

	_btn_mute = Button.new()
	_btn_mute.focus_mode = Control.FOCUS_NONE
	_btn_mute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_mute.custom_minimum_size = Vector2(0, 36)
	_btn_mute.pressed.connect(func() -> void:
		AudioManager.toggle_mute()
		_sync_from_manager()
	)
	t_row.add_child(_btn_mute)

	_btn_quiet = Button.new()
	_btn_quiet.focus_mode = Control.FOCUS_NONE
	_btn_quiet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_quiet.custom_minimum_size = Vector2(0, 36)
	_btn_quiet.tooltip_text = "Ideal für Unterricht/Büro: schaltet Musik & Umgebung ab und lässt nur dezente UI-Töne an."
	_btn_quiet.pressed.connect(func() -> void:
		AudioManager.set_quiet_mode(not AudioManager.quiet_mode)
		AudioManager.play_sfx("click")
		_sync_from_manager()
	)
	t_row.add_child(_btn_quiet)

	# Graphics quality row (Niedrig / Mittel / Hoch / Ultra) in exact existing UI style
	var gfx_sep := HSeparator.new()
	vbox.add_child(gfx_sep)

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 8)
	vbox.add_child(gfx_row)

	var gfx_lbl := Label.new()
	gfx_lbl.text = "Grafikqualität"
	gfx_lbl.custom_minimum_size = Vector2(150, 0)
	gfx_lbl.add_theme_font_size_override("font_size", 14)
	gfx_row.add_child(gfx_lbl)

	for tier_key in GraphicsSettings.TIERS:
		var tb := Button.new()
		tb.text = GraphicsSettings.get_tier_label(tier_key)
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 32)
		var tk_copy: String = tier_key
		tb.pressed.connect(func() -> void:
			GraphicsSettings.set_tier(tk_copy)
			AudioManager.play_sfx("click")
			_sync_from_manager()
		)
		gfx_row.add_child(tb)
		_gfx_btns[tier_key] = tb

	# Online server settings row (Server-Adresse gespeichert über SaveStore unter "online_settings")
	var online_sep := HSeparator.new()
	vbox.add_child(online_sep)

	var online_row := HBoxContainer.new()
	online_row.add_theme_constant_override("separation", 8)
	vbox.add_child(online_row)

	var srv_lbl := Label.new()
	srv_lbl.text = "Server-Adresse"
	srv_lbl.custom_minimum_size = Vector2(120, 0)
	srv_lbl.add_theme_font_size_override("font_size", 14)
	online_row.add_child(srv_lbl)

	_server_input = LineEdit.new()
	var web_default: String = OnlineService.get_web_default_api_base()
	_server_input.placeholder_text = web_default if web_default != "" else "https://beispiel.de/api"
	_server_input.text = OnlineService.custom_server_url
	_server_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_server_input.custom_minimum_size = Vector2(0, 32)
	online_row.add_child(_server_input)

	_btn_server_check = Button.new()
	_btn_server_check.text = "Prüfen"
	_btn_server_check.focus_mode = Control.FOCUS_NONE
	_btn_server_check.custom_minimum_size = Vector2(82, 32)
	_btn_server_check.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		_btn_server_check.disabled = true
		_lbl_online_status.text = "Prüfe Server-Verbindung …"
		_lbl_online_status.add_theme_color_override("font_color", Color(0.32, 0.42, 0.34))
		await OnlineService.set_server_url_and_check(_server_input.text)
		if is_instance_valid(_btn_server_check):
			_btn_server_check.disabled = false
		_sync_online_status()
	)
	online_row.add_child(_btn_server_check)

	_lbl_online_status = Label.new()
	_lbl_online_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_online_status.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_lbl_online_status)

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.34, 0.42, 0.34))
	hint.text = "Hinweis: Taste M schaltet jederzeit stumm. Audio startet automatisch nach dem ersten Klick und pausiert bei inaktivem Browser-Tab."
	vbox.add_child(hint)

	_sync_from_manager()
	_sync_online_status()


func toggle_modal() -> void:
	visible = not visible
	if visible:
		_sync_from_manager()
		_sync_online_status()
		AudioManager.play_sfx("menu_open")
	else:
		AudioManager.play_sfx("menu_close")


func _sync_online_status() -> void:
	if _server_input and not _server_input.has_focus():
		_server_input.text = OnlineService.custom_server_url
	if _lbl_online_status == null:
		return
	if OnlineService.is_online:
		var ver: String = (" (v%s)" % OnlineService.server_version) if OnlineService.server_version != "" else ""
		_lbl_online_status.text = "Online-Status: Verbunden%s" % ver
		_lbl_online_status.add_theme_color_override("font_color", Color(0.22, 0.50, 0.28))
	else:
		_lbl_online_status.text = "Online-Status: " + OnlineService.OFFLINE_HINT
		_lbl_online_status.add_theme_color_override("font_color", Color(0.56, 0.36, 0.28))


func _sync_from_manager() -> void:
	for k in _sliders.keys():
		var sl: HSlider = _sliders[k]
		var v: float = float(AudioManager.volumes.get(k, 0.75))
		if not is_equal_approx(sl.value, v):
			sl.set_value_no_signal(v)
		if _val_labels.has(k):
			(_val_labels[k] as Label).text = "%d%%" % int(round(v * 100.0))
	if _btn_mute:
		_btn_mute.text = "Stumm (M): AN" if AudioManager.is_muted else "Stumm (M): Aus"
		_btn_mute.modulate = Color(1.0, 0.80, 0.78) if AudioManager.is_muted else Color(1, 1, 1)
	if _btn_quiet:
		_btn_quiet.text = "Ruhemodus (Unterricht): AN" if AudioManager.quiet_mode else "Ruhemodus (Unterricht): Aus"
		_btn_quiet.modulate = Color(0.80, 0.94, 1.0) if AudioManager.quiet_mode else Color(1, 1, 1)
	GraphicsSettings.ensure_initialized()
	for tier_key in _gfx_btns.keys():
		var b: Button = _gfx_btns[tier_key]
		if is_instance_valid(b):
			b.modulate = Color(0.82, 0.96, 0.82) if tier_key == GraphicsSettings.current_tier else Color(1, 1, 1)
