class_name OnlineHubUI
extends CenterContainer
## Asynchronous Multiplayer Stage 1 hub modal:
## Tabs: "Gärten entdecken" (Neu/Beliebt/Zufällig/Code/Favoriten), "Veröffentlichen",
## "Briefkasten", and "Bestenliste" ("Schönste Gärten").

signal visit_garden_requested(garden_data: Dictionary)
signal gift_claimed_into_inventory(item_id: String, amount: int)
signal toast_requested(message: String)
signal modal_visibility_changed(is_open: bool)

var _panel: PanelContainer
var _tab_btns: Dictionary = {}
var _lbl_identity: Label
var _lbl_loading: Label
var _offline_banner: PanelContainer
var _content_box: VBoxContainer
var _identity_dialog: OnlineIdentityDialog

var _current_tab: String = "discover" # "discover", "publish", "mailbox", "leaderboard"
var _discover_sub: String = "new" # "new", "popular", "random", "code", "favorites"
var _sim: GardenSimulation
var _loading_count: int = 0
var _pending_action_after_identity: Callable = Callable()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	OnlineService.online_status_changed.connect(_on_online_status_changed)
	OnlineService.identity_changed.connect(func(_ok: bool, _n: String) -> void: _update_header_identity())
	OnlineService.unread_gifts_changed.connect(func(_c: int) -> void: _update_mailbox_tab_label())


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(860, 560)
	_panel.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.97), Color(0.56, 0.76, 0.62, 1.0), 20, 3, 20, 16)
	)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "Gärten entdecken & Online-Treff"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.22, 0.42, 0.27))
	hdr.add_child(title)

	_lbl_identity = Label.new()
	_lbl_identity.add_theme_font_size_override("font_size", 13)
	_lbl_identity.add_theme_color_override("font_color", Color(0.36, 0.46, 0.36))
	hdr.add_child(_lbl_identity)

	var btn_close := _make_btn("Schließen", Vector2(102, 34))
	btn_close.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu_close")
		visible = false
		modal_visibility_changed.emit(false)
	)
	hdr.add_child(btn_close)

	# Main tabs row
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tab_row)

	var tabs := [
		["discover", "Gärten entdecken"],
		["publish", "Garten veröffentlichen"],
		["mailbox", "Briefkasten"],
		["leaderboard", "Schönste Gärten"],
	]
	for pair in tabs:
		var tkey: String = pair[0]
		var tlbl: String = pair[1]
		var b := _make_btn(tlbl, Vector2(0, 36))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", GameData.display_font)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func() -> void:
			AudioManager.play_sfx("tab")
			_switch_tab(tkey)
		)
		tab_row.add_child(b)
		_tab_btns[tkey] = b

	# Offline banner
	_offline_banner = PanelContainer.new()
	_offline_banner.visible = false
	_offline_banner.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.98, 0.90, 0.86, 0.95), Color(0.84, 0.48, 0.42, 0.95), 12, 2, 14, 8)
	)
	var off_lbl := Label.new()
	off_lbl.text = OnlineService.OFFLINE_HINT
	off_lbl.add_theme_font_size_override("font_size", 14)
	off_lbl.add_theme_color_override("font_color", Color(0.56, 0.22, 0.18))
	_offline_banner.add_child(off_lbl)
	vbox.add_child(_offline_banner)

	# Loading indicator bar
	_lbl_loading = Label.new()
	_lbl_loading.text = "Lade Daten vom Garten-Server …"
	_lbl_loading.visible = false
	_lbl_loading.add_theme_font_size_override("font_size", 13)
	_lbl_loading.add_theme_color_override("font_color", Color(0.24, 0.50, 0.30))
	vbox.add_child(_lbl_loading)

	# Scrollable tab body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_box)

	# Identity dialog overlay
	_identity_dialog = OnlineIdentityDialog.new()
	_identity_dialog.identity_ready.connect(func(_n: String) -> void:
		_update_header_identity()
		if _pending_action_after_identity.is_valid():
			var cb: Callable = _pending_action_after_identity
			_pending_action_after_identity = Callable()
			cb.call()
		else:
			_switch_tab(_current_tab)
	)
	_identity_dialog.cancelled.connect(func() -> void:
		_pending_action_after_identity = Callable()
	)
	add_child(_identity_dialog)

	_update_header_identity()
	_update_mailbox_tab_label()


func _make_btn(text: String, min_sz: Vector2 = Vector2(0, 32), tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_sz
	if tip != "":
		b.tooltip_text = tip
	b.mouse_entered.connect(func() -> void: AudioManager.play_sfx("hover"))
	return b


func open_tab(sim: GardenSimulation, tab_key: String = "") -> void:
	_sim = sim
	visible = true
	modal_visibility_changed.emit(true)
	AudioManager.play_sfx("menu_open")
	_update_header_identity()
	_offline_banner.visible = not OnlineService.is_online
	if tab_key != "":
		_current_tab = tab_key
	if OnlineService.is_online and not OnlineService.has_identity():
		_pending_action_after_identity = func() -> void: _switch_tab(_current_tab)
		_identity_dialog.open_dialog()
		return
	_switch_tab(_current_tab)


func toggle_modal(sim: GardenSimulation) -> void:
	if visible:
		visible = false
		modal_visibility_changed.emit(false)
		AudioManager.play_sfx("menu_close")
	else:
		open_tab(sim, _current_tab)


func _on_online_status_changed(online_now: bool) -> void:
	if _offline_banner:
		_offline_banner.visible = not online_now


func _update_header_identity() -> void:
	if _lbl_identity == null:
		return
	if OnlineService.has_identity():
		var code_part := (" • Code: %s" % OnlineService.published_garden_code) if OnlineService.published_garden_code != "" else ""
		_lbl_identity.text = "Gärtner: %s%s" % [OnlineService.gardener_name, code_part]
	else:
		_lbl_identity.text = "Noch kein Gärtnername"


func _update_mailbox_tab_label() -> void:
	if not _tab_btns.has("mailbox"):
		return
	var b: Button = _tab_btns["mailbox"]
	if OnlineService.unread_gift_count > 0:
		b.text = "Briefkasten (%d)" % OnlineService.unread_gift_count
	else:
		b.text = "Briefkasten"


func _set_loading(active: bool) -> void:
	_loading_count = maxi(0, _loading_count + (1 if active else -1))
	if _lbl_loading:
		_lbl_loading.visible = _loading_count > 0


func _clear_content() -> void:
	for c in _content_box.get_children():
		c.queue_free()


func _switch_tab(tab_key: String) -> void:
	_current_tab = tab_key
	for k in _tab_btns.keys():
		var b: Button = _tab_btns[k]
		b.modulate = Color(0.78, 1.0, 0.80) if k == tab_key else Color(1, 1, 1)
	_offline_banner.visible = not OnlineService.is_online

	match tab_key:
		"discover":
			_render_discover_tab()
		"publish":
			_render_publish_tab()
		"mailbox":
			_render_mailbox_tab()
		"leaderboard":
			_render_leaderboard_tab()


func _ensure_identity_then(action: Callable) -> bool:
	if OnlineService.has_identity():
		return true
	_pending_action_after_identity = action
	_identity_dialog.open_dialog()
	return false


# ==============================================================================
# TAB 1: GÄRTEN ENTDECKEN (Neu / Beliebt / Zufällig / Code eingeben / Favoriten)
# ==============================================================================

func _render_discover_tab() -> void:
	_clear_content()

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 6)
	_content_box.add_child(sub_row)

	var subs := [
		["new", "Neu"],
		["popular", "Beliebt"],
		["random", "Zufällig"],
		["code", "Code eingeben"],
		["favorites", "Favoriten (%d)" % OnlineService.favorite_codes.size()],
	]
	for pair in subs:
		var skey: String = pair[0]
		var slbl: String = pair[1]
		var b := _make_btn(slbl, Vector2(0, 32))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.modulate = Color(0.80, 0.98, 0.82) if skey == _discover_sub else Color(1, 1, 1)
		b.pressed.connect(func() -> void:
			AudioManager.play_sfx("tab")
			_discover_sub = skey
			_render_discover_tab()
		)
		sub_row.add_child(b)

	if _discover_sub == "code":
		_render_code_search_panel()
		return
	if _discover_sub == "favorites":
		_render_favorites_list()
		return

	if not OnlineService.is_online:
		_add_info_label(OnlineService.OFFLINE_HINT)
		return

	var list_holder := VBoxContainer.new()
	list_holder.add_theme_constant_override("separation", 8)
	_content_box.add_child(list_holder)

	_set_loading(true)
	var sort_mode: String = _discover_sub
	var res: Dictionary = await OnlineService.list_gardens(sort_mode, 20)
	_set_loading(false)
	if not is_inside_tree() or not is_instance_valid(list_holder):
		return

	if not bool(res.get("ok", false)):
		_add_info_label(str(res.get("message", OnlineService.OFFLINE_HINT)), list_holder)
		return

	var gardens: Array = res.get("data", [])
	if gardens.is_empty():
		_add_info_label("Noch keine veröffentlichten Gärten in dieser Liste. Veröffentliche deinen Garten als Erster!", list_holder)
		return

	for g in gardens:
		if g is Dictionary:
			list_holder.add_child(_build_garden_card(g as Dictionary))


func _render_code_search_panel() -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.96, 0.98, 0.93, 0.94), Color(0.68, 0.80, 0.66, 0.92), 14, 2, 16, 14)
	)
	_content_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	card.add_child(cv)

	var lbl := Label.new()
	lbl.text = "Gartencode eingeben (6 Zeichen, z. B. ROSE42):"
	lbl.add_theme_font_override("font", GameData.display_font)
	lbl.add_theme_font_size_override("font_size", 17)
	cv.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	cv.add_child(row)

	var code_edit := LineEdit.new()
	code_edit.placeholder_text = "ROSE42"
	code_edit.max_length = 12
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.custom_minimum_size = Vector2(0, 38)
	row.add_child(code_edit)

	var status_lbl := Label.new()
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 13)
	status_lbl.add_theme_color_override("font_color", Color(0.74, 0.24, 0.20))
	status_lbl.visible = false
	cv.add_child(status_lbl)

	var btn_go := _make_btn("Garten besuchen", Vector2(168, 38))
	btn_go.add_theme_font_override("font", GameData.display_font)
	btn_go.add_theme_stylebox_override(
		"normal",
		GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 14, 6)
	)
	btn_go.add_theme_color_override("font_color", Color(1, 1, 1))
	var do_search := func() -> void:
		if not OnlineService.is_online:
			status_lbl.text = OnlineService.OFFLINE_HINT
			status_lbl.visible = true
			return
		var code_txt: String = code_edit.text.strip_edges().to_upper()
		if code_txt == "":
			status_lbl.text = "Bitte gib einen Gartencode ein."
			status_lbl.visible = true
			return
		status_lbl.visible = false
		await _fetch_and_visit_garden(code_txt, status_lbl)
	btn_go.pressed.connect(do_search)
	code_edit.text_submitted.connect(func(_t: String) -> void: do_search.call())
	row.add_child(btn_go)


func _render_favorites_list() -> void:
	var favs: Array[String] = OnlineService.get_favorites()
	if favs.is_empty():
		_add_info_label("Du hast noch keine Favoriten gespeichert. Besuche einen Garten und klicke oben auf „Favorit“!")
		return

	var info := Label.new()
	info.text = "Deine lokal gespeicherten Lieblingsgärten:"
	info.add_theme_font_size_override("font_size", 14)
	_content_box.add_child(info)

	for code in favs:
		var c_copy: String = code
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			GameData.make_glass_style(Color(0.98, 0.96, 0.92, 0.94), Color(0.84, 0.72, 0.54, 0.92), 12, 2, 14, 10)
		)
		_content_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var lbl := Label.new()
		lbl.text = "★ Gartencode: %s" % c_copy
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_override("font", GameData.display_font)
		lbl.add_theme_font_size_override("font_size", 17)
		row.add_child(lbl)

		var btn_visit := _make_btn("Besuchen", Vector2(116, 34))
		btn_visit.disabled = not OnlineService.is_online
		btn_visit.tooltip_text = OnlineService.OFFLINE_HINT if not OnlineService.is_online else "Diesen Garten besuchen"
		btn_visit.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			_fetch_and_visit_garden(c_copy, null)
		)
		row.add_child(btn_visit)

		var btn_rem := _make_btn("Entfernen", Vector2(102, 34))
		btn_rem.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			OnlineService.toggle_favorite(c_copy)
			_render_discover_tab()
		)
		row.add_child(btn_rem)


func _build_garden_card(g: Dictionary) -> PanelContainer:
	var code: String = str(g.get("code", "")).to_upper()
	var gname: String = str(g.get("name", "Traumgarten"))
	var owner: String = str(g.get("owner_name", "Gärtner"))
	var style: String = str(g.get("style", "Bauerngarten"))
	var stars: float = float(g.get("stars", 0.5))
	var likes: int = int(g.get("likes", 0))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.96, 0.98, 0.93, 0.94), Color(0.68, 0.80, 0.66, 0.92), 14, 2, 14, 10)
	)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 3)
	row.add_child(info_col)

	var l_title := Label.new()
	l_title.text = "%s  [%s]" % [gname, code]
	l_title.add_theme_font_override("font", GameData.display_font)
	l_title.add_theme_font_size_override("font_size", 18)
	l_title.add_theme_color_override("font_color", Color(0.20, 0.38, 0.24))
	info_col.add_child(l_title)

	var l_meta := Label.new()
	l_meta.text = "von %s • Stil: %s • ★ %.1f • ♥ %d" % [owner, style, stars, likes]
	l_meta.add_theme_font_size_override("font_size", 13)
	l_meta.add_theme_color_override("font_color", Color(0.32, 0.40, 0.32))
	info_col.add_child(l_meta)

	var is_fav: bool = OnlineService.is_favorite(code)
	var btn_fav := _make_btn("★ Favorit" if is_fav else "☆ Favorit", Vector2(96, 34))
	btn_fav.modulate = Color(1.0, 0.94, 0.72) if is_fav else Color(1, 1, 1)
	btn_fav.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		var now_fav: bool = OnlineService.toggle_favorite(code)
		btn_fav.text = "★ Favorit" if now_fav else "☆ Favorit"
		btn_fav.modulate = Color(1.0, 0.94, 0.72) if now_fav else Color(1, 1, 1)
	)
	row.add_child(btn_fav)

	var btn_visit := _make_btn("Besuchen", Vector2(110, 34))
	btn_visit.add_theme_font_override("font", GameData.display_font)
	btn_visit.add_theme_stylebox_override(
		"normal",
		GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 12, 6)
	)
	btn_visit.add_theme_color_override("font_color", Color(1, 1, 1))
	btn_visit.pressed.connect(func() -> void:
		AudioManager.play_sfx("click")
		_fetch_and_visit_garden(code, null)
	)
	row.add_child(btn_visit)

	return card


func _fetch_and_visit_garden(code: String, err_label: Label) -> void:
	_set_loading(true)
	var res: Dictionary = await OnlineService.get_garden(code)
	_set_loading(false)
	if not is_inside_tree():
		return
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		visible = false
		modal_visibility_changed.emit(false)
		visit_garden_requested.emit(res["data"])
	else:
		AudioManager.play_sfx("error")
		var msg: String = str(res.get("message", OnlineService.OFFLINE_HINT))
		if err_label != null and is_instance_valid(err_label):
			err_label.text = msg
			err_label.visible = true
		else:
			toast_requested.emit(msg)


# ==============================================================================
# TAB 2: GARTEN VERÖFFENTLICHEN
# ==============================================================================

func _render_publish_tab() -> void:
	_clear_content()

	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.96, 0.98, 0.93, 0.94), Color(0.68, 0.80, 0.66, 0.92), 14, 2, 18, 14)
	)
	_content_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 12)
	card.add_child(cv)

	var h := Label.new()
	h.text = "Deinen Garten mit anderen teilen"
	h.add_theme_font_override("font", GameData.display_font)
	h.add_theme_font_size_override("font_size", 20)
	cv.add_child(h)

	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 14)
	var cur_style: String = _sim.economy.dominant_style if _sim != null else "Bauerngarten"
	var cur_stars: float = _sim.garden_stars if _sim != null else 0.5
	info.text = "Veröffentlicht wird ein schreibgeschützter Schnappschuss deines aktuellen Gartens (Stil: %s • ★ %.1f) inklusive Vorschaubild." % [cur_style, cur_stars]
	cv.add_child(info)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	cv.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Gartenname:"
	name_lbl.custom_minimum_size = Vector2(120, 0)
	name_row.add_child(name_lbl)

	var name_edit := LineEdit.new()
	name_edit.text = OnlineService.garden_name
	name_edit.placeholder_text = "Mein Traumgarten"
	name_edit.max_length = 32
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.custom_minimum_size = Vector2(0, 36)
	name_row.add_child(name_edit)

	var auto_chk := CheckBox.new()
	auto_chk.text = "Automatisch 1× pro Spieltag aktualisieren"
	auto_chk.button_pressed = OnlineService.auto_publish_daily
	auto_chk.toggled.connect(func(pressed_now: bool) -> void:
		OnlineService.auto_publish_daily = pressed_now
		OnlineService.save_settings()
		AudioManager.play_sfx("click")
	)
	cv.add_child(auto_chk)

	var code_box := PanelContainer.new()
	code_box.add_theme_stylebox_override(
		"panel",
		GameData.make_glass_style(Color(0.99, 0.96, 0.88, 0.96), Color(0.84, 0.68, 0.42, 0.95), 12, 2, 14, 10)
	)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	code_box.add_child(code_row)

	var lbl_code := Label.new()
	lbl_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_code.add_theme_font_override("font", GameData.display_font)
	lbl_code.add_theme_font_size_override("font_size", 20)
	lbl_code.text = ("Dein Gartencode: %s" % OnlineService.published_garden_code) if OnlineService.published_garden_code != "" else "Noch nicht veröffentlicht"
	code_row.add_child(lbl_code)

	var btn_copy := _make_btn("Code kopieren", Vector2(138, 34))
	btn_copy.disabled = OnlineService.published_garden_code == ""
	btn_copy.pressed.connect(func() -> void:
		if OnlineService.published_garden_code != "":
			DisplayServer.clipboard_set(OnlineService.published_garden_code)
			AudioManager.play_sfx("click")
			toast_requested.emit("Gartencode %s in die Zwischenablage kopiert!" % OnlineService.published_garden_code)
	)
	code_row.add_child(btn_copy)
	cv.add_child(code_box)

	var btn_pub := _make_btn("Garten veröffentlichen", Vector2(220, 42))
	btn_pub.add_theme_font_override("font", GameData.display_font)
	btn_pub.add_theme_font_size_override("font_size", 18)
	btn_pub.disabled = not OnlineService.is_online
	btn_pub.tooltip_text = OnlineService.OFFLINE_HINT if not OnlineService.is_online else "Aktuellen Schnappschuss hochladen"
	btn_pub.add_theme_stylebox_override(
		"normal",
		GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 16, 8)
	)
	btn_pub.add_theme_color_override("font_color", Color(1, 1, 1))
	btn_pub.pressed.connect(func() -> void:
		if not _ensure_identity_then(func() -> void: _render_publish_tab()):
			return
		if _sim == null:
			return
		btn_pub.disabled = true
		_set_loading(true)
		var was_vis: bool = visible
		visible = false
		await get_tree().process_frame
		var preview_b64: String = GardenSnapshot.capture_preview_png_base64(get_viewport())
		visible = was_vis
		var snap: Dictionary = GardenSnapshot.export_snapshot(_sim)
		var g_name: String = name_edit.text.strip_edges()
		if g_name == "":
			g_name = "Mein Traumgarten"
		var res: Dictionary = await OnlineService.publish_garden(
			g_name,
			_sim.economy.dominant_style,
			_sim.garden_stars,
			snap,
			preview_b64,
			_sim.get_total_days()
		)
		_set_loading(false)
		if not is_inside_tree():
			return
		btn_pub.disabled = not OnlineService.is_online
		if bool(res.get("ok", false)):
			AudioManager.play_sfx("quest")
			var new_code: String = OnlineService.published_garden_code
			lbl_code.text = "Dein Gartencode: %s" % new_code
			btn_copy.disabled = new_code == ""
			_update_header_identity()
			toast_requested.emit("Garten veröffentlicht! Dein Code lautet: %s" % new_code)
		else:
			AudioManager.play_sfx("error")
			toast_requested.emit(str(res.get("message", OnlineService.OFFLINE_HINT)))
	)
	cv.add_child(btn_pub)


# ==============================================================================
# TAB 3: BRIEFKASTEN (Erhaltene Geschenke abholen)
# ==============================================================================

func _render_mailbox_tab() -> void:
	_clear_content()
	if not OnlineService.is_online:
		_add_info_label(OnlineService.OFFLINE_HINT)
		return
	if not _ensure_identity_then(func() -> void: _render_mailbox_tab()):
		return

	var list_holder := VBoxContainer.new()
	list_holder.add_theme_constant_override("separation", 8)
	_content_box.add_child(list_holder)

	_set_loading(true)
	var res: Dictionary = await OnlineService.get_gifts()
	_set_loading(false)
	if not is_inside_tree() or not is_instance_valid(list_holder):
		return

	if not bool(res.get("ok", false)):
		_add_info_label(str(res.get("message", OnlineService.OFFLINE_HINT)), list_holder)
		return

	var gifts: Array = res.get("data", [])
	if gifts.is_empty():
		_add_info_label("Dein Briefkasten ist gerade leer. Veröffentliche deinen Garten, damit andere dir Grüße und Geschenke senden können!", list_holder)
		return

	for g in gifts:
		if not (g is Dictionary):
			continue
		var gd: Dictionary = g as Dictionary
		var gid: String = str(gd.get("gift_id", ""))
		var from_name: String = str(gd.get("from_name", "Ein Gärtner"))
		var item_id: String = str(gd.get("item_id", ""))
		var amount: int = maxi(1, int(gd.get("amount", 1)))
		var msg_id: String = str(gd.get("message_id", ""))
		var msg_txt: String = OnlineService.get_gift_message_text(msg_id)
		var item_name: String = _resolve_item_display_name(item_id)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			GameData.make_glass_style(Color(0.99, 0.96, 0.92, 0.95), Color(0.84, 0.66, 0.56, 0.92), 14, 2, 14, 10)
		)
		list_holder.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 3)
		row.add_child(cv)

		var l_top := Label.new()
		l_top.text = "Geschenk von %s: %dx %s" % [from_name, amount, item_name]
		l_top.add_theme_font_override("font", GameData.display_font)
		l_top.add_theme_font_size_override("font_size", 17)
		cv.add_child(l_top)

		var l_msg := Label.new()
		l_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l_msg.text = "„%s“" % msg_txt
		l_msg.add_theme_font_size_override("font_size", 13)
		l_msg.add_theme_color_override("font_color", Color(0.32, 0.40, 0.32))
		cv.add_child(l_msg)

		var btn_claim := _make_btn("Abholen", Vector2(114, 36))
		btn_claim.add_theme_font_override("font", GameData.display_font)
		btn_claim.add_theme_stylebox_override(
			"normal",
			GameData.make_glass_style(Color(0.47, 0.71, 0.48, 0.96), Color(0.32, 0.54, 0.35, 1.0), 12, 2, 12, 6)
		)
		btn_claim.add_theme_color_override("font_color", Color(1, 1, 1))
		btn_claim.pressed.connect(func() -> void:
			btn_claim.disabled = true
			_set_loading(true)
			var c_res: Dictionary = await OnlineService.claim_gift(gid)
			_set_loading(false)
			if not is_inside_tree():
				return
			if bool(c_res.get("ok", false)) and c_res.get("data") is Dictionary:
				var cd: Dictionary = c_res["data"]
				var c_item: String = str(cd.get("item_id", item_id))
				var c_amt: int = maxi(1, int(cd.get("amount", amount)))
				AudioManager.play_sfx("harvest")
				gift_claimed_into_inventory.emit(c_item, c_amt)
				toast_requested.emit("%dx %s ins Lager abgeholt!" % [c_amt, _resolve_item_display_name(c_item)])
				if is_instance_valid(card):
					card.queue_free()
			else:
				AudioManager.play_sfx("error")
				btn_claim.disabled = false
				toast_requested.emit(str(c_res.get("message", OnlineService.OFFLINE_HINT)))
		)
		row.add_child(btn_claim)


# ==============================================================================
# TAB 4: BESTENLISTE („Schönste Gärten“ der Woche)
# ==============================================================================

func _render_leaderboard_tab() -> void:
	_clear_content()
	if not OnlineService.is_online:
		_add_info_label(OnlineService.OFFLINE_HINT)
		return

	var hdr_lbl := Label.new()
	hdr_lbl.text = "Wöchentliche Bestenliste – Schönste Gärten (nach Herzen & Sternen)"
	hdr_lbl.add_theme_font_override("font", GameData.display_font)
	hdr_lbl.add_theme_font_size_override("font_size", 17)
	_content_box.add_child(hdr_lbl)

	var list_holder := VBoxContainer.new()
	list_holder.add_theme_constant_override("separation", 6)
	_content_box.add_child(list_holder)

	_set_loading(true)
	var res: Dictionary = await OnlineService.get_leaderboard("week")
	_set_loading(false)
	if not is_inside_tree() or not is_instance_valid(list_holder):
		return

	if not bool(res.get("ok", false)):
		_add_info_label(str(res.get("message", OnlineService.OFFLINE_HINT)), list_holder)
		return

	var rows: Array = res.get("data", [])
	if rows.is_empty():
		_add_info_label("Diese Woche gibt es noch keine Einträge in der Bestenliste.", list_holder)
		return

	for entry in rows:
		if not (entry is Dictionary):
			continue
		var ed: Dictionary = entry as Dictionary
		var rank: int = int(ed.get("rank", 0))
		var code: String = str(ed.get("code", "")).to_upper()
		var gname: String = str(ed.get("name", "Traumgarten"))
		var owner: String = str(ed.get("owner_name", "Gärtner"))
		var likes: int = int(ed.get("likes", 0))
		var stars: float = float(ed.get("stars", 0.5))

		var is_mine: bool = (OnlineService.published_garden_code != "" and code == OnlineService.published_garden_code) \
			or (OnlineService.gardener_name != "" and owner == OnlineService.gardener_name)

		var bg := Color(0.99, 0.94, 0.78, 0.96) if is_mine else Color(0.96, 0.98, 0.93, 0.93)
		var bd := Color(0.84, 0.62, 0.26, 1.0) if is_mine else Color(0.68, 0.80, 0.66, 0.90)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameData.make_glass_style(bg, bd, 12, 3 if is_mine else 2, 14, 8))
		list_holder.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var lbl_rank := Label.new()
		lbl_rank.text = "#%d" % rank
		lbl_rank.custom_minimum_size = Vector2(46, 0)
		lbl_rank.add_theme_font_override("font", GameData.display_font)
		lbl_rank.add_theme_font_size_override("font_size", 20)
		lbl_rank.add_theme_color_override("font_color", Color(0.62, 0.40, 0.14) if rank <= 3 else Color(0.24, 0.40, 0.26))
		row.add_child(lbl_rank)

		var lbl_name := Label.new()
		lbl_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var me_tag := "  (Dein Garten)" if is_mine else ""
		lbl_name.text = "%s — %s [%s]%s" % [gname, owner, code, me_tag]
		lbl_name.add_theme_font_override("font", GameData.display_font)
		lbl_name.add_theme_font_size_override("font_size", 16)
		row.add_child(lbl_name)

		var lbl_stats := Label.new()
		lbl_stats.text = "♥ %d  •  ★ %.1f" % [likes, stars]
		lbl_stats.add_theme_font_override("font", GameData.display_font)
		lbl_stats.add_theme_font_size_override("font_size", 15)
		row.add_child(lbl_stats)

		var btn_visit := _make_btn("Besuchen", Vector2(100, 32))
		btn_visit.pressed.connect(func() -> void:
			AudioManager.play_sfx("click")
			_fetch_and_visit_garden(code, null)
		)
		row.add_child(btn_visit)


func _add_info_label(text: String, parent: Node = null) -> void:
	var target: Node = parent if parent != null else _content_box
	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.32, 0.40, 0.32))
	target.add_child(lbl)


func _resolve_item_display_name(item_id: String) -> String:
	var prod: Dictionary = GameData.get_product(item_id)
	if not prod.is_empty():
		return str(prod.get("name", item_id))
	var pl: Dictionary = GameData.get_plant(item_id)
	if not pl.is_empty():
		return str(pl.get("name", item_id))
	return item_id
