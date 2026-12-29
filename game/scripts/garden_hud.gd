extends CanvasLayer
## Glassmorphism German HUD, Flora & Rosa dialogue/quest card, catalog dock, Photo Mode bar, and Garten-Lexikon.

signal mode_selected(mode_name: String)
signal item_selected(mode_name: String, item_id: String)
signal overlay_selected(overlay_name: String)
signal speed_selected(speed: float)
signal rotate_requested()
signal grid_snap_toggled()
signal undo_requested()
signal redo_requested()
signal photo_mode_toggled(enabled: bool)
signal photo_time_selected(hour: float)
signal photo_weather_selected(weather_name: String)
signal photo_filter_selected(filter_name: String)
signal photo_lighting_selected(preset_id: String)
signal photo_mist_toggled(enabled: bool)
signal photo_snapshot_requested()
signal dog_call_requested()
signal dog_treat_requested()
signal tutorial_skip_requested()
signal quest_selected(quest_id: String)
signal quest_cycle_requested(dir: int)
signal save_requested()
signal menu_requested()
signal economy_changed()
signal jump_to_build_requested(object_id: String)
signal visit_garden_requested(garden_data: Dictionary)
signal gift_claimed_into_inventory(item_id: String, amount: int)

var _root: Control
var _normal_hud: Control
var _photo_hud: Control
var _filter_overlay: ColorRect
var _flash_rect: ColorRect
var _lexikon_modal: PanelContainer
var _quest_modal: PanelContainer
var _quest_modal_list: VBoxContainer
var _economy_ui: EconomyUI
var _neighbors_ui: NeighborsUI
var _audio_settings_ui: AudioSettingsUI
var _online_hub_ui: OnlineHubUI
var _last_sim: GardenSimulation

# Top bar refs
var _lbl_money: Label
var _lbl_level: Label
var _xp_bar: ProgressBar
var _lbl_stars: Label
var _lbl_rep: Label
var _lbl_date: Label
var _btn_speeds: Dictionary = {}
var _btn_mute: Button
var _btn_economy: Button
var _btn_neighbors: Button
var _btn_online: Button

# Companion card refs
var _companion_card: PanelContainer
var _portrait_rect: TextureRect
var _lbl_speaker: Label
var _lbl_quest_title: Label
var _quest_nav_row: HBoxContainer
var _lbl_quest_nav: Label
var _quest_steps_box: VBoxContainer
var _lbl_quest_reward: Label
var _lbl_dialogue: Label
var _btn_toggle_tips: Button
var _btn_skip_tut: Button
var _tips_enabled: bool = true
var _last_speaker: String = ""
var _last_dialogue_full: String = ""
var _typewriter_pos: int = 0
var _typewriter_accum: float = 0.0

# Right toolbar refs
var _overlay_btns: Dictionary = {}
var _tool_btns: Dictionary = {}
var _btn_grid_snap: Button

# Photo Mode atmospheric lighting refs
var _photo_lighting_btns: Dictionary = {}
var _btn_photo_mist: Button
var _photo_mist_on: bool = false

# Bottom dock refs
var _tab_btns: Dictionary = {}
var _filter_row: HBoxContainer
var _catalog_row: HBoxContainer
var _lbl_tile_info: Label
var _build_filter: String = "Alle"
var _plant_filter: String = "Alle"

# Floating cursor preview & toast
var _cursor_preview: PanelContainer
var _cursor_label: Label
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween

# Textures
var _tex_flora: Texture2D
var _tex_rosa: Texture2D
var _tex_coin: Texture2D
var _tex_star: Texture2D
var _tex_water: Texture2D

var _current_mode: String = "inspect"
var _current_item_id: String = ""


func _ready() -> void:
	layer = 10
	_load_textures()
	_build_ui()
	AudioManager.settings_changed.connect(_sync_mute_btn)
	OnlineService.online_status_changed.connect(func(_ok: bool) -> void: _sync_online_btn())
	OnlineService.unread_gifts_changed.connect(func(_c: int) -> void: _sync_online_btn())
	_sync_online_btn()


func _process(delta: float) -> void:
	# Cozy typewriter effect + Flora/Rosa voice blips
	if _lbl_dialogue and _tips_enabled and _typewriter_pos < _last_dialogue_full.length():
		_typewriter_accum += delta * 46.0
		var step_chars := int(_typewriter_accum)
		if step_chars > 0:
			_typewriter_accum -= float(step_chars)
			var old_pos := _typewriter_pos
			_typewriter_pos = mini(_last_dialogue_full.length(), _typewriter_pos + step_chars)
			_lbl_dialogue.text = _last_dialogue_full.substr(0, _typewriter_pos)
			if int(_typewriter_pos / 4) > int(old_pos / 4):
				AudioManager.play_voice_blip(_last_speaker)


func _load_textures() -> void:
	if ResourceLoader.exists("res://assets/ui/flora_portrait.png"):
		_tex_flora = load("res://assets/ui/flora_portrait.png")
	if ResourceLoader.exists("res://assets/ui/rosa_portrait.png"):
		_tex_rosa = load("res://assets/ui/rosa_portrait.png")
	if ResourceLoader.exists("res://assets/ui/icon_coin.png"):
		_tex_coin = load("res://assets/ui/icon_coin.png")
	if ResourceLoader.exists("res://assets/ui/icon_star.png"):
		_tex_star = load("res://assets/ui/icon_star.png")
	if ResourceLoader.exists("res://assets/ui/icon_watering_can.png"):
		_tex_water = load("res://assets/ui/icon_watering_can.png")


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = GameData.cozy_theme
	add_child(_root)

	# Full-screen Photo Filter tint overlay (passive)
	_filter_overlay = ColorRect.new()
	_filter_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_filter_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_overlay.color = Color(1, 1, 1, 0)
	_root.add_child(_filter_overlay)

	# Normal HUD Container
	_normal_hud = Control.new()
	_normal_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_normal_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_normal_hud)

	_build_top_bar()
	_build_companion_card()
	_build_right_toolbar()
	_build_bottom_dock()
	_build_cursor_preview()
	_build_toast()
	_build_photo_hud()
	_build_lexikon_modal()
	_build_quest_modal()

	_economy_ui = EconomyUI.new()
	_economy_ui.economy_changed.connect(func() -> void: economy_changed.emit())
	_economy_ui.jump_to_build_requested.connect(func(oid: String) -> void: jump_to_build_requested.emit(oid))
	_economy_ui.toast_requested.connect(func(msg: String) -> void: show_toast(msg))
	_normal_hud.add_child(_economy_ui)

	_neighbors_ui = NeighborsUI.new()
	_neighbors_ui.neighbors_changed.connect(func() -> void: economy_changed.emit())
	_neighbors_ui.jump_to_build_requested.connect(func(oid: String) -> void: jump_to_build_requested.emit(oid))
	_neighbors_ui.toast_requested.connect(func(msg: String) -> void: show_toast(msg))
	_normal_hud.add_child(_neighbors_ui)

	_audio_settings_ui = AudioSettingsUI.new()
	_normal_hud.add_child(_audio_settings_ui)

	var online_scene: PackedScene = load("res://scenes/online/online_hub.tscn")
	if online_scene != null:
		_online_hub_ui = online_scene.instantiate() as OnlineHubUI
	else:
		_online_hub_ui = OnlineHubUI.new()
	_online_hub_ui.visit_garden_requested.connect(func(gdata: Dictionary) -> void: visit_garden_requested.emit(gdata))
	_online_hub_ui.gift_claimed_into_inventory.connect(func(iid: String, amt: int) -> void: gift_claimed_into_inventory.emit(iid, amt))
	_online_hub_ui.toast_requested.connect(func(msg: String) -> void: show_toast(msg))
	_online_hub_ui.modal_visibility_changed.connect(func(is_open: bool) -> void:
		if is_open:
			PillowfortGamepad.clear_controls()
	)
	_normal_hud.add_child(_online_hub_ui)

	# White camera flash overlay
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1, 1, 1, 0)
	_root.add_child(_flash_rect)


func _make_btn(text: String, min_size: Vector2 = Vector2(0, 34), tooltip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	if tooltip != "":
		b.tooltip_text = tooltip
	b.mouse_entered.connect(func() -> void: AudioManager.play_sfx("hover"))
	b.pressed.connect(func() -> void: AudioManager.play_sfx("click"))
	return b


func _make_icon_rect(tex: Texture2D, sz: int = 24) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _build_top_bar() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	_normal_hud.add_child(margin)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.88), Color(0.75, 0.84, 0.72, 0.92), 16, 2, 14, 8))
	margin.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	# Budget
	var money_box := HBoxContainer.new()
	money_box.add_theme_constant_override("separation", 6)
	if _tex_coin:
		money_box.add_child(_make_icon_rect(_tex_coin, 24))
	_lbl_money = Label.new()
	_lbl_money.text = "450 €"
	_lbl_money.add_theme_font_override("font", GameData.display_font)
	_lbl_money.add_theme_font_size_override("font_size", 20)
	money_box.add_child(_lbl_money)
	row.add_child(money_box)

	# Level & XP
	var lvl_box := HBoxContainer.new()
	lvl_box.add_theme_constant_override("separation", 6)
	_lbl_level = Label.new()
	_lbl_level.text = "Lvl 1"
	_lbl_level.add_theme_font_override("font", GameData.display_font)
	_lbl_level.add_theme_font_size_override("font_size", 18)
	lvl_box.add_child(_lbl_level)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(76, 16)
	_xp_bar.show_percentage = false
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lvl_box.add_child(_xp_bar)
	row.add_child(lvl_box)

	# Garden Rating
	var star_box := HBoxContainer.new()
	star_box.add_theme_constant_override("separation", 5)
	if _tex_star:
		star_box.add_child(_make_icon_rect(_tex_star, 24))
	_lbl_stars = Label.new()
	_lbl_stars.text = "0.5 / 5.0"
	_lbl_stars.add_theme_font_override("font", GameData.display_font)
	_lbl_stars.add_theme_font_size_override("font_size", 18)
	star_box.add_child(_lbl_stars)
	row.add_child(star_box)

	# Reputation
	_lbl_rep = Label.new()
	_lbl_rep.text = "Ruf 20"
	_lbl_rep.tooltip_text = "Garten-Ruf (0–100): steigert Besucherzahl & Verkaufspreise"
	_lbl_rep.add_theme_font_override("font", GameData.display_font)
	_lbl_rep.add_theme_font_size_override("font_size", 16)
	_lbl_rep.add_theme_color_override("font_color", Color(0.55, 0.36, 0.14))
	row.add_child(_lbl_rep)

	# Spacer
	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sp1)

	# Date / Season / Weather
	_lbl_date = Label.new()
	_lbl_date.text = "Mo • Frühling • März Tag 1 • 09:30 • Sonne"
	_lbl_date.add_theme_font_size_override("font_size", 14)
	row.add_child(_lbl_date)

	# Speed buttons
	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 4)
	for pair in [["||", 0.0, "Pause (Leertaste)"], ["1x", 1.0, "Normale Zeit"], ["2x", 2.0, "Schneller"], ["4x", 4.0, "Sehr schnell"]]:
		var lbl_s: String = pair[0]
		var spd_val: float = pair[1]
		var tip_s: String = pair[2]
		var b := _make_btn(lbl_s, Vector2(36, 32), tip_s)
		b.pressed.connect(func() -> void: speed_selected.emit(spd_val))
		spd_box.add_child(b)
		_btn_speeds[spd_val] = b
	row.add_child(spd_box)

	# Audio Settings, Mute, Save, Menu
	_btn_mute = _make_btn("Audio", Vector2(64, 32), "Audio-Einstellungen & Ruhemodus öffnen (Taste M = Stumm)")
	_btn_mute.pressed.connect(func() -> void:
		_close_other_modals("audio")
		_audio_settings_ui.toggle_modal()
	)
	row.add_child(_btn_mute)

	var btn_save := _make_btn("Speichern", Vector2(88, 32), "Garten jetzt speichern")
	btn_save.pressed.connect(func() -> void: save_requested.emit())
	row.add_child(btn_save)

	var btn_menu := _make_btn("Menü", Vector2(64, 32), "Zurück zum Startbildschirm")
	btn_menu.pressed.connect(func() -> void: menu_requested.emit())
	row.add_child(btn_menu)


func _build_companion_card() -> void:
	var margin := MarginContainer.new()
	margin.anchor_left = 0.0
	margin.anchor_top = 0.0
	margin.anchor_right = 0.0
	margin.anchor_bottom = 0.0
	margin.offset_left = 16
	margin.offset_top = 74
	margin.offset_right = 392
	margin.offset_bottom = 420
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_normal_hud.add_child(margin)

	_companion_card = PanelContainer.new()
	_companion_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_companion_card.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.89), Color(0.86, 0.68, 0.60, 0.92), 16, 2, 12, 10))
	margin.add_child(_companion_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_companion_card.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vbox.add_child(top_row)

	_portrait_rect = _make_icon_rect(_tex_flora, 60)
	top_row.add_child(_portrait_rect)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	top_row.add_child(title_col)

	_lbl_speaker = Label.new()
	_lbl_speaker.text = "Flora • Pflanzen-Expertin"
	_lbl_speaker.add_theme_font_override("font", GameData.display_font)
	_lbl_speaker.add_theme_font_size_override("font_size", 16)
	_lbl_speaker.add_theme_color_override("font_color", Color(0.24, 0.46, 0.28))
	title_col.add_child(_lbl_speaker)

	_lbl_quest_title = Label.new()
	_lbl_quest_title.text = "Phase 1: Dein erstes Traumbeet"
	_lbl_quest_title.add_theme_font_override("font", GameData.display_font)
	_lbl_quest_title.add_theme_font_size_override("font_size", 14)
	_lbl_quest_title.add_theme_color_override("font_color", Color(0.42, 0.30, 0.24))
	_lbl_quest_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_col.add_child(_lbl_quest_title)

	# Quest Switcher Row (shown when multiple quests are active)
	_quest_nav_row = HBoxContainer.new()
	_quest_nav_row.add_theme_constant_override("separation", 6)
	_quest_nav_row.visible = false
	vbox.add_child(_quest_nav_row)

	var btn_prev := _make_btn("◀", Vector2(28, 24), "Vorheriger Auftrag")
	btn_prev.add_theme_font_size_override("font_size", 11)
	btn_prev.pressed.connect(func() -> void: quest_cycle_requested.emit(-1))
	_quest_nav_row.add_child(btn_prev)

	_lbl_quest_nav = Label.new()
	_lbl_quest_nav.text = "Auftrag 1 von 3 aktiv"
	_lbl_quest_nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_quest_nav.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_quest_nav.add_theme_font_size_override("font_size", 12)
	_lbl_quest_nav.add_theme_color_override("font_color", Color(0.36, 0.46, 0.34))
	_quest_nav_row.add_child(_lbl_quest_nav)

	var btn_next := _make_btn("▶", Vector2(28, 24), "Nächster Auftrag")
	btn_next.add_theme_font_size_override("font_size", 11)
	btn_next.pressed.connect(func() -> void: quest_cycle_requested.emit(1))
	_quest_nav_row.add_child(btn_next)

	# Sub-goals checklist
	_quest_steps_box = VBoxContainer.new()
	_quest_steps_box.add_theme_constant_override("separation", 2)
	vbox.add_child(_quest_steps_box)

	# Reward preview line
	_lbl_quest_reward = Label.new()
	_lbl_quest_reward.text = ""
	_lbl_quest_reward.add_theme_font_size_override("font_size", 12)
	_lbl_quest_reward.add_theme_color_override("font_color", Color(0.62, 0.40, 0.14))
	_lbl_quest_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_lbl_quest_reward)

	_lbl_dialogue = Label.new()
	_lbl_dialogue.custom_minimum_size = Vector2(320, 0)
	_lbl_dialogue.text = "Willkommen im Garten!"
	_lbl_dialogue.add_theme_font_size_override("font_size", 13)
	_lbl_dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_lbl_dialogue)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	var btn_qlog := _make_btn("Auftragsbuch", Vector2(106, 28), "Alle Aufträge von Flora & Rosa anzeigen")
	btn_qlog.add_theme_font_size_override("font_size", 12)
	btn_qlog.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.90, 0.95, 0.86, 0.94), Color(0.48, 0.70, 0.50, 0.95), 10, 2, 8, 4))
	btn_qlog.pressed.connect(func() -> void: _toggle_quest_modal())
	btn_row.add_child(btn_qlog)

	_btn_toggle_tips = _make_btn("Tipps aus", Vector2(82, 28), "Sprechblasen von Flora & Rosa ein-/ausblenden")
	_btn_toggle_tips.add_theme_font_size_override("font_size", 12)
	_btn_toggle_tips.pressed.connect(func() -> void:
		_tips_enabled = not _tips_enabled
		_lbl_dialogue.visible = _tips_enabled
		_btn_toggle_tips.text = "Tipps aus" if _tips_enabled else "Tipps an"
	)
	btn_row.add_child(_btn_toggle_tips)

	_btn_skip_tut = _make_btn("Überspringen", Vector2(96, 28), "Aufträge ausblenden und frei gestalten")
	_btn_skip_tut.add_theme_font_size_override("font_size", 12)
	_btn_skip_tut.pressed.connect(func() -> void: tutorial_skip_requested.emit())
	btn_row.add_child(_btn_skip_tut)


func _build_right_toolbar() -> void:
	var holder := VBoxContainer.new()
	holder.anchor_left = 1.0
	holder.anchor_right = 1.0
	holder.anchor_top = 0.0
	holder.anchor_bottom = 0.0
	holder.offset_left = -156
	holder.offset_right = -16
	holder.offset_top = 72
	holder.offset_bottom = 480
	holder.add_theme_constant_override("separation", 6)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_normal_hud.add_child(holder)

	# Tools Card
	var tool_panel := PanelContainer.new()
	tool_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.86), Color(0.75, 0.84, 0.72, 0.92), 14, 2, 8, 6))
	holder.add_child(tool_panel)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tool_panel.add_child(tv)

	var t_hdr := Label.new()
	t_hdr.text = "Werkzeuge"
	t_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_hdr.add_theme_font_override("font", GameData.display_font)
	t_hdr.add_theme_font_size_override("font_size", 14)
	tv.add_child(t_hdr)

	var btn_water := _make_btn("Gießkanne (G)", Vector2(120, 26), "Pflanzen & Boden gießen")
	btn_water.add_theme_font_size_override("font_size", 12)
	btn_water.pressed.connect(func() -> void: mode_selected.emit("water"))
	tv.add_child(btn_water)
	_tool_btns["water"] = btn_water

	var fm_row := HBoxContainer.new()
	fm_row.add_theme_constant_override("separation", 4)
	var btn_fert := _make_btn("Düngen", Vector2(58, 25), "Boden düngen (Bio-Kompost 0 € oder Kunstdünger 8 €)")
	btn_fert.add_theme_font_size_override("font_size", 11)
	btn_fert.pressed.connect(func() -> void: mode_selected.emit("fertilize"))
	fm_row.add_child(btn_fert)
	_tool_btns["fertilize"] = btn_fert

	var btn_maint := _make_btn("Warten", Vector2(58, 25), "Verwitterte Objekte pflegen (10 €)")
	btn_maint.add_theme_font_size_override("font_size", 11)
	btn_maint.pressed.connect(func() -> void: mode_selected.emit("maintain"))
	fm_row.add_child(btn_maint)
	_tool_btns["maintain"] = btn_maint
	tv.add_child(fm_row)

	var btn_harv := _make_btn("Ernten/Jäten", Vector2(120, 26), "Reife Pflanzen ernten, Stationen öffnen oder Unkraut entfernen")
	btn_harv.add_theme_font_size_override("font_size", 12)
	btn_harv.pressed.connect(func() -> void: mode_selected.emit("inspect"))
	tv.add_child(btn_harv)
	_tool_btns["inspect"] = btn_harv

	var btn_dem := _make_btn("Entfernen", Vector2(120, 26), "Objekte oder Pflanzen wieder abbauen (70% Erstattung)")
	btn_dem.add_theme_font_size_override("font_size", 12)
	btn_dem.pressed.connect(func() -> void: mode_selected.emit("demolish"))
	tv.add_child(btn_dem)
	_tool_btns["demolish"] = btn_dem

	var btn_rot := _make_btn("Drehen (R)", Vector2(120, 25), "Objekt in 15°-Schritten drehen")
	btn_rot.add_theme_font_size_override("font_size", 12)
	btn_rot.pressed.connect(func() -> void: rotate_requested.emit())
	tv.add_child(btn_rot)

	_btn_grid_snap = _make_btn("Raster: An", Vector2(120, 25), "Zwischen Raster- und freier Platzierung wechseln")
	_btn_grid_snap.add_theme_font_size_override("font_size", 12)
	_btn_grid_snap.pressed.connect(func() -> void: grid_snap_toggled.emit())
	tv.add_child(_btn_grid_snap)

	var ur_row := HBoxContainer.new()
	ur_row.add_theme_constant_override("separation", 4)
	var btn_undo := _make_btn("Zurück", Vector2(58, 25), "Rückgängig (Strg+Z)")
	btn_undo.add_theme_font_size_override("font_size", 12)
	btn_undo.pressed.connect(func() -> void: undo_requested.emit())
	var btn_redo := _make_btn("Vor", Vector2(58, 25), "Wiederholen (Strg+Y)")
	btn_redo.add_theme_font_size_override("font_size", 12)
	btn_redo.pressed.connect(func() -> void: redo_requested.emit())
	ur_row.add_child(btn_undo)
	ur_row.add_child(btn_redo)
	tv.add_child(ur_row)

	var btn_photo := _make_btn("Fotomodus (F)", Vector2(120, 28), "Freie Kamera, Filter & Schnappschuss")
	btn_photo.add_theme_font_size_override("font_size", 12)
	btn_photo.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.92, 0.72, 0.65, 0.92), Color(0.76, 0.48, 0.40, 1.0), 12, 2, 8, 4))
	btn_photo.pressed.connect(func() -> void: photo_mode_toggled.emit(true))
	tv.add_child(btn_photo)

	# Overlays Card
	var ov_panel := PanelContainer.new()
	ov_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.86), Color(0.75, 0.84, 0.72, 0.92), 14, 2, 8, 6))
	holder.add_child(ov_panel)

	var ov_v := VBoxContainer.new()
	ov_v.add_theme_constant_override("separation", 4)
	ov_panel.add_child(ov_v)

	var ov_hdr := Label.new()
	ov_hdr.text = "Ansichten"
	ov_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ov_hdr.add_theme_font_override("font", GameData.display_font)
	ov_hdr.add_theme_font_size_override("font_size", 13)
	ov_v.add_child(ov_hdr)

	var ov_grid := GridContainer.new()
	ov_grid.columns = 2
	ov_grid.add_theme_constant_override("h_separation", 4)
	ov_grid.add_theme_constant_override("v_separation", 4)
	ov_v.add_child(ov_grid)

	for pair in [["Normal", "none"], ["Wasser", "water"], ["Sonne", "sun"], ["Nährst.", "nutrients"]]:
		var lbl_o: String = pair[0]
		var key_o: String = pair[1]
		var bo := _make_btn(lbl_o, Vector2(58, 24), "Boden-Overlay: " + lbl_o)
		bo.add_theme_font_size_override("font_size", 12)
		bo.pressed.connect(func() -> void: overlay_selected.emit(key_o))
		ov_grid.add_child(bo)
		_overlay_btns[key_o] = bo

	# Bello Companion Card (docked cleanly beside the right toolbar, clear of bottom info bar)
	var dog_panel := PanelContainer.new()
	dog_panel.anchor_left = 1.0
	dog_panel.anchor_right = 1.0
	dog_panel.anchor_top = 0.0
	dog_panel.anchor_bottom = 0.0
	dog_panel.offset_left = -318
	dog_panel.offset_right = -166
	dog_panel.offset_top = 72
	dog_panel.offset_bottom = 136
	dog_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.96, 0.92, 0.88), Color(0.86, 0.68, 0.56, 0.94), 14, 2, 8, 6))
	_normal_hud.add_child(dog_panel)

	var dog_v := VBoxContainer.new()
	dog_v.add_theme_constant_override("separation", 4)
	dog_panel.add_child(dog_v)

	var dog_hdr := Label.new()
	dog_hdr.text = "Gartenhund Bello"
	dog_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dog_hdr.add_theme_font_override("font", GameData.display_font)
	dog_hdr.add_theme_font_size_override("font_size", 13)
	dog_hdr.add_theme_color_override("font_color", Color(0.56, 0.34, 0.22))
	dog_v.add_child(dog_hdr)

	var dog_row := HBoxContainer.new()
	dog_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dog_row.add_theme_constant_override("separation", 4)
	var btn_call_dog := _make_btn("Rufen (H)", Vector2(68, 26), "Bello zu deinem aktuellen Kamerablick rufen (Taste H)")
	btn_call_dog.add_theme_font_size_override("font_size", 11)
	btn_call_dog.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.96, 0.90, 0.82, 0.95), Color(0.80, 0.58, 0.42, 0.95), 10, 2, 6, 3))
	btn_call_dog.pressed.connect(func() -> void: dog_call_requested.emit())
	dog_row.add_child(btn_call_dog)

	var btn_treat := _make_btn("Leckerli", Vector2(58, 26), "Bello ein kleines Leckerli geben – er freut sich riesig!")
	btn_treat.add_theme_font_size_override("font_size", 11)
	btn_treat.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.98, 0.88, 0.88, 0.95), Color(0.84, 0.52, 0.54, 0.95), 10, 2, 6, 3))
	btn_treat.pressed.connect(func() -> void: dog_treat_requested.emit())
	dog_row.add_child(btn_treat)
	dog_v.add_child(dog_row)


func _build_bottom_dock() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	_normal_hud.add_child(margin)

	var dock_v := VBoxContainer.new()
	dock_v.add_theme_constant_override("separation", 6)
	dock_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(dock_v)

	# Mode tabs + tile info bar
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	tab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_v.add_child(tab_row)

	for pair in [["Entdecken", "inspect"], ["Bauen (B)", "build"], ["Pflanzen (P)", "plant"]]:
		var t_lbl: String = pair[0]
		var t_key: String = pair[1]
		var bt := _make_btn(t_lbl, Vector2(114, 36))
		bt.add_theme_font_override("font", GameData.display_font)
		bt.add_theme_font_size_override("font_size", 15)
		bt.pressed.connect(func() -> void: mode_selected.emit(t_key))
		tab_row.add_child(bt)
		_tab_btns[t_key] = bt

	_btn_economy = _make_btn("Wirtschaft (W)", Vector2(130, 36), "Wochenmarkt, Lager, Verarbeitung, Besuche, Finanzen & Gartenschau")
	_btn_economy.add_theme_font_override("font", GameData.display_font)
	_btn_economy.add_theme_font_size_override("font_size", 14)
	_btn_economy.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.95, 0.89, 0.72, 0.95), Color(0.76, 0.58, 0.28, 1.0), 12, 2, 10, 6))
	_btn_economy.pressed.connect(func() -> void: toggle_economy_modal())
	tab_row.add_child(_btn_economy)

	_btn_neighbors = _make_btn("Dorf & Café (N)", Vector2(132, 36), "Nachbarschaft (5 NPCs), Dorf-Pinnwand, Gartencafé & Jahreszeiten-Events")
	_btn_neighbors.add_theme_font_override("font", GameData.display_font)
	_btn_neighbors.add_theme_font_size_override("font_size", 14)
	_btn_neighbors.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.96, 0.86, 0.82, 0.95), Color(0.78, 0.48, 0.42, 1.0), 12, 2, 10, 6))
	_btn_neighbors.pressed.connect(func() -> void: toggle_neighbors_modal())
	tab_row.add_child(_btn_neighbors)

	_btn_online = _make_btn("Online (O)", Vector2(106, 36), OnlineService.OFFLINE_HINT)
	_btn_online.add_theme_font_override("font", GameData.display_font)
	_btn_online.add_theme_font_size_override("font_size", 14)
	_btn_online.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.86, 0.94, 0.95, 0.95), Color(0.44, 0.68, 0.72, 1.0), 12, 2, 10, 6))
	_btn_online.pressed.connect(func() -> void: toggle_online_modal())
	tab_row.add_child(_btn_online)

	var btn_lex := _make_btn("Lexikon", Vector2(88, 36), "Wissen zu allen Pflanzen & Objekten")
	btn_lex.add_theme_font_override("font", GameData.display_font)
	btn_lex.add_theme_font_size_override("font_size", 15)
	btn_lex.pressed.connect(func() -> void:
		_close_other_modals("lexikon")
		_lexikon_modal.visible = not _lexikon_modal.visible
		AudioManager.play_sfx("menu_open" if _lexikon_modal.visible else "menu_close")
	)
	tab_row.add_child(btn_lex)

	var btn_quests := _make_btn("Aufträge", Vector2(96, 36), "Auftragsbuch von Flora & Rosa öffnen")
	btn_quests.add_theme_font_override("font", GameData.display_font)
	btn_quests.add_theme_font_size_override("font_size", 15)
	btn_quests.pressed.connect(func() -> void: _toggle_quest_modal())
	tab_row.add_child(btn_quests)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_row.add_child(spacer)

	var info_panel := PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.84), Color(0.75, 0.84, 0.72, 0.85), 12, 1, 12, 6))
	_lbl_tile_info = Label.new()
	_lbl_tile_info.text = "Fahre über ein Gartenfeld für Details"
	_lbl_tile_info.add_theme_font_size_override("font_size", 13)
	info_panel.add_child(_lbl_tile_info)
	tab_row.add_child(info_panel)

	# Category filter chips row (shown in build/plant modes)
	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", 6)
	_filter_row.visible = false
	dock_v.add_child(_filter_row)

	# Scrollable catalog panel
	var cat_panel := PanelContainer.new()
	cat_panel.custom_minimum_size = Vector2(0, 86)
	cat_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.88), Color(0.75, 0.84, 0.72, 0.92), 16, 2, 10, 8))
	dock_v.add_child(cat_panel)

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	cat_panel.add_child(scroll)

	_catalog_row = HBoxContainer.new()
	_catalog_row.add_theme_constant_override("separation", 8)
	scroll.add_child(_catalog_row)


func _build_cursor_preview() -> void:
	_cursor_preview = PanelContainer.new()
	_cursor_preview.visible = false
	_cursor_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor_preview.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.94), Color(0.45, 0.70, 0.48, 0.95), 10, 2, 10, 6))
	_cursor_label = Label.new()
	_cursor_label.add_theme_font_size_override("font_size", 13)
	_cursor_preview.add_child(_cursor_label)
	_normal_hud.add_child(_cursor_preview)


func _build_toast() -> void:
	var holder := CenterContainer.new()
	holder.anchor_left = 0.0
	holder.anchor_right = 1.0
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_top = -196
	holder.offset_bottom = -148
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.28, 0.48, 0.32, 0.94), Color(0.86, 0.94, 0.82, 0.95), 14, 2, 18, 8))
	_toast_label = Label.new()
	_toast_label.add_theme_font_override("font", GameData.display_font)
	_toast_label.add_theme_font_size_override("font_size", 17)
	_toast_label.add_theme_color_override("font_color", Color(0.99, 0.98, 0.95))
	_toast_panel.add_child(_toast_label)
	holder.add_child(_toast_panel)


func _build_photo_hud() -> void:
	_photo_hud = Control.new()
	_photo_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_photo_hud.visible = false
	_photo_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_photo_hud)

	# Top subtle badge
	var top_m := MarginContainer.new()
	top_m.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_m.add_theme_constant_override("margin_top", 16)
	_photo_hud.add_child(top_m)

	var top_c := CenterContainer.new()
	top_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_m.add_child(top_c)

	var top_p := PanelContainer.new()
	top_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_p.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.18, 0.22, 0.19, 0.72), Color(0.95, 0.90, 0.80, 0.6), 14, 1, 16, 6))
	var top_l := Label.new()
	top_l.text = "Fotomodus • Rechtsklick-Ziehen = Kamera schwenken • WASD = Bewegen • Mausrad = Zoom"
	top_l.add_theme_color_override("font_color", Color(0.99, 0.97, 0.93))
	top_p.add_child(top_l)
	top_c.add_child(top_p)

	# Bottom Photo Control Bar
	var bot_m := MarginContainer.new()
	bot_m.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_m.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_m.add_theme_constant_override("margin_left", 20)
	bot_m.add_theme_constant_override("margin_right", 20)
	bot_m.add_theme_constant_override("margin_bottom", 18)
	_photo_hud.add_child(bot_m)

	var bar_p := PanelContainer.new()
	bar_p.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.90), Color(0.86, 0.68, 0.60, 0.95), 18, 2, 16, 12))
	bot_m.add_child(bar_p)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	bar_p.add_child(vbox)

	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 8)
	vbox.add_child(row1)

	var l_time := Label.new()
	l_time.text = "Tageszeit:"
	row1.add_child(l_time)
	for pair in [["Morgen", 8.0], ["Mittag", 13.0], ["Abend", 18.8], ["Nacht", 22.0]]:
		var bt := _make_btn(pair[0], Vector2(78, 32))
		var h_val: float = pair[1]
		bt.pressed.connect(func() -> void: photo_time_selected.emit(h_val))
		row1.add_child(bt)

	var l_w := Label.new()
	l_w.text = "  Wetter:"
	row1.add_child(l_w)
	for wn in ["Sonne", "Regen", "Hitzewelle"]:
		var bw := _make_btn(wn, Vector2(82, 32))
		var w_str: String = wn
		bw.pressed.connect(func() -> void: photo_weather_selected.emit(w_str))
		row1.add_child(bw)

	var row_atmo := HBoxContainer.new()
	row_atmo.alignment = BoxContainer.ALIGNMENT_CENTER
	row_atmo.add_theme_constant_override("separation", 6)
	vbox.add_child(row_atmo)

	var l_atmo := Label.new()
	l_atmo.text = "Lichtstimmung:"
	row_atmo.add_child(l_atmo)
	var presets := [
		["Standard", "standard", "Normales Gartenlicht"],
		["Goldene Abendsonne", "goldene_abendsonne", "Warmes tiefstehendes Abendlicht & sanfter Goldschimmer"],
		["Morgentau", "morgentau", "Zartes Pastell-Morgenlicht mit frischem Tau-Dunst"],
		["Sternenklar", "sternenklar", "Mondschein, leuchtende Gartenlaternen & Glühwürmchen"],
		["Pastelltraum", "pastelltraum", "Sanftes rosig-warmes Märchenlicht"],
	]
	for p_info in presets:
		var p_lbl: String = p_info[0]
		var p_id: String = p_info[1]
		var p_tip: String = p_info[2]
		var bp := _make_btn(p_lbl, Vector2(0, 30), p_tip)
		bp.add_theme_font_size_override("font_size", 12)
		bp.pressed.connect(func() -> void: photo_lighting_selected.emit(p_id))
		row_atmo.add_child(bp)
		_photo_lighting_btns[p_id] = bp

	_btn_photo_mist = _make_btn("Leichter Nebel: Aus", Vector2(142, 30), "Sanften Morgen- oder Abendnebel im Garten ein-/ausschalten")
	_btn_photo_mist.add_theme_font_size_override("font_size", 12)
	_btn_photo_mist.pressed.connect(func() -> void:
		_photo_mist_on = not _photo_mist_on
		_sync_photo_mist_btn()
		photo_mist_toggled.emit(_photo_mist_on)
	)
	row_atmo.add_child(_btn_photo_mist)
	set_active_photo_lighting("standard")

	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 8)
	vbox.add_child(row2)

	var l_f := Label.new()
	l_f.text = "Filter:"
	row2.add_child(l_f)
	for fn in ["Normal", "Pastell", "Goldstunde", "Frühling", "Vintage"]:
		var bf := _make_btn(fn, Vector2(88, 32))
		var f_str: String = fn
		bf.pressed.connect(func() -> void:
			apply_photo_filter(f_str)
			photo_filter_selected.emit(f_str)
		)
		row2.add_child(bf)

	var btn_snap := _make_btn("Schnappschuss!", Vector2(158, 38))
	btn_snap.add_theme_font_override("font", GameData.display_font)
	btn_snap.add_theme_font_size_override("font_size", 17)
	btn_snap.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 14, 6))
	btn_snap.add_theme_color_override("font_color", Color(1, 1, 1))
	btn_snap.pressed.connect(func() -> void:
		play_shutter_flash()
		photo_snapshot_requested.emit()
	)
	row2.add_child(btn_snap)

	var btn_exit := _make_btn("Zurück (F)", Vector2(104, 38))
	btn_exit.pressed.connect(func() -> void: photo_mode_toggled.emit(false))
	row2.add_child(btn_exit)


func _build_lexikon_modal() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_normal_hud.add_child(center)

	_lexikon_modal = PanelContainer.new()
	_lexikon_modal.visible = false
	_lexikon_modal.custom_minimum_size = Vector2(680, 440)
	_lexikon_modal.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.96), Color(0.65, 0.78, 0.62, 1.0), 20, 3, 20, 16))
	center.add_child(_lexikon_modal)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_lexikon_modal.add_child(vbox)

	var hdr_row := HBoxContainer.new()
	var title := Label.new()
	title.text = "Garten-Lexikon von Flora & Rosa"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 24)
	hdr_row.add_child(title)
	var btn_close := _make_btn("Schließen", Vector2(100, 34))
	btn_close.pressed.connect(func() -> void: _lexikon_modal.visible = false)
	hdr_row.add_child(btn_close)
	vbox.add_child(hdr_row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	for p in GameData.plants:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.95, 0.98, 0.93, 0.9), Color(0.75, 0.85, 0.72, 0.85), 10, 1, 12, 8))
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s (%s) • Kauf: %d € | Ernte: %d €\n%s\n%s" % [
			str(p.get("name", "")),
			str(p.get("category", "")),
			int(p.get("price", 0)),
			int(p.get("sell_value", 0)),
			str(p.get("description", "")),
			str(p.get("flora_tip", "")),
		]
		card.add_child(lbl)
		list.add_child(card)

	for o in GameData.objects:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.98, 0.95, 0.92, 0.9), Color(0.86, 0.74, 0.66, 0.85), 10, 1, 12, 8))
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s (%s • %s) • Preis: %d €\n%s\n%s" % [
			str(o.get("name", "")),
			str(o.get("category", "")),
			str(o.get("style", "")),
			int(o.get("price", 0)),
			str(o.get("description", "")),
			str(o.get("rosa_tip", "")),
		]
		card.add_child(lbl)
		list.add_child(card)


func _build_quest_modal() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_normal_hud.add_child(center)

	_quest_modal = PanelContainer.new()
	_quest_modal.visible = false
	_quest_modal.custom_minimum_size = Vector2(720, 470)
	_quest_modal.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.96), Color(0.84, 0.66, 0.56, 1.0), 20, 3, 20, 16))
	center.add_child(_quest_modal)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_quest_modal.add_child(vbox)

	var hdr_row := HBoxContainer.new()
	var title := Label.new()
	title.text = "Auftragsbuch von Flora & Rosa"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 24)
	hdr_row.add_child(title)
	var btn_close := _make_btn("Schließen", Vector2(100, 34))
	btn_close.pressed.connect(func() -> void: _quest_modal.visible = false)
	hdr_row.add_child(btn_close)
	vbox.add_child(hdr_row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_quest_modal_list = VBoxContainer.new()
	_quest_modal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_modal_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_quest_modal_list)


func _toggle_quest_modal() -> void:
	_lexikon_modal.visible = false
	_quest_modal.visible = not _quest_modal.visible
	if _quest_modal.visible and _last_sim != null:
		_rebuild_quest_modal(_last_sim)


func _rebuild_quest_modal(sim: GardenSimulation) -> void:
	if _quest_modal_list == null:
		return
	for c in _quest_modal_list.get_children():
		c.queue_free()

	var all_q := sim.get_all_quests_status()
	for q in all_q:
		var qid: String = str(q.get("id", ""))
		var status: String = str(q.get("status", "locked"))
		var giver: String = str(q.get("giver", "flora"))

		var bg_col := Color(0.95, 0.98, 0.93, 0.94)
		var bd_col := Color(0.55, 0.76, 0.56, 0.92)
		if status == "completed":
			bg_col = Color(0.91, 0.96, 0.89, 0.88)
			bd_col = Color(0.42, 0.68, 0.44, 0.95)
		elif status == "locked":
			bg_col = Color(0.94, 0.93, 0.91, 0.76)
			bd_col = Color(0.76, 0.74, 0.70, 0.75)
		elif giver == "rosa":
			bg_col = Color(0.99, 0.95, 0.93, 0.95)
			bd_col = Color(0.86, 0.62, 0.54, 0.95)
		elif giver == "beide":
			bg_col = Color(0.98, 0.97, 0.91, 0.95)
			bd_col = Color(0.84, 0.72, 0.44, 0.95)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameData.make_glass_style(bg_col, bd_col, 12, 2, 14, 10))
		_quest_modal_list.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var badge_txt := "AKTIV"
		if status == "completed":
			badge_txt = "ERLEDIGT ✓"
		elif status == "locked":
			badge_txt = "GESPERRT"

		var lbl_t := Label.new()
		lbl_t.text = "[%s] %s — %s" % [badge_txt, str(q.get("quest_title", "")), str(q.get("giver_label", ""))]
		lbl_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_t.add_theme_font_override("font", GameData.display_font)
		lbl_t.add_theme_font_size_override("font_size", 16)
		top.add_child(lbl_t)

		if status == "active":
			var is_pinned := (qid == sim.pinned_quest_id)
			var btn_pin := _make_btn("Angepinnt" if is_pinned else "Anpinnen", Vector2(96, 28))
			btn_pin.add_theme_font_size_override("font_size", 12)
			btn_pin.disabled = is_pinned
			btn_pin.pressed.connect(func() -> void:
				quest_selected.emit(qid)
				_rebuild_quest_modal(sim)
			)
			top.add_child(btn_pin)

		if status != "locked":
			var steps: Array = q.get("steps", [])
			for st in steps:
				if st is Dictionary:
					var done: bool = bool(st.get("done", false))
					var cur_n: int = int(st.get("current", 0))
					var tgt_n: int = int(st.get("target", 1))
					var prog_txt := (" (%d/%d)" % [cur_n, tgt_n]) if tgt_n > 1 else ""
					var sl := Label.new()
					sl.text = ("%s %s%s" % ["✓" if done else "○", str(st.get("short", "")), prog_txt])
					sl.add_theme_font_size_override("font_size", 13)
					sl.add_theme_color_override("font_color", Color(0.26, 0.54, 0.28) if done else Color(0.20, 0.28, 0.20))
					sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					cv.add_child(sl)
		else:
			var lock_lbl := Label.new()
			lock_lbl.text = "Schließe zuerst frühere Aufträge von Flora & Rosa ab, um diese Phase freizuschalten."
			lock_lbl.add_theme_font_size_override("font_size", 13)
			lock_lbl.add_theme_color_override("font_color", Color(0.45, 0.45, 0.43))
			cv.add_child(lock_lbl)

		var sb: float = float(q.get("star_boost", 0.0))
		var star_part := (" • +%.2f ★" % sb) if sb > 0.0 else ""
		var unlock_part := (" • %s" % str(q.get("unlock_label", ""))) if str(q.get("unlock_label", "")) != "" else ""
		var rew_lbl := Label.new()
		rew_lbl.text = "Belohnung: +%d € • +%d XP%s%s" % [
			int(q.get("reward_money", 0)),
			int(q.get("reward_xp", 0)),
			star_part,
			unlock_part,
		]
		rew_lbl.add_theme_font_size_override("font_size", 12)
		rew_lbl.add_theme_color_override("font_color", Color(0.60, 0.38, 0.12))
		rew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(rew_lbl)


func _close_other_modals(except_name: String) -> void:
	if except_name != "lexikon" and _lexikon_modal:
		_lexikon_modal.visible = false
	if except_name != "quest" and _quest_modal:
		_quest_modal.visible = false
	if except_name != "economy" and _economy_ui:
		_economy_ui.visible = false
	if except_name != "neighbors" and _neighbors_ui:
		_neighbors_ui.visible = false
	if except_name != "audio" and _audio_settings_ui:
		_audio_settings_ui.visible = false
	if except_name != "online" and _online_hub_ui:
		_online_hub_ui.visible = false


func _sync_mute_btn() -> void:
	if _btn_mute == null:
		return
	if AudioManager.is_muted:
		_btn_mute.text = "Stumm"
		_btn_mute.modulate = Color(1.0, 0.80, 0.78)
	elif AudioManager.quiet_mode:
		_btn_mute.text = "Ruhe"
		_btn_mute.modulate = Color(0.80, 0.94, 1.0)
	else:
		_btn_mute.text = "Audio"
		_btn_mute.modulate = Color(1, 1, 1)


func _sync_online_btn() -> void:
	if _btn_online == null:
		return
	if not OnlineService.is_online:
		_btn_online.disabled = true
		_btn_online.text = "Online (O)"
		_btn_online.tooltip_text = OnlineService.OFFLINE_HINT
	else:
		_btn_online.disabled = false
		if OnlineService.unread_gift_count > 0:
			_btn_online.text = "Online (%d)" % OnlineService.unread_gift_count
		else:
			_btn_online.text = "Online (O)"
		_btn_online.tooltip_text = "Gärten entdecken, deinen Garten teilen, Briefkasten & Bestenliste (Taste O)"


func toggle_economy_modal(tab_key: String = "") -> void:
	if _economy_ui == null:
		return
	if _economy_ui.visible and tab_key == "":
		_economy_ui.toggle_modal(_last_sim)
	else:
		_close_other_modals("economy")
		_economy_ui.open_tab(_last_sim, tab_key)


func toggle_neighbors_modal(tab_key: String = "") -> void:
	if _neighbors_ui == null:
		return
	if _neighbors_ui.visible and tab_key == "":
		_neighbors_ui.toggle_modal(_last_sim)
	else:
		_close_other_modals("neighbors")
		_neighbors_ui.open_tab(_last_sim, tab_key)


func toggle_online_modal(tab_key: String = "") -> void:
	if not OnlineService.is_online:
		show_toast(OnlineService.OFFLINE_HINT)
		return
	if _online_hub_ui == null:
		return
	if _online_hub_ui.visible and tab_key == "":
		_online_hub_ui.toggle_modal(_last_sim)
	else:
		_close_other_modals("online")
		_online_hub_ui.open_tab(_last_sim, tab_key)


func is_any_modal_open() -> bool:
	return (_lexikon_modal and _lexikon_modal.visible) \
		or (_quest_modal and _quest_modal.visible) \
		or (_economy_ui and _economy_ui.visible) \
		or (_neighbors_ui and _neighbors_ui.visible) \
		or (_audio_settings_ui and _audio_settings_ui.visible) \
		or (_online_hub_ui and _online_hub_ui.visible)


func close_all_modals() -> void:
	_close_other_modals("")


func update_stats(sim: GardenSimulation) -> void:
	_last_sim = sim
	if _lbl_money:
		_lbl_money.text = "∞ € (Sandbox)" if sim.sandbox_mode else ("%d €" % sim.money)
		var low_col := Color(0.80, 0.24, 0.22) if (not sim.sandbox_mode and sim.money < 60) else Color(0.18, 0.25, 0.19)
		_lbl_money.add_theme_color_override("font_color", low_col)
	if _lbl_level:
		_lbl_level.text = "Lvl %d" % sim.level
	if _xp_bar:
		_xp_bar.max_value = float(sim.level * 120)
		_xp_bar.value = float(sim.xp)
	if _lbl_stars:
		_lbl_stars.text = "%.1f / 5.0" % sim.garden_stars
	if _lbl_rep:
		_lbl_rep.text = "Ruf %d" % int(round(sim.economy.reputation))
	if _btn_economy:
		_btn_economy.text = "Markt! (W)" if sim.is_market_day() else "Wirtschaft (W)"
		_btn_economy.modulate = Color(1.0, 0.94, 0.72) if sim.is_market_day() else Color(1, 1, 1)
	if _lbl_date:
		var hh := int(floor(sim.day_time))
		var mm := int(floor((sim.day_time - float(hh)) * 60.0))
		var wd_short := sim.get_weekday_name().substr(0, 2)
		_lbl_date.text = "%s • %s • %s T%d • %02d:%02d • %s" % [
			wd_short,
			sim.get_season_name(),
			sim.get_month_name().substr(0, 3),
			sim.day,
			hh, mm,
			sim.weather
		]
	for spd in _btn_speeds.keys():
		var b: Button = _btn_speeds[spd]
		var active := is_equal_approx(float(spd), sim.time_speed)
		b.modulate = Color(0.75, 1.0, 0.78) if active else Color(1, 1, 1)
	if _economy_ui and _economy_ui.visible:
		_economy_ui.refresh(sim)


func _set_dialogue_text(txt: String) -> void:
	if txt == _last_dialogue_full:
		return
	_last_dialogue_full = txt
	_typewriter_pos = 0
	_typewriter_accum = 0.0
	if _lbl_dialogue:
		_lbl_dialogue.text = "" if _tips_enabled else txt


func update_quest_card(sim: GardenSimulation, override_speaker: String = "", override_dialogue: String = "") -> void:
	_last_sim = sim
	if _quest_modal != null and _quest_modal.visible:
		_rebuild_quest_modal(sim)

	for c in _quest_steps_box.get_children():
		c.queue_free()

	var qinfo := sim.get_current_quest_info()
	if qinfo.is_empty():
		_quest_nav_row.visible = false
		_lbl_quest_title.text = "Freies Gestalten"
		var done_lbl := Label.new()
		done_lbl.text = "• Gestalte deinen 5-Sterne-Traumgarten & handle am Wochenmarkt!"
		done_lbl.add_theme_font_size_override("font_size", 13)
		done_lbl.add_theme_color_override("font_color", Color(0.18, 0.34, 0.20))
		_quest_steps_box.add_child(done_lbl)
		_lbl_quest_reward.text = "Abgeschlossen: %d / %d Aufträge" % [sim.completed_quests.size(), GameData.quests.size()]
		_btn_skip_tut.visible = false
		var spk := override_speaker if override_speaker != "" else "flora"
		_set_speaker(spk)
		if override_dialogue != "":
			_set_dialogue_text(override_dialogue)
		else:
			var season := sim.get_season_name()
			_set_dialogue_text("Wunderschöner %s heute! Ernte reife Pflanzen fürs Lager, verarbeite sie oder öffne Wirtschaft (W) für Wochenmarkt & Hofladen." % season)
		return

	var actives := sim.get_active_quest_ids()
	_quest_nav_row.visible = actives.size() > 1
	if actives.size() > 1:
		var idx := maxi(0, actives.find(sim.pinned_quest_id))
		_lbl_quest_nav.text = "Auftrag %d von %d aktiv" % [idx + 1, actives.size()]

	_btn_skip_tut.visible = (str(qinfo.get("id", "")) == "q1_traumbeet")
	_lbl_quest_title.text = "%s (%d/%d)" % [
		str(qinfo["quest_title"]),
		int(qinfo["done_steps"]),
		int(qinfo["step_count"]),
	]

	var steps: Array = qinfo.get("steps", [])
	for st in steps:
		if st is Dictionary:
			var done: bool = bool(st.get("done", false))
			var cur_n: int = int(st.get("current", 0))
			var tgt_n: int = int(st.get("target", 1))
			var prog := (" (%d/%d)" % [cur_n, tgt_n]) if tgt_n > 1 else ""
			var sl := Label.new()
			sl.text = "%s %s%s" % ["✓" if done else "○", str(st.get("short", "")), prog]
			sl.add_theme_font_size_override("font_size", 13)
			sl.add_theme_color_override("font_color", Color(0.32, 0.58, 0.34) if done else Color(0.16, 0.32, 0.18))
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_quest_steps_box.add_child(sl)

	var sb: float = float(qinfo.get("star_boost", 0.0))
	var star_txt := (" • +%.2f ★" % sb) if sb > 0.0 else ""
	_lbl_quest_reward.text = "Belohnung: +%d € • +%d XP%s" % [
		int(qinfo.get("reward_money", 0)),
		int(qinfo.get("reward_xp", 0)),
		star_txt,
	]

	var spk := override_speaker if override_speaker != "" else str(qinfo["speaker"])
	_set_speaker(spk)
	_set_dialogue_text(override_dialogue if override_dialogue != "" else str(qinfo["dialogue"]))


func _set_speaker(speaker: String) -> void:
	var changed := (_last_speaker != "" and _last_speaker != speaker)
	_last_speaker = speaker
	if speaker == "rosa":
		_portrait_rect.texture = _tex_rosa
		_lbl_speaker.text = "Rosa • Gestalterin"
		_lbl_speaker.add_theme_color_override("font_color", Color(0.68, 0.34, 0.30))
	else:
		_portrait_rect.texture = _tex_flora
		_lbl_speaker.text = "Flora • Pflanzen-Expertin"
		_lbl_speaker.add_theme_color_override("font_color", Color(0.24, 0.46, 0.28))
	if changed:
		AudioManager.play_speaker_jingle(speaker)


func set_active_mode(mode_name: String, selected_item: String) -> void:
	_current_mode = mode_name
	_current_item_id = selected_item
	for k in _tab_btns.keys():
		var b: Button = _tab_btns[k]
		b.modulate = Color(0.76, 1.0, 0.78) if k == mode_name else Color(1, 1, 1)
	for k in _tool_btns.keys():
		var b: Button = _tool_btns[k]
		b.modulate = Color(0.76, 1.0, 0.78) if k == mode_name else Color(1, 1, 1)
	_rebuild_catalog(mode_name, selected_item)


func _matches_build_filter(cat: String) -> bool:
	if _build_filter == "Alle":
		return true
	if _build_filter == "Beete":
		return cat == "Beete"
	if _build_filter == "Verarbeitung":
		return cat == "Verarbeitung"
	if _build_filter == "Wirtschaft":
		return cat == "Wirtschaft"
	if _build_filter == "Möbel & Deko":
		return cat == "Möbel" or cat == "Deko"
	if _build_filter == "Licht":
		return cat == "Beleuchtung"
	if _build_filter == "Wasser & Öko":
		return cat == "Wasser" or cat == "Ökologie"
	if _build_filter == "Wege & Zäune":
		return cat == "Wege" or cat == "Zäune"
	return true


func _matches_plant_filter(cat: String) -> bool:
	if _plant_filter == "Alle":
		return true
	if _plant_filter == "Blumen":
		return cat == "Blumen"
	if _plant_filter == "Kräuter":
		return cat == "Kräuter"
	if _plant_filter == "Gemüse & Bäume":
		return cat == "Gemüse" or cat == "Bäume"
	return true


func _rebuild_filter_chips(mode_name: String) -> void:
	for c in _filter_row.get_children():
		c.queue_free()

	if mode_name == "build":
		_filter_row.visible = true
		for f_name in ["Alle", "Beete", "Verarbeitung", "Wirtschaft", "Möbel & Deko", "Licht", "Wasser & Öko", "Wege & Zäune"]:
			var fn: String = f_name
			var b := _make_btn(fn, Vector2(0, 26))
			b.add_theme_font_size_override("font_size", 12)
			b.modulate = Color(0.78, 1.0, 0.80) if fn == _build_filter else Color(1, 1, 1)
			b.pressed.connect(func() -> void:
				AudioManager.play_sfx("tab")
				_build_filter = fn
				_rebuild_catalog(_current_mode, _current_item_id)
			)
			_filter_row.add_child(b)
	elif mode_name == "plant":
		_filter_row.visible = true
		for f_name in ["Alle", "Blumen", "Kräuter", "Gemüse & Bäume"]:
			var fn: String = f_name
			var b := _make_btn(fn, Vector2(0, 26))
			b.add_theme_font_size_override("font_size", 12)
			b.modulate = Color(0.78, 1.0, 0.80) if fn == _plant_filter else Color(1, 1, 1)
			b.pressed.connect(func() -> void:
				AudioManager.play_sfx("tab")
				_plant_filter = fn
				_rebuild_catalog(_current_mode, _current_item_id)
			)
			_filter_row.add_child(b)
	else:
		_filter_row.visible = false


func _rebuild_catalog(mode_name: String, selected_item: String) -> void:
	_rebuild_filter_chips(mode_name)
	for c in _catalog_row.get_children():
		c.queue_free()

	if mode_name == "build":
		for obj in GameData.objects:
			var cat: String = str(obj.get("category", ""))
			if not _matches_build_filter(cat):
				continue
			var oid: String = str(obj.get("id", ""))
			var unlocked := true if _last_sim == null else _last_sim.is_object_unlocked(oid)
			var req_l: int = int(obj.get("unlock_level", 1))
			var sub := ("%s • %d €" % [cat, int(obj.get("price", 0))]) if unlocked else ("Gesperrt • ab Lvl %d" % req_l)
			var b := _make_catalog_card(
				str(obj.get("name", "")),
				sub,
				str(obj.get("description", "")),
				Color.html(str(obj.get("accent_color", "#9BBF95"))),
				oid == selected_item
			)
			b.disabled = not unlocked
			b.pressed.connect(func() -> void: item_selected.emit("build", oid))
			_catalog_row.add_child(b)
	elif mode_name == "plant":
		for pl in GameData.plants:
			var cat: String = str(pl.get("category", ""))
			if not _matches_plant_filter(cat):
				continue
			var pid: String = str(pl.get("id", ""))
			var unlocked := true if _last_sim == null else _last_sim.is_plant_unlocked(pid)
			var req_l: int = int(pl.get("unlock_level", 1))
			var sub := ("%s • %d €" % [cat, int(pl.get("price", 0))]) if unlocked else ("Gesperrt • ab Lvl %d" % req_l)
			var b := _make_catalog_card(
				str(pl.get("name", "")),
				sub,
				str(pl.get("description", "")),
				Color.html(str(pl.get("accent_color", "#6DB56D"))),
				pid == selected_item
			)
			b.disabled = not unlocked
			b.pressed.connect(func() -> void: item_selected.emit("plant", pid))
			_catalog_row.add_child(b)
	elif mode_name == "water":
		var lbl := Label.new()
		lbl.text = "Gießkanne aktiv: Klicke auf ein Beet oder eine Pflanze, um sie zu gießen und ihr Wachstum zu fördern!"
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_catalog_row.add_child(lbl)
	elif mode_name == "fertilize":
		var lbl := Label.new()
		var has_c := _last_sim != null and _last_sim.economy.has_compost(_last_sim)
		lbl.text = "Düngen aktiv: %s Klicke auf ein Beet oder Wiesenfeld, um die Nährstoffe (+45%%) aufzufüllen!" % (
			"Bio-Kompost (0 €, erhält Bio-Bonus!)" if has_c else "Kunstdünger (8 €, entfernt Bio-Bonus – baue einen Komposthaufen!)"
		)
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_catalog_row.add_child(lbl)
	elif mode_name == "maintain":
		var lbl := Label.new()
		lbl.text = "Wartung aktiv: Klicke auf verwitterte Holzobjekte, Teiche oder Wege (10 €), um volle Ästhetik wiederherzustellen!"
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_catalog_row.add_child(lbl)
	elif mode_name == "demolish":
		var lbl := Label.new()
		lbl.text = "Abriss-Werkzeug aktiv: Klicke auf ein Objekt oder Unkraut, um es zu entfernen (70 % Kaufpreis zurück)."
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_catalog_row.add_child(lbl)
	else:
		var lbl := Label.new()
		lbl.text = "Entdecken & Ernten: Klicke auf reife Pflanzen (ins Lager), auf Stationen (Verarbeitung öffnen) oder auf Wildwuchs."
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_catalog_row.add_child(lbl)


func _make_catalog_card(title: String, sub: String, tip: String, accent: Color, is_selected: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(158, 66)
	b.tooltip_text = tip
	var bg := Color(0.86, 0.95, 0.84, 0.96) if is_selected else Color(0.98, 0.96, 0.92, 0.92)
	var bd := accent.darkened(0.2) if is_selected else accent
	b.add_theme_stylebox_override("normal", GameData.make_glass_style(bg, bd, 12, 3 if is_selected else 2, 10, 6))
	b.add_theme_stylebox_override("hover", GameData.make_glass_style(Color(0.90, 0.96, 0.88, 0.98), accent.darkened(0.25), 12, 3, 10, 6))
	b.text = "%s\n%s" % [title, sub]
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(func() -> void: AudioManager.play_sfx("click"))
	return b


func set_active_overlay(overlay_name: String) -> void:
	for k in _overlay_btns.keys():
		var b: Button = _overlay_btns[k]
		b.modulate = Color(0.76, 1.0, 0.78) if k == overlay_name else Color(1, 1, 1)


func set_grid_snap_label(enabled: bool) -> void:
	if _btn_grid_snap:
		_btn_grid_snap.text = "Raster: An" if enabled else "Raster: Frei"


func update_tile_info(text: String) -> void:
	if _lbl_tile_info:
		_lbl_tile_info.text = text


func update_cursor_preview(visible_now: bool, screen_pos: Vector2, text: String, valid: bool) -> void:
	_cursor_preview.visible = visible_now and not _photo_hud.visible
	if not _cursor_preview.visible:
		return
	_cursor_label.text = text
	var border_col := Color(0.36, 0.68, 0.40, 0.96) if valid else Color(0.84, 0.34, 0.30, 0.96)
	_cursor_preview.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.94), border_col, 10, 2, 10, 6))
	_cursor_preview.position = screen_pos + Vector2(18, -42)


func show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(func() -> void:
		if is_instance_valid(_toast_panel):
			_toast_panel.visible = false
	)


func set_photo_mode_ui(enabled: bool) -> void:
	_normal_hud.visible = not enabled
	_photo_hud.visible = enabled
	if not enabled:
		apply_photo_filter("Normal")
		set_active_photo_lighting("standard")
		_photo_mist_on = false
		_sync_photo_mist_btn()


func set_active_photo_lighting(preset_id: String) -> void:
	for k in _photo_lighting_btns.keys():
		var b: Button = _photo_lighting_btns[k]
		if is_instance_valid(b):
			b.modulate = Color(1.0, 0.90, 0.68) if k == preset_id else Color(1, 1, 1)


func _sync_photo_mist_btn() -> void:
	if _btn_photo_mist == null:
		return
	_btn_photo_mist.text = "Leichter Nebel: An" if _photo_mist_on else "Leichter Nebel: Aus"
	_btn_photo_mist.modulate = Color(0.80, 0.96, 1.0) if _photo_mist_on else Color(1, 1, 1)


func apply_photo_filter(filter_name: String) -> void:
	match filter_name:
		"Pastell":
			_filter_overlay.color = Color(1.0, 0.88, 0.92, 0.14)
		"Goldstunde":
			_filter_overlay.color = Color(1.0, 0.76, 0.42, 0.18)
		"Frühling":
			_filter_overlay.color = Color(0.76, 0.96, 0.78, 0.14)
		"Vintage":
			_filter_overlay.color = Color(0.82, 0.70, 0.50, 0.22)
		_:
			_filter_overlay.color = Color(1, 1, 1, 0.0)


func play_shutter_flash() -> void:
	_flash_rect.color = Color(1, 1, 1, 0.85)
	var tw := create_tween()
	tw.tween_property(_flash_rect, "color:a", 0.0, 0.35)
