extends Node
## Persistent storage wrapper (`SaveStore` autoload).
##
## Uses `PillowfortStorage` when the Pillowfort host bridge is available, and
## falls back to `user://save_store/` (IndexedDB in self-hosted web exports,
## local user data folder on desktop) otherwise.
## Preserves the exact `{ "ok": bool, "data": Variant, "error": String }`
## response format and key names of `PillowfortStorage`.

const _BRIDGE_GLOBAL := "pillowfortGodotBridge"
const _LOCAL_DIR := "user://save_store"

var _bridge_checked: bool = false
var _bridge_available: bool = false
var _next_local_sub_id: int = 1
var _local_auto_saves: Dictionary = {} # sub_id -> { "callback": Callable, "options": Dictionary, "timer": Timer }


func _exit_tree() -> void:
	_flush_local_auto_saves("exit")
	for sub_id in _local_auto_saves.keys():
		var entry: Dictionary = _local_auto_saves[sub_id]
		var t: Variant = entry.get("timer", null)
		if t is Timer and is_instance_valid(t):
			(t as Timer).queue_free()
	_local_auto_saves.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_flush_local_auto_saves("lifecycle")


func is_pillowfort_bridge_available() -> bool:
	if _bridge_checked:
		return _bridge_available
	_bridge_checked = true
	if OS.has_feature("web"):
		var bridge: Variant = JavaScriptBridge.get_interface(_BRIDGE_GLOBAL)
		_bridge_available = bridge != null
	else:
		_bridge_available = false
	return _bridge_available


func get_value(key: String, default_value: Variant = null) -> Dictionary:
	if is_pillowfort_bridge_available():
		return await PillowfortStorage.get_value(key, default_value)
	return _local_get_value(key, default_value)


func set_value(key: String, value: Variant) -> Dictionary:
	if is_pillowfort_bridge_available():
		return await PillowfortStorage.set_value(key, value)
	return _local_set_value(key, value)


func delete_key(key: String) -> Dictionary:
	if is_pillowfort_bridge_available():
		return await PillowfortStorage.delete_key(key)
	return _local_delete_key(key)


func clear() -> Dictionary:
	if is_pillowfort_bridge_available():
		return await PillowfortStorage.clear()
	return _local_clear()


func keys() -> Dictionary:
	if is_pillowfort_bridge_available():
		return await PillowfortStorage.keys()
	return _local_keys()


func on_auto_save(callback: Callable, options: Dictionary = {}) -> Callable:
	if not callback.is_valid():
		return func() -> void: pass
	if is_pillowfort_bridge_available():
		return PillowfortStorage.on_auto_save(callback, options)

	var sub_id: int = _next_local_sub_id
	_next_local_sub_id += 1
	var interval_ms: int = int(options.get("intervalMs", 10000))
	var timer: Timer = null
	if interval_ms > 0:
		timer = Timer.new()
		timer.wait_time = maxf(1.0, float(interval_ms) / 1000.0)
		timer.one_shot = false
		timer.autostart = false
		timer.timeout.connect(func() -> void:
			_run_single_local_auto_save(sub_id, "interval")
		)
		add_child(timer)
		timer.start()

	_local_auto_saves[sub_id] = {
		"callback": callback,
		"options": options.duplicate(true),
		"timer": timer,
	}

	return func() -> void:
		if not _local_auto_saves.has(sub_id):
			return
		var entry: Dictionary = _local_auto_saves[sub_id]
		var t: Variant = entry.get("timer", null)
		if t is Timer and is_instance_valid(t):
			(t as Timer).stop()
			(t as Timer).queue_free()
		_local_auto_saves.erase(sub_id)


func _ensure_local_dir() -> bool:
	if DirAccess.dir_exists_absolute(_LOCAL_DIR):
		return true
	var err: Error = DirAccess.make_dir_recursive_absolute(_LOCAL_DIR)
	return err == OK


func _key_to_path(key: String) -> String:
	var encoded: String = key.uri_encode()
	if encoded == "":
		encoded = "empty_key"
	return "%s/%s.json" % [_LOCAL_DIR, encoded]


func _local_get_value(key: String, default_value: Variant) -> Dictionary:
	var path: String = _key_to_path(key)
	if not FileAccess.file_exists(path):
		return {"ok": true, "data": default_value, "error": ""}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "data": default_value, "error": "Datei konnte nicht gelesen werden"}
	var text: String = f.get_as_text()
	f.close()
	if text.is_empty():
		return {"ok": true, "data": default_value, "error": ""}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and (parsed as Dictionary).has("value"):
		return {"ok": true, "data": (parsed as Dictionary)["value"], "error": ""}
	return {"ok": true, "data": default_value, "error": ""}


func _local_set_value(key: String, value: Variant) -> Dictionary:
	if not _ensure_local_dir():
		return {"ok": false, "data": null, "error": "Speicherordner konnte nicht erstellt werden"}
	var path: String = _key_to_path(key)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "data": null, "error": "Datei konnte nicht geschrieben werden"}
	var envelope: Dictionary = {
		"key": key,
		"value": value,
	}
	f.store_string(JSON.stringify(envelope))
	f.flush()
	f.close()
	return {"ok": true, "data": value, "error": ""}


func _local_delete_key(key: String) -> Dictionary:
	var path: String = _key_to_path(key)
	if FileAccess.file_exists(path):
		var err: Error = DirAccess.remove_absolute(path)
		if err != OK:
			return {"ok": false, "data": null, "error": "Schlüssel konnte nicht gelöscht werden"}
	return {"ok": true, "data": null, "error": ""}


func _local_clear() -> Dictionary:
	if not DirAccess.dir_exists_absolute(_LOCAL_DIR):
		return {"ok": true, "data": null, "error": ""}
	var dir: DirAccess = DirAccess.open(_LOCAL_DIR)
	if dir == null:
		return {"ok": false, "data": null, "error": "Speicherordner konnte nicht geöffnet werden"}
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			dir.remove(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	return {"ok": true, "data": null, "error": ""}


func _local_keys() -> Dictionary:
	var result: Array[String] = []
	if not DirAccess.dir_exists_absolute(_LOCAL_DIR):
		return {"ok": true, "data": result, "error": ""}
	var dir: DirAccess = DirAccess.open(_LOCAL_DIR)
	if dir == null:
		return {"ok": false, "data": result, "error": "Speicherordner konnte nicht geöffnet werden"}
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var f: FileAccess = FileAccess.open("%s/%s" % [_LOCAL_DIR, fname], FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if parsed is Dictionary and (parsed as Dictionary).has("key"):
					result.append(str((parsed as Dictionary)["key"]))
		fname = dir.get_next()
	dir.list_dir_end()
	return {"ok": true, "data": result, "error": ""}


func _run_single_local_auto_save(sub_id: int, reason: String) -> void:
	if not _local_auto_saves.has(sub_id):
		return
	var entry: Dictionary = _local_auto_saves[sub_id]
	var cb: Callable = entry.get("callback", Callable())
	if not cb.is_valid():
		return
	var payload: Variant = cb.call(reason)
	if payload == null:
		return
	var opts: Dictionary = entry.get("options", {})
	var single_key: String = str(opts.get("key", ""))
	if single_key != "":
		_local_set_value(single_key, payload)
	elif payload is Dictionary:
		for k in (payload as Dictionary).keys():
			_local_set_value(str(k), (payload as Dictionary)[k])


func _flush_local_auto_saves(reason: String) -> void:
	for sub_id in _local_auto_saves.keys():
		_run_single_local_auto_save(sub_id, reason)
