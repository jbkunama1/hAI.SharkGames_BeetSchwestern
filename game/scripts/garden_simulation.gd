class_name GardenSimulation
extends RefCounted
## Pure simulation module for BeetSchwestern: grid, soil, plants, weather, seasons, economy, quests, and undo/redo.

const GRID_W: int = 20
const GRID_H: int = 16
const SEASONS: Array[String] = ["Frühling", "Sommer", "Herbst", "Winter"]
const MONTHS: Array[String] = [
	"März", "April", "Mai",
	"Juni", "Juli", "August",
	"September", "Oktober", "November",
	"Dezember", "Januar", "Februar"
]
const WEATHERS: Array[String] = ["Sonne", "Regen", "Hitzewelle"]

# Grid tiles: Array of GRID_W * GRID_H Dictionaries
var tiles: Array[Dictionary] = []

# Time & weather
var day_time: float = 9.5 # 0..24 hours, starts at 09:30 sunny morning
var day: int = 1
var month_index: int = 0 # 0..11 (starts in März = Frühling)
var year: int = 1
var time_speed: float = 1.0 # 0, 1, 2, 4
var weather: String = "Sonne"
var forecast: Array[String] = ["Sonne", "Regen", "Sonne"]

# Economy & progression
var economy: EconomyManager = EconomyManager.new()
var neighbors: NeighborsManager = NeighborsManager.new()
var sandbox_mode: bool = false
var money: int = 450
var xp: int = 0
var level: int = 1
var garden_stars: float = 0.5
var rating_breakdown: Dictionary = {
	"ertrag": 0.0,
	"aesthetik": 0.0,
	"biodiversitaet": 0.0,
	"gemuetlichkeit": 0.0,
}

# Quest / Tutorial state
var tutorial_skipped: bool = false
var completed_quests: Array[String] = []
var quest_progress: Dictionary = {} # quest_id -> { step_id -> {"count": int, "items": Array, "done": bool} }
var pinned_quest_id: String = ""
var quest_star_bonus: float = 0.0
var all_quests_done: bool = false
var snapshots_taken: int = 0

# Undo / Redo stacks
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
const MAX_UNDO: int = 40

# Signals emitted via callbacks / events dictionary for clean decoupling
var dirty_tiles: Array[Vector2i] = []
var day_changed: bool = false
var leveled_up: bool = false
var plant_grew_stage: bool = false
var quest_advanced_message: Dictionary = {}


func init_new_garden(is_sandbox: bool = false) -> void:
	sandbox_mode = is_sandbox
	money = 99999 if sandbox_mode else 450
	xp = 0
	level = 1
	day_time = 9.5
	day = 1
	month_index = 0
	year = 1
	time_speed = 1.0
	weather = "Sonne"
	forecast = ["Sonne", "Regen", "Sonne"]
	tutorial_skipped = is_sandbox
	completed_quests.clear()
	quest_progress.clear()
	pinned_quest_id = ""
	quest_star_bonus = 0.0
	all_quests_done = false
	snapshots_taken = 0
	undo_stack.clear()
	redo_stack.clear()
	leveled_up = false
	plant_grew_stage = false
	economy.reset_new_economy(0)
	neighbors.reset_new_state(0)
	_sync_active_quests()

	tiles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 202604

	for z in range(GRID_H):
		for x in range(GRID_W):
			# Leave a welcoming open center clearing around (8..11, 6..9) for first raised bed & bench
			var in_center := (x >= 7 and x <= 12 and z >= 5 and z <= 10)
			var has_weed := false
			if not in_center and rng.randf() < 0.17:
				has_weed = true
			elif in_center and rng.randf() < 0.04:
				has_weed = true

			var tile := {
				"x": x,
				"z": z,
				"moisture": clampf(0.48 + rng.randf_range(-0.08, 0.08), 0.1, 1.0),
				"nutrients": clampf(0.65 + rng.randf_range(-0.1, 0.1), 0.2, 1.0),
				"sun": 0.90,
				"weed": has_weed,
				"object_id": "",
				"object_rot": 0.0,
				"object_offset_x": 0.0,
				"object_offset_z": 0.0,
				"condition": 1.0,
				"is_organic": true,
				"plant_id": "",
				"plant_growth": 0.0,
				"plant_stage": 0,
				"watered_today": false,
				"harvest_ready": false,
				"last_crop_id": "",
				"repeat_crop_count": 0,
			}
			tiles.append(tile)

	recalculate_sun_and_rating()


func is_valid_coord(gx: int, gz: int) -> bool:
	return gx >= 0 and gx < GRID_W and gz >= 0 and gz < GRID_H


func get_tile(gx: int, gz: int) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {}
	return tiles[gz * GRID_W + gx]


func get_season_index() -> int:
	return int(month_index / 3) % 4


func get_season_name() -> String:
	return SEASONS[get_season_index()]


func get_month_name() -> String:
	return MONTHS[month_index % 12]


func get_total_days() -> int:
	return (year - 1) * 120 + month_index * 10 + (day - 1)


func get_weekday_index() -> int:
	return economy.get_weekday_index(get_total_days())


func get_weekday_name() -> String:
	return economy.get_weekday_name(get_total_days())


func is_market_day() -> bool:
	return economy.is_market_day(get_total_days())


func get_date_label() -> String:
	return "%s T%d J%d" % [get_month_name().substr(0, 3), day, year]


func is_object_unlocked(object_id: String) -> bool:
	if sandbox_mode:
		return true
	var odef: Dictionary = GameData.get_object(object_id)
	return level >= int(odef.get("unlock_level", 1))


func is_plant_unlocked(plant_id: String) -> bool:
	if sandbox_mode:
		return true
	var pdef: Dictionary = GameData.get_plant(plant_id)
	return level >= int(pdef.get("unlock_level", 1))


func get_water_cost() -> int:
	if sandbox_mode:
		return 0
	var discount := 0.0
	for t in tiles:
		var oid: String = str(t.get("object_id", ""))
		if oid != "":
			var odef: Dictionary = GameData.get_object(oid)
			discount = maxf(discount, float(odef.get("water_discount", 0.0)))
	return maxi(1, int(round(4.0 * (1.0 - discount))))


func can_afford(cost: int) -> bool:
	return sandbox_mode or money >= cost


func spend_money(cost: int) -> void:
	if sandbox_mode:
		return
	money = maxi(0, money - cost)


func earn_money(amount: int) -> void:
	if sandbox_mode:
		return
	money += amount


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= level * 120:
		xp -= level * 120
		level += 1
		leveled_up = true


func step(delta: float) -> void:
	dirty_tiles.clear()
	day_changed = false
	plant_grew_stage = false
	if time_speed <= 0.0:
		return

	# 1x speed = 1 in-game hour per 3.2 real seconds (~76s per full day)
	var hours_delta := (delta / 3.2) * time_speed
	day_time += hours_delta
	if day_time >= 24.0:
		day_time -= 24.0
		_advance_day()

	# Step processing stations
	economy.step_stations(hours_delta, self)

	# Continuous soil & plant simulation
	var day_fraction := hours_delta / 24.0
	var evap_rate := 0.22
	if weather == "Hitzewelle":
		evap_rate = 0.42
	elif weather == "Regen":
		evap_rate = -0.55 # Rain refills moisture!

	for i in range(tiles.size()):
		var t: Dictionary = tiles[i]
		var old_m: float = float(t["moisture"])
		var new_m := clampf(old_m - evap_rate * day_fraction, 0.05, 1.0)
		t["moisture"] = new_m

		var pid: String = str(t["plant_id"])
		if pid != "" and not bool(t["harvest_ready"]):
			var pdef: Dictionary = GameData.get_plant(pid)
			var growth_days := maxf(1.0, float(pdef.get("growth_days", 3.0)))
			var rate := 1.0

			# Moisture factor
			var need_w := float(pdef.get("water_need", 0.5))
			if new_m >= need_w * 0.7:
				rate *= 1.15
			elif new_m < 0.2:
				rate *= 0.35

			# Raised bed bonus
			var oid: String = str(t["object_id"])
			if oid != "":
				var odef: Dictionary = GameData.get_object(oid)
				rate *= (1.0 + float(odef.get("soil_bonus", 0.0)))

			# Companion planting bonus (good neighbors within 1 tile)
			if _has_good_neighbor(int(t["x"]), int(t["z"]), pdef):
				rate *= 1.25

			# Winter slows growth
			if get_season_index() == 3:
				rate *= 0.35

			var g := clampf(float(t["plant_growth"]) + (day_fraction / growth_days) * rate * 2.2, 0.0, 1.0)
			t["plant_growth"] = g
			var stage_models: Array = pdef.get("stage_models", [])
			var max_stage := maxi(0, stage_models.size() - 1)
			var new_stage := mini(max_stage, int(floor(g * float(max_stage + 1))))
			if g >= 1.0:
				new_stage = max_stage
				t["harvest_ready"] = true
			if new_stage != int(t["plant_stage"]):
				t["plant_stage"] = new_stage
				plant_grew_stage = true
				dirty_tiles.append(Vector2i(int(t["x"]), int(t["z"])))


func _has_good_neighbor(gx: int, gz: int, pdef: Dictionary) -> bool:
	var goods: Array = pdef.get("good_neighbors", [])
	if goods.is_empty():
		return false
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var nt := get_tile(gx + dx, gz + dz)
			if not nt.is_empty():
				var npid := str(nt.get("plant_id", ""))
				if npid != "" and goods.has(npid):
					return true
	return false


func _advance_day() -> void:
	day_changed = true
	var prev_month_name := get_month_name()
	var prev_year := year
	var month_rolled := false
	day += 1
	if day > 10: # 10 days per month for snappy cozy seasonal progression!
		day = 1
		month_rolled = true
		month_index = (month_index + 1) % 12
		if month_index == 0:
			year += 1

	# Roll weather from forecast
	if forecast.size() > 0:
		weather = forecast.pop_front()
	var season := get_season_index()
	var roll := randf()
	var next_w := "Sonne"
	if season == 1 and roll < 0.32:
		next_w = "Hitzewelle"
	elif roll < 0.30:
		next_w = "Regen"
	forecast.append(next_w)

	for t in tiles:
		t["watered_today"] = false

	economy.on_new_day(self, get_total_days(), month_rolled, prev_month_name, prev_year)
	neighbors.on_new_day(self, get_total_days())
	recalculate_sun_and_rating()


func advance_to_next_market_day() -> int:
	var days_adv := 0
	var guard := 0
	while not is_market_day() and guard < 7:
		day_time = 9.0
		_advance_day()
		economy.step_stations(12.0, self)
		days_adv += 1
		guard += 1
	return days_adv


func can_place_object(gx: int, gz: int, object_id: String) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false, "reason": "Außerhalb des Grundstücks"}
	var odef: Dictionary = GameData.get_object(object_id)
	if odef.is_empty():
		return {"ok": false, "reason": "Unbekanntes Objekt"}
	if not is_object_unlocked(object_id):
		return {"ok": false, "reason": "Freigeschaltet ab Level %d" % int(odef.get("unlock_level", 1))}
	var price: int = int(odef.get("price", 0))
	if not can_afford(price):
		return {"ok": false, "reason": "Nicht genug Budget (%d €)" % price}
	var t := get_tile(gx, gz)
	if str(t["object_id"]) != "":
		return {"ok": false, "reason": "Feld ist bereits bebaut"}
	if str(t["plant_id"]) != "" and not bool(odef.get("allows_planting", false)):
		return {"ok": false, "reason": "Hier wächst bereits eine Pflanze"}
	return {"ok": true, "cost": price}


func place_object(gx: int, gz: int, object_id: String, rot_deg: float = 0.0, offset: Vector2 = Vector2.ZERO, record_undo: bool = true) -> Dictionary:
	var chk := can_place_object(gx, gz, object_id)
	if not bool(chk.get("ok", false)):
		return chk
	var t := get_tile(gx, gz)
	var odef: Dictionary = GameData.get_object(object_id)
	var price: int = int(odef.get("price", 0))
	var had_weed: bool = bool(t["weed"])

	spend_money(price)
	if not sandbox_mode and price > 0:
		economy.record_transaction(get_date_label(), "Bau & Objekte", str(odef.get("name", object_id)), -price)
	t["weed"] = false
	t["object_id"] = object_id
	t["object_rot"] = rot_deg
	t["object_offset_x"] = offset.x
	t["object_offset_z"] = offset.y
	t["condition"] = 1.0
	if bool(odef.get("allows_planting", false)):
		t["nutrients"] = clampf(float(t["nutrients"]) + 0.25, 0.0, 1.0)
	if bool(odef.get("is_station", false)):
		economy.register_station(gx, gz, object_id)
	add_xp(int(odef.get("xp", 10)))

	if record_undo:
		_push_undo({
			"type": "place_object",
			"gx": gx, "gz": gz,
			"object_id": object_id,
			"rot_deg": rot_deg,
			"offset_x": offset.x, "offset_z": offset.y,
			"price": price,
			"had_weed": had_weed,
		})

	recalculate_sun_and_rating()
	_check_quest_trigger("build", object_id, {"gx": gx, "gz": gz})
	return {"ok": true, "cost": price}


func can_plant(gx: int, gz: int, plant_id: String) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false, "reason": "Außerhalb des Grundstücks"}
	var pdef: Dictionary = GameData.get_plant(plant_id)
	if pdef.is_empty():
		return {"ok": false, "reason": "Unbekannte Pflanze"}
	if not is_plant_unlocked(plant_id):
		return {"ok": false, "reason": "Freigeschaltet ab Level %d" % int(pdef.get("unlock_level", 1))}
	var price: int = int(pdef.get("price", 0))
	if not can_afford(price):
		return {"ok": false, "reason": "Nicht genug Budget (%d €)" % price}
	var t := get_tile(gx, gz)
	if str(t["plant_id"]) != "":
		return {"ok": false, "reason": "Hier wächst schon eine Pflanze"}
	var oid: String = str(t["object_id"])
	if oid != "":
		var odef: Dictionary = GameData.get_object(oid)
		if not bool(odef.get("allows_planting", false)):
			return {"ok": false, "reason": "Auf diesem Objekt kann man nicht pflanzen"}
	return {"ok": true, "cost": price}


func plant_seed(gx: int, gz: int, plant_id: String, record_undo: bool = true) -> Dictionary:
	var chk := can_plant(gx, gz, plant_id)
	if not bool(chk.get("ok", false)):
		return chk
	var t := get_tile(gx, gz)
	var pdef: Dictionary = GameData.get_plant(plant_id)
	var price: int = int(pdef.get("price", 0))
	var had_weed: bool = bool(t["weed"])

	spend_money(price)
	if not sandbox_mode and price > 0:
		economy.record_transaction(get_date_label(), "Saatgut", str(pdef.get("name", plant_id)), -price)
	t["weed"] = false
	t["plant_id"] = plant_id
	t["plant_growth"] = 0.05
	t["plant_stage"] = 0
	t["harvest_ready"] = false
	add_xp(int(pdef.get("xp", 15)) / 2)

	if record_undo:
		_push_undo({
			"type": "plant_seed",
			"gx": gx, "gz": gz,
			"plant_id": plant_id,
			"price": price,
			"had_weed": had_weed,
		})

	recalculate_sun_and_rating()
	var oid: String = str(t["object_id"])
	var in_bed := oid != "" and bool(GameData.get_object(oid).get("allows_planting", false))
	var has_comp := _has_companion_pair(gx, gz, plant_id, pdef)
	_check_quest_trigger("plant", plant_id, {"gx": gx, "gz": gz, "in_bed": in_bed, "object_id": oid, "companion": has_comp})
	return {"ok": true, "cost": price}


func water_tile(gx: int, gz: int) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false, "reason": "Ungültiges Feld"}
	var cost := get_water_cost()
	if not can_afford(cost):
		return {"ok": false, "reason": "Nicht genug Budget für Wasser"}
	var t := get_tile(gx, gz)
	spend_money(cost)
	if not sandbox_mode and cost > 0:
		economy.record_transaction(get_date_label(), "Wasser", "Gießen", -cost)
	t["moisture"] = clampf(float(t["moisture"]) + 0.55, 0.0, 1.0)
	t["watered_today"] = true

	# Give a satisfying immediate boost to young seedlings when watered!
	var pid: String = str(t["plant_id"])
	if pid != "" and not bool(t["harvest_ready"]):
		t["plant_growth"] = clampf(float(t["plant_growth"]) + 0.18, 0.0, 1.0)
		var pdef: Dictionary = GameData.get_plant(pid)
		var stage_models: Array = pdef.get("stage_models", [])
		var max_stage := maxi(0, stage_models.size() - 1)
		t["plant_stage"] = mini(max_stage, int(floor(float(t["plant_growth"]) * float(max_stage + 1))))
		if float(t["plant_growth"]) >= 1.0:
			t["plant_stage"] = max_stage
			t["harvest_ready"] = true
		_check_quest_trigger("water", pid, {"gx": gx, "gz": gz})
	return {"ok": true, "cost": cost, "plant_id": pid}


func fertilize_tile(gx: int, gz: int) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false, "reason": "Ungültiges Feld"}
	var t := get_tile(gx, gz)
	var use_compost := economy.has_compost(self)
	var cost := 0 if (use_compost or sandbox_mode) else EconomyManager.SYNTHETIC_FERTILIZER_COST
	if not can_afford(cost):
		return {"ok": false, "reason": "Nicht genug Budget (%d €)" % cost}
	if cost > 0:
		spend_money(cost)
		economy.record_transaction(get_date_label(), "Dünger", "Kunstdünger", -cost)
		t["is_organic"] = false
	else:
		t["is_organic"] = true
	t["nutrients"] = clampf(float(t["nutrients"]) + 0.45, 0.0, 1.0)
	add_xp(5)
	return {"ok": true, "cost": cost, "used_compost": use_compost}


func maintain_tile(gx: int, gz: int) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false, "reason": "Ungültiges Feld"}
	var t := get_tile(gx, gz)
	var oid: String = str(t.get("object_id", ""))
	if oid == "":
		return {"ok": false, "reason": "Hier steht kein Objekt zum Warten"}
	if float(t.get("condition", 1.0)) >= 0.95:
		return {"ok": false, "reason": "Objekt ist bereits in bestem Zustand!"}
	var cost := 0 if sandbox_mode else EconomyManager.MAINTENANCE_REPAIR_COST
	if not can_afford(cost):
		return {"ok": false, "reason": "Nicht genug Budget (%d €)" % cost}
	if cost > 0:
		spend_money(cost)
		var odef: Dictionary = GameData.get_object(oid)
		economy.record_transaction(get_date_label(), "Wartung", "Pflege: %s" % str(odef.get("name", oid)), -cost)
	t["condition"] = 1.0
	add_xp(8)
	recalculate_sun_and_rating()
	return {"ok": true, "cost": cost}


func maintain_all_objects() -> Dictionary:
	var worn := economy.get_weathered_tiles(self)
	if worn.is_empty():
		return {"ok": false, "reason": "Alle Gartenobjekte sind bestens gepflegt!"}
	var total_cost := 0 if sandbox_mode else worn.size() * EconomyManager.MAINTENANCE_REPAIR_COST
	if not can_afford(total_cost):
		return {"ok": false, "reason": "Nicht genug Budget (%d € für %d Objekte)" % [total_cost, worn.size()]}
	for w in worn:
		var t := get_tile(int(w["gx"]), int(w["gz"]))
		t["condition"] = 1.0
	if total_cost > 0:
		spend_money(total_cost)
		economy.record_transaction(get_date_label(), "Wartung", "Komplettwartung (%d Objekte)" % worn.size(), -total_cost)
	add_xp(worn.size() * 6)
	recalculate_sun_and_rating()
	return {"ok": true, "count": worn.size(), "cost": total_cost}


func harvest_or_clear(gx: int, gz: int) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false}
	var t := get_tile(gx, gz)
	if bool(t["harvest_ready"]) and str(t["plant_id"]) != "":
		var pid: String = str(t["plant_id"])
		var pdef: Dictionary = GameData.get_plant(pid)

		# Quality calculation (0=Bronze, 1=Silber, 2=Gold) from care, soil, raised bed & companion planting!
		var q_score := 0.0
		q_score += float(t.get("moisture", 0.5)) * 0.8
		q_score += float(t.get("nutrients", 0.5)) * 1.0
		var oid: String = str(t.get("object_id", ""))
		if oid != "" and bool(GameData.get_object(oid).get("allows_planting", false)):
			q_score += 0.55
		if _has_companion_pair(gx, gz, pid, pdef):
			q_score += 0.65
		# Fruchtfolge penalty on repeat same crop
		if str(t["last_crop_id"]) == pid:
			t["repeat_crop_count"] = int(t["repeat_crop_count"]) + 1
			if int(t["repeat_crop_count"]) >= 2:
				q_score -= 0.7
		else:
			t["last_crop_id"] = pid
			t["repeat_crop_count"] = 0

		var quality := 0
		if q_score >= 2.05:
			quality = 2 # Gold
		elif q_score >= 1.35:
			quality = 1 # Silber

		var is_org := bool(t.get("is_organic", true))
		var is_heir := bool(pdef.get("is_heirloom", false))
		var batch := economy.add_to_inventory(pid, 1, quality, is_org, is_heir)
		var est_val := economy.calculate_batch_unit_price(batch, false, false)

		add_xp(int(pdef.get("xp", 20)))
		t["plant_id"] = ""
		t["plant_growth"] = 0.0
		t["plant_stage"] = 0
		t["harvest_ready"] = false
		t["nutrients"] = clampf(float(t["nutrients"]) - 0.12, 0.15, 1.0)
		recalculate_sun_and_rating()
		_check_quest_trigger("harvest", pid, {"gx": gx, "gz": gz})
		return {
			"ok": true,
			"action": "harvest",
			"value": est_val,
			"name": str(pdef.get("name", pid)),
			"quality_name": EconomyManager.QUALITY_NAMES[quality],
			"is_organic": is_org,
			"is_heirloom": is_heir,
		}

	if bool(t["weed"]):
		t["weed"] = false
		earn_money(5)
		if not sandbox_mode:
			economy.record_transaction(get_date_label(), "Gartenpflege", "Wildwuchs entfernt", 5)
		add_xp(5)
		recalculate_sun_and_rating()
		return {"ok": true, "action": "weed", "value": 5}

	return {"ok": false}


func demolish_tile(gx: int, gz: int, record_undo: bool = true) -> Dictionary:
	if not is_valid_coord(gx, gz):
		return {"ok": false}
	var t := get_tile(gx, gz)
	var oid: String = str(t["object_id"])
	var pid: String = str(t["plant_id"])
	if oid == "" and pid == "" and not bool(t["weed"]):
		return {"ok": false}

	if pid != "":
		var pdef: Dictionary = GameData.get_plant(pid)
		var refund: int = int(pdef.get("price", 0)) / 2
		earn_money(refund)
		t["plant_id"] = ""
		t["plant_growth"] = 0.0
		t["plant_stage"] = 0
		t["harvest_ready"] = false
		recalculate_sun_and_rating()
		return {"ok": true, "refund": refund}

	if oid != "":
		var odef: Dictionary = GameData.get_object(oid)
		var refund: int = int(round(float(odef.get("price", 0)) * 0.7))
		var old_rot := float(t["object_rot"])
		var old_ox := float(t["object_offset_x"])
		var old_oz := float(t["object_offset_z"])
		earn_money(refund)
		if not sandbox_mode and refund > 0:
			economy.record_transaction(get_date_label(), "Bau & Objekte", "Rückbau: %s" % str(odef.get("name", oid)), refund)
		if bool(odef.get("is_station", false)):
			economy.unregister_station(gx, gz)
		t["object_id"] = ""
		t["object_rot"] = 0.0
		t["object_offset_x"] = 0.0
		t["object_offset_z"] = 0.0
		t["condition"] = 1.0
		if record_undo:
			_push_undo({
				"type": "demolish_object",
				"gx": gx, "gz": gz,
				"object_id": oid,
				"rot_deg": old_rot,
				"offset_x": old_ox, "offset_z": old_oz,
				"refund": refund,
			})
		recalculate_sun_and_rating()
		return {"ok": true, "refund": refund}

	if bool(t["weed"]):
		t["weed"] = false
		earn_money(5)
		return {"ok": true, "refund": 5}

	return {"ok": false}


func _push_undo(entry: Dictionary) -> void:
	undo_stack.append(entry)
	if undo_stack.size() > MAX_UNDO:
		undo_stack.pop_front()
	redo_stack.clear()


func undo() -> Dictionary:
	if undo_stack.is_empty():
		return {"ok": false}
	var act: Dictionary = undo_stack.pop_back()
	var gx: int = int(act["gx"])
	var gz: int = int(act["gz"])
	var t := get_tile(gx, gz)
	var typ: String = str(act["type"])

	if typ == "place_object":
		t["object_id"] = ""
		t["object_rot"] = 0.0
		t["object_offset_x"] = 0.0
		t["object_offset_z"] = 0.0
		t["weed"] = bool(act.get("had_weed", false))
		earn_money(int(act.get("price", 0)))
	elif typ == "plant_seed":
		t["plant_id"] = ""
		t["plant_growth"] = 0.0
		t["plant_stage"] = 0
		t["harvest_ready"] = false
		t["weed"] = bool(act.get("had_weed", false))
		earn_money(int(act.get("price", 0)))
	elif typ == "demolish_object":
		t["object_id"] = str(act["object_id"])
		t["object_rot"] = float(act["rot_deg"])
		t["object_offset_x"] = float(act["offset_x"])
		t["object_offset_z"] = float(act["offset_z"])
		spend_money(int(act.get("refund", 0)))

	redo_stack.append(act)
	recalculate_sun_and_rating()
	return {"ok": true, "coord": Vector2i(gx, gz)}


func redo() -> Dictionary:
	if redo_stack.is_empty():
		return {"ok": false}
	var act: Dictionary = redo_stack.pop_back()
	var gx: int = int(act["gx"])
	var gz: int = int(act["gz"])
	var typ: String = str(act["type"])
	if typ == "place_object":
		var res := place_object(gx, gz, str(act["object_id"]), float(act["rot_deg"]), Vector2(float(act["offset_x"]), float(act["offset_z"])), false)
		if bool(res.get("ok", false)):
			undo_stack.append(act)
			return {"ok": true, "coord": Vector2i(gx, gz)}
	elif typ == "plant_seed":
		var res := plant_seed(gx, gz, str(act["plant_id"]), false)
		if bool(res.get("ok", false)):
			undo_stack.append(act)
			return {"ok": true, "coord": Vector2i(gx, gz)}
	elif typ == "demolish_object":
		var res := demolish_tile(gx, gz, false)
		if bool(res.get("ok", false)):
			undo_stack.append(act)
			return {"ok": true, "coord": Vector2i(gx, gz)}
	return {"ok": false}


func _has_companion_pair(gx: int, gz: int, plant_id: String, pdef: Dictionary) -> bool:
	if _has_good_neighbor(gx, gz, pdef):
		return true
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var nt := get_tile(gx + dx, gz + dz)
			if not nt.is_empty():
				var npid: String = str(nt.get("plant_id", ""))
				if npid != "":
					var npdef: Dictionary = GameData.get_plant(npid)
					var ngoods: Array = npdef.get("good_neighbors", [])
					if ngoods.has(plant_id):
						return true
	return false


func notify_photo_taken() -> void:
	snapshots_taken += 1
	_check_quest_trigger("photo", "snapshot", {"stars": garden_stars})


func notify_grill_started(recipe_id: String) -> void:
	_check_quest_trigger("grill", recipe_id)


func _are_prereqs_met(q: Dictionary) -> bool:
	var prereqs: Array = q.get("prereqs", [])
	for pr in prereqs:
		if not completed_quests.has(str(pr)):
			return false
	return true


func _sync_active_quests() -> void:
	if GameData.quests.is_empty():
		return
	var active_ids: Array[String] = []
	for q in GameData.quests:
		var qid: String = str(q.get("id", ""))
		if qid == "" or completed_quests.has(qid):
			continue
		if _are_prereqs_met(q):
			active_ids.append(qid)
			if not quest_progress.has(qid):
				var sp: Dictionary = {}
				var steps: Array = q.get("steps", [])
				for st in steps:
					if st is Dictionary:
						sp[str(st.get("id", ""))] = {"count": 0, "items": [], "done": false}
				quest_progress[qid] = sp

	all_quests_done = active_ids.is_empty() and completed_quests.size() >= GameData.quests.size()
	if pinned_quest_id == "" or not active_ids.has(pinned_quest_id):
		pinned_quest_id = active_ids[0] if active_ids.size() > 0 else ""


func get_active_quest_ids() -> Array[String]:
	if tutorial_skipped or all_quests_done:
		return []
	var res: Array[String] = []
	for q in GameData.quests:
		var qid: String = str(q.get("id", ""))
		if qid != "" and not completed_quests.has(qid) and _are_prereqs_met(q):
			res.append(qid)
	return res


func set_pinned_quest(quest_id: String) -> void:
	var actives := get_active_quest_ids()
	if actives.has(quest_id):
		pinned_quest_id = quest_id


func cycle_pinned_quest(dir: int = 1) -> void:
	var actives := get_active_quest_ids()
	if actives.size() <= 1:
		return
	var idx := actives.find(pinned_quest_id)
	if idx < 0:
		idx = 0
	pinned_quest_id = actives[(idx + dir + actives.size()) % actives.size()]


func get_quest_snapshot(quest_id: String) -> Dictionary:
	var q: Dictionary = GameData.get_quest(quest_id)
	if q.is_empty():
		return {}
	var steps: Array = q.get("steps", [])
	var qprog: Dictionary = quest_progress.get(quest_id, {})
	var step_infos: Array[Dictionary] = []
	var done_count := 0
	var focus_step: Dictionary = {}

	for st in steps:
		if not (st is Dictionary):
			continue
		var sid: String = str(st.get("id", ""))
		var cond: Dictionary = st.get("condition", {})
		var target_n: int = maxi(1, int(cond.get("count", 1)))
		var p_entry: Dictionary = qprog.get(sid, {"count": 0, "items": [], "done": false})
		var is_done: bool = bool(p_entry.get("done", false))
		if completed_quests.has(quest_id):
			is_done = true
		var cur_n: int = target_n if is_done else mini(target_n, int(p_entry.get("count", 0)))
		if is_done:
			done_count += 1
		var sinfo := {
			"id": sid,
			"short": str(st.get("short", "")),
			"speaker": str(st.get("speaker", "flora")),
			"dialogue": str(st.get("dialogue", "")),
			"current": cur_n,
			"target": target_n,
			"done": is_done,
		}
		step_infos.append(sinfo)
		if focus_step.is_empty() and not is_done:
			focus_step = sinfo

	if focus_step.is_empty() and step_infos.size() > 0:
		focus_step = step_infos[step_infos.size() - 1]

	var status := "locked"
	if completed_quests.has(quest_id):
		status = "completed"
	elif _are_prereqs_met(q):
		status = "active"

	return {
		"id": quest_id,
		"quest_title": str(q.get("title", "")),
		"giver": str(q.get("giver", "flora")),
		"giver_label": str(q.get("giver_label", "Flora")),
		"status": status,
		"steps": step_infos,
		"done_steps": done_count,
		"step_count": step_infos.size(),
		"step_short": str(focus_step.get("short", "")),
		"speaker": str(focus_step.get("speaker", "flora")),
		"dialogue": str(focus_step.get("dialogue", "")),
		"reward_money": int(q.get("reward_money", 100)),
		"reward_xp": int(q.get("reward_xp", 80)),
		"star_boost": float(q.get("star_boost", 0.0)),
		"unlock_label": str(q.get("unlock_label", "")),
	}


func get_current_quest_info() -> Dictionary:
	if tutorial_skipped or all_quests_done:
		return {}
	_sync_active_quests()
	if pinned_quest_id == "":
		return {}
	return get_quest_snapshot(pinned_quest_id)


func get_all_quests_status() -> Array[Dictionary]:
	_sync_active_quests()
	var list: Array[Dictionary] = []
	for q in GameData.quests:
		var qid: String = str(q.get("id", ""))
		if qid != "":
			list.append(get_quest_snapshot(qid))
	return list


func _matches_step_condition(cond: Dictionary, action_type: String, target_id: String, meta: Dictionary) -> bool:
	if str(cond.get("type", "")) != action_type:
		return false

	var targets: Array = cond.get("targets", [])
	if targets.size() > 0 and not targets.has(target_id):
		return false

	var cat: String = str(cond.get("category", ""))
	if cat != "":
		if action_type == "build":
			var odef: Dictionary = GameData.get_object(target_id)
			if str(odef.get("category", "")) != cat:
				return false
		elif action_type == "plant" or action_type == "water" or action_type == "harvest":
			var pdef: Dictionary = GameData.get_plant(target_id)
			if str(pdef.get("category", "")) != cat:
				return false

	if bool(cond.get("in_bed", false)) and not bool(meta.get("in_bed", false)):
		return false
	if bool(cond.get("companion", false)) and not bool(meta.get("companion", false)):
		return false
	var min_stars: float = float(cond.get("min_stars", 0.0))
	if min_stars > 0.0 and float(meta.get("stars", garden_stars)) < min_stars:
		return false

	return true


func _check_quest_trigger(action_type: String, target_id: String, meta: Dictionary = {}) -> void:
	if tutorial_skipped or all_quests_done:
		return
	_sync_active_quests()
	var actives := get_active_quest_ids()
	if actives.is_empty():
		return

	var completed_any_quest := false
	var progressed_step_msg: Dictionary = {}

	for qid in actives:
		var q: Dictionary = GameData.get_quest(qid)
		var steps: Array = q.get("steps", [])
		var qprog: Dictionary = quest_progress.get(qid, {})
		var is_sequential := (qid == "q1_traumbeet")

		var quest_progressed := false
		for st in steps:
			if not (st is Dictionary):
				continue
			var sid: String = str(st.get("id", ""))
			var p_entry: Dictionary = qprog.get(sid, {"count": 0, "items": [], "done": false})
			if bool(p_entry.get("done", false)):
				continue

			var cond: Dictionary = st.get("condition", {})
			if _matches_step_condition(cond, action_type, target_id, meta):
				var target_n: int = maxi(1, int(cond.get("count", 1)))
				var is_distinct: bool = bool(cond.get("distinct", false))
				var changed := false
				if is_distinct:
					var items: Array = p_entry.get("items", [])
					if not items.has(target_id):
						items.append(target_id)
						p_entry["items"] = items
						p_entry["count"] = items.size()
						changed = true
				else:
					p_entry["count"] = int(p_entry.get("count", 0)) + 1
					changed = true

				if changed:
					quest_progressed = true
					if int(p_entry["count"]) >= target_n:
						p_entry["done"] = true
					qprog[sid] = p_entry
					if progressed_step_msg.is_empty() or qid == pinned_quest_id:
						progressed_step_msg = {
							"completed": false,
							"quest_id": qid,
							"quest_title": str(q.get("title", "")),
							"step_done": bool(p_entry["done"]),
							"step_short": str(st.get("short", "")),
							"speaker": str(st.get("speaker", "flora")),
							"dialogue": str(st.get("dialogue", "")),
						}

			if is_sequential:
				break # Tutorial guides step by step

		if quest_progressed:
			quest_progress[qid] = qprog
			# Check if all steps in this quest are now done
			var all_done := true
			for st in steps:
				if st is Dictionary:
					var sid: String = str(st.get("id", ""))
					var pe: Dictionary = qprog.get(sid, {})
					if not bool(pe.get("done", false)):
						all_done = false
						break

			if all_done:
				completed_any_quest = true
				completed_quests.append(qid)
				var rm: int = int(q.get("reward_money", 100))
				var rxp: int = int(q.get("reward_xp", 80))
				var sb: float = float(q.get("star_boost", 0.0))
				earn_money(rm)
				if not sandbox_mode and rm > 0:
					economy.record_transaction(get_date_label(), "Aufträge", str(q.get("title", "Auftrag")), rm)
				add_xp(rxp)
				quest_star_bonus += sb
				recalculate_sun_and_rating()
				quest_advanced_message = {
					"completed": true,
					"quest_id": qid,
					"quest_title": str(q.get("title", "")),
					"speaker": str(q.get("complete_speaker", "rosa")),
					"dialogue": str(q.get("complete_dialogue", "Auftrag abgeschlossen!")),
					"reward_money": rm,
					"reward_xp": rxp,
					"star_boost": sb,
					"unlock_label": str(q.get("unlock_label", "")),
				}
				_sync_active_quests()

	if not completed_any_quest and not progressed_step_msg.is_empty():
		quest_advanced_message = progressed_step_msg


func recalculate_sun_and_rating() -> void:
	# 1. Reset sun and apply soft shadows near trees
	for t in tiles:
		t["sun"] = 0.92 if weather != "Regen" else 0.55

	var ertrag_pts := 0.0
	var aesth_pts := 0.0
	var bio_pts := 0.0
	var cozy_pts := 0.0

	for t in tiles:
		var oid: String = str(t["object_id"])
		var pid: String = str(t["plant_id"])
		if oid != "":
			var odef: Dictionary = GameData.get_object(oid)
			var cond: float = float(t.get("condition", 1.0))
			var cond_mult := 1.0 if cond >= 0.75 else (0.55 if cond >= 0.5 else 0.25)
			aesth_pts += float(odef.get("aesthetics", 0)) * cond_mult
			bio_pts += float(odef.get("biodiversity", 0))
			cozy_pts += float(odef.get("coziness", 0)) * (0.7 + 0.3 * cond)
			if bool(odef.get("is_station", false)):
				ertrag_pts += 12.0
		if pid != "":
			var pdef: Dictionary = GameData.get_plant(pid)
			ertrag_pts += 14.0 + float(t["plant_growth"]) * 10.0
			aesth_pts += float(pdef.get("aesthetics", 0))
			bio_pts += float(pdef.get("biodiversity", 0))
			cozy_pts += float(pdef.get("coziness", 0))
			if pid == "apfelbaum":
				var gx: int = int(t["x"])
				var gz: int = int(t["z"])
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						var nt := get_tile(gx + dx, gz + dz)
						if not nt.is_empty():
							nt["sun"] = maxf(0.35, float(nt["sun"]) - 0.35)

	economy.compute_garden_value_and_style(self)
	var val_boost: float = clampf(float(economy.garden_value) / 2500.0, 0.0, 0.35)

	rating_breakdown["ertrag"] = clampf(ertrag_pts / 90.0, 0.0, 1.0)
	rating_breakdown["aesthetik"] = clampf((aesth_pts / 110.0) + economy.style_bonus * 0.25, 0.0, 1.0)
	rating_breakdown["biodiversitaet"] = clampf(bio_pts / 90.0, 0.0, 1.0)
	rating_breakdown["gemuetlichkeit"] = clampf(cozy_pts / 90.0, 0.0, 1.0)

	var avg: float = (
		float(rating_breakdown["ertrag"])
		+ float(rating_breakdown["aesthetik"])
		+ float(rating_breakdown["biodiversitaet"])
		+ float(rating_breakdown["gemuetlichkeit"])
	) / 4.0
	garden_stars = snappedf(clampf(0.5 + avg * 4.2 + quest_star_bonus + val_boost, 0.5, 5.0), 0.1)


func to_save_dict() -> Dictionary:
	var compact_tiles: Array = []
	for t in tiles:
		if str(t["object_id"]) != "" or str(t["plant_id"]) != "" or bool(t["weed"]):
			compact_tiles.append({
				"x": int(t["x"]),
				"z": int(t["z"]),
				"m": snappedf(float(t["moisture"]), 0.01),
				"n": snappedf(float(t["nutrients"]), 0.01),
				"w": bool(t["weed"]),
				"o": str(t["object_id"]),
				"r": snappedf(float(t["object_rot"]), 1.0),
				"ox": snappedf(float(t["object_offset_x"]), 0.01),
				"oz": snappedf(float(t["object_offset_z"]), 0.01),
				"c": snappedf(float(t.get("condition", 1.0)), 0.01),
				"org": bool(t.get("is_organic", true)),
				"p": str(t["plant_id"]),
				"g": snappedf(float(t["plant_growth"]), 0.01),
				"s": int(t["plant_stage"]),
				"hr": bool(t["harvest_ready"]),
			})
	return {
		"schemaVersion": 4,
		"sandbox_mode": sandbox_mode,
		"money": money,
		"xp": xp,
		"level": level,
		"day_time": snappedf(day_time, 0.01),
		"day": day,
		"month_index": month_index,
		"year": year,
		"weather": weather,
		"tutorial_skipped": tutorial_skipped,
		"completed_quests": completed_quests.duplicate(),
		"quest_progress": quest_progress.duplicate(true),
		"pinned_quest_id": pinned_quest_id,
		"quest_star_bonus": snappedf(quest_star_bonus, 0.01),
		"all_quests_done": all_quests_done,
		"tiles": compact_tiles,
		"economy": economy.to_save_dict(),
		"neighbors": neighbors.to_save_dict(),
	}


func from_save_dict(raw: Dictionary) -> void:
	init_new_garden(bool(raw.get("sandbox_mode", false)))
	# Clear initial random weeds before restoring saved tiles
	for t in tiles:
		t["weed"] = false
	money = int(raw.get("money", money))
	xp = int(raw.get("xp", 0))
	level = maxi(1, int(raw.get("level", 1)))
	day_time = clampf(float(raw.get("day_time", 9.5)), 0.0, 23.99)
	day = clampi(int(raw.get("day", 1)), 1, 10)
	month_index = clampi(int(raw.get("month_index", 0)), 0, 11)
	year = maxi(1, int(raw.get("year", 1)))
	weather = str(raw.get("weather", "Sonne"))
	tutorial_skipped = bool(raw.get("tutorial_skipped", false))

	completed_quests.clear()
	quest_progress.clear()
	quest_star_bonus = float(raw.get("quest_star_bonus", 0.0))

	if int(raw.get("schemaVersion", 1)) >= 2:
		var cq: Variant = raw.get("completed_quests", [])
		if cq is Array:
			for qid in cq:
				completed_quests.append(str(qid))
		var qp: Variant = raw.get("quest_progress", {})
		if qp is Dictionary:
			quest_progress = qp.duplicate(true)
		pinned_quest_id = str(raw.get("pinned_quest_id", ""))
	else:
		# Migrate v1 linear quest index gracefully
		var old_idx := int(raw.get("active_quest_index", 0))
		if old_idx >= 1:
			completed_quests.append("q1_traumbeet")
			quest_star_bonus = 0.1

	_sync_active_quests()

	# Load or migrate economy data (v1/v2 saves get clean starter defaults!)
	economy.from_save_dict(raw.get("economy", {}), get_season_index())

	# Load or migrate neighbors/cafe/events data (v1-v3 saves start with 0 hearts & unlocked Cafe blueprint!)
	neighbors.from_save_dict(raw.get("neighbors", {}), self)

	var saved_tiles: Variant = raw.get("tiles", [])
	if saved_tiles is Array:
		for st in saved_tiles:
			if st is Dictionary:
				var gx := int(st.get("x", -1))
				var gz := int(st.get("z", -1))
				var t := get_tile(gx, gz)
				if not t.is_empty():
					t["moisture"] = clampf(float(st.get("m", 0.5)), 0.05, 1.0)
					t["nutrients"] = clampf(float(st.get("n", 0.65)), 0.1, 1.0)
					t["weed"] = bool(st.get("w", false))
					t["object_id"] = str(st.get("o", ""))
					t["object_rot"] = float(st.get("r", 0.0))
					t["object_offset_x"] = float(st.get("ox", 0.0))
					t["object_offset_z"] = float(st.get("oz", 0.0))
					t["condition"] = clampf(float(st.get("c", 1.0)), 0.25, 1.0)
					t["is_organic"] = bool(st.get("org", true))
					t["plant_id"] = str(st.get("p", ""))
					t["plant_growth"] = clampf(float(st.get("g", 0.0)), 0.0, 1.0)
					t["plant_stage"] = int(st.get("s", 0))
					t["harvest_ready"] = bool(st.get("hr", false))
					var oid: String = str(t["object_id"])
					if oid != "" and bool(GameData.get_object(oid).get("is_station", false)):
						economy.register_station(gx, gz, oid)

	recalculate_sun_and_rating()
