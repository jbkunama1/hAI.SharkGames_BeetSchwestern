class_name EconomyManager
extends RefCounted
## Modular, testable economy engine for BeetSchwestern:
## 1) Wochenmarkt & Lager, 2) Verarbeitung, 3) Gartenbesuche & Hofladen,
## 4) Laufende Kosten & Wartung, 5) Finanzübersicht & Gartenbank, 6) Fortschritt & Gartenschau.

const WEEKDAYS: Array[String] = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
const QUALITY_NAMES: Array[String] = ["Bronze", "Silber", "Gold"]
const QUALITY_MULT: Array[float] = [1.0, 1.25, 1.55]
const ORGANIC_BONUS: float = 0.25
const HEIRLOOM_BONUS: float = 0.30

const HELPER_WATER_WAGE: int = 45
const HELPER_CASHIER_WAGE: int = 35
const SYNTHETIC_FERTILIZER_COST: int = 8
const MAINTENANCE_REPAIR_COST: int = 10

const LOAN_MAX_LIMIT: int = 1500
const LOAN_MONTHLY_INTEREST: float = 0.08
const MAX_LEDGER_ENTRIES: int = 200
const MAX_HISTORY_WEEKS: int = 8
const MAX_REVIEWS: int = 12

# 1. Lager & Wochenmarkt
var inventory: Array[Dictionary] = [] # {id, product_id, qty, quality, is_organic, is_heirloom, shelf_days_left, max_shelf_days}
var _next_batch_id: int = 1
var demand_factors: Dictionary = {} # product_id -> float (0.55..1.45)
var current_prices: Dictionary = {} # product_id -> int
var price_history: Dictionary = {} # product_id -> Array[int] (last 8 weeks)
var active_event: Dictionary = {} # current market event dict or empty
var event_weeks_left: int = 0

# 2. Verarbeitungsstationen: tile_key "x_z" -> {station_id, level (1..3), jobs: Array[{recipe_id, progress_hours, total_hours, is_organic, quality}]}
var stations: Dictionary = {}

# 3. Gartenbesuche & Hofladen
var open_days: Array[int] = [5, 6] # Samstag (5), Sonntag (6)
var ticket_price: int = 8
var evening_open: bool = false
var farm_shop_auto_sell: bool = true
var reputation: float = 20.0 # 0..100
var last_visit_report: Dictionary = {}
var reviews: Array[Dictionary] = [] # {author, rating, text, day_label}

# 4. Helfer
var helper_watering: bool = false
var helper_cashier: bool = false

# 5. Finanzen & Gartenbank
var ledger: Array[Dictionary] = [] # {date, category, label, amount}
var monthly_history: Array[Dictionary] = [] # {label, income, expense, profit}
var current_month_income: int = 0
var current_month_expense: int = 0
var loan_balance: int = 0
var total_interest_paid: int = 0

# 6. Fortschritt & Gartenschau
var garden_value: int = 0
var style_bonus: float = 0.0
var dominant_style: String = "Bauerngarten"
var shows_entered_keys: Array[String] = [] # "year_season"
var trophies: Array[Dictionary] = [] # {title, season, year, stars, prize}

# Pending notifications / events for HUD & Audio
var pending_toasts: Array[String] = []
var pending_advisor_warning: Dictionary = {} # {speaker, text}
var pending_sfx: Array[String] = []
var _low_funds_warned_day: int = -10


func reset_new_economy(season_index: int = 0) -> void:
	inventory.clear()
	_next_batch_id = 1
	demand_factors.clear()
	current_prices.clear()
	price_history.clear()
	active_event.clear()
	event_weeks_left = 0
	stations.clear()
	open_days = [5, 6]
	ticket_price = 8
	evening_open = false
	farm_shop_auto_sell = true
	reputation = 20.0
	last_visit_report.clear()
	reviews.clear()
	helper_watering = false
	helper_cashier = false
	ledger.clear()
	monthly_history.clear()
	current_month_income = 0
	current_month_expense = 0
	loan_balance = 0
	total_interest_paid = 0
	garden_value = 0
	style_bonus = 0.0
	dominant_style = "Bauerngarten"
	shows_entered_keys.clear()
	trophies.clear()
	pending_toasts.clear()
	pending_advisor_warning.clear()
	pending_sfx.clear()
	_low_funds_warned_day = -10

	_init_market_data(season_index)


func _init_market_data(season_index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42019
	for p in GameData.products:
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		demand_factors[pid] = 1.0
		var base_p: float = float(p.get("base_price", 30))
		var sf: float = _get_season_factor(p, season_index)
		var hist: Array = []
		for w in range(6):
			var jitter: float = rng.randf_range(0.90, 1.12)
			hist.append(maxi(5, int(round(base_p * sf * jitter))))
		price_history[pid] = hist
	recalculate_market_prices(season_index, false)


func _get_season_factor(pdef: Dictionary, season_index: int) -> float:
	var sfs: Array = pdef.get("season_factors", [1.0, 1.0, 1.0, 1.0])
	if sfs.size() >= 4:
		return float(sfs[clampi(season_index, 0, 3)])
	return 1.0


func get_weekday_index(total_days: int) -> int:
	return posmod(total_days, 7)


func get_weekday_name(total_days: int) -> String:
	return WEEKDAYS[get_weekday_index(total_days)]


func is_market_day(total_days: int) -> bool:
	return get_weekday_index(total_days) == 5 # Samstag


func days_until_market(total_days: int) -> int:
	var wd := get_weekday_index(total_days)
	return (5 - wd + 7) % 7


# ==============================================================================
# LEDGER & FINANCE TRACKING
# ==============================================================================
func record_transaction(date_label: String, category: String, label: String, amount: int) -> void:
	if amount == 0:
		return
	ledger.push_front({
		"date": date_label,
		"category": category,
		"label": label,
		"amount": amount,
	})
	if ledger.size() > MAX_LEDGER_ENTRIES:
		ledger.resize(MAX_LEDGER_ENTRIES)
	if amount > 0:
		current_month_income += amount
	else:
		current_month_expense += absi(amount)


func get_category_totals() -> Dictionary:
	var totals: Dictionary = {}
	for entry in ledger:
		var cat: String = str(entry.get("category", "Sonstiges"))
		totals[cat] = int(totals.get(cat, 0)) + int(entry.get("amount", 0))
	return totals


func archive_month(month_label: String, year_num: int) -> void:
	monthly_history.append({
		"label": "%s J%d" % [month_label.substr(0, 3), year_num],
		"income": current_month_income,
		"expense": current_month_expense,
		"profit": current_month_income - current_month_expense,
	})
	if monthly_history.size() > 12:
		monthly_history.pop_front()
	current_month_income = 0
	current_month_expense = 0


func get_yearly_summary() -> Dictionary:
	var inc := current_month_income
	var exp := current_month_expense
	for m in monthly_history:
		inc += int(m.get("income", 0))
		exp += int(m.get("expense", 0))
	return {
		"income": inc,
		"expense": exp,
		"profit": inc - exp,
	}


# ==============================================================================
# 1. WOCHENMARKT & LAGER
# ==============================================================================
func recalculate_market_prices(season_index: int, push_history: bool = true) -> void:
	var ev_prods: Array = active_event.get("affected_products", [])
	var ev_mult: float = float(active_event.get("multiplier", 1.0))
	for p in GameData.products:
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var base_p: float = float(p.get("base_price", 30))
		var sf: float = _get_season_factor(p, season_index)
		var df: float = float(demand_factors.get(pid, 1.0))
		var em: float = ev_mult if ev_prods.has(pid) else 1.0
		var rep_bonus: float = 1.0 + (reputation / 100.0) * 0.18
		var final_p: int = maxi(6, int(round(base_p * sf * df * em * rep_bonus)))
		current_prices[pid] = final_p
		if push_history:
			var hist: Array = price_history.get(pid, [])
			hist.append(final_p)
			while hist.size() > MAX_HISTORY_WEEKS:
				hist.pop_front()
			price_history[pid] = hist


func get_market_price(product_id: String) -> int:
	if current_prices.has(product_id):
		return int(current_prices[product_id])
	var pdef: Dictionary = GameData.get_product(product_id)
	return int(pdef.get("base_price", 25))


func calculate_batch_unit_price(batch: Dictionary, is_farm_shop: bool = false, has_market_stand: bool = false) -> int:
	var pid: String = str(batch.get("product_id", ""))
	var base: float = float(get_market_price(pid))
	var q_idx: int = clampi(int(batch.get("quality", 0)), 0, 2)
	var mult: float = QUALITY_MULT[q_idx]
	if bool(batch.get("is_organic", true)):
		mult += ORGANIC_BONUS
	if bool(batch.get("is_heirloom", false)):
		mult += HEIRLOOM_BONUS
	if is_farm_shop:
		mult *= 1.15
		if has_market_stand:
			mult *= 1.15
	return maxi(5, int(round(base * mult)))


func add_to_inventory(product_id: String, qty: int, quality: int, is_organic: bool, is_heirloom: bool) -> Dictionary:
	var pdef: Dictionary = GameData.get_product(product_id)
	var max_days: int = int(pdef.get("shelf_life_days", 8))
	# Try stacking with identical fresh batch
	for b in inventory:
		if str(b["product_id"]) == product_id \
			and int(b["quality"]) == quality \
			and bool(b["is_organic"]) == is_organic \
			and bool(b["is_heirloom"]) == is_heirloom \
			and int(b["shelf_days_left"]) == max_days:
			b["qty"] = int(b["qty"]) + qty
			return b

	var batch := {
		"id": _next_batch_id,
		"product_id": product_id,
		"qty": qty,
		"quality": clampi(quality, 0, 2),
		"is_organic": is_organic,
		"is_heirloom": is_heirloom,
		"shelf_days_left": max_days,
		"max_shelf_days": max_days,
	}
	_next_batch_id += 1
	inventory.append(batch)
	return batch


func get_stock_count(product_id: String) -> int:
	var total := 0
	for b in inventory:
		if str(b.get("product_id", "")) == product_id:
			total += int(b.get("qty", 0))
	return total


func consume_stock(product_id: String, qty: int) -> Dictionary:
	## Consumes oldest batches first, returns {ok, avg_quality, all_organic}
	if get_stock_count(product_id) < qty:
		return {"ok": false}
	var remaining := qty
	var q_sum := 0
	var all_org := true
	var i := 0
	while i < inventory.size() and remaining > 0:
		var b: Dictionary = inventory[i]
		if str(b["product_id"]) == product_id:
			var take := mini(remaining, int(b["qty"]))
			q_sum += int(b["quality"]) * take
			if not bool(b["is_organic"]):
				all_org = false
			b["qty"] = int(b["qty"]) - take
			remaining -= take
			if int(b["qty"]) <= 0:
				inventory.remove_at(i)
				continue
		i += 1
	return {
		"ok": true,
		"avg_quality": int(round(float(q_sum) / float(maxi(1, qty)))),
		"all_organic": all_org,
	}


func sell_batch_at_market(batch_id: int, total_days: int, season_index: int, date_label: String, allow_direct_fallback: bool = false) -> Dictionary:
	var on_market_day := is_market_day(total_days)
	if not on_market_day and not allow_direct_fallback:
		return {"ok": false, "reason": "Wochenmarkt ist jeden Samstag geöffnet! (Noch %d Tage)" % days_until_market(total_days)}

	var idx := -1
	for i in range(inventory.size()):
		if int(inventory[i].get("id", -1)) == batch_id:
			idx = i
			break
	if idx < 0:
		return {"ok": false, "reason": "Ware nicht mehr im Lager"}

	var b: Dictionary = inventory[idx]
	var pid: String = str(b["product_id"])
	var qty: int = int(b["qty"])
	var unit_price: int = calculate_batch_unit_price(b, false, false)
	if not on_market_day and allow_direct_fallback:
		unit_price = maxi(4, int(round(float(unit_price) * 0.72))) # Direktabgabe unter der Woche bringt 72%
	var revenue: int = unit_price * qty
	inventory.remove_at(idx)

	# Oversupply drops demand slightly!
	var cur_d: float = float(demand_factors.get(pid, 1.0))
	demand_factors[pid] = clampf(cur_d - 0.06 * float(qty), 0.55, 1.45)
	recalculate_market_prices(season_index, false)

	var pdef: Dictionary = GameData.get_product(pid)
	var pname: String = str(pdef.get("name", pid))
	var cat_lbl := "Wochenmarkt" if on_market_day else "Direktverkauf"
	record_transaction(date_label, cat_lbl, "%dx %s (%s)" % [qty, pname, QUALITY_NAMES[int(b["quality"])]], revenue)
	pending_sfx.append("money_in")
	return {"ok": true, "revenue": revenue, "name": pname, "qty": qty}


func sell_all_at_market(total_days: int, season_index: int, date_label: String) -> Dictionary:
	if not is_market_day(total_days):
		return {"ok": false, "reason": "Der Wochenmarkt ist nur samstags geöffnet!"}
	if inventory.is_empty():
		return {"ok": false, "reason": "Dein Lager ist leer."}
	var total_rev := 0
	var count := 0
	var ids: Array[int] = []
	for b in inventory:
		ids.append(int(b["id"]))
	for bid in ids:
		var r := sell_batch_at_market(bid, total_days, season_index, date_label, false)
		if bool(r.get("ok", false)):
			total_rev += int(r.get("revenue", 0))
			count += int(r.get("qty", 0))
	return {"ok": true, "revenue": total_rev, "count": count}


# ==============================================================================
# 2. VERARBEITUNGSSTATIONEN
# ==============================================================================
func register_station(gx: int, gz: int, station_id: String) -> void:
	var key := "%d_%d" % [gx, gz]
	if not stations.has(key):
		stations[key] = {
			"gx": gx,
			"gz": gz,
			"station_id": station_id,
			"level": 1,
			"jobs": [],
		}


func unregister_station(gx: int, gz: int) -> void:
	var key := "%d_%d" % [gx, gz]
	if stations.has(key):
		stations.erase(key)


func get_station_speed_mult(level_num: int) -> float:
	match clampi(level_num, 1, 3):
		2: return 1.35
		3: return 1.75
		_: return 1.0


func get_station_capacity(level_num: int) -> int:
	return clampi(level_num, 1, 3)


func get_station_upgrade_cost(tile_key: String) -> int:
	if not stations.has(tile_key):
		return 0
	var st: Dictionary = stations[tile_key]
	var lvl: int = int(st.get("level", 1))
	if lvl >= 3:
		return 0
	var odef: Dictionary = GameData.get_object(str(st.get("station_id", "")))
	var costs: Array = odef.get("upgrade_costs", [110, 220])
	var idx := clampi(lvl - 1, 0, costs.size() - 1)
	return int(costs[idx])


func upgrade_station(tile_key: String, sim_money: int, sandbox: bool, date_label: String) -> Dictionary:
	if not stations.has(tile_key):
		return {"ok": false, "reason": "Station nicht gefunden"}
	var st: Dictionary = stations[tile_key]
	var lvl: int = int(st.get("level", 1))
	if lvl >= 3:
		return {"ok": false, "reason": "Bereits auf Maximalstufe 3"}
	var cost: int = get_station_upgrade_cost(tile_key)
	if not sandbox and sim_money < cost:
		return {"ok": false, "reason": "Nicht genug Budget (%d €)" % cost}
	st["level"] = lvl + 1
	var odef: Dictionary = GameData.get_object(str(st.get("station_id", "")))
	if not sandbox:
		record_transaction(date_label, "Ausbau", "%s Stufe %d" % [str(odef.get("name", "")), lvl + 1], -cost)
	pending_sfx.append("unlock")
	return {"ok": true, "cost": cost, "new_level": lvl + 1}


func start_recipe(tile_key: String, recipe_id: String, player_level: int, sandbox: bool) -> Dictionary:
	if not stations.has(tile_key):
		return {"ok": false, "reason": "Station nicht gefunden"}
	var st: Dictionary = stations[tile_key]
	var rdef: Dictionary = GameData.get_recipe(recipe_id)
	if rdef.is_empty():
		return {"ok": false, "reason": "Unbekanntes Rezept"}
	if str(rdef.get("station_id", "")) != str(st.get("station_id", "")):
		return {"ok": false, "reason": "Falsche Verarbeitungsstation"}
	var req_lvl: int = int(rdef.get("unlock_level", 1))
	if not sandbox and player_level < req_lvl:
		return {"ok": false, "reason": "Erst ab Level %d freigeschaltet" % req_lvl}

	var jobs: Array = st.get("jobs", [])
	var cap: int = get_station_capacity(int(st.get("level", 1)))
	if jobs.size() >= cap:
		return {"ok": false, "reason": "Kapazität voll (%d/%d) – baue Station aus!" % [jobs.size(), cap]}

	var inputs: Dictionary = rdef.get("inputs", {})
	for pid in inputs.keys():
		var need: int = int(inputs[pid])
		if get_stock_count(str(pid)) < need:
			var pdef: Dictionary = GameData.get_product(str(pid))
			return {"ok": false, "reason": "Es fehlt: %dx %s" % [need, str(pdef.get("name", pid))]}

	var avg_q := 1
	var all_org := true
	if inputs.size() > 0:
		var q_acc := 0
		var q_cnt := 0
		for pid in inputs.keys():
			var res := consume_stock(str(pid), int(inputs[pid]))
			q_acc += int(res.get("avg_quality", 1))
			q_cnt += 1
			if not bool(res.get("all_organic", true)):
				all_org = false
		avg_q = clampi(int(round(float(q_acc) / float(maxi(1, q_cnt)))), 0, 2)

	var base_hours: float = float(rdef.get("duration_hours", 6.0))
	var eff_hours: float = base_hours / get_station_speed_mult(int(st.get("level", 1)))
	jobs.append({
		"recipe_id": recipe_id,
		"progress_hours": 0.0,
		"total_hours": eff_hours,
		"quality": avg_q,
		"is_organic": all_org,
	})
	st["jobs"] = jobs
	var st_id: String = str(st.get("station_id", ""))
	if st_id == "gartenkueche" or st_id == "aussenkueche":
		pending_sfx.append("proc_cook")
	elif st_id == "saftpresse":
		pending_sfx.append("proc_press")
	elif st_id == "kraeutertrockner":
		pending_sfx.append("proc_dry")
	else:
		pending_sfx.append("place_wood")
	return {"ok": true, "recipe_name": str(rdef.get("name", recipe_id)), "station_id": st_id}


func has_active_station_job(gx: int, gz: int) -> bool:
	var key := "%d_%d" % [gx, gz]
	if not stations.has(key):
		return false
	var jobs: Array = stations[key].get("jobs", [])
	return not jobs.is_empty()


func step_stations(hours_delta: float, sim: GardenSimulation) -> void:
	for k in stations.keys():
		var st: Dictionary = stations[k]
		var jobs: Array = st.get("jobs", [])
		var st_id: String = str(st.get("station_id", ""))
		# Auto-queue autonomous stations (Bienenstock, Hühnerstall) when idle
		if jobs.is_empty() and (st_id == "bienenstock" or st_id == "huehnerstall"):
			var auto_rec := "rec_bluetenhonig" if st_id == "bienenstock" else "rec_freilandeier"
			start_recipe(k, auto_rec, sim.level, true)
			jobs = st.get("jobs", [])

		if jobs.is_empty():
			continue

		# Active job (index 0) progresses; level 3 processes 2 slots in parallel!
		var active_slots := 2 if int(st.get("level", 1)) >= 3 else 1
		var finished_indices: Array[int] = []
		for j_idx in range(mini(active_slots, jobs.size())):
			var job: Dictionary = jobs[j_idx]
			job["progress_hours"] = float(job["progress_hours"]) + hours_delta
			if float(job["progress_hours"]) >= float(job["total_hours"]):
				finished_indices.append(j_idx)

		finished_indices.reverse()
		for f_idx in finished_indices:
			var job: Dictionary = jobs[f_idx]
			jobs.remove_at(f_idx)
			var rdef: Dictionary = GameData.get_recipe(str(job["recipe_id"]))
			if not rdef.is_empty():
				var out_pid: String = str(rdef.get("output_product_id", ""))
				var out_qty: int = int(rdef.get("output_qty", 1))
				var out_pdef: Dictionary = GameData.get_product(out_pid)
				var qual: int = clampi(int(job.get("quality", 1)) + (1 if int(st.get("level", 1)) >= 3 else 0), 0, 2)
				var is_heir: bool = bool(out_pdef.get("is_heirloom", false))
				add_to_inventory(out_pid, out_qty, qual, bool(job.get("is_organic", true)), is_heir)
				sim.add_xp(int(rdef.get("xp", 25)))
				pending_toasts.append("Verarbeitung fertig: %dx %s (%s)!" % [out_qty, str(out_pdef.get("name", out_pid)), QUALITY_NAMES[qual]])
				pending_sfx.append("proc_done")
		st["jobs"] = jobs


# ==============================================================================
# 3. DAILY & WEEKLY TICK: SPOILAGE, MAINTENANCE, VISITORS, BILLS
# ==============================================================================
func on_new_day(sim: GardenSimulation, total_days: int, month_rolled: bool, prev_month_name: String, prev_year: int) -> void:
	var date_lbl := "%s T%d J%d" % [sim.get_month_name().substr(0, 3), sim.day, sim.year]
	var wd := get_weekday_index(total_days)

	# 1. Inventory spoilage tick
	var spoiled_count := 0
	var i := 0
	while i < inventory.size():
		var b: Dictionary = inventory[i]
		b["shelf_days_left"] = int(b["shelf_days_left"]) - 1
		if int(b["shelf_days_left"]) <= 0:
			spoiled_count += int(b["qty"])
			inventory.remove_at(i)
			continue
		i += 1
	if spoiled_count > 0:
		pending_toasts.append("%d frische Produkte im Lager verdorben – verarbeite sie rechtzeitig!" % spoiled_count)

	# 2. Maintenance decay on wood / pond / path objects
	var decay_mult := 1.35 if sim.weather == "Regen" else 1.0
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "":
			var odef: Dictionary = GameData.get_object(oid)
			var mtype: String = str(odef.get("maintenance_type", _infer_maintenance_type(oid)))
			if mtype != "none":
				var cur_c: float = float(t.get("condition", 1.0))
				t["condition"] = maxf(0.25, cur_c - 0.035 * decay_mult)

	# 3. Watering helper automatically waters thirsty plants!
	if helper_watering:
		for t in sim.tiles:
			if str(t.get("plant_id", "")) != "" and float(t.get("moisture", 0.5)) < 0.65:
				t["moisture"] = clampf(float(t["moisture"]) + 0.45, 0.0, 1.0)
				t["watered_today"] = true

	# 4. Saturday Wochenmarkt reminder
	if wd == 5:
		pending_toasts.append("Heute ist Samstag – der Wochenmarkt ist geöffnet!")

	# 5. Garden visitors on open days!
	if open_days.has(wd):
		_run_visitor_day(sim, date_lbl)

	# 6. Weekly tick on Monday (weekday 0)
	if wd == 0:
		_on_new_week(sim, date_lbl)

	# 7. Monthly tick on month roll
	if month_rolled:
		_on_new_month(sim, date_lbl, prev_month_name, prev_year)

	# 8. Check low-funds advisor warning
	_check_low_funds_warning(sim, total_days)


func _infer_maintenance_type(oid: String) -> String:
	if oid == "gartenteich":
		return "pond"
	if oid == "natursteinweg":
		return "path"
	if oid in ["hochbeet_holz", "holzbank_kissen", "pavillon", "rosenbogen", "staketenzaun", "insektenhotel", "regentonne"]:
		return "wood"
	return "none"


func _run_visitor_day(sim: GardenSimulation, date_lbl: String) -> void:
	var seats := 0
	var paths := 0
	var lights := 0
	var weeds := 0
	var worn_objs := 0
	var has_market_stand := false
	for t in sim.tiles:
		if bool(t.get("weed", false)):
			weeds += 1
		var oid: String = str(t.get("object_id", ""))
		if oid == "":
			continue
		if oid == "holzbank_kissen":
			seats += 2
		elif oid == "pavillon":
			seats += 4
		elif oid == "gartencafe":
			seats += 4
		elif oid == "natursteinweg":
			paths += 1
		elif oid == "marktstand":
			has_market_stand = true
		var odef: Dictionary = GameData.get_object(oid)
		if bool(odef.get("is_light", false)):
			lights += 1
		if float(t.get("condition", 1.0)) < 0.65:
			worn_objs += 1

	var fair_price: float = 4.0 + sim.garden_stars * 2.4 + (reputation / 100.0) * 3.5 + (2.0 if evening_open and lights >= 2 else 0.0)
	var price_ratio: float = float(ticket_price) / maxf(1.0, fair_price)
	var price_factor := 1.0
	if price_ratio > 1.15:
		price_factor = maxf(0.18, 1.0 - (price_ratio - 1.15) * 1.15)
	elif price_ratio < 0.85:
		price_factor = minf(1.25, 1.0 + (0.85 - price_ratio) * 0.4)

	var weather_factor := 1.0
	if sim.weather == "Regen":
		weather_factor = 0.58
	elif sim.weather == "Hitzewelle":
		weather_factor = 0.82

	var base_visitors: float = 3.0 + sim.garden_stars * 4.2 + style_bonus * 6.0 + (reputation / 100.0) * 10.0 + float(mini(seats, 8)) * 0.6 + float(mini(paths, 10)) * 0.35
	if evening_open and lights >= 2:
		base_visitors *= 1.25
	if helper_cashier:
		base_visitors *= 1.20
	var visitor_count: int = maxi(1, int(round(base_visitors * price_factor * weather_factor)))

	# Satisfaction 0..100
	var sat: float = 42.0 + sim.garden_stars * 9.5 + style_bonus * 12.0
	sat += minf(10.0, float(seats) * 2.0)
	sat += minf(8.0, float(paths) * 1.2)
	if evening_open:
		sat += 8.0 if lights >= 2 else -12.0
	sat -= float(weeds) * 1.6
	sat -= float(worn_objs) * 4.5
	if sim.weather == "Regen":
		sat -= 8.0
	if price_ratio > 1.2:
		sat -= (price_ratio - 1.2) * 32.0
	sat = clampf(sat, 10.0, 100.0)

	var ticket_rev: int = visitor_count * ticket_price
	if ticket_rev > 0:
		sim.earn_money(ticket_rev)
		record_transaction(date_lbl, "Gartenbesuche", "%d Besucher × %d € Eintritt" % [visitor_count, ticket_price], ticket_rev)

	# Hofladen sales (visitors prefer processed goods!)
	var shop_rev := 0
	var shop_items := 0
	if farm_shop_auto_sell and not inventory.is_empty():
		var buyers: int = maxi(1, int(round(float(visitor_count) * (0.35 + (sat / 100.0) * 0.35) * (1.2 if helper_cashier else 1.0))))
		var max_to_sell := mini(buyers, 6)
		for _b in range(max_to_sell):
			var chosen_idx := _find_best_farm_shop_batch()
			if chosen_idx < 0:
				break
			var batch: Dictionary = inventory[chosen_idx]
			var price_u: int = calculate_batch_unit_price(batch, true, has_market_stand)
			shop_rev += price_u
			shop_items += 1
			batch["qty"] = int(batch["qty"]) - 1
			if int(batch["qty"]) <= 0:
				inventory.remove_at(chosen_idx)
		if shop_rev > 0:
			sim.earn_money(shop_rev)
			record_transaction(date_lbl, "Hofladen", "%d Produkte an Besucher verkauft" % shop_items, shop_rev)

	# Reputation update
	var rep_delta: float = (sat - 55.0) * 0.14
	if price_ratio > 1.35:
		rep_delta -= 2.5
	reputation = clampf(reputation + rep_delta, 0.0, 100.0)

	# Generate authentic German visitor review
	var rev := _generate_visitor_review(sat, price_ratio, seats, lights, weeds, worn_objs, shop_items, date_lbl)
	reviews.push_front(rev)
	if reviews.size() > MAX_REVIEWS:
		reviews.resize(MAX_REVIEWS)

	last_visit_report = {
		"date": date_lbl,
		"visitors": visitor_count,
		"satisfaction": int(round(sat)),
		"ticket_rev": ticket_rev,
		"shop_rev": shop_rev,
		"shop_items": shop_items,
		"rep_delta": snappedf(rep_delta, 0.1),
		"fair_price": int(round(fair_price)),
	}
	sim.add_xp(mini(45, visitor_count * 2))
	pending_toasts.append("Öffnungstag: %d Besucher (%d%% Zufrieden) • +%d € Eintritt%s" % [
		visitor_count,
		int(round(sat)),
		ticket_rev,
		(" • +%d € Hofladen" % shop_rev) if shop_rev > 0 else "",
	])
	pending_sfx.append("money_in")


func _find_best_farm_shop_batch() -> int:
	# Prefer processed goods first, then flowers/fresh
	for i in range(inventory.size()):
		var pdef: Dictionary = GameData.get_product(str(inventory[i].get("product_id", "")))
		if bool(pdef.get("is_processed", false)):
			return i
	return 0 if inventory.size() > 0 else -1


func _generate_visitor_review(sat: float, price_ratio: float, seats: int, lights: int, weeds: int, worn_objs: int, shop_items: int, date_lbl: String) -> Dictionary:
	var names := ["Frau Weber", "Familie Klein", "Lukas M.", "Oma Ingrid", "Tanja & Ben", "Herr Bergmann", "Sophie K.", "Gartenclub Lindau"]
	var author: String = names[randi() % names.size()]
	var stars := clampi(int(round(sat / 20.0)), 1, 5)
	var text := ""
	if price_ratio > 1.35:
		text = "Schöner Garten, aber der Eintritt war uns leider etwas zu teuer."
	elif worn_objs >= 2:
		text = "Tolle Pflanzen, aber einige Holzobjekte oder Wege könnten Pflege vertragen."
	elif weeds >= 6:
		text = "Potenzial ist da, doch ziemlich viel Wildwuchs auf der Wiese."
	elif sat >= 82.0:
		if shop_items > 0:
			text = "Traumhafter Garten und köstliche Produkte im Hofladen – wir kommen wieder!"
		elif evening_open and lights >= 2:
			text = "Die Abendbeleuchtung war einfach magisch! Wunderschöne Atmosphäre."
		else:
			text = "Ein echtes Kleinod! Liebevoll gestaltet, super gemütlich und gepflegt."
	elif seats == 0:
		text = "Hübsche Beete, aber eine gemütliche Bank zum Verweilen hat gefehlt."
	else:
		text = "Netter Ausflug am Wochenende, wir freuen uns auf die nächste Saison!"
	return {"author": author, "stars": stars, "text": text, "date": date_lbl}


func _on_new_week(sim: GardenSimulation, date_lbl: String) -> void:
	# 1. Demand recovery toward 1.0
	for pid in demand_factors.keys():
		var d: float = float(demand_factors[pid])
		demand_factors[pid] = lerpf(d, 1.0, 0.35)

	# 2. Market event tick / roll
	if event_weeks_left > 0:
		event_weeks_left -= 1
		if event_weeks_left <= 0:
			active_event.clear()
	if active_event.is_empty() and not GameData.market_events.is_empty() and randf() < 0.48:
		var s_idx := sim.get_season_index()
		var candidates: Array[Dictionary] = []
		for ev in GameData.market_events:
			var sh: int = int(ev.get("season_hint", -1))
			if sh == -1 or sh == s_idx:
				candidates.append(ev)
		if candidates.size() > 0:
			active_event = candidates[randi() % candidates.size()].duplicate(true)
			event_weeks_left = int(active_event.get("duration_weeks", 2))
			pending_toasts.append("Marktereignis: %s" % str(active_event.get("title", "")))

	recalculate_market_prices(sim.get_season_index(), true)

	# 3. Weekly running costs (electricity, animal feed, helper wages)
	if not sim.sandbox_mode:
		var costs := get_weekly_cost_estimate(sim)
		var power_c: int = int(costs["power"])
		var feed_c: int = int(costs["feed"])
		var helper_c: int = int(costs["helpers"])
		if power_c > 0:
			sim.spend_money(power_c)
			record_transaction(date_lbl, "Strom", "Wöchentliche Stromkosten", -power_c)
		if feed_c > 0:
			sim.spend_money(feed_c)
			record_transaction(date_lbl, "Tierfutter", "Futter für Hühnerstall", -feed_c)
		if helper_c > 0:
			sim.spend_money(helper_c)
			record_transaction(date_lbl, "Helfer", "Wochenlohn Gartenhelfer", -helper_c)


func _on_new_month(sim: GardenSimulation, date_lbl: String, prev_month_name: String, prev_year: int) -> void:
	# Monthly loan interest
	if loan_balance > 0 and not sim.sandbox_mode:
		var interest: int = maxi(5, int(round(float(loan_balance) * LOAN_MONTHLY_INTEREST)))
		sim.spend_money(interest)
		total_interest_paid += interest
		record_transaction(date_lbl, "Bank & Zinsen", "Monatszinsen Gartenbank (8%)", -interest)
		pending_toasts.append("Gartenbank: %d € Monatszinsen abgebucht" % interest)
	archive_month(prev_month_name, prev_year)


func _check_low_funds_warning(sim: GardenSimulation, total_days: int) -> void:
	if sim.sandbox_mode:
		return
	var weekly := get_weekly_cost_estimate(sim)
	var proj_cost: int = int(weekly["total"])
	if (sim.money < 60 or (proj_cost > 0 and sim.money < proj_cost)) and total_days - _low_funds_warned_day >= 3:
		_low_funds_warned_day = total_days
		var spk := "flora" if randf() < 0.5 else "rosa"
		var msg := "Achtung, unser Kontostand wird knapp (%d €)! Verkaufe Waren am Samstag auf dem Wochenmarkt, öffne den Garten für Besucher oder nutze zur Not einen kleinen Kredit der Gartenbank." % sim.money
		pending_advisor_warning = {"speaker": spk, "text": msg}


# ==============================================================================
# 4. RUNNING COSTS & MAINTENANCE HELPERS
# ==============================================================================
func has_compost(sim: GardenSimulation) -> bool:
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "" and bool(GameData.get_object(oid).get("is_compost", false)):
			return true
	return false


func get_power_discount(sim: GardenSimulation) -> float:
	var disc := 0.0
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "":
			disc = maxf(disc, float(GameData.get_object(oid).get("power_discount", 0.0)))
	return disc


func get_weekly_cost_estimate(sim: GardenSimulation) -> Dictionary:
	var raw_power := 0
	var feed := 0
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid == "":
			continue
		var odef: Dictionary = GameData.get_object(oid)
		if bool(odef.get("is_light", false)):
			raw_power += 3
		elif oid == "gartenteich":
			raw_power += 4
		raw_power += int(odef.get("power_cost", 0))
		feed += int(odef.get("feed_cost", 0))

	var p_disc := get_power_discount(sim)
	var power := int(round(float(raw_power) * (1.0 - p_disc)))
	var helpers := (HELPER_WATER_WAGE if helper_watering else 0) + (HELPER_CASHIER_WAGE if helper_cashier else 0)
	return {
		"power_raw": raw_power,
		"power_discount": p_disc,
		"power": power,
		"feed": feed,
		"helpers": helpers,
		"total": power + feed + helpers,
	}


func get_weathered_tiles(sim: GardenSimulation) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "" and float(t.get("condition", 1.0)) < 0.85:
			var odef: Dictionary = GameData.get_object(oid)
			res.append({
				"gx": int(t["x"]),
				"gz": int(t["z"]),
				"name": str(odef.get("name", oid)),
				"condition": float(t.get("condition", 1.0)),
				"cost": MAINTENANCE_REPAIR_COST,
			})
	return res


# ==============================================================================
# 5. GARTENBANK (LOANS)
# ==============================================================================
func take_loan(amount: int, sim: GardenSimulation, date_label: String) -> Dictionary:
	if sim.sandbox_mode:
		return {"ok": false, "reason": "Im Sandbox-Modus nicht nötig"}
	if amount <= 0:
		return {"ok": false, "reason": "Ungültiger Betrag"}
	if loan_balance + amount > LOAN_MAX_LIMIT:
		return {"ok": false, "reason": "Kreditlimit (%d €) überschritten!" % LOAN_MAX_LIMIT}
	loan_balance += amount
	sim.earn_money(amount)
	record_transaction(date_label, "Bank & Zinsen", "Gartenbank-Kredit aufgenommen", amount)
	pending_sfx.append("money_in")
	return {"ok": true, "loan_balance": loan_balance}


func repay_loan(amount: int, sim: GardenSimulation, date_label: String) -> Dictionary:
	if loan_balance <= 0:
		return {"ok": false, "reason": "Kein offener Kredit"}
	var pay := mini(amount, loan_balance)
	if not sim.sandbox_mode and sim.money < pay:
		return {"ok": false, "reason": "Nicht genug Guthaben (%d €)" % pay}
	sim.spend_money(pay)
	loan_balance -= pay
	record_transaction(date_label, "Bank & Zinsen", "Kredittilgung Gartenbank", -pay)
	pending_sfx.append("money_out")
	return {"ok": true, "paid": pay, "loan_balance": loan_balance}


# ==============================================================================
# 6. GARTENSCHAU & BALANCING
# ==============================================================================
func can_enter_garden_show(sim: GardenSimulation) -> Dictionary:
	var s_idx := sim.get_season_index()
	var show: Dictionary = GameData.get_garden_show(s_idx)
	if show.is_empty():
		return {"ok": false, "reason": "Aktuell keine Gartenschau"}
	var key := "%d_%d" % [sim.year, s_idx]
	if shows_entered_keys.has(key):
		return {"ok": false, "reason": "Diese Saison bereits teilgenommen!", "show": show}
	var min_s: float = float(show.get("min_stars", 1.5))
	if sim.garden_stars < min_s:
		return {"ok": false, "reason": "Mindestens %.1f ★ benötigt (aktuell %.1f ★)" % [min_s, sim.garden_stars], "show": show}
	return {"ok": true, "show": show}


func enter_garden_show(sim: GardenSimulation, date_label: String) -> Dictionary:
	var chk := can_enter_garden_show(sim)
	if not bool(chk.get("ok", false)):
		return chk
	var show: Dictionary = chk["show"]
	var s_idx := sim.get_season_index()
	var key := "%d_%d" % [sim.year, s_idx]
	shows_entered_keys.append(key)

	var base_p: int = int(show.get("base_prize", 180))
	var per_s: float = float(show.get("star_bonus_per_point", 80))
	var val_bonus: int = mini(150, int(garden_value / 25))
	var prize: int = base_p + int(round(sim.garden_stars * per_s)) + val_bonus
	var rep_gain: float = float(show.get("reputation_gain", 6.0))
	var xp_gain: int = int(show.get("xp_reward", 100))

	sim.earn_money(prize)
	sim.add_xp(xp_gain)
	reputation = clampf(reputation + rep_gain, 0.0, 100.0)
	record_transaction(date_label, "Gartenschau", "Preisgeld: %s" % str(show.get("title", "")), prize)
	trophies.push_front({
		"title": str(show.get("title", "")),
		"season": sim.get_season_name(),
		"year": sim.year,
		"stars": sim.garden_stars,
		"prize": prize,
	})
	pending_sfx.append("quest")
	return {"ok": true, "prize": prize, "xp": xp_gain, "rep": rep_gain, "title": str(show.get("title", ""))}


func compute_garden_value_and_style(sim: GardenSimulation) -> void:
	var val := 0
	var style_counts: Dictionary = {}
	var total_styled := 0
	for t in sim.tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "":
			var odef: Dictionary = GameData.get_object(oid)
			var cond: float = float(t.get("condition", 1.0))
			val += int(round(float(odef.get("price", 0)) * (0.6 + 0.4 * cond)))
			var st: String = str(odef.get("style", ""))
			if st != "":
				style_counts[st] = int(style_counts.get(st, 0)) + 1
				total_styled += 1
		var pid: String = str(t.get("plant_id", ""))
		if pid != "":
			var pdef: Dictionary = GameData.get_plant(pid)
			val += int(pdef.get("price", 10)) + int(round(float(t.get("plant_growth", 0.0)) * 20.0))

	for k in stations.keys():
		var st_lvl: int = int(stations[k].get("level", 1))
		val += (st_lvl - 1) * 140

	garden_value = val
	if total_styled >= 3:
		var best_st := "Bauerngarten"
		var best_c := 0
		for st_name in style_counts.keys():
			if int(style_counts[st_name]) > best_c:
				best_c = int(style_counts[st_name])
				best_st = str(st_name)
		dominant_style = best_st
		style_bonus = clampf((float(best_c) / float(total_styled)) * 0.65, 0.0, 0.65)
	else:
		style_bonus = 0.0


# ==============================================================================
# SERIALIZATION & SAVE MIGRATION
# ==============================================================================
func to_save_dict() -> Dictionary:
	return {
		"inventory": inventory.duplicate(true),
		"next_batch_id": _next_batch_id,
		"demand_factors": demand_factors.duplicate(true),
		"price_history": price_history.duplicate(true),
		"active_event": active_event.duplicate(true),
		"event_weeks_left": event_weeks_left,
		"stations": stations.duplicate(true),
		"open_days": open_days.duplicate(),
		"ticket_price": ticket_price,
		"evening_open": evening_open,
		"farm_shop_auto_sell": farm_shop_auto_sell,
		"reputation": snappedf(reputation, 0.1),
		"last_visit_report": last_visit_report.duplicate(true),
		"reviews": reviews.duplicate(true),
		"helper_watering": helper_watering,
		"helper_cashier": helper_cashier,
		"ledger": ledger.slice(0, 80),
		"monthly_history": monthly_history.duplicate(true),
		"current_month_income": current_month_income,
		"current_month_expense": current_month_expense,
		"loan_balance": loan_balance,
		"total_interest_paid": total_interest_paid,
		"shows_entered_keys": shows_entered_keys.duplicate(),
		"trophies": trophies.duplicate(true),
	}


func from_save_dict(raw: Variant, season_index: int) -> void:
	reset_new_economy(season_index)
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		# Graceful migration for v1/v2 saves without economy data!
		return
	var d: Dictionary = raw
	if d.get("inventory") is Array:
		inventory.clear()
		for b in d["inventory"]:
			if b is Dictionary:
				inventory.append(b.duplicate(true))
	_next_batch_id = maxi(1, int(d.get("next_batch_id", inventory.size() + 1)))
	if d.get("demand_factors") is Dictionary:
		for k in (d["demand_factors"] as Dictionary).keys():
			demand_factors[str(k)] = clampf(float(d["demand_factors"][k]), 0.55, 1.45)
	if d.get("price_history") is Dictionary:
		for k in (d["price_history"] as Dictionary).keys():
			if d["price_history"][k] is Array:
				price_history[str(k)] = (d["price_history"][k] as Array).duplicate()
	if d.get("active_event") is Dictionary:
		active_event = (d["active_event"] as Dictionary).duplicate(true)
	event_weeks_left = int(d.get("event_weeks_left", 0))
	if d.get("stations") is Dictionary:
		stations = (d["stations"] as Dictionary).duplicate(true)
	if d.get("open_days") is Array:
		open_days.clear()
		for od in d["open_days"]:
			open_days.append(clampi(int(od), 0, 6))
	ticket_price = clampi(int(d.get("ticket_price", 8)), 0, 50)
	evening_open = bool(d.get("evening_open", false))
	farm_shop_auto_sell = bool(d.get("farm_shop_auto_sell", true))
	reputation = clampf(float(d.get("reputation", 20.0)), 0.0, 100.0)
	if d.get("last_visit_report") is Dictionary:
		last_visit_report = (d["last_visit_report"] as Dictionary).duplicate(true)
	if d.get("reviews") is Array:
		reviews.clear()
		for rv in d["reviews"]:
			if rv is Dictionary:
				reviews.append(rv.duplicate(true))
	helper_watering = bool(d.get("helper_watering", false))
	helper_cashier = bool(d.get("helper_cashier", false))
	if d.get("ledger") is Array:
		ledger.clear()
		for le in d["ledger"]:
			if le is Dictionary:
				ledger.append(le.duplicate(true))
	if d.get("monthly_history") is Array:
		monthly_history.clear()
		for mh in d["monthly_history"]:
			if mh is Dictionary:
				monthly_history.append(mh.duplicate(true))
	current_month_income = int(d.get("current_month_income", 0))
	current_month_expense = int(d.get("current_month_expense", 0))
	loan_balance = maxi(0, int(d.get("loan_balance", 0)))
	total_interest_paid = maxi(0, int(d.get("total_interest_paid", 0)))
	if d.get("shows_entered_keys") is Array:
		shows_entered_keys.clear()
		for sk in d["shows_entered_keys"]:
			shows_entered_keys.append(str(sk))
	if d.get("trophies") is Array:
		trophies.clear()
		for tr in d["trophies"]:
			if tr is Dictionary:
				trophies.append(tr.duplicate(true))

	recalculate_market_prices(season_index, false)
