extends Node
## Global data catalog, mode selection, and cozy glassmorphism UI theme builder.

const GAME_VERSION: String = "1.0.0"

var plants: Array[Dictionary] = []
var objects: Array[Dictionary] = []
var quests: Array[Dictionary] = []
var products: Array[Dictionary] = []
var recipes: Array[Dictionary] = []
var market_events: Array[Dictionary] = []
var garden_shows: Array[Dictionary] = []
var neighbors: Array[Dictionary] = []
var pinnwand_templates: Array[Dictionary] = []
var neighbor_dialogues: Dictionary = {}
var cafe_recipes: Array[Dictionary] = []
var seasonal_events: Array[Dictionary] = []

var plants_by_id: Dictionary = {}
var objects_by_id: Dictionary = {}
var quests_by_id: Dictionary = {}
var products_by_id: Dictionary = {}
var recipes_by_id: Dictionary = {}
var neighbors_by_id: Dictionary = {}
var cafe_recipes_by_id: Dictionary = {}
var seasonal_events_by_id: Dictionary = {}

var selected_mode: String = "campaign" # "campaign" or "sandbox"
var load_saved_garden: bool = false

var display_font: FontVariation
var body_font: FontVariation
var cozy_theme: Theme


func _ready() -> void:
	_load_json_catalogs()
	_build_fonts_and_theme()


func _load_json_catalogs() -> void:
	var p_data: Variant = _read_json("res://data/plants.json")
	if p_data is Dictionary and p_data.get("plants") is Array:
		for item in p_data["plants"]:
			if item is Dictionary:
				plants.append(item)
				plants_by_id[str(item.get("id", ""))] = item

	var o_data: Variant = _read_json("res://data/objects.json")
	if o_data is Dictionary and o_data.get("objects") is Array:
		for item in o_data["objects"]:
			if item is Dictionary:
				objects.append(item)
				objects_by_id[str(item.get("id", ""))] = item

	var q_data: Variant = _read_json("res://data/quests.json")
	if q_data is Dictionary and q_data.get("quests") is Array:
		for item in q_data["quests"]:
			if item is Dictionary:
				quests.append(item)
				quests_by_id[str(item.get("id", ""))] = item

	var prod_data: Variant = _read_json("res://data/economy_products.json")
	if prod_data is Dictionary and prod_data.get("products") is Array:
		for item in prod_data["products"]:
			if item is Dictionary:
				products.append(item)
				products_by_id[str(item.get("id", ""))] = item

	var rec_data: Variant = _read_json("res://data/economy_recipes.json")
	if rec_data is Dictionary and rec_data.get("recipes") is Array:
		for item in rec_data["recipes"]:
			if item is Dictionary:
				recipes.append(item)
				recipes_by_id[str(item.get("id", ""))] = item

	var ev_data: Variant = _read_json("res://data/economy_events.json")
	if ev_data is Dictionary:
		if ev_data.get("market_events") is Array:
			for item in ev_data["market_events"]:
				if item is Dictionary:
					market_events.append(item)
		if ev_data.get("garden_shows") is Array:
			for item in ev_data["garden_shows"]:
				if item is Dictionary:
					garden_shows.append(item)

	var nb_data: Variant = _read_json("res://data/neighbors/nachbarn.json")
	if nb_data is Dictionary:
		if nb_data.get("neighbors") is Array:
			for item in nb_data["neighbors"]:
				if item is Dictionary:
					neighbors.append(item)
					neighbors_by_id[str(item.get("id", ""))] = item
		if nb_data.get("pinnwand_templates") is Array:
			for item in nb_data["pinnwand_templates"]:
				if item is Dictionary:
					pinnwand_templates.append(item)

	var dlg_data: Variant = _read_json("res://data/neighbors/dialoge.json")
	if dlg_data is Dictionary and dlg_data.get("dialogues") is Dictionary:
		neighbor_dialogues = dlg_data["dialogues"]

	var cafe_data: Variant = _read_json("res://data/neighbors/cafe-rezepte.json")
	if cafe_data is Dictionary and cafe_data.get("cafe_recipes") is Array:
		for item in cafe_data["cafe_recipes"]:
			if item is Dictionary:
				cafe_recipes.append(item)
				cafe_recipes_by_id[str(item.get("id", ""))] = item

	var sev_data: Variant = _read_json("res://data/neighbors/events.json")
	if sev_data is Dictionary and sev_data.get("events") is Array:
		for item in sev_data["events"]:
			if item is Dictionary:
				seasonal_events.append(item)
				seasonal_events_by_id[str(item.get("id", ""))] = item


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("Missing data file: " + path)
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	return JSON.parse_string(text)


func get_plant(id: String) -> Dictionary:
	if plants_by_id.has(id):
		return plants_by_id[id]
	return {}


func get_object(id: String) -> Dictionary:
	if objects_by_id.has(id):
		return objects_by_id[id]
	return {}


func get_quest(id: String) -> Dictionary:
	if quests_by_id.has(id):
		return quests_by_id[id]
	return {}


func get_product(id: String) -> Dictionary:
	if products_by_id.has(id):
		return products_by_id[id]
	return {}


func get_recipe(id: String) -> Dictionary:
	if recipes_by_id.has(id):
		return recipes_by_id[id]
	return {}


func get_neighbor(id: String) -> Dictionary:
	if neighbors_by_id.has(id):
		return neighbors_by_id[id]
	return {}


func get_neighbor_dialogues(id: String) -> Dictionary:
	if neighbor_dialogues.has(id) and neighbor_dialogues[id] is Dictionary:
		return neighbor_dialogues[id]
	return {}


func get_cafe_recipe(id: String) -> Dictionary:
	if cafe_recipes_by_id.has(id):
		return cafe_recipes_by_id[id]
	return {}


func get_seasonal_event(id: String) -> Dictionary:
	if seasonal_events_by_id.has(id):
		return seasonal_events_by_id[id]
	return {}


func get_seasonal_event_for_season(season_index: int) -> Dictionary:
	for ev in seasonal_events:
		if int(ev.get("season_index", -1)) == season_index:
			return ev
	return {}


func get_recipes_for_station(station_id: String) -> Array[Dictionary]:
	var res: Array[Dictionary] = []
	for r in recipes:
		if str(r.get("station_id", "")) == station_id:
			res.append(r)
	return res


func get_garden_show(season_index: int) -> Dictionary:
	for s in garden_shows:
		if int(s.get("season_index", -1)) == season_index:
			return s
	return {}


func _make_font(ttf_path: String) -> FontVariation:
	var fv := FontVariation.new()
	if ResourceLoader.exists(ttf_path):
		fv.base_font = load(ttf_path)
	var fallbacks: Array[Font] = []
	if ResourceLoader.exists("res://assets/fonts/NotoSansSymbols2-Regular.ttf"):
		fallbacks.append(load("res://assets/fonts/NotoSansSymbols2-Regular.ttf"))
	if ResourceLoader.exists("res://assets/fonts/NotoEmoji-Regular.ttf"):
		fallbacks.append(load("res://assets/fonts/NotoEmoji-Regular.ttf"))
	fv.fallbacks = fallbacks
	return fv


func _build_fonts_and_theme() -> void:
	display_font = _make_font("res://assets/fonts/LilitaOne-Regular.ttf")
	body_font = _make_font("res://assets/fonts/VarelaRound-Regular.ttf")

	var is_touch := DisplayServer.is_touchscreen_available()
	var base_font_sz := 20 if is_touch else 15

	cozy_theme = Theme.new()
	cozy_theme.default_font = body_font
	cozy_theme.default_font_size = base_font_sz

	# Glassmorphism PanelContainer style (warm frosted cream)
	var glass_panel := make_glass_style(Color(0.99, 0.97, 0.93, 0.86), Color(0.74, 0.83, 0.71, 0.92), 16, 2)
	cozy_theme.set_stylebox("panel", "PanelContainer", glass_panel)

	# Buttons (soft sage/cream glass with warm hover and pressed states)
	var btn_normal := make_glass_style(Color(0.97, 0.95, 0.90, 0.90), Color(0.70, 0.80, 0.68, 0.92), 12, 2, 12, 7)
	var btn_hover := make_glass_style(Color(0.90, 0.95, 0.87, 0.96), Color(0.45, 0.68, 0.48, 0.98), 12, 2, 12, 7)
	var btn_pressed := make_glass_style(Color(0.46, 0.68, 0.48, 0.96), Color(0.32, 0.52, 0.35, 1.0), 12, 2, 12, 7)
	var btn_disabled := make_glass_style(Color(0.88, 0.87, 0.84, 0.65), Color(0.76, 0.76, 0.74, 0.5), 12, 1, 12, 7)

	cozy_theme.set_stylebox("normal", "Button", btn_normal)
	cozy_theme.set_stylebox("hover", "Button", btn_hover)
	cozy_theme.set_stylebox("pressed", "Button", btn_pressed)
	cozy_theme.set_stylebox("focus", "Button", btn_hover)
	cozy_theme.set_stylebox("disabled", "Button", btn_disabled)

	var text_dark := Color(0.18, 0.25, 0.19, 1.0)
	cozy_theme.set_color("font_color", "Label", text_dark)
	cozy_theme.set_color("font_color", "Button", text_dark)
	cozy_theme.set_color("font_hover_color", "Button", Color(0.12, 0.22, 0.14, 1.0))
	cozy_theme.set_color("font_pressed_color", "Button", Color(0.99, 0.98, 0.96, 1.0))
	cozy_theme.set_color("font_disabled_color", "Button", Color(0.45, 0.48, 0.45, 0.75))
	cozy_theme.set_color("default_color", "RichTextLabel", text_dark)

	# Progress bar
	var pb_bg := make_glass_style(Color(0.86, 0.89, 0.84, 0.85), Color(0.70, 0.78, 0.68, 0.8), 8, 1, 2, 2)
	var pb_fill := make_glass_style(Color(0.48, 0.74, 0.48, 0.95), Color(0.36, 0.60, 0.38, 1.0), 7, 1, 2, 2)
	cozy_theme.set_stylebox("background", "ProgressBar", pb_bg)
	cozy_theme.set_stylebox("fill", "ProgressBar", pb_fill)

	# Tooltip panel
	var tt_style := make_glass_style(Color(0.99, 0.97, 0.92, 0.96), Color(0.84, 0.66, 0.56, 0.95), 10, 2, 10, 8)
	cozy_theme.set_stylebox("panel", "TooltipPanel", tt_style)
	cozy_theme.set_color("font_color", "TooltipLabel", text_dark)


func make_glass_style(
	bg_color: Color,
	border_color: Color,
	radius: int = 14,
	border_w: int = 2,
	pad_h: int = 12,
	pad_v: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.18, 0.22, 0.16, 0.14)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb
