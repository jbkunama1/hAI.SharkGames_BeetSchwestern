class_name OnlineRealtimeInterface
extends RefCounted
## Prepared interface stub for Multiplayer Stage 2 (real-time garden visits via WebSocket).
## Intentionally unimplemented in Stage 1 (asynchronous HTTP-only multiplayer).

signal connection_state_changed(connected: bool)
signal peer_joined(peer_id: String, gardener_name: String)
signal peer_left(peer_id: String)
signal peer_state_updated(peer_id: String, state: Dictionary)


func is_supported() -> bool:
	return false


func is_connected_to_garden() -> bool:
	return false


func connect_to_garden(_garden_code: String, _player_id: String, _player_secret: String) -> Dictionary:
	return {
		"ok": false,
		"error": "not_implemented",
		"message": "Echtzeit-Besuche werden in Stufe 2 verfügbar sein.",
	}


func disconnect_from_garden() -> void:
	pass


func send_visitor_state(_state: Dictionary) -> void:
	pass


func poll() -> void:
	pass
