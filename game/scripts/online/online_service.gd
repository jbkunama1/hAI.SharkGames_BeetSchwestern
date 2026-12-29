extends Node
## Asynchronous Multiplayer Stage 1 service (`OnlineService` autoload).
##
## Uses Godot `HTTPRequest` with JSON, 8s timeout, max 1 retry, no hardcoded
## server URLs or secrets, and graceful offline fallback when no server responds.

signal online_status_changed(is_online: bool)
signal identity_changed(has_identity: bool, gardener_name: String)
signal favorites_changed()
signal unread_gifts_changed(count: int)

const SETTINGS_KEY := "online_settings"
const IDENTITY_KEY := "online_identity"
const FAVORITES_KEY := "online_favorites"
const PUBLISH_META_KEY := "online_publish_meta"
const GIFT_MESSAGES_PATH := "res://data/online/gift_messages.json"

const REQUEST_TIMEOUT_SEC: float = 8.0
const MAX_RETRIES: int = 1
const OFFLINE_HINT := "Online-Funktionen sind gerade nicht erreichbar."

const ERROR_MESSAGES: Dictionary = {
	"not_found": "Der gesuchte Garten oder Eintrag wurde leider nicht gefunden.",
	"rate_limited": "Etwas zu schnell! Bitte warte einen kurzen Moment und versuche es erneut.",
	"invalid_input": "Die Eingabe ist leider ungültig. Bitte überprüfe deine Angaben.",
	"unauthorized": "Deine Gärtner-Identität konnte nicht bestätigt werden. Bitte prüfe deine Anmeldung.",
	"server_error": "Der Garten-Server macht gerade eine kurze Pause. Bitte versuche es später erneut.",
	"offline": "Online-Funktionen sind gerade nicht erreichbar.",
	"timeout": "Die Verbindung zum Server hat zu lange gedauert. Bitte versuche es erneut.",
	"network_error": "Online-Funktionen sind gerade nicht erreichbar.",
}

var is_online: bool = false
var server_version: String = ""
var health_checked: bool = false

# Persisted settings (SaveStore: "online_settings")
var custom_server_url: String = ""
var auto_publish_daily: bool = false
var garden_name: String = "Mein Traumgarten"

# Persisted identity (SaveStore: "online_identity") — secret is NEVER displayed
var player_id: String = ""
var _player_secret: String = ""
var gardener_name: String = ""

# Persisted publish metadata & favorites
var published_garden_code: String = ""
var last_auto_publish_day: int = -1
var favorite_codes: Array[String] = []
var liked_codes_today: Dictionary = {} # code -> date_key "YYYY-MM-DD"

# Predefined gift messages loaded from res://data/online/gift_messages.json
var gift_messages: Array[Dictionary] = []
var gift_messages_by_id: Dictionary = {}

# Cross-scene visit state
var active_visit_garden: Dictionary = {}
var visit_inventory_snapshot: Array[Dictionary] = []
var pending_gift_deductions: Array[Dictionary] = [] # [{ "item_id": String, "amount": int }]
var unread_gift_count: int = 0

# Prepared Stage 2 real-time interface (not active in Stage 1)
var realtime: OnlineRealtimeInterface = OnlineRealtimeInterface.new()

var _initialized: bool = false


func _ready() -> void:
	_load_gift_messages()
	_initialize_async()


func _initialize_async() -> void:
	await _load_persisted_state()
	if not is_inside_tree():
		return
	_initialized = true
	await check_health()


func _load_gift_messages() -> void:
	gift_messages.clear()
	gift_messages_by_id.clear()
	if not FileAccess.file_exists(GIFT_MESSAGES_PATH):
		return
	var f: FileAccess = FileAccess.open(GIFT_MESSAGES_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary and (parsed as Dictionary).get("messages") is Array:
		var arr: Array = (parsed as Dictionary)["messages"]
		for item in arr:
			if item is Dictionary:
				var mid: String = str((item as Dictionary).get("message_id", ""))
				var txt: String = str((item as Dictionary).get("text", ""))
				if mid != "" and txt != "":
					var entry: Dictionary = {"message_id": mid, "text": txt}
					gift_messages.append(entry)
					gift_messages_by_id[mid] = txt


func get_gift_message_text(message_id: String) -> String:
	if gift_messages_by_id.has(message_id):
		return str(gift_messages_by_id[message_id])
	return "Ein lieber Gruß aus einem anderen Traumgarten!"


func _load_persisted_state() -> void:
	var s_res: Dictionary = await SaveStore.get_value(SETTINGS_KEY, null)
	if not is_inside_tree():
		return
	if bool(s_res.get("ok", false)) and s_res.get("data") is Dictionary:
		var sd: Dictionary = s_res["data"]
		custom_server_url = str(sd.get("server_url", "")).strip_edges()
		auto_publish_daily = bool(sd.get("auto_publish_daily", false))
		var gname: String = str(sd.get("garden_name", "")).strip_edges()
		if gname != "":
			garden_name = gname

	var id_res: Dictionary = await SaveStore.get_value(IDENTITY_KEY, null)
	if not is_inside_tree():
		return
	if bool(id_res.get("ok", false)) and id_res.get("data") is Dictionary:
		var idd: Dictionary = id_res["data"]
		player_id = str(idd.get("player_id", ""))
		_player_secret = str(idd.get("secret", ""))
		gardener_name = str(idd.get("name", ""))

	var fav_res: Dictionary = await SaveStore.get_value(FAVORITES_KEY, null)
	if not is_inside_tree():
		return
	favorite_codes.clear()
	if bool(fav_res.get("ok", false)) and fav_res.get("data") is Array:
		for c in (fav_res["data"] as Array):
			var code: String = _normalize_code(str(c))
			if code != "" and not favorite_codes.has(code):
				favorite_codes.append(code)

	var pub_res: Dictionary = await SaveStore.get_value(PUBLISH_META_KEY, null)
	if not is_inside_tree():
		return
	if bool(pub_res.get("ok", false)) and pub_res.get("data") is Dictionary:
		var pd: Dictionary = pub_res["data"]
		published_garden_code = _normalize_code(str(pd.get("code", "")))
		last_auto_publish_day = int(pd.get("last_auto_publish_day", -1))
		var liked: Variant = pd.get("liked_today", {})
		if liked is Dictionary:
			liked_codes_today = (liked as Dictionary).duplicate()


func save_settings() -> void:
	await SaveStore.set_value(SETTINGS_KEY, {
		"server_url": custom_server_url,
		"auto_publish_daily": auto_publish_daily,
		"garden_name": garden_name,
	})


func _save_identity() -> void:
	await SaveStore.set_value(IDENTITY_KEY, {
		"player_id": player_id,
		"secret": _player_secret,
		"name": gardener_name,
	})


func _save_favorites() -> void:
	await SaveStore.set_value(FAVORITES_KEY, favorite_codes.duplicate())


func _save_publish_meta() -> void:
	await SaveStore.set_value(PUBLISH_META_KEY, {
		"code": published_garden_code,
		"last_auto_publish_day": last_auto_publish_day,
		"liked_today": liked_codes_today,
	})


func has_identity() -> bool:
	return player_id != "" and _player_secret != "" and gardener_name != ""


func get_web_default_api_base() -> String:
	if OS.has_feature("web"):
		var win: Variant = JavaScriptBridge.get_interface("window")
		if win != null:
			var loc: Variant = win.location
			if loc != null:
				var origin: String = str(loc.origin).strip_edges()
				if origin != "" and origin != "null" and (origin.begins_with("http://") or origin.begins_with("https://")):
					return origin.trim_suffix("/") + "/api"
	return ""


func get_api_base_url() -> String:
	var raw: String = custom_server_url.strip_edges()
	if raw != "":
		raw = raw.trim_suffix("/")
		if not raw.ends_with("/api"):
			raw = raw + "/api"
		return raw
	return get_web_default_api_base()


func set_server_url_and_check(new_url: String) -> bool:
	custom_server_url = new_url.strip_edges()
	await save_settings()
	return await check_health()


func get_error_message(error_code: String) -> String:
	if ERROR_MESSAGES.has(error_code):
		return str(ERROR_MESSAGES[error_code])
	return OFFLINE_HINT


static func validate_gardener_name(raw_name: String) -> Dictionary:
	var trimmed: String = raw_name.strip_edges()
	if trimmed.length() < 3 or trimmed.length() > 20:
		return {
			"ok": false,
			"name": trimmed,
			"reason": "Bitte wähle einen Namen mit 3 bis 20 Zeichen.",
		}
	var allowed_extra := " -_äöüÄÖÜß"
	for i in range(trimmed.length()):
		var ch: String = trimmed.substr(i, 1)
		var code: int = ch.unicode_at(0)
		var is_ascii_letter: bool = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
		var is_digit: bool = (code >= 48 and code <= 57)
		var is_extra: bool = allowed_extra.find(ch) >= 0
		if not (is_ascii_letter or is_digit or is_extra):
			return {
				"ok": false,
				"name": trimmed,
				"reason": "Erlaubt sind nur Buchstaben, Zahlen, Leerzeichen, - und _.",
			}
	return {"ok": true, "name": trimmed, "reason": ""}


static func _normalize_code(raw: String) -> String:
	return raw.strip_edges().to_upper()


func _today_key() -> String:
	var dt: Dictionary = Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1))]


func has_liked_today(code: String) -> bool:
	var norm: String = _normalize_code(code)
	return str(liked_codes_today.get(norm, "")) == _today_key()


func is_favorite(code: String) -> bool:
	return favorite_codes.has(_normalize_code(code))


func toggle_favorite(code: String) -> bool:
	var norm: String = _normalize_code(code)
	if norm == "":
		return false
	var now_fav: bool = false
	if favorite_codes.has(norm):
		favorite_codes.erase(norm)
		now_fav = false
	else:
		favorite_codes.append(norm)
		now_fav = true
	_save_favorites()
	favorites_changed.emit()
	return now_fav


func get_favorites() -> Array[String]:
	return favorite_codes.duplicate()


# ==============================================================================
# API CALLS
# ==============================================================================

func check_health() -> bool:
	var base: String = get_api_base_url()
	if base == "":
		_set_online_state(false, "")
		return false
	var res: Dictionary = await _request_json(HTTPClient.METHOD_GET, "/health", null, false)
	if not is_inside_tree():
		return false
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		var ver: String = str((res["data"] as Dictionary).get("version", ""))
		_set_online_state(true, ver)
		return true
	_set_online_state(false, "")
	return false


func _set_online_state(online_now: bool, ver: String) -> void:
	health_checked = true
	server_version = ver
	var changed: bool = (is_online != online_now)
	is_online = online_now
	if changed or health_checked:
		online_status_changed.emit(is_online)


func register_player(raw_name: String) -> Dictionary:
	var check: Dictionary = validate_gardener_name(raw_name)
	if not bool(check.get("ok", false)):
		return {"ok": false, "error": "invalid_input", "message": str(check.get("reason", get_error_message("invalid_input")))}
	var clean_name: String = str(check["name"])
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/players", {"name": clean_name}, false)
	if not is_inside_tree():
		return {"ok": false, "error": "offline", "message": OFFLINE_HINT}
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		var d: Dictionary = res["data"]
		var pid: String = str(d.get("player_id", ""))
		var sec: String = str(d.get("secret", ""))
		if pid != "" and sec != "":
			player_id = pid
			_player_secret = sec
			gardener_name = clean_name
			await _save_identity()
			identity_changed.emit(true, gardener_name)
			return {"ok": true, "data": {"player_id": pid, "name": clean_name}, "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "error": err_code, "message": get_error_message(err_code)}


func publish_garden(
	g_name: String,
	style: String,
	stars: float,
	snapshot: Dictionary,
	preview_png_base64: String,
	game_day: int = -1
) -> Dictionary:
	if not is_online:
		return {"ok": false, "error": "offline", "message": OFFLINE_HINT}
	if not has_identity():
		return {"ok": false, "error": "unauthorized", "message": get_error_message("unauthorized")}
	var clean_gname: String = g_name.strip_edges()
	if clean_gname == "":
		clean_gname = "Mein Traumgarten"
	garden_name = clean_gname
	await save_settings()

	var body: Dictionary = {
		"name": clean_gname,
		"style": style,
		"stars": snappedf(stars, 0.1),
		"snapshot": snapshot,
		"preview_png_base64": preview_png_base64,
	}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_PUT, "/gardens/me", body, true)
	if not is_inside_tree():
		return {"ok": false, "error": "offline", "message": OFFLINE_HINT}
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		var code: String = _normalize_code(str((res["data"] as Dictionary).get("code", "")))
		if code != "":
			published_garden_code = code
		if game_day >= 0:
			last_auto_publish_day = game_day
		await _save_publish_meta()
		return {"ok": true, "data": {"code": published_garden_code}, "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "error": err_code, "message": get_error_message(err_code)}


func list_gardens(sort: String = "new", limit: int = 20) -> Dictionary:
	if not is_online:
		return {"ok": false, "data": [], "error": "offline", "message": OFFLINE_HINT}
	var valid_sort: String = sort if sort in ["new", "popular", "random"] else "new"
	var path: String = "/gardens?sort=%s&limit=%d" % [valid_sort, clampi(limit, 1, 50)]
	var res: Dictionary = await _request_json(HTTPClient.METHOD_GET, path, null, false)
	if bool(res.get("ok", false)):
		var arr: Array = res["data"] if res.get("data") is Array else []
		return {"ok": true, "data": arr, "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "data": [], "error": err_code, "message": get_error_message(err_code)}


func get_garden(code: String) -> Dictionary:
	if not is_online:
		return {"ok": false, "data": {}, "error": "offline", "message": OFFLINE_HINT}
	var norm: String = _normalize_code(code)
	if norm.length() < 3 or norm.length() > 12:
		return {"ok": false, "data": {}, "error": "invalid_input", "message": "Bitte gib einen gültigen Gartencode ein (z. B. ROSE42)."}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_GET, "/gardens/" + norm.uri_encode(), null, false)
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		return {"ok": true, "data": res["data"], "error": "", "message": ""}
	var err_code: String = str(res.get("error", "not_found"))
	return {"ok": false, "data": {}, "error": err_code, "message": get_error_message(err_code)}


func like_garden(code: String) -> Dictionary:
	if not is_online:
		return {"ok": false, "data": {}, "error": "offline", "message": OFFLINE_HINT}
	if not has_identity():
		return {"ok": false, "data": {}, "error": "unauthorized", "message": get_error_message("unauthorized")}
	var norm: String = _normalize_code(code)
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/gardens/%s/like" % norm.uri_encode(), {}, true)
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		liked_codes_today[norm] = _today_key()
		await _save_publish_meta()
		return {"ok": true, "data": res["data"], "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "data": {}, "error": err_code, "message": get_error_message(err_code)}


func send_gift(code: String, item_id: String, amount: int, message_id: String) -> Dictionary:
	if not is_online:
		return {"ok": false, "data": {}, "error": "offline", "message": OFFLINE_HINT}
	if not has_identity():
		return {"ok": false, "data": {}, "error": "unauthorized", "message": get_error_message("unauthorized")}
	var norm: String = _normalize_code(code)
	var body: Dictionary = {
		"item_id": item_id,
		"amount": maxi(1, amount),
		"message_id": message_id,
	}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/gardens/%s/gifts" % norm.uri_encode(), body, true)
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		return {"ok": true, "data": res["data"], "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "data": {}, "error": err_code, "message": get_error_message(err_code)}


func get_gifts() -> Dictionary:
	if not is_online:
		return {"ok": false, "data": [], "error": "offline", "message": OFFLINE_HINT}
	if not has_identity():
		return {"ok": false, "data": [], "error": "unauthorized", "message": get_error_message("unauthorized")}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_GET, "/gifts", null, true)
	if bool(res.get("ok", false)):
		var arr: Array = res["data"] if res.get("data") is Array else []
		unread_gift_count = arr.size()
		unread_gifts_changed.emit(unread_gift_count)
		return {"ok": true, "data": arr, "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "data": [], "error": err_code, "message": get_error_message(err_code)}


func claim_gift(gift_id: String) -> Dictionary:
	if not is_online:
		return {"ok": false, "data": {}, "error": "offline", "message": OFFLINE_HINT}
	if not has_identity():
		return {"ok": false, "data": {}, "error": "unauthorized", "message": get_error_message("unauthorized")}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/gifts/%s/claim" % gift_id.uri_encode(), {}, true)
	if bool(res.get("ok", false)) and res.get("data") is Dictionary:
		unread_gift_count = maxi(0, unread_gift_count - 1)
		unread_gifts_changed.emit(unread_gift_count)
		return {"ok": true, "data": res["data"], "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "data": {}, "error": err_code, "message": get_error_message(err_code)}


func get_leaderboard(period: String = "week") -> Dictionary:
	if not is_online:
		return {"ok": false, "data": [], "error": "offline", "message": OFFLINE_HINT}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_GET, "/leaderboard?period=" + period.uri_encode(), null, false)
	if bool(res.get("ok", false)):
		var arr: Array = res["data"] if res.get("data") is Array else []
		return {"ok": true, "data": arr, "error": "", "message": ""}
	var err_code: String = str(res.get("error", "server_error"))
	return {"ok": false, "data": [], "error": err_code, "message": get_error_message(err_code)}


# ==============================================================================
# LOW-LEVEL HTTP CLIENT (8s timeout, max 1 retry, JSON)
# ==============================================================================

func _request_json(method: int, endpoint: String, body: Variant = null, send_secret: bool = false) -> Dictionary:
	var base: String = get_api_base_url()
	if base == "":
		return {"ok": false, "data": null, "error": "offline"}

	var url: String = base + endpoint
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
	])
	var body_str: String = ""
	if body != null:
		headers.append("Content-Type: application/json")
		body_str = JSON.stringify(body)
	if send_secret and _player_secret != "":
		headers.append("X-Player-Secret: " + _player_secret)

	var last_error: String = "network_error"
	for attempt in range(MAX_RETRIES + 1):
		if not is_inside_tree():
			return {"ok": false, "data": null, "error": "offline"}

		var http := HTTPRequest.new()
		http.timeout = REQUEST_TIMEOUT_SEC
		add_child(http)

		var req_err: Error = http.request(url, headers, method, body_str)
		if req_err != OK:
			http.queue_free()
			last_error = "network_error"
			continue

		var completed: Array = await http.request_completed
		if is_instance_valid(http):
			http.queue_free()
		if not is_inside_tree():
			return {"ok": false, "data": null, "error": "offline"}

		var result_code: int = int(completed[0])
		var response_code: int = int(completed[1])
		var raw_body: PackedByteArray = completed[3]

		if result_code == HTTPRequest.RESULT_TIMEOUT:
			last_error = "timeout"
			continue
		if result_code != HTTPRequest.RESULT_SUCCESS:
			last_error = "network_error"
			continue

		var text: String = raw_body.get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null

		if parsed is Dictionary:
			var d: Dictionary = parsed as Dictionary
			if bool(d.get("ok", false)) and response_code >= 200 and response_code < 300:
				return {"ok": true, "data": d.get("data", null), "error": ""}
			var api_err: String = str(d.get("error", ""))
			if api_err != "":
				# Retry once on 5xx server_error only
				if response_code >= 500 and attempt < MAX_RETRIES:
					last_error = api_err
					continue
				return {"ok": false, "data": null, "error": api_err}

		if response_code == 404:
			return {"ok": false, "data": null, "error": "not_found"}
		if response_code == 429:
			return {"ok": false, "data": null, "error": "rate_limited"}
		if response_code == 400 or response_code == 422:
			return {"ok": false, "data": null, "error": "invalid_input"}
		if response_code == 401 or response_code == 403:
			return {"ok": false, "data": null, "error": "unauthorized"}
		if response_code >= 500:
			last_error = "server_error"
			continue
		last_error = "server_error"

	return {"ok": false, "data": null, "error": last_error}
