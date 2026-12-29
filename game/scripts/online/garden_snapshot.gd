class_name GardenSnapshot
extends RefCounted
## Export/Import helpers for read-only multiplayer garden snapshots (`snapshot_version: 1`)
## and preview PNG capture (max 512x288, Base64).

const SNAPSHOT_VERSION: int = 1
const PREVIEW_MAX_W: int = 512
const PREVIEW_MAX_H: int = 288


static func export_snapshot(sim: GardenSimulation) -> Dictionary:
	if sim == null:
		return {"snapshot_version": SNAPSHOT_VERSION, "tiles": []}
	var compact_tiles: Array = []
	for t in sim.tiles:
		if str(t.get("object_id", "")) != "" or str(t.get("plant_id", "")) != "" or bool(t.get("weed", false)):
			compact_tiles.append({
				"x": int(t.get("x", 0)),
				"z": int(t.get("z", 0)),
				"m": snappedf(float(t.get("moisture", 0.5)), 0.01),
				"n": snappedf(float(t.get("nutrients", 0.65)), 0.01),
				"w": bool(t.get("weed", false)),
				"o": str(t.get("object_id", "")),
				"r": snappedf(float(t.get("object_rot", 0.0)), 1.0),
				"ox": snappedf(float(t.get("object_offset_x", 0.0)), 0.01),
				"oz": snappedf(float(t.get("object_offset_z", 0.0)), 0.01),
				"c": snappedf(float(t.get("condition", 1.0)), 0.01),
				"p": str(t.get("plant_id", "")),
				"g": snappedf(float(t.get("plant_growth", 0.0)), 0.01),
				"s": int(t.get("plant_stage", 0)),
				"hr": bool(t.get("harvest_ready", false)),
			})

	return {
		"snapshot_version": SNAPSHOT_VERSION,
		"grid_w": GardenSimulation.GRID_W,
		"grid_h": GardenSimulation.GRID_H,
		"day_time": snappedf(sim.day_time, 0.01),
		"day": sim.day,
		"month_index": sim.month_index,
		"year": sim.year,
		"weather": sim.weather,
		"level": sim.level,
		"stars": snappedf(sim.garden_stars, 0.1),
		"style": sim.economy.dominant_style,
		"tiles": compact_tiles,
	}


static func import_snapshot(snapshot: Dictionary) -> GardenSimulation:
	var sim := GardenSimulation.new()
	sim.init_new_garden(true)
	sim.time_speed = 0.0
	sim.tutorial_skipped = true

	# Clear random starter weeds before applying snapshot tiles
	for t in sim.tiles:
		t["weed"] = false

	if snapshot.is_empty():
		sim.recalculate_sun_and_rating()
		return sim

	var _ver: int = int(snapshot.get("snapshot_version", 1))
	sim.day_time = clampf(float(snapshot.get("day_time", 10.5)), 0.0, 23.99)
	sim.day = clampi(int(snapshot.get("day", 1)), 1, 10)
	sim.month_index = clampi(int(snapshot.get("month_index", 0)), 0, 11)
	sim.year = maxi(1, int(snapshot.get("year", 1)))
	var w_str: String = str(snapshot.get("weather", "Sonne"))
	sim.weather = w_str if GardenSimulation.WEATHERS.has(w_str) else "Sonne"
	sim.level = maxi(1, int(snapshot.get("level", 1)))

	var raw_tiles: Variant = snapshot.get("tiles", [])
	if raw_tiles is Array:
		for st in raw_tiles:
			if st is Dictionary:
				var gx: int = int(st.get("x", -1))
				var gz: int = int(st.get("z", -1))
				var tile: Dictionary = sim.get_tile(gx, gz)
				if tile.is_empty():
					continue
				tile["moisture"] = clampf(float(st.get("m", 0.55)), 0.05, 1.0)
				tile["nutrients"] = clampf(float(st.get("n", 0.65)), 0.1, 1.0)
				tile["weed"] = bool(st.get("w", false))
				var oid: String = str(st.get("o", ""))
				if oid != "" and not GameData.get_object(oid).is_empty():
					tile["object_id"] = oid
				tile["object_rot"] = float(st.get("r", 0.0))
				tile["object_offset_x"] = clampf(float(st.get("ox", 0.0)), -0.45, 0.45)
				tile["object_offset_z"] = clampf(float(st.get("oz", 0.0)), -0.45, 0.45)
				tile["condition"] = clampf(float(st.get("c", 1.0)), 0.25, 1.0)
				var pid: String = str(st.get("p", ""))
				if pid != "" and not GameData.get_plant(pid).is_empty():
					tile["plant_id"] = pid
					tile["plant_growth"] = clampf(float(st.get("g", 0.0)), 0.0, 1.0)
					tile["plant_stage"] = maxi(0, int(st.get("s", 0)))
					tile["harvest_ready"] = bool(st.get("hr", false))

	sim.recalculate_sun_and_rating()
	if snapshot.has("stars"):
		var s_val: float = float(snapshot.get("stars", sim.garden_stars))
		if not is_nan(s_val) and not is_inf(s_val):
			sim.garden_stars = clampf(snappedf(s_val, 0.1), 0.5, 5.0)
	if str(snapshot.get("style", "")) != "":
		sim.economy.dominant_style = str(snapshot.get("style", sim.economy.dominant_style))
	return sim


static func capture_preview_png_base64(viewport: Viewport) -> String:
	if viewport == null:
		return ""
	var tex: ViewportTexture = viewport.get_texture()
	if tex == null:
		return ""
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return ""

	var src_w: int = img.get_width()
	var src_h: int = img.get_height()
	if src_w > PREVIEW_MAX_W or src_h > PREVIEW_MAX_H:
		var scale_f: float = minf(float(PREVIEW_MAX_W) / float(src_w), float(PREVIEW_MAX_H) / float(src_h))
		var dst_w: int = maxi(1, int(round(float(src_w) * scale_f)))
		var dst_h: int = maxi(1, int(round(float(src_h) * scale_f)))
		img.resize(dst_w, dst_h, Image.INTERPOLATE_BILINEAR)

	var png_bytes: PackedByteArray = img.save_png_to_buffer()
	if png_bytes.is_empty():
		return ""
	return Marshalls.raw_to_base64(png_bytes)


static func build_sister_comment(sim: GardenSimulation, garden_meta: Dictionary) -> Dictionary:
	var plant_count: int = 0
	var obj_count: int = 0
	var has_pond: bool = false
	var has_cafe: bool = false
	var has_bench: bool = false
	var distinct_plants: Dictionary = {}

	if sim != null:
		for t in sim.tiles:
			var pid: String = str(t.get("plant_id", ""))
			var oid: String = str(t.get("object_id", ""))
			if pid != "":
				plant_count += 1
				distinct_plants[pid] = true
			if oid != "":
				obj_count += 1
				if oid == "gartenteich":
					has_pond = true
				elif oid == "gartencafe":
					has_cafe = true
				elif oid.find("bank") >= 0:
					has_bench = true

	var owner: String = str(garden_meta.get("owner_name", "diesem Garten"))
	var style: String = str(garden_meta.get("style", sim.economy.dominant_style if sim != null else "Bauerngarten"))
	var stars: float = float(garden_meta.get("stars", sim.garden_stars if sim != null else 0.5))

	if has_cafe:
		return {
			"speaker": "rosa",
			"text": "Schau mal, ein eigenes Gartencafé bei %s! Hier möchte man sofort bei Kaffee und Kuchen verweilen." % owner,
		}
	if distinct_plants.size() >= 5:
		return {
			"speaker": "flora",
			"text": "Beeindruckend! %s pflegt %d verschiedene Pflanzenarten – die Bienen und Schmetterlinge lieben diese Vielfalt!" % [owner, distinct_plants.size()],
		}
	if has_pond:
		return {
			"speaker": "rosa",
			"text": "Der Gartenteich verleiht diesem %s eine herrliche Ruhe. Eine wunderschöne Gestaltung!" % style,
		}
	if stars >= 4.0:
		return {
			"speaker": "flora",
			"text": "Wow, %.1f Sterne! Man sieht sofort, wie viel Herzblut %s in jedes Beet gesteckt hat." % [stars, owner],
		}
	if has_bench:
		return {
			"speaker": "rosa",
			"text": "Eine gemütliche Bank mitten im Grünen – der %s von %s lädt richtig zum Durchatmen ein!" % [style, owner],
		}
	if plant_count >= 4:
		return {
			"speaker": "flora",
			"text": "Hier sprießt und gedeiht es prächtig! %d liebevoll gepflegte Pflanzen warten auf die Ernte." % plant_count,
		}
	if obj_count >= 3:
		return {
			"speaker": "rosa",
			"text": "Ein charmant angelegter %s! Ein paar kleine Details machen den Garten von %s schon richtig einladend." % [style, owner],
		}
	return {
		"speaker": "flora",
		"text": "Ein frischer neuer Traumgarten von %s – vielleicht magst du ein Herz oder ein kleines Geschenk dalassen!" % owner,
	}
