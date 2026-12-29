class_name EconomyUI
extends CenterContainer
## Unified Glassmorphism Economy Hub Modal with 6 tabs:
## 1) Wochenmarkt & Lager (+ 8-week price chart)
## 2) Verarbeitung (Stations, Upgrades 1-3, Recipes)
## 3) Besuche & Hofladen (Open days, ticket price, evening, reputation, reviews)
## 4) Kosten & Wartung (Running costs, helpers, object maintenance)
## 5) Finanzen & Bank (Ledger, monthly/yearly bar chart, Gartenbank loans)
## 6) Fortschritt & Schau (Level unlocks, 0-5★ rating, Garden value, Gartenschau)

signal economy_changed()
signal jump_to_build_requested(object_id: String)
signal toast_requested(msg: String)

var _panel: PanelContainer
var _tab_btns: Dictionary = {}
var _active_tab: String = "market"
var _content_box: VBoxContainer
var _selected_chart_product: String = "erdbeere"
var _finance_chart_mode: String = "monthly" # "monthly" or "yearly"
var _sim: GardenSimulation


class PriceChartControl extends Control:
	var values: Array = []
	var title_text: String = ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.96, 0.98, 0.94, 0.92), true)
		draw_rect(r, Color(0.70, 0.80, 0.68, 0.95), false, 2.0)

		var font := GameData.body_font
		draw_string(font, Vector2(10, 18), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.20, 0.30, 0.22))

		if values.is_empty():
			return

		var pad_l := 42.0
		var pad_r := 14.0
		var pad_t := 26.0
		var pad_b := 22.0
		var plot_w := maxf(20.0, size.x - pad_l - pad_r)
		var plot_h := maxf(20.0, size.y - pad_t - pad_b)

		var min_v := 999999.0
		var max_v := 1.0
		for v in values:
			var fv := float(v)
			min_v = minf(min_v, fv)
			max_v = maxf(max_v, fv)
		min_v = maxf(0.0, floor(min_v * 0.85))
		max_v = maxf(min_v + 10.0, ceil(max_v * 1.12))

		# Grid lines
		for i in range(3):
			var frac := float(i) / 2.0
			var gy := pad_t + plot_h * (1.0 - frac)
			draw_line(Vector2(pad_l, gy), Vector2(pad_l + plot_w, gy), Color(0.78, 0.84, 0.76, 0.7), 1.0)
			var val_lbl := "%d€" % int(round(lerpf(min_v, max_v, frac)))
			draw_string(font, Vector2(4, gy + 4), val_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.32, 0.40, 0.32))

		var pts: PackedVector2Array = []
		var n := values.size()
		for i in range(n):
			var x := pad_l + (plot_w * float(i) / float(maxi(1, n - 1)))
			var norm := clampf((float(values[i]) - min_v) / (max_v - min_v), 0.0, 1.0)
			var y := pad_t + plot_h * (1.0 - norm)
			pts.append(Vector2(x, y))
			draw_string(font, Vector2(x - 10, size.y - 5), "W%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.36, 0.42, 0.36))

		if pts.size() >= 2:
			draw_polyline(pts, Color(0.32, 0.62, 0.38, 1.0), 3.0, true)
		for p in pts:
			draw_circle(p, 4.5, Color(0.86, 0.46, 0.36, 1.0))
			draw_circle(p, 2.2, Color(1, 1, 1, 1))


class FinanceChartControl extends Control:
	var bars: Array[Dictionary] = [] # {label, income, expense, profit}
	var chart_title: String = ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.96, 0.98, 0.94, 0.92), true)
		draw_rect(r, Color(0.70, 0.80, 0.68, 0.95), false, 2.0)

		var font := GameData.body_font
		draw_string(font, Vector2(10, 18), chart_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.20, 0.30, 0.22))

		# Legend
		draw_rect(Rect2(size.x - 245, 7, 10, 10), Color(0.36, 0.68, 0.42))
		draw_string(font, Vector2(size.x - 231, 17), "Einnahmen", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.3, 0.2))
		draw_rect(Rect2(size.x - 160, 7, 10, 10), Color(0.84, 0.42, 0.38))
		draw_string(font, Vector2(size.x - 146, 17), "Ausgaben", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.3, 0.2))
		draw_rect(Rect2(size.x - 80, 7, 10, 10), Color(0.88, 0.68, 0.24))
		draw_string(font, Vector2(size.x - 66, 17), "Gewinn", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.3, 0.2))

		if bars.is_empty():
			draw_string(font, Vector2(20, size.y * 0.55), "Noch keine Buchungsdaten vorhanden.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.45, 0.48, 0.44))
			return

		var pad_l := 48.0
		var pad_r := 14.0
		var pad_t := 28.0
		var pad_b := 24.0
		var plot_w := maxf(20.0, size.x - pad_l - pad_r)
		var plot_h := maxf(20.0, size.y - pad_t - pad_b)

		var max_v := 100.0
		for b in bars:
			max_v = maxf(max_v, float(b.get("income", 0)))
			max_v = maxf(max_v, float(b.get("expense", 0)))
			max_v = maxf(max_v, absf(float(b.get("profit", 0))))
		max_v = ceil(max_v / 50.0) * 50.0

		for i in range(3):
			var frac := float(i) / 2.0
			var gy := pad_t + plot_h * (1.0 - frac)
			draw_line(Vector2(pad_l, gy), Vector2(pad_l + plot_w, gy), Color(0.78, 0.84, 0.76, 0.7), 1.0)
			draw_string(font, Vector2(4, gy + 4), "%d€" % int(round(max_v * frac)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.32, 0.40, 0.32))

		var n := bars.size()
		var group_w := plot_w / float(maxi(1, n))
		var bar_w := clampf(group_w * 0.24, 8.0, 26.0)
		var base_y := pad_t + plot_h

		for i in range(n):
			var b: Dictionary = bars[i]
			var cx := pad_l + group_w * (float(i) + 0.5)
			var inc_h := (float(b.get("income", 0)) / max_v) * plot_h
			var exp_h := (float(b.get("expense", 0)) / max_v) * plot_h
			var prof_v := float(b.get("profit", 0))
			var prof_h := (absf(prof_v) / max_v) * plot_h

			draw_rect(Rect2(cx - bar_w * 1.55, base_y - inc_h, bar_w, inc_h), Color(0.36, 0.68, 0.42, 0.92), true)
			draw_rect(Rect2(cx - bar_w * 0.5, base_y - exp_h, bar_w, exp_h), Color(0.84, 0.42, 0.38, 0.92), true)
			var p_col := Color(0.88, 0.68, 0.24, 0.95) if prof_v >= 0.0 else Color(0.65, 0.26, 0.26, 0.95)
			draw_rect(Rect2(cx + bar_w * 0.55, base_y - prof_h, bar_w, prof_h), p_col, true)
			draw_string(font, Vector2(cx - 22, size.y - 6), str(b.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.28, 0.34, 0.28))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_shell()


func _make_btn(text: String, min_sz: Vector2 = Vector2(0, 30), tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_sz
	if tip != "":
		b.tooltip_text = tip
	b.pressed.connect(func() -> void: AudioManager.play_sfx("click"))
	return b


func _build_shell() -> void:
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(900, 560)
	_panel.add_theme_stylebox_override("panel", GameData.make_glass_style(Color(0.99, 0.97, 0.93, 0.97), Color(0.64, 0.78, 0.60, 1.0), 20, 3, 18, 14))
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "Gartenwirtschaft & Hofladen"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameData.display_font)
	title.add_theme_font_size_override("font_size", 24)
	hdr.add_child(title)

	var btn_close := _make_btn("Schließen (W)", Vector2(126, 34))
	btn_close.pressed.connect(func() -> void:
		AudioManager.play_sfx("menu_close")
		visible = false
	)
	hdr.add_child(btn_close)

	# Tabs row
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	vbox.add_child(tab_row)

	var tabs := [
		["market", "Wochenmarkt & Lager"],
		["processing", "Verarbeitung"],
		["visitors", "Besuche & Hofladen"],
		["costs", "Kosten & Wartung"],
		["finance", "Finanzen & Bank"],
		["progress", "Fortschritt & Schau"],
	]
	for pair in tabs:
		var tkey: String = pair[0]
		var tlbl: String = pair[1]
		var b := _make_btn(tlbl, Vector2(0, 32))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void:
			AudioManager.play_sfx("tab")
			_active_tab = tkey
			refresh(_sim)
		)
		tab_row.add_child(b)
		_tab_btns[tkey] = b

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_box)


func open_tab(sim: GardenSimulation, tab_key: String = "") -> void:
	_sim = sim
	if tab_key != "":
		_active_tab = tab_key
	visible = true
	AudioManager.play_sfx("menu_open")
	refresh(sim)


func toggle_modal(sim: GardenSimulation) -> void:
	if visible:
		AudioManager.play_sfx("menu_close")
		visible = false
	else:
		open_tab(sim, _active_tab)


func refresh(sim: GardenSimulation) -> void:
	_sim = sim
	if _sim == null or _content_box == null:
		return

	for k in _tab_btns.keys():
		var b: Button = _tab_btns[k]
		b.modulate = Color(0.76, 1.0, 0.78) if k == _active_tab else Color(1, 1, 1)

	for c in _content_box.get_children():
		c.queue_free()

	match _active_tab:
		"market": _build_market_tab()
		"processing": _build_processing_tab()
		"visitors": _build_visitors_tab()
		"costs": _build_costs_tab()
		"finance": _build_finance_tab()
		"progress": _build_progress_tab()


func _make_card(bg: Color = Color(0.95, 0.98, 0.93, 0.92), bd: Color = Color(0.72, 0.83, 0.69, 0.92)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", GameData.make_glass_style(bg, bd, 12, 2, 12, 10))
	return p


func _make_section_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", GameData.display_font)
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(0.20, 0.34, 0.22))
	return l


# ==============================================================================
# TAB 1: WOCHENMARKT & LAGER
# ==============================================================================
func _build_market_tab() -> void:
	var eco := _sim.economy
	var on_market := _sim.is_market_day()
	var days_left := eco.days_until_market(_sim.get_total_days())

	# Status banner
	var banner := _make_card(
		Color(0.89, 0.96, 0.87, 0.96) if on_market else Color(0.98, 0.95, 0.89, 0.94),
		Color(0.42, 0.70, 0.44, 0.96) if on_market else Color(0.84, 0.70, 0.50, 0.92)
	)
	_content_box.add_child(banner)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	banner.add_child(bh)

	var b_lbl := Label.new()
	b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if on_market:
		b_lbl.text = "HEUTE IST SAMSTAG – WOCHENMARKT GEÖFFNET! Verkaufe deine Waren zu vollen dynamischen Marktpreisen (inkl. Qualitäts-, Bio- & Seltenheitsbonus)."
	else:
		b_lbl.text = "Heute ist %s. Der Wochenmarkt öffnet jeden Samstag (noch %d Tag%s). Unter der Woche ist ein Direktverkauf zu 72 %% möglich." % [
			_sim.get_weekday_name(), days_left, "" if days_left == 1 else "e"
		]
	bh.add_child(b_lbl)

	if on_market:
		var btn_all := _make_btn("Alles am Markt verkaufen", Vector2(190, 34))
		btn_all.add_theme_stylebox_override("normal", GameData.make_glass_style(Color(0.46, 0.70, 0.46, 0.95), Color(0.30, 0.52, 0.32, 1.0), 10, 2, 10, 6))
		btn_all.add_theme_color_override("font_color", Color(1, 1, 1))
		btn_all.pressed.connect(func() -> void:
			var r := eco.sell_all_at_market(_sim.get_total_days(), _sim.get_season_index(), _sim.get_date_label())
			if bool(r.get("ok", false)):
				_sim.earn_money(int(r["revenue"]))
				toast_requested.emit("Wochenmarkt: %d Artikel für +%d € verkauft!" % [int(r["count"]), int(r["revenue"])])
				economy_changed.emit()
				refresh(_sim)
			else:
				toast_requested.emit(str(r.get("reason", "")))
		)
		bh.add_child(btn_all)
	else:
		var btn_jump := _make_btn("Bis Samstag vorspulen", Vector2(175, 34), "Spult tageweise bis zum nächsten Wochenmarkt-Samstag vor")
		btn_jump.pressed.connect(func() -> void:
			var adv := _sim.advance_to_next_market_day()
			toast_requested.emit("%d Tag(e) vorgespult – Willkommen auf dem Samstags-Wochenmarkt!" % adv)
			economy_changed.emit()
			refresh(_sim)
		)
		bh.add_child(btn_jump)

	# Active Market Event banner
	if not eco.active_event.is_empty():
		var ev_card := _make_card(Color(0.99, 0.93, 0.84, 0.96), Color(0.88, 0.58, 0.28, 0.95))
		_content_box.add_child(ev_card)
		var ev_l := Label.new()
		ev_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ev_l.text = "MARKTEREIGNIS (%d Woche(n) aktiv): %s — %s (Preis ×%.2f)" % [
			eco.event_weeks_left,
			str(eco.active_event.get("title", "")),
			str(eco.active_event.get("description", "")),
			float(eco.active_event.get("multiplier", 1.0)),
		]
		ev_card.add_child(ev_l)

	# Split: Left = Lager, Right = Preisdiagramm & Marktpreise
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	_content_box.add_child(split)

	# Left: Lager
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 6)
	split.add_child(left_v)

	left_v.add_child(_make_section_lbl("Dein Lager (%d Posten)" % eco.inventory.size()))
	if eco.inventory.is_empty():
		var empty_c := _make_card()
		var el := Label.new()
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.text = "Dein Lager ist noch leer. Ernte reife Pflanzen oder verarbeite Zutaten in einer Station!"
		empty_c.add_child(el)
		left_v.add_child(empty_c)
	else:
		for batch in eco.inventory:
			var bid: int = int(batch["id"])
			var pid: String = str(batch["product_id"])
			var pdef: Dictionary = GameData.get_product(pid)
			var q_idx: int = int(batch.get("quality", 0))
			var unit_p: int = eco.calculate_batch_unit_price(batch, false, false)
			var shelf_l: int = int(batch.get("shelf_days_left", 1))
			var tags: Array[String] = [EconomyManager.QUALITY_NAMES[q_idx]]
			if bool(batch.get("is_organic", true)):
				tags.append("Bio +25%")
			if bool(batch.get("is_heirloom", false)):
				tags.append("Alte Sorte +30%")

			var card := _make_card(
				Color(0.99, 0.93, 0.90, 0.95) if shelf_l <= 2 else Color(0.96, 0.98, 0.94, 0.94),
				Color(0.86, 0.45, 0.36, 0.95) if shelf_l <= 2 else Color(0.72, 0.82, 0.68, 0.9)
			)
			left_v.add_child(card)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			card.add_child(row)

			var info := Label.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_theme_font_size_override("font_size", 13)
			info.text = "%dx %s [%s]\nHaltbarkeit: %d Tage • Marktwert: %d €/Stk" % [
				int(batch["qty"]), str(pdef.get("name", pid)), ", ".join(tags), shelf_l, unit_p
			]
			row.add_child(info)

			var btn_sell := _make_btn("Verkaufen" if on_market else "Direkt (-28%)", Vector2(108, 30))
			btn_sell.add_theme_font_size_override("font_size", 12)
			btn_sell.pressed.connect(func() -> void:
				var res := eco.sell_batch_at_market(bid, _sim.get_total_days(), _sim.get_season_index(), _sim.get_date_label(), not on_market)
				if bool(res.get("ok", false)):
					_sim.earn_money(int(res["revenue"]))
					toast_requested.emit("%dx %s verkauft (+%d €)!" % [int(res["qty"]), str(res["name"]), int(res["revenue"])])
					economy_changed.emit()
					refresh(_sim)
				else:
					toast_requested.emit(str(res.get("reason", "")))
			)
			row.add_child(btn_sell)

	# Right: Price Chart + Dynamic Market Table
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 6)
	split.add_child(right_v)

	right_v.add_child(_make_section_lbl("Preisdiagramm (letzte Wochen)"))
	var chart := PriceChartControl.new()
	chart.custom_minimum_size = Vector2(360, 145)
	var sel_pdef: Dictionary = GameData.get_product(_selected_chart_product)
	chart.title_text = "%s — Aktuell: %d € (Nachfrage: %d%%)" % [
		str(sel_pdef.get("name", _selected_chart_product)),
		eco.get_market_price(_selected_chart_product),
		int(round(float(eco.demand_factors.get(_selected_chart_product, 1.0)) * 100.0)),
	]
	chart.values = eco.price_history.get(_selected_chart_product, [30, 32, 35])
	right_v.add_child(chart)

	right_v.add_child(_make_section_lbl("Aktuelle Marktpreise (%s)" % _sim.get_season_name()))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	right_v.add_child(grid)

	for p in GameData.products:
		var pid: String = str(p.get("id", ""))
		var cur_p: int = eco.get_market_price(pid)
		var base_p: int = int(p.get("base_price", 30))
		var trend := "▲" if cur_p > int(round(base_p * 1.08)) else ("▼" if cur_p < int(round(base_p * 0.92)) else "•")
		var b := _make_btn("%s %s: %d €" % [trend, str(p.get("name", pid)), cur_p], Vector2(0, 26), "Klick für Preisdiagramm")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 12)
		b.modulate = Color(0.80, 1.0, 0.82) if pid == _selected_chart_product else Color(1, 1, 1)
		b.pressed.connect(func() -> void:
			_selected_chart_product = pid
			refresh(_sim)
		)
		grid.add_child(b)


# ==============================================================================
# TAB 2: VERARBEITUNG
# ==============================================================================
func _build_processing_tab() -> void:
	var eco := _sim.economy
	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.text = "Verarbeitete Produkte sind deutlich länger haltbar, erzielen höhere Marktpreise und verkaufen sich im Hofladen an Gartenbesucher! Baue Stationen im Bau-Modus (Kategorie „Verarbeitung“) und verbessere sie bis Stufe 3."
	_content_box.add_child(intro)

	if eco.stations.is_empty():
		var empty_c := _make_card(Color(0.98, 0.95, 0.90, 0.94), Color(0.84, 0.68, 0.56, 0.92))
		_content_box.add_child(empty_c)
		var ev := VBoxContainer.new()
		ev.add_theme_constant_override("separation", 8)
		empty_c.add_child(ev)
		var el := Label.new()
		el.text = "Du hast noch keine Verarbeitungsstation im Garten gebaut. Wähle eine Station zum direkten Bauen:"
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ev.add_child(el)
		var brow := HFlowContainer.new()
		brow.add_theme_constant_override("h_separation", 8)
		brow.add_theme_constant_override("v_separation", 6)
		ev.add_child(brow)
		for st_id in ["gartenkueche", "aussenkueche", "kraeutertrockner", "saftpresse", "bienenstock", "huehnerstall", "bindetisch", "anzuchtbereich"]:
			var odef: Dictionary = GameData.get_object(st_id)
			var req_l: int = int(odef.get("unlock_level", 1))
			var unlocked := _sim.is_object_unlocked(st_id)
			var btn := _make_btn("%s (%d €%s)" % [str(odef.get("name", st_id)), int(odef.get("price", 0)), "" if unlocked else " • Lvl %d" % req_l], Vector2(0, 32))
			btn.disabled = not unlocked
			var sid_copy: String = st_id
			btn.pressed.connect(func() -> void:
				visible = false
				jump_to_build_requested.emit(sid_copy)
			)
			brow.add_child(btn)
		return

	# List each placed station
	for tile_key in eco.stations.keys():
		var st: Dictionary = eco.stations[tile_key]
		var st_id: String = str(st.get("station_id", ""))
		var st_lvl: int = int(st.get("level", 1))
		var odef: Dictionary = GameData.get_object(st_id)
		var cap: int = eco.get_station_capacity(st_lvl)
		var spd: float = eco.get_station_speed_mult(st_lvl)
		var jobs: Array = st.get("jobs", [])

		var card := _make_card()
		_content_box.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)

		var tl := Label.new()
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_override("font", GameData.display_font)
		tl.add_theme_font_size_override("font_size", 16)
		tl.text = "%s — Stufe %d/3 (Tempo ×%.2f • Kapazität %d/%d)" % [str(odef.get("name", st_id)), st_lvl, spd, jobs.size(), cap]
		top.add_child(tl)

		if st_lvl < 3:
			var up_cost: int = eco.get_station_upgrade_cost(tile_key)
			var btn_up := _make_btn("Ausbauen Stufe %d (%d €)" % [st_lvl + 1, up_cost], Vector2(180, 28))
			btn_up.add_theme_font_size_override("font_size", 12)
			var tk_copy: String = tile_key
			btn_up.pressed.connect(func() -> void:
				var res := eco.upgrade_station(tk_copy, _sim.money, _sim.sandbox_mode, _sim.get_date_label())
				if bool(res.get("ok", false)):
					_sim.spend_money(int(res["cost"]))
					_sim.recalculate_sun_and_rating()
					toast_requested.emit("%s auf Stufe %d ausgebaut!" % [str(odef.get("name", st_id)), int(res["new_level"])])
					economy_changed.emit()
					refresh(_sim)
				else:
					toast_requested.emit(str(res.get("reason", "")))
			)
			top.add_child(btn_up)

		# Active jobs progress
		for job in jobs:
			var rdef: Dictionary = GameData.get_recipe(str(job["recipe_id"]))
			var pct := clampf(float(job["progress_hours"]) / maxf(0.1, float(job["total_hours"])), 0.0, 1.0)
			var jrow := HBoxContainer.new()
			jrow.add_theme_constant_override("separation", 8)
			var jl := Label.new()
			jl.text = "In Arbeit: %s (%d%%)" % [str(rdef.get("name", "")), int(round(pct * 100.0))]
			jl.add_theme_font_size_override("font_size", 13)
			jrow.add_child(jl)
			var pb := ProgressBar.new()
			pb.custom_minimum_size = Vector2(180, 14)
			pb.max_value = 100.0
			pb.value = pct * 100.0
			pb.show_percentage = false
			pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			jrow.add_child(pb)
			cv.add_child(jrow)

		# Recipes for this station
		var rec_list := GameData.get_recipes_for_station(st_id)
		var rgrid := HFlowContainer.new()
		rgrid.add_theme_constant_override("h_separation", 8)
		rgrid.add_theme_constant_override("v_separation", 6)
		cv.add_child(rgrid)
		for rec in rec_list:
			var rid: String = str(rec["id"])
			var req_l: int = int(rec.get("unlock_level", 1))
			var inputs: Dictionary = rec.get("inputs", {})
			var in_parts: Array[String] = []
			var has_all := true
			for ipid in inputs.keys():
				var need: int = int(inputs[ipid])
				var have: int = eco.get_stock_count(str(ipid))
				if have < need:
					has_all = false
				var ipdef: Dictionary = GameData.get_product(str(ipid))
				in_parts.append("%d/%d %s" % [have, need, str(ipdef.get("name", ipid))])
			var in_txt := "Ohne Zutaten" if in_parts.is_empty() else ", ".join(in_parts)
			var out_p: Dictionary = GameData.get_product(str(rec.get("output_product_id", "")))
			var btn_r := _make_btn(
				"%s (%s) => %dx %s (%d €)" % [
					str(rec.get("name", rid)), in_txt, int(rec.get("output_qty", 1)),
					str(out_p.get("name", "")), eco.get_market_price(str(rec.get("output_product_id", "")))
				],
				Vector2(0, 30),
				str(rec.get("description", ""))
			)
			btn_r.add_theme_font_size_override("font_size", 12)
			btn_r.disabled = (not _sim.sandbox_mode and _sim.level < req_l) or not has_all or jobs.size() >= cap
			var tk_copy2: String = tile_key
			btn_r.pressed.connect(func() -> void:
				var res := eco.start_recipe(tk_copy2, rid, _sim.level, _sim.sandbox_mode)
				if bool(res.get("ok", false)):
					if str(res.get("station_id", "")) == "aussenkueche" and _sim.has_method("notify_grill_started"):
						_sim.notify_grill_started(rid)
					toast_requested.emit("Gestartet: %s" % str(res["recipe_name"]))
					economy_changed.emit()
					refresh(_sim)
				else:
					toast_requested.emit(str(res.get("reason", "")))
			)
			rgrid.add_child(btn_r)


# ==============================================================================
# TAB 3: BESUCHE & HOFLADEN
# ==============================================================================
func _build_visitors_tab() -> void:
	var eco := _sim.economy

	# Reputation & settings card
	var top_c := _make_card()
	_content_box.add_child(top_c)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	top_c.add_child(tv)

	var rep_row := HBoxContainer.new()
	rep_row.add_theme_constant_override("separation", 10)
	tv.add_child(rep_row)
	var rl := Label.new()
	rl.add_theme_font_override("font", GameData.display_font)
	rl.add_theme_font_size_override("font_size", 16)
	rl.text = "Garten-Ruf: %.0f / 100 (+%d%% Preise & mehr Besucher)" % [eco.reputation, int(round((eco.reputation / 100.0) * 18.0))]
	rep_row.add_child(rl)
	var rep_pb := ProgressBar.new()
	rep_pb.custom_minimum_size = Vector2(220, 18)
	rep_pb.max_value = 100.0
	rep_pb.value = eco.reputation
	rep_pb.show_percentage = false
	rep_pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rep_row.add_child(rep_pb)

	# Open days selector
	var od_row := HBoxContainer.new()
	od_row.add_theme_constant_override("separation", 6)
	tv.add_child(od_row)
	var od_lbl := Label.new()
	od_lbl.text = "Öffnungstage:"
	od_row.add_child(od_lbl)
	var short_days := ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
	for d_idx in range(7):
		var is_open := eco.open_days.has(d_idx)
		var bd := _make_btn(short_days[d_idx], Vector2(46, 30))
		bd.modulate = Color(0.74, 1.0, 0.76) if is_open else Color(1, 1, 1)
		var idx_copy := d_idx
		bd.pressed.connect(func() -> void:
			if eco.open_days.has(idx_copy):
				eco.open_days.erase(idx_copy)
			else:
				eco.open_days.append(idx_copy)
			economy_changed.emit()
			refresh(_sim)
		)
		od_row.add_child(bd)

	# Ticket price & toggles
	var pr_row := HBoxContainer.new()
	pr_row.add_theme_constant_override("separation", 8)
	tv.add_child(pr_row)
	var fair_est: int = int(round(4.0 + _sim.garden_stars * 2.4 + (eco.reputation / 100.0) * 3.5))
	var pl := Label.new()
	pl.text = "Eintrittspreis: %d € (Fair für %.1f★: ca. %d €)" % [eco.ticket_price, _sim.garden_stars, fair_est]
	pr_row.add_child(pl)

	var btn_minus := _make_btn("-2 €", Vector2(54, 28))
	btn_minus.pressed.connect(func() -> void:
		eco.ticket_price = maxi(0, eco.ticket_price - 2)
		refresh(_sim)
	)
	pr_row.add_child(btn_minus)

	var btn_plus := _make_btn("+2 €", Vector2(54, 28))
	btn_plus.pressed.connect(func() -> void:
		eco.ticket_price = mini(40, eco.ticket_price + 2)
		refresh(_sim)
	)
	pr_row.add_child(btn_plus)

	var btn_eve := _make_btn("Abendöffnung: %s" % ("An" if eco.evening_open else "Aus"), Vector2(150, 28), "Mit mind. 2 Lichtquellen +25% Besucher & höhere Zufriedenheit!")
	btn_eve.modulate = Color(0.82, 0.96, 1.0) if eco.evening_open else Color(1, 1, 1)
	btn_eve.pressed.connect(func() -> void:
		eco.evening_open = not eco.evening_open
		refresh(_sim)
	)
	pr_row.add_child(btn_eve)

	var btn_shop := _make_btn("Hofladen-Verkauf: %s" % ("Aktiv" if eco.farm_shop_auto_sell else "Aus"), Vector2(170, 28), "Besucher kaufen automatisch verarbeitete Produkte aus dem Lager")
	btn_shop.modulate = Color(0.78, 1.0, 0.80) if eco.farm_shop_auto_sell else Color(1, 1, 1)
	btn_shop.pressed.connect(func() -> void:
		eco.farm_shop_auto_sell = not eco.farm_shop_auto_sell
		refresh(_sim)
	)
	pr_row.add_child(btn_shop)

	# Last visit report
	if not eco.last_visit_report.is_empty():
		var rep_c := _make_card(Color(0.92, 0.97, 0.91, 0.95), Color(0.48, 0.72, 0.50, 0.95))
		_content_box.add_child(rep_c)
		var r := eco.last_visit_report
		var rl2 := Label.new()
		rl2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl2.text = "Letzter Öffnungstag (%s): %d Besucher • Zufriedenheit: %d%% • Eintritt: +%d € • Hofladen: +%d € (%d Artikel) • Ruf: %+.1f" % [
			str(r.get("date", "")), int(r.get("visitors", 0)), int(r.get("satisfaction", 0)),
			int(r.get("ticket_rev", 0)), int(r.get("shop_rev", 0)), int(r.get("shop_items", 0)), float(r.get("rep_delta", 0.0))
		]
		rep_c.add_child(rl2)

	# Visitor reviews
	_content_box.add_child(_make_section_lbl("Gästebuch & Bewertungen"))
	if eco.reviews.is_empty():
		var rc := _make_card()
		var rl3 := Label.new()
		rl3.text = "Noch keine Besucherbewertungen. Sobald ein Öffnungstag stattfindet, hinterlassen deine Gäste hier Kommentare!"
		rl3.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rc.add_child(rl3)
		_content_box.add_child(rc)
	else:
		for rev in eco.reviews:
			var rc := _make_card(Color(0.99, 0.97, 0.93, 0.94), Color(0.84, 0.74, 0.62, 0.9))
			var rl3 := Label.new()
			rl3.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl3.add_theme_font_size_override("font_size", 13)
			var stars_s := "★".repeat(int(rev.get("stars", 3))) + "☆".repeat(5 - int(rev.get("stars", 3)))
			rl3.text = "%s (%s) %s\n„%s“" % [str(rev.get("author", "Gast")), str(rev.get("date", "")), stars_s, str(rev.get("text", ""))]
			rc.add_child(rl3)
			_content_box.add_child(rc)


# ==============================================================================
# TAB 4: KOSTEN & WARTUNG
# ==============================================================================
func _build_costs_tab() -> void:
	var eco := _sim.economy
	var est := eco.get_weekly_cost_estimate(_sim)
	var has_comp := eco.has_compost(_sim)

	var c_card := _make_card()
	_content_box.add_child(c_card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	c_card.add_child(cv)
	cv.add_child(_make_section_lbl("Laufende Betriebskosten (pro Woche / Nutzung)"))
	var cl := Label.new()
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.text = "• Wasser pro Gießvorgang: %d € (Regentonne spart 50 %%, Zisterne spart 85 %%)\n• Strom (Lichter, Teich, Stationen): %d €/Woche (Roh: %d €, Solar-Rabatt: %d %%)\n• Tierfutter (Hühnerstall): %d €/Woche\n• Dünger: %s\n• Gartenhelfer: %d €/Woche\n=> Geschätzte Wochenfixkosten: %d €/Woche" % [
		_sim.get_water_cost(),
		int(est["power"]), int(est["power_raw"]), int(round(float(est["power_discount"]) * 100.0)),
		int(est["feed"]),
		"Kostenloser Bio-Kompost aktiv!" if has_comp else "Kunstdünger 8 € (Baue einen Komposthaufen für kostenlosen Bio-Dünger!)",
		int(est["helpers"]),
		int(est["total"]),
	]
	cv.add_child(cl)

	# Optional Helpers
	var h_card := _make_card(Color(0.95, 0.97, 0.99, 0.94), Color(0.64, 0.78, 0.88, 0.92))
	_content_box.add_child(h_card)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 6)
	h_card.add_child(hv)
	hv.add_child(_make_section_lbl("Optionale Gartenhelfer (Wochenlohn)"))

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hv.add_child(hrow)

	var btn_hw := _make_btn(
		"Gießhilfe (%d €/Woche): %s" % [EconomyManager.HELPER_WATER_WAGE, "Aktiv" if eco.helper_watering else "Einstellen"],
		Vector2(280, 34),
		"Gießt automatisch jeden Tag alle durstigen Pflanzen"
	)
	btn_hw.modulate = Color(0.76, 1.0, 0.78) if eco.helper_watering else Color(1, 1, 1)
	btn_hw.pressed.connect(func() -> void:
		eco.helper_watering = not eco.helper_watering
		toast_requested.emit("Gießhilfe eingestellt!" if eco.helper_watering else "Gießhilfe abgemeldet.")
		refresh(_sim)
	)
	hrow.add_child(btn_hw)

	var btn_hc := _make_btn(
		"Kassierer (%d €/Woche): %s" % [EconomyManager.HELPER_CASHIER_WAGE, "Aktiv" if eco.helper_cashier else "Einstellen"],
		Vector2(280, 34),
		"+20 % mehr Besucher & Hofladen-Verkäufe am Öffnungstag"
	)
	btn_hc.modulate = Color(0.76, 1.0, 0.78) if eco.helper_cashier else Color(1, 1, 1)
	btn_hc.pressed.connect(func() -> void:
		eco.helper_cashier = not eco.helper_cashier
		toast_requested.emit("Kassierer für Öffnungstage eingestellt!" if eco.helper_cashier else "Kassierer abgemeldet.")
		refresh(_sim)
	)
	hrow.add_child(btn_hc)

	# Maintenance list
	var worn := eco.get_weathered_tiles(_sim)
	var m_hdr := HBoxContainer.new()
	_content_box.add_child(m_hdr)
	var ml := _make_section_lbl("Wartung & Pflege (%d Objekte pflegebedürftig)" % worn.size())
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_hdr.add_child(ml)

	if not worn.is_empty():
		var total_c := 0 if _sim.sandbox_mode else worn.size() * EconomyManager.MAINTENANCE_REPAIR_COST
		var btn_fix_all := _make_btn("Alle warten (%d €)" % total_c, Vector2(160, 32))
		btn_fix_all.pressed.connect(func() -> void:
			var res := _sim.maintain_all_objects()
			if bool(res.get("ok", false)):
				AudioManager.play_sfx("place_wood")
				toast_requested.emit("%d Gartenobjekte gepflegt & repariert!" % int(res["count"]))
				economy_changed.emit()
				refresh(_sim)
			else:
				toast_requested.emit(str(res.get("reason", "")))
		)
		m_hdr.add_child(btn_fix_all)

	if worn.is_empty():
		var ok_c := _make_card()
		var okl := Label.new()
		okl.text = "Alle Holzobjekte, Teiche und Wege sind in gepflegtem Zustand – volle Ästhetik!"
		ok_c.add_child(okl)
		_content_box.add_child(ok_c)
	else:
		for w in worn:
			var wc := _make_card(Color(0.99, 0.94, 0.90, 0.94), Color(0.84, 0.62, 0.48, 0.92))
			_content_box.add_child(wc)
			var wr := HBoxContainer.new()
			wc.add_child(wr)
			var wl := Label.new()
			wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			wl.text = "%s (Feld %d,%d) — Zustand: %d %%" % [str(w["name"]), int(w["gx"]), int(w["gz"]), int(round(float(w["condition"]) * 100.0))]
			wr.add_child(wl)
			var gx_c: int = int(w["gx"])
			var gz_c: int = int(w["gz"])
			var btn_fix := _make_btn("Warten (%d €)" % int(w["cost"]), Vector2(115, 28))
			btn_fix.pressed.connect(func() -> void:
				var r := _sim.maintain_tile(gx_c, gz_c)
				if bool(r.get("ok", false)):
					AudioManager.play_sfx("place_wood")
					toast_requested.emit("Objekt gepflegt!")
					economy_changed.emit()
					refresh(_sim)
				else:
					toast_requested.emit(str(r.get("reason", "")))
			)
			wr.add_child(btn_fix)


# ==============================================================================
# TAB 5: FINANZEN & GARTENBANK
# ==============================================================================
func _build_finance_tab() -> void:
	var eco := _sim.economy
	var yr := eco.get_yearly_summary()

	# Summary row + toggle
	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 10)
	_content_box.add_child(top_r)

	var sum_c := _make_card()
	sum_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_r.add_child(sum_c)
	var sl := Label.new()
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.text = "Kontostand: %s   •   Gartenwert: %d €   •   Jahresbilanz: +%d € Einnahmen / -%d € Ausgaben / %+d € Gewinn" % [
		"∞ € (Sandbox)" if _sim.sandbox_mode else ("%d €" % _sim.money),
		eco.garden_value, int(yr["income"]), int(yr["expense"]), int(yr["profit"])
	]
	sum_c.add_child(sl)

	var btn_mode := _make_btn("Ansicht: %s" % ("Monate" if _finance_chart_mode == "monthly" else "Jahr"), Vector2(140, 34))
	btn_mode.pressed.connect(func() -> void:
		_finance_chart_mode = "yearly" if _finance_chart_mode == "monthly" else "monthly"
		refresh(_sim)
	)
	top_r.add_child(btn_mode)

	# Bar Chart
	var fchart := FinanceChartControl.new()
	fchart.custom_minimum_size = Vector2(820, 160)
	var bars: Array[Dictionary] = []
	if _finance_chart_mode == "monthly":
		fchart.chart_title = "Monatsbilanz (Einnahmen, Ausgaben & Gewinn)"
		for m in eco.monthly_history:
			bars.append(m)
		bars.append({
			"label": "Aktuell",
			"income": eco.current_month_income,
			"expense": eco.current_month_expense,
			"profit": eco.current_month_income - eco.current_month_expense,
		})
	else:
		fchart.chart_title = "Jahresbilanz (Gesamtübersicht)"
		bars.append({"label": "Jahr %d" % _sim.year, "income": yr["income"], "expense": yr["expense"], "profit": yr["profit"]})
	fchart.bars = bars
	_content_box.add_child(fchart)

	# Gartenbank Loan Card
	var bank_c := _make_card(Color(0.98, 0.96, 0.90, 0.95), Color(0.84, 0.68, 0.42, 0.95))
	_content_box.add_child(bank_c)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bank_c.add_child(bv)
	bv.add_child(_make_section_lbl("Gartenbank — Kredit & Tilgung (8 %% Monatszins, Limit %d €)" % EconomyManager.LOAN_MAX_LIMIT))
	var bl := Label.new()
	bl.text = "Offener Kredit: %d €   •   Verfügbarer Kreditrahmen: %d €   •   Bisher gezahlte Zinsen: %d €" % [
		eco.loan_balance, maxi(0, EconomyManager.LOAN_MAX_LIMIT - eco.loan_balance), eco.total_interest_paid
	]
	bv.add_child(bl)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	bv.add_child(brow)

	for amt in [200, 500]:
		var a_copy: int = amt
		var b_take := _make_btn("+%d € Kredit aufnehmen" % a_copy, Vector2(180, 30))
		b_take.disabled = _sim.sandbox_mode or (eco.loan_balance + a_copy > EconomyManager.LOAN_MAX_LIMIT)
		b_take.pressed.connect(func() -> void:
			var r := eco.take_loan(a_copy, _sim, _sim.get_date_label())
			if bool(r.get("ok", false)):
				toast_requested.emit("Gartenbank: +%d € Kredit ausgezahlt!" % a_copy)
				economy_changed.emit()
				refresh(_sim)
			else:
				toast_requested.emit(str(r.get("reason", "")))
		)
		brow.add_child(b_take)

	var b_rep := _make_btn("200 € tilgen", Vector2(130, 30))
	b_rep.disabled = eco.loan_balance <= 0
	b_rep.pressed.connect(func() -> void:
		var r := eco.repay_loan(200, _sim, _sim.get_date_label())
		if bool(r.get("ok", false)):
			toast_requested.emit("Gartenbank: %d € Kredit getilgt!" % int(r["paid"]))
			economy_changed.emit()
			refresh(_sim)
		else:
			toast_requested.emit(str(r.get("reason", "")))
	)
	brow.add_child(b_rep)

	var b_rep_all := _make_btn("Alles tilgen", Vector2(120, 30))
	b_rep_all.disabled = eco.loan_balance <= 0
	b_rep_all.pressed.connect(func() -> void:
		var r := eco.repay_loan(eco.loan_balance, _sim, _sim.get_date_label())
		if bool(r.get("ok", false)):
			toast_requested.emit("Kredit vollständig zurückgezahlt!")
			economy_changed.emit()
			refresh(_sim)
		else:
			toast_requested.emit(str(r.get("reason", "")))
	)
	brow.add_child(b_rep_all)

	# Recent Ledger
	_content_box.add_child(_make_section_lbl("Buchungsliste (letzte %d Buchungen)" % mini(18, eco.ledger.size())))
	if eco.ledger.is_empty():
		var ll := Label.new()
		ll.text = "Noch keine Buchungen erfasst."
		_content_box.add_child(ll)
	else:
		for i in range(mini(18, eco.ledger.size())):
			var e: Dictionary = eco.ledger[i]
			var amt_v: int = int(e.get("amount", 0))
			var row := HBoxContainer.new()
			var dl := Label.new()
			dl.text = "[%s] %s — %s" % [str(e.get("date", "")), str(e.get("category", "")), str(e.get("label", ""))]
			dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dl.add_theme_font_size_override("font_size", 13)
			row.add_child(dl)
			var al := Label.new()
			al.text = "%+d €" % amt_v
			al.add_theme_font_override("font", GameData.display_font)
			al.add_theme_font_size_override("font_size", 14)
			al.add_theme_color_override("font_color", Color(0.22, 0.54, 0.28) if amt_v >= 0 else Color(0.76, 0.28, 0.26))
			row.add_child(al)
			_content_box.add_child(row)


# ==============================================================================
# TAB 6: FORTSCHRITT & GARTENSCHAU
# ==============================================================================
func _build_progress_tab() -> void:
	var eco := _sim.economy

	# Rating & Garden value
	var r_card := _make_card()
	_content_box.add_child(r_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	r_card.add_child(rv)
	rv.add_child(_make_section_lbl("Gartenbewertung: %.1f / 5.0 ★   •   Gartenwert: %d €   •   Stil: %s (+%d%%)" % [
		_sim.garden_stars, eco.garden_value, eco.dominant_style, int(round(eco.style_bonus * 100.0))
	]))

	var b_names := [
		["Ertrag & Verarbeitung", "ertrag"],
		["Ästhetik & Pflege", "aesthetik"],
		["Biodiversität", "biodiversitaet"],
		["Gemütlichkeit", "gemuetlichkeit"],
	]
	for pair in b_names:
		var br := HBoxContainer.new()
		br.add_theme_constant_override("separation", 10)
		var bl := Label.new()
		bl.custom_minimum_size = Vector2(180, 0)
		var val_pct := int(round(float(_sim.rating_breakdown.get(pair[1], 0.0)) * 100.0))
		bl.text = "%s (%d%%)" % [pair[0], val_pct]
		br.add_child(bl)
		var pb := ProgressBar.new()
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(200, 16)
		pb.max_value = 100.0
		pb.value = float(val_pct)
		pb.show_percentage = false
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		br.add_child(pb)
		rv.add_child(br)

	# Seasonal Garden Show
	var chk := eco.can_enter_garden_show(_sim)
	var show: Dictionary = chk.get("show", {})
	var sc := _make_card(Color(0.99, 0.96, 0.88, 0.96), Color(0.86, 0.68, 0.34, 0.96))
	_content_box.add_child(sc)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	sc.add_child(sv)
	sv.add_child(_make_section_lbl("Saisonale Gartenschau: %s" % str(show.get("title", "Wettbewerb"))))
	var sl := Label.new()
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.text = "%s\nVoraussetzung: mind. %.1f ★ • Basis-Preisgeld: %d € (+ Bonus für Sterne & Gartenwert) • +%d XP • +%.0f Ruf" % [
		str(show.get("description", "")),
		float(show.get("min_stars", 1.5)),
		int(show.get("base_prize", 180)),
		int(show.get("xp_reward", 100)),
		float(show.get("reputation_gain", 6.0)),
	]
	sv.add_child(sl)

	var btn_show := _make_btn("An der Gartenschau teilnehmen!" if bool(chk.get("ok", false)) else str(chk.get("reason", "Gesperrt")), Vector2(280, 34))
	btn_show.disabled = not bool(chk.get("ok", false))
	btn_show.pressed.connect(func() -> void:
		var res := eco.enter_garden_show(_sim, _sim.get_date_label())
		if bool(res.get("ok", false)):
			toast_requested.emit("Gartenschau gewonnen: +%d € Preisgeld, +%d XP, +%.0f Ruf!" % [int(res["prize"]), int(res["xp"]), float(res["rep"])])
			economy_changed.emit()
			refresh(_sim)
	)
	sv.add_child(btn_show)

	# Trophies
	if not eco.trophies.is_empty():
		_content_box.add_child(_make_section_lbl("Gewonnene Auszeichnungen"))
		for tr in eco.trophies:
			var tl := Label.new()
			tl.text = "🏆 %s (%s Jahr %d) — %.1f ★ • Preisgeld: +%d €" % [str(tr["title"]), str(tr["season"]), int(tr["year"]), float(tr["stars"]), int(tr["prize"])]
			_content_box.add_child(tl)

	# Level unlocks overview
	var u_card := _make_card()
	_content_box.add_child(u_card)
	var uv := VBoxContainer.new()
	uv.add_theme_constant_override("separation", 4)
	u_card.add_child(uv)
	uv.add_child(_make_section_lbl("Freischaltungen nach Level (Aktuell: Level %d • %d/%d XP)" % [_sim.level, _sim.xp, _sim.level * 120]))
	var ul := Label.new()
	ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ul.add_theme_font_size_override("font_size", 13)
	ul.text = "• Level 1: Starter-Beete, Blumen, Kräuter, Erdbeere, Kompost, Hofladen-Stand, Gartenküche, Kräutertrockner, Saftpresse, Bindetisch\n• Level 2: Hokkaido-Kürbis (Alte Sorte), Regenzisterne, Solarmodul, Bienenstock, Hühnerstall, Anzuchtbereich, Apfelkuchen- & Kräutersalz-Rezepte\n• Level 3: Edles Rosenbouquet-Rezept & volle Meisterschaft (Im Sandbox-Modus ist alles sofort verfügbar!)"
	uv.add_child(ul)
