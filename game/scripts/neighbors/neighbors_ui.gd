class_name NeighborsUI
extends CenterContainer
## Unified Glassmorphism Modal for Nachbarschaft, Dorf-Pinnwand, Gartencafé & Jahreszeiten-Events.

signal neighbors_changed()
signal jump_to_build_requested(object_id: String)
signal toast_requested(msg: String)

var _panel: PanelContainer
var _tab_btns: Dictionary = {}
var _active_tab: String = "neighbors"
var _content_box: VBoxContainer
var _sim: GardenSimulation

# Live dialogue banner inside Neighbors tab
var _last_dialogue_speaker: String = ""
var _last_dialogue_text: String = ""
var _last_dialogue_accent: Color = Color(0.45, 0.65, 0.45)

# Last hosted event evaluation banner inside Events tab
var _last_event_result: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()


func _build_shell() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(920, 560)
	_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.97), Color(0.70, 0.80, 0.66, 0.98), 18, 2, 16, 14))
	add_child(_panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	_panel.add_child(root_v)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_v.add_child(hdr)

	var title := Label.new()
	title.text = "Nachbarschaft, Gartencafé & Events"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.20, 0.34, 0.22))
	hdr.add_child(title)

	var btn_close := _make_btn("Schließen (Esc)", Vector2(130, 32))
	btn_close.pressed.connect(func() -> void:
		visible = false
		AudioManager.play_sfx("menu_close")
	)
	hdr.add_child(btn_close)

	# Tab Bar
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	root_v.add_child(tab_row)

	var tabs := [
		["neighbors", "Nachbarn"],
		["pinnwand", "Dorf-Pinnwand"],
		["cafe", "Gartencafé"],
		["events", "Jahreszeiten-Events"],
	]
	for pair in tabs:
		var tkey: String = pair[0]
		var tlbl: String = pair[1]
		var b := _make_btn(tlbl, Vector2(0, 34))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", GameData.display_font)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(func() -> void:
			AudioManager.play_sfx("tab")
			_active_tab = tkey
			_refresh()
		)
		tab_row.add_child(b)
		_tab_btns[tkey] = b

	# Scrollable body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_box)


func toggle_modal(sim: GardenSimulation) -> void:
	_sim = sim
	visible = not visible
	AudioManager.play_sfx("menu_open" if visible else "menu_close")
	if visible:
		_refresh()


func open_tab(sim: GardenSimulation, tab_key: String = "") -> void:
	_sim = sim
	if tab_key != "" and _tab_btns.has(tab_key):
		_active_tab = tab_key
	visible = true
	AudioManager.play_sfx("menu_open")
	_refresh()


func refresh_if_visible(sim: GardenSimulation) -> void:
	_sim = sim
	if visible:
		_refresh()


func _make_btn(text: String, min_size: Vector2 = Vector2(0, 32), tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	if tip != "":
		b.tooltip_text = tip
	b.mouse_entered.connect(func() -> void: AudioManager.play_sfx("hover"))
	b.pressed.connect(func() -> void: AudioManager.play_sfx("click"))
	return b


func _make_card(bg: Color = Color(0.98, 0.96, 0.91, 0.94), border: Color = Color(0.75, 0.83, 0.72, 0.95)) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", GameData.make_glass_style(bg, border, 14, 2, 12, 10))
	return p


func _format_hearts(h: float) -> String:
	var full := int(floor(h + 0.0001))
	var s := ""
	for i in range(5):
		s += "♥" if i < full else "♡"
	return "%s  (%.1f / 5.0)" % [s, h]


func _product_name(pid: String) -> String:
	var pdef: Dictionary = GameData.get_product(pid)
	if not pdef.is_empty():
		return str(pdef.get("name", pid))
	var pl: Dictionary = GameData.get_plant(pid)
	if not pl.is_empty():
		return str(pl.get("name", pid))
	return pid


func _refresh() -> void:
	if _sim == null or _content_box == null:
		return

	for k in _tab_btns.keys():
		var b: Button = _tab_btns[k]
		b.modulate = Color(0.80, 1.0, 0.82) if k == _active_tab else Color(1, 1, 1)

	for c in _content_box.get_children():
		c.queue_free()

	match _active_tab:
		"neighbors":
			_build_neighbors_tab()
		"pinnwand":
			_build_pinnwand_tab()
		"cafe":
			_build_cafe_tab()
		"events":
			_build_events_tab()


# ==============================================================================
# TAB 1: NACHBARN (0–5 HERZEN, GESPRÄCH, GESCHENK, 3♥ TAUSCH, 5♥ BELOHNUNG)
# ==============================================================================
func _build_neighbors_tab() -> void:
	var nb_mgr := _sim.neighbors
	var total_days := _sim.get_total_days()

	# Speech box if someone just spoke
	if _last_dialogue_text != "":
		var dlg_card := _make_card(Color(0.95, 0.99, 0.93, 0.96), _last_dialogue_accent)
		_content_box.add_child(dlg_card)
		var dv := VBoxContainer.new()
		dv.add_theme_constant_override("separation", 3)
		dlg_card.add_child(dv)

		var spk := Label.new()
		spk.text = _last_dialogue_speaker
		spk.add_theme_font_override("font", GameData.display_font)
		spk.add_theme_font_size_override("font_size", 16)
		spk.add_theme_color_override("font_color", _last_dialogue_accent.darkened(0.25))
		dv.add_child(spk)

		var txt := Label.new()
		txt.text = "„%s“" % _last_dialogue_text
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.add_theme_font_size_override("font_size", 14)
		dv.add_child(txt)

	var intro := Label.new()
	intro.text = "Pflege Freundschaften mit deinen 5 Nachbarn durch tägliche Gespräche, Geschenke aus dem Lager und erfüllte Wünsche. Ab 3 ♥ wird der Tausch freigeschaltet, bei 5 ♥ wartet eine einmalige Belohnung!"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 13)
	intro.add_theme_color_override("font_color", Color(0.28, 0.36, 0.28))
	_content_box.add_child(intro)

	for nb in GameData.neighbors:
		var nid: String = str(nb.get("id", ""))
		var nb_name: String = str(nb.get("name", nid))
		var role: String = str(nb.get("role", ""))
		var pers: String = str(nb.get("personality", ""))
		var accent := Color.html(str(nb.get("accent_color", "#7FA87E")))
		var hearts: float = nb_mgr.get_hearts(nid)
		var full_h: int = nb_mgr.get_full_hearts(nid)
		var fav_id: String = str(nb.get("favorite_plant", ""))
		var wishlist: Array = nb.get("wishlist", [])
		var st: Dictionary = nb_mgr.neighbor_states.get(nid, {})
		var reward_claimed: bool = bool(st.get("reward_claimed", false))

		var card := _make_card(Color(0.99, 0.97, 0.92, 0.95), accent)
		_content_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		# Top row: Name + Role + Hearts
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		cv.add_child(top)

		var title_lbl := Label.new()
		title_lbl.text = "%s  •  %s" % [nb_name, role]
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_override("font", GameData.display_font)
		title_lbl.add_theme_font_size_override("font_size", 17)
		title_lbl.add_theme_color_override("font_color", accent.darkened(0.32))
		top.add_child(title_lbl)

		var h_lbl := Label.new()
		h_lbl.text = _format_hearts(hearts)
		h_lbl.add_theme_font_override("font", GameData.display_font)
		h_lbl.add_theme_font_size_override("font_size", 16)
		h_lbl.add_theme_color_override("font_color", Color(0.82, 0.28, 0.34))
		top.add_child(h_lbl)

		# Personality & Wishlist
		var p_lbl := Label.new()
		p_lbl.text = pers
		p_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_lbl.add_theme_font_size_override("font_size", 13)
		cv.add_child(p_lbl)

		var wish_names: Array[String] = []
		for wid in wishlist:
			wish_names.append(_product_name(str(wid)))
		var meta_lbl := Label.new()
		meta_lbl.text = "Lieblingspflanze: %s   |   Wunschliste: %s" % [_product_name(fav_id), ", ".join(wish_names)]
		meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", Color(0.34, 0.44, 0.32))
		cv.add_child(meta_lbl)

		# Action Row: Talk + Gift + Trade (3♥) + 5♥ Reward
		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 8)
		cv.add_child(act_row)

		var can_talk := nb_mgr.can_talk_today(nid, total_days)
		var btn_talk := _make_btn("Sprechen (+♥)" if can_talk else "Plaudern", Vector2(126, 30), "Mit %s sprechen (1× täglich Herz-Bonus)" % nb_name)
		btn_talk.add_theme_font_size_override("font_size", 13)
		btn_talk.pressed.connect(func() -> void:
			var res := nb_mgr.talk_to_neighbor(nid, _sim)
			if bool(res.get("ok", false)):
				_last_dialogue_speaker = "%s (%s)" % [nb_name, role]
				_last_dialogue_text = str(res.get("dialogue", ""))
				_last_dialogue_accent = accent
				var gain := float(res.get("heart_gain", 0.0))
				if gain > 0.0:
					toast_requested.emit("%s freut sich über das Gespräch! (+%.2f ♥)" % [nb_name, gain])
				neighbors_changed.emit()
				_refresh()
		)
		act_row.add_child(btn_talk)

		# Gift picker: prefer favorite, then wishlist, then any stocked item
		var best_gift_pid := ""
		var best_gift_label := ""
		if _sim.sandbox_mode:
			best_gift_pid = fav_id
			best_gift_label = _product_name(fav_id)
		else:
			if _sim.economy.get_stock_count(fav_id) > 0:
				best_gift_pid = fav_id
			else:
				for wid in wishlist:
					if _sim.economy.get_stock_count(str(wid)) > 0:
						best_gift_pid = str(wid)
						break
				if best_gift_pid == "" and not _sim.economy.inventory.is_empty():
					best_gift_pid = str(_sim.economy.inventory[0].get("product_id", ""))
			best_gift_label = _product_name(best_gift_pid) if best_gift_pid != "" else ""

		var can_gift := nb_mgr.can_gift_today(nid, total_days)
		var gift_btn_txt := "Heute beschenkt ✓"
		if can_gift:
			gift_btn_txt = ("Schenken: %s" % best_gift_label) if best_gift_pid != "" else "Lager leer (erst ernten)"
		var btn_gift := _make_btn(gift_btn_txt, Vector2(185, 30), "Ein Produkt aus deinem Lager verschenken (1× täglich)")
		btn_gift.add_theme_font_size_override("font_size", 12)
		btn_gift.disabled = not can_gift or best_gift_pid == ""
		var chosen_gift := best_gift_pid
		btn_gift.pressed.connect(func() -> void:
			var res := nb_mgr.gift_to_neighbor(nid, chosen_gift, _sim)
			if bool(res.get("ok", false)):
				_last_dialogue_speaker = "%s — %s" % [nb_name, str(res.get("tier_label", "Geschenk"))]
				_last_dialogue_text = str(res.get("reaction", ""))
				_last_dialogue_accent = accent
				toast_requested.emit("%s: +%.2f ♥ (%s)" % [nb_name, float(res.get("heart_gain", 0.0)), str(res.get("tier_label", ""))])
				neighbors_changed.emit()
				_refresh()
			else:
				toast_requested.emit(str(res.get("reason", "Schenken nicht möglich")))
		)
		act_row.add_child(btn_gift)

		# 3-Heart Trade button
		var tr: Dictionary = nb.get("trade", {})
		var tr_req: int = int(nb.get("trade_hearts", 3))
		var tr_label: String = str(tr.get("label", "Tausch"))
		var btn_trade := _make_btn("Tausch (ab %d ♥)" % tr_req if full_h < tr_req else "Tauschen (3 ♥)", Vector2(138, 30), tr_label)
		btn_trade.add_theme_font_size_override("font_size", 12)
		btn_trade.disabled = full_h < tr_req
		btn_trade.pressed.connect(func() -> void:
			var res := nb_mgr.execute_neighbor_trade(nid, _sim)
			if bool(res.get("ok", false)):
				toast_requested.emit(str(res.get("message", "Tausch abgeschlossen!")))
				neighbors_changed.emit()
				_refresh()
			else:
				AudioManager.play_sfx("error")
				toast_requested.emit(str(res.get("reason", "Tausch nicht möglich")))
		)
		act_row.add_child(btn_trade)

		# 5-Heart One-Time Reward button
		var rew: Dictionary = nb.get("max_reward", {})
		var rew_req: int = int(nb.get("max_reward_hearts", 5))
		var rew_txt := "5♥ Belohnung ✓" if reward_claimed else ("Belohnung (ab %d ♥)" % rew_req if full_h < rew_req else "5♥ Belohnung abholen!")
		var btn_rew := _make_btn(rew_txt, Vector2(165, 30), str(rew.get("description", "")))
		btn_rew.add_theme_font_size_override("font_size", 12)
		btn_rew.disabled = reward_claimed or full_h < rew_req
		if not btn_rew.disabled:
			btn_rew.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.98, 0.90, 0.66, 0.96), Color(0.80, 0.56, 0.20, 1.0), 10, 2, 10, 5))
		btn_rew.pressed.connect(func() -> void:
			var res := nb_mgr.claim_max_heart_reward(nid, _sim)
			if bool(res.get("ok", false)):
				toast_requested.emit("Belohnung erhalten: %s (+%d €, +%d Ruf)!" % [
					str(res.get("title", "")), int(res.get("money", 0)), int(round(float(res.get("reputation", 0.0))))
				])
				neighbors_changed.emit()
				_refresh()
			else:
				toast_requested.emit(str(res.get("reason", "")))
		)
		act_row.add_child(btn_rew)

		# Show trade hint cleanly below
		var tr_hint := Label.new()
		tr_hint.text = "Tausch (ab %d ♥): %s" % [tr_req, tr_label]
		tr_hint.add_theme_font_size_override("font_size", 11)
		tr_hint.add_theme_color_override("font_color", Color(0.42, 0.44, 0.40))
		cv.add_child(tr_hint)


# ==============================================================================
# TAB 2: DORF-PINNWAND (1–3 WECHSELNDE BESTELLUNGEN PRO WOCHE)
# ==============================================================================
func _build_pinnwand_tab() -> void:
	var nb_mgr := _sim.neighbors

	var hdr_card := _make_card(Color(0.97, 0.95, 0.88, 0.95), Color(0.76, 0.60, 0.42, 0.95))
	_content_box.add_child(hdr_card)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	hdr_card.add_child(hv)

	var htitle := Label.new()
	htitle.text = "Dorf-Pinnwand — Wochenbestellungen (Woche %d)" % (nb_mgr.pinnwand_week_index + 1)
	htitle.add_theme_font_override("font", GameData.display_font)
	htitle.add_theme_font_size_override("font_size", 18)
	htitle.add_theme_color_override("font_color", Color(0.42, 0.28, 0.16))
	hv.add_child(htitle)

	var hsub := Label.new()
	hsub.text = "Jeden Montag hängen 1–3 neue Bestellungen der Nachbarn an der Dorf-Pinnwand. Erfülle sie aus deinem Lager für gutes Geld, Ruf und Herz-Fortschritt!"
	hsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hsub.add_theme_font_size_override("font_size", 13)
	hv.add_child(hsub)

	if nb_mgr.pinnwand_orders.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Derzeit hängen keine offenen Bestellungen an der Pinnwand."
		_content_box.add_child(empty_lbl)
		return

	for ord in nb_mgr.pinnwand_orders:
		var oid: String = str(ord.get("id", ""))
		var nid: String = str(ord.get("neighbor_id", ""))
		var nb_def: Dictionary = GameData.get_neighbor(nid)
		var nb_name: String = str(nb_def.get("name", "Nachbar"))
		var pid: String = str(ord.get("product_id", ""))
		var qty: int = int(ord.get("qty", 1))
		var have: int = _sim.economy.get_stock_count(pid)
		var done: bool = bool(ord.get("completed", false))
		var rm: int = int(ord.get("reward_money", 90))
		var rh: float = float(ord.get("reward_hearts", 0.75))
		var rrep: float = float(ord.get("reward_reputation", 3.0))

		var card := _make_card(
			Color(0.92, 0.96, 0.90, 0.92) if done else Color(0.99, 0.97, 0.92, 0.95),
			Color(0.46, 0.72, 0.48, 0.95) if done else Color(0.80, 0.66, 0.46, 0.95)
		)
		_content_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		row.add_child(info)

		var t_lbl := Label.new()
		t_lbl.text = "%s  —  von %s" % [str(ord.get("title", "Bestellung")), nb_name]
		t_lbl.add_theme_font_override("font", GameData.display_font)
		t_lbl.add_theme_font_size_override("font_size", 16)
		info.add_child(t_lbl)

		var req_lbl := Label.new()
		req_lbl.text = "Gesucht: %d× %s   (Im Lager: %d)" % [qty, _product_name(pid), have]
		req_lbl.add_theme_font_size_override("font_size", 13)
		req_lbl.add_theme_color_override("font_color", Color(0.22, 0.50, 0.26) if (have >= qty or _sim.sandbox_mode) else Color(0.62, 0.30, 0.24))
		info.add_child(req_lbl)

		var rew_lbl := Label.new()
		rew_lbl.text = "Belohnung: +%d €  •  +%.2f ♥ (%s)  •  +%.0f Ruf" % [rm, rh, nb_name, rrep]
		rew_lbl.add_theme_font_size_override("font_size", 12)
		rew_lbl.add_theme_color_override("font_color", Color(0.58, 0.38, 0.14))
		info.add_child(rew_lbl)

		var btn := _make_btn("Erledigt ✓" if done else "Liefern", Vector2(124, 36))
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.disabled = done or (not _sim.sandbox_mode and have < qty)
		btn.pressed.connect(func() -> void:
			var res := nb_mgr.fulfill_pinnwand_order(oid, _sim)
			if bool(res.get("ok", false)):
				toast_requested.emit("Pinnwand-Bestellung geliefert! +%d € & +%.2f ♥ bei %s" % [
					int(res.get("money", 0)), float(res.get("hearts", 0.0)), str(res.get("neighbor_name", ""))
				])
				neighbors_changed.emit()
				_refresh()
			else:
				AudioManager.play_sfx("error")
				toast_requested.emit(str(res.get("reason", "Lieferung fehlgeschlagen")))
		)
		row.add_child(btn)


# ==============================================================================
# TAB 3: GARTENCAFÉ (6 REZEPTE AUS EIGENER ERNTE, GÄSTE & TRINKGELD)
# ==============================================================================
func _build_cafe_tab() -> void:
	var nb_mgr := _sim.neighbors
	var built := nb_mgr.has_cafe_built(_sim)
	var tip_pct := int(round(nb_mgr.get_tip_rate(_sim.garden_stars) * 100.0))

	# Status Card
	var status_card := _make_card(Color(0.99, 0.96, 0.91, 0.96), Color(0.86, 0.58, 0.48, 0.95))
	_content_box.add_child(status_card)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	status_card.add_child(sv)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	sv.add_child(top)

	var st_title := Label.new()
	st_title.text = "Gartencafé — %s" % ("Im Garten aufgebaut ✓" if built else "Bauplan freigeschaltet (noch nicht gebaut)")
	st_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_title.add_theme_font_override("font", GameData.display_font)
	st_title.add_theme_font_size_override("font_size", 18)
	st_title.add_theme_color_override("font_color", Color(0.56, 0.28, 0.22))
	top.add_child(st_title)

	if not built:
		var btn_build := _make_btn("Gartencafé bauen (180 €)", Vector2(205, 34))
		btn_build.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.95, 0.84, 0.72, 0.96), Color(0.76, 0.46, 0.34, 1.0), 10, 2, 10, 6))
		btn_build.pressed.connect(func() -> void:
			visible = false
			jump_to_build_requested.emit("gartencafe")
		)
		top.add_child(btn_build)
	else:
		var btn_open := _make_btn("Café: Geöffnet ✓" if nb_mgr.cafe_open else "Café: Geschlossen", Vector2(170, 34), "An Öffnungstagen kommen Café-Gäste vorbei")
		btn_open.modulate = Color(0.80, 1.0, 0.82) if nb_mgr.cafe_open else Color(1.0, 0.88, 0.84)
		btn_open.pressed.connect(func() -> void:
			nb_mgr.cafe_open = not nb_mgr.cafe_open
			toast_requested.emit("Gartencafé ist jetzt %s." % ("geöffnet" if nb_mgr.cafe_open else "geschlossen"))
			neighbors_changed.emit()
			_refresh()
		)
		top.add_child(btn_open)

	var open_day_names: Array[String] = []
	for d in _sim.economy.open_days:
		open_day_names.append(EconomyManager.WEEKDAYS[clampi(int(d), 0, 6)].substr(0, 2))
	var open_days_str := ", ".join(open_day_names) if not open_day_names.is_empty() else "Keine (in Wirtschaft / Besuche einstellen)"

	var info_lbl := Label.new()
	info_lbl.text = "Öffnungstage: %s   •   Trinkgeld-Quote: +%d%% (steigt mit %.1f ★ Gartenbewertung)\nGesamtumsatz Café: %d € (%d bediente Gäste) — alle Einnahmen fließen direkt in deine Finanzübersicht." % [
		open_days_str, tip_pct, _sim.garden_stars, nb_mgr.total_cafe_revenue, nb_mgr.total_cafe_guests
	]
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 13)
	sv.add_child(info_lbl)

	# Last Café Day Report
	if not nb_mgr.last_cafe_report.is_empty():
		var rep := nb_mgr.last_cafe_report
		var rep_lbl := Label.new()
		rep_lbl.text = "Letzter Öffnungstag (%s): %d Gäste • %d € Umsatz + %d € Trinkgeld = %d €  (%s)" % [
			str(rep.get("date", "")),
			int(rep.get("guests", 0)),
			int(rep.get("base_revenue", 0)),
			int(rep.get("tips", 0)),
			int(rep.get("total_revenue", 0)),
			str(rep.get("note", "")),
		]
		rep_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rep_lbl.add_theme_font_size_override("font_size", 12)
		rep_lbl.add_theme_color_override("font_color", Color(0.24, 0.48, 0.28))
		sv.add_child(rep_lbl)

	# Menu Section (6 Recipes)
	var menu_hdr := Label.new()
	menu_hdr.text = "Speisekarte — 6 Rezepte aus eigener Ernte (Vorrat gesamt: %d Portionen)" % nb_mgr.get_total_cafe_portions()
	menu_hdr.add_theme_font_override("font", GameData.display_font)
	menu_hdr.add_theme_font_size_override("font_size", 16)
	_content_box.add_child(menu_hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	var cur_season: String = _sim.get_season_name()
	for r in GameData.cafe_recipes:
		var rid: String = str(r.get("id", ""))
		var rname: String = str(r.get("name", rid))
		var rcat: String = str(r.get("category", ""))
		var price: int = int(r.get("price", 18))
		var portions: int = int(r.get("portions", 2))
		var s_bonus: String = str(r.get("season_bonus", ""))
		var accent := Color.html(str(r.get("accent_color", "#8CB584")))
		var stocked: int = int(nb_mgr.cafe_menu_stock.get(rid, 0))
		var ings: Dictionary = r.get("ingredients", {})

		var card := _make_card(Color(0.99, 0.97, 0.93, 0.95), accent)
		grid.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var r_top := HBoxContainer.new()
		cv.add_child(r_top)

		var rl := Label.new()
		rl.text = "%s (%s)" % [rname, rcat]
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.add_theme_font_override("font", GameData.display_font)
		rl.add_theme_font_size_override("font_size", 15)
		rl.add_theme_color_override("font_color", accent.darkened(0.32))
		r_top.add_child(rl)

		var price_txt := "%d €" % price
		if s_bonus == cur_season:
			price_txt = "%d € (+15%% Saison!)" % int(round(float(price) * 1.15))
		var pl := Label.new()
		pl.text = price_txt
		pl.add_theme_font_override("font", GameData.display_font)
		pl.add_theme_font_size_override("font_size", 14)
		pl.add_theme_color_override("font_color", Color(0.56, 0.36, 0.14))
		r_top.add_child(pl)

		var desc := Label.new()
		desc.text = str(r.get("description", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		cv.add_child(desc)

		var ing_parts: Array[String] = []
		for pid in ings.keys():
			var need: int = int(ings[pid])
			var have: int = _sim.economy.get_stock_count(str(pid))
			ing_parts.append("%d× %s (%d)" % [need, _product_name(str(pid)), have])
		var il := Label.new()
		il.text = "Zutaten: %s  =  +%d Portionen" % [", ".join(ing_parts), portions]
		il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		il.add_theme_font_size_override("font_size", 12)
		il.add_theme_color_override("font_color", Color(0.30, 0.40, 0.30))
		cv.add_child(il)

		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 8)
		cv.add_child(foot)

		var st_lbl := Label.new()
		st_lbl.text = "Vorrätig: %d Port." % stocked
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_lbl.add_theme_font_override("font", GameData.display_font)
		st_lbl.add_theme_font_size_override("font_size", 13)
		st_lbl.add_theme_color_override("font_color", Color(0.22, 0.50, 0.26) if stocked > 0 else Color(0.55, 0.46, 0.42))
		foot.add_child(st_lbl)

		var chk := nb_mgr.can_prepare_cafe_recipe(rid, _sim)
		var btn_prep := _make_btn("Zubereiten", Vector2(108, 28), str(chk.get("reason", "Aus eigener Ernte zubereiten")))
		btn_prep.add_theme_font_size_override("font_size", 12)
		btn_prep.disabled = not bool(chk.get("ok", false))
		btn_prep.pressed.connect(func() -> void:
			var res := nb_mgr.prepare_cafe_recipe(rid, _sim)
			if bool(res.get("ok", false)):
				toast_requested.emit("%d× %s für die Café-Karte zubereitet!" % [int(res.get("portions", 1)), str(res.get("name", ""))])
				neighbors_changed.emit()
				_refresh()
			else:
				AudioManager.play_sfx("error")
				toast_requested.emit(str(res.get("reason", "Zubereitung fehlgeschlagen")))
		)
		foot.add_child(btn_prep)


# ==============================================================================
# TAB 4: JAHRESZEITEN-EVENTS (4 EVENTS / JAHR, ROSA = DEKO, FLORA = ESSEN)
# ==============================================================================
func _build_events_tab() -> void:
	var nb_mgr := _sim.neighbors
	var cur_season_idx: int = _sim.get_season_index()

	# Recent evaluation result banner
	if not _last_event_result.is_empty():
		var evr := _last_event_result
		var stars: int = int(evr.get("stars", 1))
		var star_str := "★".repeat(stars) + "☆".repeat(3 - stars)
		var res_card := _make_card(Color(0.97, 0.95, 0.84, 0.97), Color(0.84, 0.64, 0.24, 1.0))
		_content_box.add_child(res_card)
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 4)
		res_card.add_child(rv)

		var rt := Label.new()
		rt.text = "Ergebnis %s (Jahr %d):  %s  (%d / 3 Sterne)  —  +%d € • +%d Ruf" % [
			str(evr.get("name", "")),
			int(evr.get("year", 1)),
			star_str,
			stars,
			int(evr.get("reward_money", 0)),
			int(round(float(evr.get("reward_rep", 0.0)))),
		]
		rt.add_theme_font_override("font", GameData.display_font)
		rt.add_theme_font_size_override("font_size", 16)
		rt.add_theme_color_override("font_color", Color(0.56, 0.34, 0.10))
		rv.add_child(rt)

		var rosa_l := Label.new()
		rosa_l.text = "Rosa (Deko: %d/100): „%s“" % [int(evr.get("deco_score", 0)), str(evr.get("rosa_quote", ""))]
		rosa_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rosa_l.add_theme_font_size_override("font_size", 13)
		rosa_l.add_theme_color_override("font_color", Color(0.60, 0.28, 0.26))
		rv.add_child(rosa_l)

		var flora_l := Label.new()
		flora_l.text = "Flora (Essen: %d/100): „%s“" % [int(evr.get("food_score", 0)), str(evr.get("flora_quote", ""))]
		flora_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		flora_l.add_theme_font_size_override("font_size", 13)
		flora_l.add_theme_color_override("font_color", Color(0.22, 0.44, 0.26))
		rv.add_child(flora_l)

	var intro := Label.new()
	intro.text = "Aktuelle Jahreszeit: %s (Jahr %d). Jedes der 4 Jahreszeiten-Events kann einmal pro Jahr ausgerichtet werden. Rosa bewertet deine Deko, Flora das Essen aus deinem Gartencafé!" % [
		_sim.get_season_name(), _sim.year
	]
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 13)
	_content_box.add_child(intro)

	for ev in GameData.seasonal_events:
		var ev_id: String = str(ev.get("id", ""))
		var ev_name: String = str(ev.get("name", ev_id))
		var ev_sidx: int = int(ev.get("season_index", 0))
		var ev_sname: String = str(ev.get("season_name", ""))
		var accent := Color.html(str(ev.get("accent_color", "#88C77E")))
		var is_season_now := (ev_sidx == cur_season_idx)
		var already_hosted := nb_mgr.has_hosted_event_this_year(ev_id, _sim.year)
		var reqs := nb_mgr.evaluate_event_requirements(ev, _sim)

		var met_cnt := 0
		for r in reqs:
			if bool(r.get("met", false)):
				met_cnt += 1

		var card := _make_card(
			Color(0.95, 0.99, 0.93, 0.96) if is_season_now else Color(0.97, 0.96, 0.93, 0.88),
			accent if is_season_now else Color(0.76, 0.78, 0.74, 0.85)
		)
		_content_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var badge := "AKTUELLE SAISON" if is_season_now else ev_sname.to_upper()
		var tl := Label.new()
		tl.text = "[%s]  %s (%s)" % [badge, ev_name, ev_sname]
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", GameData.display_font)
		tl.add_theme_font_size_override("font_size", 17)
		tl.add_theme_color_override("font_color", accent.darkened(0.30))
		top.add_child(tl)

		var btn_txt := "Gefei­ert in J%d ✓" % _sim.year if already_hosted else ("Event ausrichten!" if is_season_now else "Nur im %s" % ev_sname)
		var btn_host := _make_btn(btn_txt, Vector2(165, 32))
		btn_host.disabled = already_hosted or not is_season_now or met_cnt < 2
		if not btn_host.disabled:
			btn_host.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.86, 0.96, 0.82, 0.96), Color(0.36, 0.68, 0.40, 1.0), 10, 2, 10, 5))
		btn_host.pressed.connect(func() -> void:
			var res := nb_mgr.host_seasonal_event(ev_id, _sim)
			if bool(res.get("ok", false)):
				_last_event_result = res.get("result", {})
				toast_requested.emit("%s gefeiert! %d ★ — +%d € & +%d Ruf!" % [
					ev_name,
					int(_last_event_result.get("stars", 1)),
					int(_last_event_result.get("reward_money", 0)),
					int(round(float(_last_event_result.get("reward_rep", 0.0)))),
				])
				neighbors_changed.emit()
				_refresh()
			else:
				AudioManager.play_sfx("error")
				toast_requested.emit(str(res.get("reason", "Event kann noch nicht starten")))
		)
		top.add_child(btn_host)

		var dl := Label.new()
		dl.text = str(ev.get("description", ""))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 13)
		cv.add_child(dl)

		for r in reqs:
			var is_m: bool = bool(r.get("met", false))
			var rl := Label.new()
			rl.text = "%s %s (%d/%d)" % ["✓" if is_m else "○", str(r.get("label", "")), int(r.get("current", 0)), int(r.get("target", 1))]
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.add_theme_font_size_override("font_size", 12)
			rl.add_theme_color_override("font_color", Color(0.22, 0.52, 0.26) if is_m else Color(0.46, 0.34, 0.28))
			cv.add_child(rl)

		var rews: Dictionary = ev.get("rewards", {})
		var r1: Dictionary = rews.get("1", {})
		var r3: Dictionary = rews.get("3", {})
		var rew_l := Label.new()
		rew_l.text = "Belohnung (1–3 ★): %d–%d €  •  +%d–%d Ruf  •  +0,25 ♥ bei allen Nachbarn  (mind. 2 Anforderungen nötig)" % [
			int(r1.get("money", 150)), int(r3.get("money", 450)),
			int(round(float(r1.get("reputation", 5.0)))), int(round(float(r3.get("reputation", 18.0)))),
		]
		rew_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rew_l.add_theme_font_size_override("font_size", 11)
		rew_l.add_theme_color_override("font_color", Color(0.54, 0.36, 0.14))
		cv.add_child(rew_l)

	# Past Events History
	if not nb_mgr.event_history.is_empty():
		var h_lbl := Label.new()
		h_lbl.text = "Vergangene Feste"
		h_lbl.add_theme_font_override("font", GameData.display_font)
		h_lbl.add_theme_font_size_override("font_size", 15)
		_content_box.add_child(h_lbl)

		for h in nb_mgr.event_history:
			var st_n: int = int(h.get("stars", 1))
			var line := Label.new()
			line.text = "• Jahr %d — %s (%s): %s  (Deko %d • Essen %d • +%d €)" % [
				int(h.get("year", 1)),
				str(h.get("name", "")),
				str(h.get("season_name", "")),
				"★".repeat(st_n) + "☆".repeat(3 - st_n),
				int(h.get("deco_score", 0)),
				int(h.get("food_score", 0)),
				int(h.get("reward_money", 0)),
			]
			line.add_theme_font_size_override("font_size", 12)
			_content_box.add_child(line)
