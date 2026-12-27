class_name NeighborsManager
extends RefCounted
## Modular, data-driven engine for Nachbarschaft, Gartencafé & Jahreszeiten-Events.
## Designed to stay lean and extensible (future hooks: cafe_tier, npc_schedules, private_events).

const MAX_HEARTS: float = 5.0
const CHAT_HEART_GAIN: float = 0.30
const GIFT_FAVORITE_GAIN: float = 0.90
const GIFT_WISHLIST_GAIN: float = 0.65
const GIFT_NEUTRAL_GAIN: float = 0.35

# 1. Nachbarschaft state
# neighbor_id -> {hearts: float (0..5), last_talked_day: int, last_gifted_day: int, reward_claimed: bool, trade_count: int}
var neighbor_states: Dictionary = {}
# Weekly Dorf-Pinnwand orders (1..3 active orders per week)
var pinnwand_orders: Array[Dictionary] = [] # {id, template_id, neighbor_id, title, product_id, qty, reward_money, reward_hearts, reward_reputation, completed}
var pinnwand_week_index: int = -1

# 2. Gartencafé state (single tier, no upgrades in this expansion)
var cafe_blueprint_unlocked: bool = true
var cafe_open: bool = true
var cafe_menu_stock: Dictionary = {} # recipe_id -> int portions ready to serve
var last_cafe_report: Dictionary = {} # {date, guests, dishes_sold, base_revenue, tips, total_revenue, garden_stars}
var total_cafe_revenue: int = 0
var total_cafe_guests: int = 0

# 3. Jahreszeiten-Events state
var hosted_event_keys: Array[String] = [] # "year_event_id" (once per year per season)
var event_history: Array[Dictionary] = [] # {year, event_id, name, season_name, stars, deco_score, food_score, reward_money, reward_rep, rosa_quote, flora_quote}

# Feedback queues consumed by GardenWorld
var pending_toasts: Array[String] = []
var pending_sfx: Array[String] = []


func reset_new_state(total_days: int = 0) -> void:
	neighbor_states.clear()
	for nb in GameData.neighbors:
		var nid: String = str(nb.get("id", ""))
		if nid != "":
			neighbor_states[nid] = _default_neighbor_state()

	cafe_blueprint_unlocked = true
	cafe_open = true
	cafe_menu_stock.clear()
	for r in GameData.cafe_recipes:
		var rid: String = str(r.get("id", ""))
		if rid != "":
			cafe_menu_stock[rid] = 0
	last_cafe_report.clear()
	total_cafe_revenue = 0
	total_cafe_guests = 0

	hosted_event_keys.clear()
	event_history.clear()
	pending_toasts.clear()
	pending_sfx.clear()

	pinnwand_orders.clear()
	pinnwand_week_index = -1
	_roll_weekly_pinnwand(total_days)


func _default_neighbor_state() -> Dictionary:
	return {
		"hearts": 0.0,
		"last_talked_day": -1,
		"last_gifted_day": -1,
		"reward_claimed": false,
		"trade_count": 0,
	}


func _ensure_neighbor_state(nid: String) -> Dictionary:
	if not neighbor_states.has(nid) or not (neighbor_states[nid] is Dictionary):
		neighbor_states[nid] = _default_neighbor_state()
	return neighbor_states[nid]


func get_hearts(nid: String) -> float:
	var st := _ensure_neighbor_state(nid)
	return clampf(float(st.get("hearts", 0.0)), 0.0, MAX_HEARTS)


func get_full_hearts(nid: String) -> int:
	return int(floor(get_hearts(nid) + 0.0001))


func _add_hearts(nid: String, delta: float) -> float:
	var st := _ensure_neighbor_state(nid)
	var old_h: float = float(st.get("hearts", 0.0))
	var new_h: float = clampf(old_h + delta, 0.0, MAX_HEARTS)
	st["hearts"] = snappedf(new_h, 0.05)
	return new_h - old_h


# ==============================================================================
# 1. NACHBARN: GESPRÄCH, GESCHENK, TAUSCH (3★), BELOHNUNG (5★)
# ==============================================================================
func can_talk_today(nid: String, total_days: int) -> bool:
	var st := _ensure_neighbor_state(nid)
	return int(st.get("last_talked_day", -1)) < total_days


func can_gift_today(nid: String, total_days: int) -> bool:
	var st := _ensure_neighbor_state(nid)
	return int(st.get("last_gifted_day", -1)) < total_days


func talk_to_neighbor(nid: String, sim: GardenSimulation) -> Dictionary:
	var ndef: Dictionary = GameData.get_neighbor(nid)
	if ndef.is_empty():
		return {"ok": false, "reason": "Nachbar nicht gefunden."}

	var total_days: int = sim.get_total_days()
	var st := _ensure_neighbor_state(nid)
	var first_today: bool = int(st.get("last_talked_day", -1)) < total_days
	var gain := 0.0
	if first_today:
		st["last_talked_day"] = total_days
		gain = _add_hearts(nid, CHAT_HEART_GAIN)
		sim.add_xp(8)
		pending_sfx.append("click")

	var hearts := get_hearts(nid)
	var dlgs: Dictionary = GameData.get_neighbor_dialogues(nid)
	var tier := "low"
	if hearts >= 3.5:
		tier = "high"
	elif hearts >= 1.5:
		tier = "mid"
	var lines: Array = dlgs.get(tier, [])
	var line := "Schön, dich heute im Garten zu sehen!"
	if not lines.is_empty():
		line = str(lines[(total_days + int(hearts * 10.0)) % lines.size()])

	return {
		"ok": true,
		"name": str(ndef.get("name", nid)),
		"dialogue": line,
		"heart_gain": gain,
		"hearts": get_hearts(nid),
		"first_today": first_today,
	}


func gift_to_neighbor(nid: String, product_id: String, sim: GardenSimulation) -> Dictionary:
	var ndef: Dictionary = GameData.get_neighbor(nid)
	if ndef.is_empty():
		return {"ok": false, "reason": "Nachbar nicht gefunden."}

	var total_days: int = sim.get_total_days()
	if not can_gift_today(nid, total_days):
		return {"ok": false, "reason": "%s hat heute bereits ein Geschenk erhalten." % str(ndef.get("name", nid))}

	if not sim.sandbox_mode:
		if sim.economy.get_stock_count(product_id) < 1:
			return {"ok": false, "reason": "Nicht im Lager vorhanden."}
		var cons: Dictionary = sim.economy.consume_stock(product_id, 1)
		if not bool(cons.get("ok", false)):
			return {"ok": false, "reason": "Konnte Produkt nicht aus dem Lager entnehmen."}

	var st := _ensure_neighbor_state(nid)
	st["last_gifted_day"] = total_days

	var fav: String = str(ndef.get("favorite_plant", ""))
	var wishlist: Array = ndef.get("wishlist", [])
	var dlgs: Dictionary = GameData.get_neighbor_dialogues(nid)

	var gain_base := GIFT_NEUTRAL_GAIN
	var reaction := str(dlgs.get("gift_neutral", "Vielen Dank für das Geschenk!"))
	var tier_label := "Freundliches Geschenk"
	if product_id == fav:
		gain_base = GIFT_FAVORITE_GAIN
		reaction = str(dlgs.get("gift_favorite", "Meine Lieblingspflanze! Tausend Dank!"))
		tier_label = "Lieblingsgeschenk!"
	elif wishlist.has(product_id):
		gain_base = GIFT_WISHLIST_GAIN
		reaction = str(dlgs.get("gift_wishlist", "Genau auf meiner Wunschliste! Danke!"))
		tier_label = "Wunsch erfüllt!"

	var actual_gain := _add_hearts(nid, gain_base)
	sim.add_xp(14)
	pending_sfx.append("harvest")

	return {
		"ok": true,
		"name": str(ndef.get("name", nid)),
		"reaction": reaction,
		"tier_label": tier_label,
		"heart_gain": actual_gain,
		"hearts": get_hearts(nid),
	}


func execute_neighbor_trade(nid: String, sim: GardenSimulation) -> Dictionary:
	var ndef: Dictionary = GameData.get_neighbor(nid)
	if ndef.is_empty():
		return {"ok": false, "reason": "Nachbar nicht gefunden."}

	var req_hearts: int = int(ndef.get("trade_hearts", 3))
	if get_full_hearts(nid) < req_hearts:
		return {"ok": false, "reason": "Erst ab %d Herzen freigeschaltet!" % req_hearts}

	var tr: Dictionary = ndef.get("trade", {})
	var give_pid: String = str(tr.get("give_product", ""))
	var give_qty: int = maxi(1, int(tr.get("give_qty", 1)))
	var recv_pid: String = str(tr.get("receive_product", ""))
	var recv_qty: int = maxi(1, int(tr.get("receive_qty", 1)))

	if not sim.sandbox_mode:
		if sim.economy.get_stock_count(give_pid) < give_qty:
			var gname: String = str(GameData.get_product(give_pid).get("name", give_pid))
			return {"ok": false, "reason": "Du brauchst %d× %s im Lager." % [give_qty, gname]}
		var cons: Dictionary = sim.economy.consume_stock(give_pid, give_qty)
		if not bool(cons.get("ok", false)):
			return {"ok": false, "reason": "Tausch fehlgeschlagen."}

	sim.economy.add_to_inventory(recv_pid, recv_qty, 2, true, recv_pid == "saatgut_tuechen")
	var st := _ensure_neighbor_state(nid)
	st["trade_count"] = int(st.get("trade_count", 0)) + 1
	_add_hearts(nid, 0.20)
	sim.add_xp(18)
	pending_sfx.append("money_in")

	var rname: String = str(GameData.get_product(recv_pid).get("name", recv_pid))
	return {
		"ok": true,
		"message": "Tausch erfolgreich! %d× %s (Gold) ins Lager gelegt." % [recv_qty, rname],
	}


func claim_max_heart_reward(nid: String, sim: GardenSimulation) -> Dictionary:
	var ndef: Dictionary = GameData.get_neighbor(nid)
	if ndef.is_empty():
		return {"ok": false, "reason": "Nachbar nicht gefunden."}

	var st := _ensure_neighbor_state(nid)
	if bool(st.get("reward_claimed", false)):
		return {"ok": false, "reason": "Belohnung bereits abgeholt."}
	var req_h: int = int(ndef.get("max_reward_hearts", 5))
	if get_full_hearts(nid) < req_h:
		return {"ok": false, "reason": "Erst ab %d Herzen verfügbar!" % req_h}

	var rew: Dictionary = ndef.get("max_reward", {})
	var r_prod: String = str(rew.get("reward_product", ""))
	var r_qty: int = int(rew.get("reward_qty", 1))
	var r_money: int = int(rew.get("reward_money", 150))
	var r_rep: float = float(rew.get("reward_reputation", 5.0))
	var r_title: String = str(rew.get("title", "Nachbarschafts-Belohnung"))

	st["reward_claimed"] = true
	if r_prod != "" and r_qty > 0:
		sim.economy.add_to_inventory(r_prod, r_qty, 2, true, true)
	if r_money > 0:
		sim.earn_money(r_money)
		if not sim.sandbox_mode:
			sim.economy.record_transaction(sim.get_date_label(), "Nachbarschaft", "%s: %s" % [str(ndef.get("name", "")), r_title], r_money)
	if r_rep > 0.0:
		sim.economy.reputation = clampf(sim.economy.reputation + r_rep, 0.0, 100.0)
	sim.add_xp(65)
	pending_sfx.append("quest")

	return {
		"ok": true,
		"title": r_title,
		"money": r_money,
		"reputation": r_rep,
	}


# ==============================================================================
# 2. DORF-PINNWAND (1–3 WECHSELNDE BESTELLUNGEN PRO WOCHE)
# ==============================================================================
func _roll_weekly_pinnwand(total_days: int) -> void:
	var week_idx := int(total_days / 7)
	if week_idx == pinnwand_week_index and not pinnwand_orders.is_empty():
		return
	pinnwand_week_index = week_idx
	pinnwand_orders.clear()

	if GameData.pinnwand_templates.is_empty():
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 90513 + week_idx * 7919
	var pool: Array[Dictionary] = GameData.pinnwand_templates.duplicate()
	# Deterministic Fisher-Yates shuffle
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Dictionary = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp

	# 1 to 3 orders per week (prefer 2-3 so board feels lively)
	var count := mini(pool.size(), rng.randi_range(2, 3))
	var used_neighbors: Array[String] = []
	for item in pool:
		if pinnwand_orders.size() >= count:
			break
		var nid: String = str(item.get("neighbor_id", ""))
		if used_neighbors.has(nid) and pool.size() >= count + 2:
			continue
		used_neighbors.append(nid)
		pinnwand_orders.append({
			"id": "%s_w%d" % [str(item.get("id", "ord")), week_idx],
			"template_id": str(item.get("id", "")),
			"neighbor_id": nid,
			"title": str(item.get("title", "Dorf-Bestellung")),
			"product_id": str(item.get("product_id", "tomate")),
			"qty": maxi(1, int(item.get("qty", 1))),
			"reward_money": int(item.get("reward_money", 90)),
			"reward_hearts": float(item.get("reward_hearts", 0.75)),
			"reward_reputation": float(item.get("reward_reputation", 3.0)),
			"completed": false,
		})


func fulfill_pinnwand_order(order_id: String, sim: GardenSimulation) -> Dictionary:
	for ord in pinnwand_orders:
		if str(ord.get("id", "")) == order_id:
			if bool(ord.get("completed", false)):
				return {"ok": false, "reason": "Bestellung wurde bereits erfüllt."}
			var pid: String = str(ord.get("product_id", ""))
			var qty: int = maxi(1, int(ord.get("qty", 1)))
			if not sim.sandbox_mode:
				if sim.economy.get_stock_count(pid) < qty:
					var pname: String = str(GameData.get_product(pid).get("name", pid))
					return {"ok": false, "reason": "Du brauchst %d× %s im Lager." % [qty, pname]}
				var cons: Dictionary = sim.economy.consume_stock(pid, qty)
				if not bool(cons.get("ok", false)):
					return {"ok": false, "reason": "Lagerbestand reicht nicht aus."}

			ord["completed"] = true
			var nid: String = str(ord.get("neighbor_id", ""))
			var rm: int = int(ord.get("reward_money", 90))
			var rh: float = float(ord.get("reward_hearts", 0.75))
			var rrep: float = float(ord.get("reward_reputation", 3.0))

			sim.earn_money(rm)
			if not sim.sandbox_mode and rm > 0:
				var nb_name: String = str(GameData.get_neighbor(nid).get("name", "Nachbar"))
				sim.economy.record_transaction(sim.get_date_label(), "Dorf-Pinnwand", "%s: %s" % [nb_name, str(ord.get("title", ""))], rm)
			if nid != "":
				_add_hearts(nid, rh)
			sim.economy.reputation = clampf(sim.economy.reputation + rrep, 0.0, 100.0)
			sim.add_xp(30)
			pending_sfx.append("money_in")

			return {
				"ok": true,
				"money": rm,
				"hearts": rh,
				"reputation": rrep,
				"neighbor_name": str(GameData.get_neighbor(nid).get("name", "Nachbar")),
			}
	return {"ok": false, "reason": "Bestellung nicht gefunden."}


# ==============================================================================
# 3. GARTENCAFÉ (BAUBARES CAFÉ, 6 REZEPTE, GÄSTE & TRINKGELD)
# ==============================================================================
func has_cafe_built(sim: GardenSimulation) -> bool:
	for t in sim.tiles:
		if str(t.get("object_id", "")) == "gartencafe":
			return true
	return false


func get_total_cafe_portions() -> int:
	var total := 0
	for k in cafe_menu_stock.keys():
		total += int(cafe_menu_stock.get(k, 0))
	return total


func get_stocked_recipe_count() -> int:
	var cnt := 0
	for k in cafe_menu_stock.keys():
		if int(cafe_menu_stock.get(k, 0)) > 0:
			cnt += 1
	return cnt


func can_prepare_cafe_recipe(recipe_id: String, sim: GardenSimulation) -> Dictionary:
	var rdef: Dictionary = GameData.get_cafe_recipe(recipe_id)
	if rdef.is_empty():
		return {"ok": false, "reason": "Unbekanntes Rezept."}
	if not has_cafe_built(sim):
		return {"ok": false, "reason": "Baue zuerst das Gartencafé im Garten!"}
	var ings: Dictionary = rdef.get("ingredients", {})
	if not sim.sandbox_mode:
		for pid in ings.keys():
			var need: int = int(ings[pid])
			var have: int = sim.economy.get_stock_count(str(pid))
			if have < need:
				var pname: String = str(GameData.get_product(str(pid)).get("name", str(pid)))
				return {"ok": false, "reason": "Fehlt: %d× %s (im Lager: %d)" % [need, pname, have]}
	return {"ok": true}


func prepare_cafe_recipe(recipe_id: String, sim: GardenSimulation) -> Dictionary:
	var chk := can_prepare_cafe_recipe(recipe_id, sim)
	if not bool(chk.get("ok", false)):
		return chk
	var rdef: Dictionary = GameData.get_cafe_recipe(recipe_id)
	var ings: Dictionary = rdef.get("ingredients", {})
	if not sim.sandbox_mode:
		for pid in ings.keys():
			var cons: Dictionary = sim.economy.consume_stock(str(pid), int(ings[pid]))
			if not bool(cons.get("ok", false)):
				return {"ok": false, "reason": "Zutaten konnten nicht entnommen werden."}

	var portions: int = maxi(1, int(rdef.get("portions", 2)))
	cafe_menu_stock[recipe_id] = int(cafe_menu_stock.get(recipe_id, 0)) + portions
	sim.add_xp(12)
	pending_sfx.append("proc_cook")
	return {
		"ok": true,
		"name": str(rdef.get("name", recipe_id)),
		"portions": portions,
		"stock_now": int(cafe_menu_stock[recipe_id]),
	}


func get_tip_rate(garden_stars: float) -> float:
	# Tip scales smoothly with garden rating: ~8% at 0.5★ up to ~32% at 5.0★
	return clampf(0.05 + (garden_stars / 5.0) * 0.27, 0.05, 0.35)


func _run_cafe_service_day(sim: GardenSimulation, date_lbl: String) -> void:
	if not has_cafe_built(sim) or not cafe_open:
		return

	var available_ids: Array[String] = []
	for r in GameData.cafe_recipes:
		var rid: String = str(r.get("id", ""))
		if int(cafe_menu_stock.get(rid, 0)) > 0:
			available_ids.append(rid)

	if available_ids.is_empty():
		last_cafe_report = {
			"date": date_lbl,
			"guests": 0,
			"dishes_sold": 0,
			"base_revenue": 0,
			"tips": 0,
			"total_revenue": 0,
			"garden_stars": sim.garden_stars,
			"note": "Keine Speisen auf der Karte – bereite Rezepte aus deiner Ernte vor!",
		}
		return

	var weather_mult := 1.0
	if sim.weather == "Regen":
		weather_mult = 0.70
	elif sim.weather == "Hitzewelle":
		weather_mult = 1.10 # Cold drinks sell well!

	var base_guests: float = 2.0 + sim.garden_stars * 1.6 + (sim.economy.reputation / 100.0) * 4.0
	var guests: int = maxi(1, int(round(base_guests * weather_mult)))

	var season_name: String = sim.get_season_name()
	var base_rev := 0
	var dishes_sold := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7731 + sim.get_total_days() * 31

	for _g in range(guests):
		# Re-check available stock
		var pool: Array[String] = []
		for rid in available_ids:
			if int(cafe_menu_stock.get(rid, 0)) > 0:
				pool.append(rid)
		if pool.is_empty():
			break
		var chosen_id: String = pool[rng.randi() % pool.size()]
		cafe_menu_stock[chosen_id] = int(cafe_menu_stock[chosen_id]) - 1
		var rdef: Dictionary = GameData.get_cafe_recipe(chosen_id)
		var price: int = int(rdef.get("price", 18))
		if str(rdef.get("season_bonus", "")) == season_name:
			price = int(round(float(price) * 1.15))
		base_rev += price
		dishes_sold += 1

	var tip_rate := get_tip_rate(sim.garden_stars)
	var tips: int = int(round(float(base_rev) * tip_rate))
	var total_rev: int = base_rev + tips

	if total_rev > 0:
		sim.earn_money(total_rev)
		if not sim.sandbox_mode:
			sim.economy.record_transaction(
				date_lbl,
				"Gartencafé",
				"%d Gäste (%d Speisen + %d € Trinkgeld)" % [dishes_sold, dishes_sold, tips],
				total_rev
			)
		sim.economy.reputation = clampf(sim.economy.reputation + float(dishes_sold) * 0.35, 0.0, 100.0)
		total_cafe_revenue += total_rev
		total_cafe_guests += dishes_sold
		pending_sfx.append("money_in")
		pending_toasts.append("Gartencafé: %d Gäste bedient! +%d € (inkl. %d € Trinkgeld)" % [dishes_sold, total_rev, tips])

	last_cafe_report = {
		"date": date_lbl,
		"guests": dishes_sold,
		"dishes_sold": dishes_sold,
		"base_revenue": base_rev,
		"tips": tips,
		"total_revenue": total_rev,
		"garden_stars": sim.garden_stars,
		"note": "Trinkgeld-Quote: %d%% (durch %.1f ★ Gartenbewertung)" % [int(round(tip_rate * 100.0)), sim.garden_stars],
	}


# ==============================================================================
# 4. JAHRESZEITEN-EVENTS (4 EVENTS / JAHR, ROSA = DEKO, FLORA = ESSEN)
# ==============================================================================
func _gather_garden_event_metrics(sim: GardenSimulation) -> Dictionary:
	var seats := 0
	var lights := 0
	var decor := 0
	var plants_counts: Dictionary = {}

	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "":
			var odef: Dictionary = GameData.get_object(oid)
			if oid == "holzbank_kissen":
				seats += 2
			elif oid == "pavillon":
				seats += 4
				decor += 1
			elif oid == "gartencafe":
				seats += int(odef.get("seats", 4))
			if bool(odef.get("is_light", false)):
				lights += 1
			var cat: String = str(odef.get("category", ""))
			if cat == "Deko" or cat == "Ökologie":
				decor += 1

		var pid: String = str(t.get("plant_id", ""))
		if pid != "":
			plants_counts[pid] = int(plants_counts.get(pid, 0)) + 1

	return {
		"seats": seats,
		"lights": lights,
		"decor": decor,
		"plants": plants_counts,
		"cafe_built": has_cafe_built(sim),
		"cafe_open": has_cafe_built(sim) and cafe_open,
		"cafe_portions": get_total_cafe_portions(),
	}


func evaluate_event_requirements(event_def: Dictionary, sim: GardenSimulation) -> Array[Dictionary]:
	var metrics := _gather_garden_event_metrics(sim)
	var plants_counts: Dictionary = metrics["plants"]
	var results: Array[Dictionary] = []

	var reqs: Array = event_def.get("requirements", [])
	for req in reqs:
		if not (req is Dictionary):
			continue
		var rtype: String = str(req.get("type", ""))
		var min_v: int = maxi(1, int(req.get("min", 1)))
		var cur_v := 0
		match rtype:
			"seats":
				cur_v = int(metrics["seats"])
			"lights":
				cur_v = int(metrics["lights"])
			"decor":
				cur_v = int(metrics["decor"])
			"cafe_open":
				cur_v = 1 if bool(metrics["cafe_open"]) else 0
			"plants_any":
				var ids: Array = req.get("ids", [])
				for pid in ids:
					cur_v += int(plants_counts.get(str(pid), 0))
		results.append({
			"label": str(req.get("label", "")),
			"current": cur_v,
			"target": min_v,
			"met": cur_v >= min_v,
			"type": rtype,
		})
	return results


func has_hosted_event_this_year(event_id: String, year: int) -> bool:
	return hosted_event_keys.has("%d_%s" % [year, event_id])


func host_seasonal_event(event_id: String, sim: GardenSimulation) -> Dictionary:
	var ev: Dictionary = GameData.get_seasonal_event(event_id)
	if ev.is_empty():
		return {"ok": false, "reason": "Unbekanntes Event."}

	var req_season: int = int(ev.get("season_index", 0))
	if sim.get_season_index() != req_season:
		return {"ok": false, "reason": "Dieses Event findet nur im %s statt!" % str(ev.get("season_name", ""))}

	var key := "%d_%s" % [sim.year, event_id]
	if hosted_event_keys.has(key):
		return {"ok": false, "reason": "%s wurde in Jahr %d bereits gefeiert!" % [str(ev.get("name", "")), sim.year]}

	var req_results := evaluate_event_requirements(ev, sim)
	var met_count := 0
	var deco_met := 0
	var deco_total := 0
	var food_met := 0
	var food_total := 0

	for r in req_results:
		var is_met: bool = bool(r.get("met", false))
		if is_met:
			met_count += 1
		var rt: String = str(r.get("type", ""))
		if rt in ["seats", "lights", "decor"]:
			deco_total += 1
			if is_met:
				deco_met += 1
		else:
			food_total += 1
			if is_met:
				food_met += 1

	# Require at least 2 met requirements to host the event
	if met_count < 2:
		return {"ok": false, "reason": "Erfülle mindestens 2 Anforderungen, um das Fest auszurichten!"}

	# Rosa rates Decoration (0..100)
	var deco_req_ratio: float = float(deco_met) / float(maxi(1, deco_total))
	var aesth: float = float(sim.rating_breakdown.get("aesthetik", 0.0))
	var cozy: float = float(sim.rating_breakdown.get("gemuetlichkeit", 0.0))
	var deco_score: int = clampi(int(round(deco_req_ratio * 60.0 + (aesth * 22.0) + (cozy * 18.0))), 20, 100)

	# Flora rates Food & Cafe (0..100)
	var food_req_ratio: float = float(food_met) / float(maxi(1, food_total))
	var pref_recipes: Array = ev.get("preferred_recipes", [])
	var pref_stocked := 0
	for prid in pref_recipes:
		if int(cafe_menu_stock.get(str(prid), 0)) > 0:
			pref_stocked += 1
	var total_portions := get_total_cafe_portions()
	var menu_bonus := minf(25.0, float(pref_stocked) * 10.0 + float(mini(total_portions, 5)) * 2.0)
	var ertrag: float = float(sim.rating_breakdown.get("ertrag", 0.0))
	var food_score: int = clampi(int(round(food_req_ratio * 55.0 + menu_bonus + ertrag * 20.0)), 20, 100)

	# Consume up to 3 café portions for the party if available
	var to_serve := 3
	for prid in pref_recipes:
		if to_serve <= 0:
			break
		var k: String = str(prid)
		var avail: int = int(cafe_menu_stock.get(k, 0))
		if avail > 0:
			var take := mini(avail, to_serve)
			cafe_menu_stock[k] = avail - take
			to_serve -= take

	var avg_score: float = (float(deco_score) + float(food_score)) * 0.5
	var stars := 1
	if avg_score >= 82.0 and met_count >= req_results.size():
		stars = 3
	elif avg_score >= 58.0:
		stars = 2

	var rewards_map: Dictionary = ev.get("rewards", {})
	var rew: Dictionary = rewards_map.get(str(stars), {"money": 150, "reputation": 6.0, "xp": 60})
	var r_money: int = int(rew.get("money", 150))
	var r_rep: float = float(rew.get("reputation", 6.0))
	var r_xp: int = int(rew.get("xp", 60))

	hosted_event_keys.append(key)
	sim.earn_money(r_money)
	if not sim.sandbox_mode and r_money > 0:
		sim.economy.record_transaction(sim.get_date_label(), "Events", "%s (%d ★)" % [str(ev.get("name", "")), stars], r_money)
	sim.economy.reputation = clampf(sim.economy.reputation + r_rep, 0.0, 100.0)
	sim.add_xp(r_xp)

	# All neighbors enjoy the festival (+0.25 heart each!)
	for nb in GameData.neighbors:
		var nid: String = str(nb.get("id", ""))
		if nid != "":
			_add_hearts(nid, 0.25)

	var rosa_q: Dictionary = ev.get("rosa_quotes", {})
	var flora_q: Dictionary = ev.get("flora_quotes", {})
	var r_tier := "high" if deco_score >= 80 else ("mid" if deco_score >= 55 else "low")
	var f_tier := "high" if food_score >= 80 else ("mid" if food_score >= 55 else "low")

	var entry := {
		"year": sim.year,
		"event_id": event_id,
		"name": str(ev.get("name", event_id)),
		"season_name": str(ev.get("season_name", "")),
		"stars": stars,
		"deco_score": deco_score,
		"food_score": food_score,
		"reward_money": r_money,
		"reward_rep": r_rep,
		"rosa_quote": str(rosa_q.get(r_tier, "Wunderschöne Deko!")),
		"flora_quote": str(flora_q.get(f_tier, "Köstliche Bewirtung!")),
	}
	event_history.push_front(entry)
	if event_history.size() > 16:
		event_history.resize(16)

	pending_sfx.append("quest")
	return {"ok": true, "result": entry}


# ==============================================================================
# 5. DAILY TICK & SAVE / MIGRATION
# ==============================================================================
func on_new_day(sim: GardenSimulation, total_days: int) -> void:
	var wd: int = sim.economy.get_weekday_index(total_days)
	var date_lbl: String = sim.get_date_label()

	# Weekly Dorf-Pinnwand rotation on Mondays (or if week rolled)
	var week_idx := int(total_days / 7)
	if week_idx != pinnwand_week_index:
		_roll_weekly_pinnwand(total_days)
		pending_toasts.append("Neue Bestellungen an der Dorf-Pinnwand verfügbar!")

	# Gartencafé service on visitor open days!
	if sim.economy.open_days.has(wd):
		_run_cafe_service_day(sim, date_lbl)


func to_save_dict() -> Dictionary:
	return {
		"schema": 1,
		"neighbor_states": neighbor_states.duplicate(true),
		"pinnwand_orders": pinnwand_orders.duplicate(true),
		"pinnwand_week_index": pinnwand_week_index,
		"cafe_blueprint_unlocked": cafe_blueprint_unlocked,
		"cafe_open": cafe_open,
		"cafe_menu_stock": cafe_menu_stock.duplicate(true),
		"last_cafe_report": last_cafe_report.duplicate(true),
		"total_cafe_revenue": total_cafe_revenue,
		"total_cafe_guests": total_cafe_guests,
		"hosted_event_keys": hosted_event_keys.duplicate(),
		"event_history": event_history.duplicate(true),
	}


func from_save_dict(raw: Variant, sim: GardenSimulation) -> void:
	# Always start from clean defaults so old saves (v1/v2/v3) migrate cleanly
	# with 0 hearts for all 5 neighbors and the Gartencafé blueprint unlocked!
	reset_new_state(sim.get_total_days())
	if not (raw is Dictionary) or raw.is_empty():
		return

	var saved_nb: Variant = raw.get("neighbor_states", {})
	if saved_nb is Dictionary:
		for nid in saved_nb.keys():
			if saved_nb[nid] is Dictionary:
				var st: Dictionary = saved_nb[nid]
				neighbor_states[str(nid)] = {
					"hearts": clampf(float(st.get("hearts", 0.0)), 0.0, MAX_HEARTS),
					"last_talked_day": int(st.get("last_talked_day", -1)),
					"last_gifted_day": int(st.get("last_gifted_day", -1)),
					"reward_claimed": bool(st.get("reward_claimed", false)),
					"trade_count": int(st.get("trade_count", 0)),
				}

	var saved_pw: Variant = raw.get("pinnwand_orders", [])
	if saved_pw is Array and not saved_pw.is_empty():
		pinnwand_orders.clear()
		for item in saved_pw:
			if item is Dictionary:
				pinnwand_orders.append(item.duplicate(true))
		pinnwand_week_index = int(raw.get("pinnwand_week_index", int(sim.get_total_days() / 7)))

	cafe_blueprint_unlocked = bool(raw.get("cafe_blueprint_unlocked", true))
	cafe_open = bool(raw.get("cafe_open", true))
	var saved_stock: Variant = raw.get("cafe_menu_stock", {})
	if saved_stock is Dictionary:
		for rid in saved_stock.keys():
			cafe_menu_stock[str(rid)] = maxi(0, int(saved_stock[rid]))
	if raw.get("last_cafe_report") is Dictionary:
		last_cafe_report = raw["last_cafe_report"].duplicate(true)
	total_cafe_revenue = maxi(0, int(raw.get("total_cafe_revenue", 0)))
	total_cafe_guests = maxi(0, int(raw.get("total_cafe_guests", 0)))

	var saved_ev_keys: Variant = raw.get("hosted_event_keys", [])
	if saved_ev_keys is Array:
		hosted_event_keys.clear()
		for k in saved_ev_keys:
			hosted_event_keys.append(str(k))

	var saved_hist: Variant = raw.get("event_history", [])
	if saved_hist is Array:
		event_history.clear()
		for h in saved_hist:
			if h is Dictionary:
				event_history.append(h.duplicate(true))
