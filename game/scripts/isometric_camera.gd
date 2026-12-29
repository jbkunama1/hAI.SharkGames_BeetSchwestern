extends Node3D
## Smooth isometric 3D camera rig with pan, zoom, orbit rotation, and Photo Mode free angle.

@export var pan_speed: float = 11.0
@export var zoom_min: float = 6.5
@export var zoom_max: float = 24.0
@export var bounds_x: Vector2 = Vector2(-10.0, 10.0)
@export var bounds_z: Vector2 = Vector2(-8.0, 8.0)

var target_pos: Vector3 = Vector3.ZERO
var target_yaw: float = deg_to_rad(45.0)
var target_pitch: float = deg_to_rad(-38.0)
var target_distance: float = 14.5

var photo_mode: bool = false
var _dragging_pan: bool = false
var _dragging_orbit: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO

@onready var pitch_pivot: Node3D = $PitchPivot
@onready var camera: Camera3D = $PitchPivot/Camera3D


func _ready() -> void:
	position = target_pos
	rotation.y = target_yaw
	if pitch_pivot:
		pitch_pivot.rotation.x = target_pitch
	if camera:
		camera.position = Vector3(0.0, 0.0, target_distance)


func _process(delta: float) -> void:
	# Keyboard + Hardware Gamepad pan (WASD / Arrow keys / Left Stick)
	var move_input := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_input.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_input.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_input.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_input.x += 1.0
	var joy_x: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var joy_y: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if absf(joy_x) > 0.22:
		move_input.x += joy_x
	if absf(joy_y) > 0.22:
		move_input.y += joy_y

	if move_input.length_squared() > 0.01:
		move_input = move_input.normalized()
		var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
		var right := Vector3(cos(rotation.y), 0.0, -sin(rotation.y))
		var speed_scale := clampf(target_distance / 14.0, 0.65, 1.6)
		target_pos += (right * move_input.x - forward * move_input.y) * pan_speed * speed_scale * delta
		target_pos.x = clampf(target_pos.x, bounds_x.x, bounds_x.y)
		target_pos.z = clampf(target_pos.z, bounds_z.x, bounds_z.y)

	# Smooth orbit keys Q / E + Right Stick X
	if Input.is_key_pressed(KEY_Q):
		target_yaw -= 1.45 * delta
	if Input.is_key_pressed(KEY_E):
		target_yaw += 1.45 * delta
	var joy_rx: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(joy_rx) > 0.22:
		target_yaw += joy_rx * 1.45 * delta

	var lerp_t := clampf(delta * 9.0, 0.0, 1.0)
	position = position.lerp(target_pos, lerp_t)
	rotation.y = lerp_angle(rotation.y, target_yaw, lerp_t)
	if pitch_pivot:
		pitch_pivot.rotation.x = lerpf(pitch_pivot.rotation.x, target_pitch, lerp_t)
	if camera:
		camera.position.z = lerpf(camera.position.z, target_distance, lerp_t)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(-1.4)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.4)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				if mb.shift_pressed or photo_mode:
					_dragging_orbit = true
				else:
					_dragging_pan = true
				_last_mouse_pos = mb.position
			else:
				_dragging_pan = false
				_dragging_orbit = false

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var rel: Vector2 = mm.relative
		if _dragging_orbit:
			target_yaw -= rel.x * 0.0065
			var min_pitch := deg_to_rad(-65.0)
			var max_pitch := deg_to_rad(-12.0) if photo_mode else deg_to_rad(-24.0)
			target_pitch = clampf(target_pitch - rel.y * 0.005, min_pitch, max_pitch)
		elif _dragging_pan:
			var forward := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
			var right := Vector3(cos(rotation.y), 0.0, -sin(rotation.y))
			var factor := target_distance * 0.0018
			target_pos -= right * rel.x * factor
			target_pos += forward * rel.y * factor
			target_pos.x = clampf(target_pos.x, bounds_x.x, bounds_x.y)
			target_pos.z = clampf(target_pos.z, bounds_z.x, bounds_z.y)


func zoom_by(delta_dist: float) -> void:
	target_distance = clampf(target_distance + delta_dist, zoom_min, zoom_max)


func rotate_step(deg: float) -> void:
	target_yaw += deg_to_rad(deg)


func set_photo_mode(enabled: bool) -> void:
	photo_mode = enabled
	if enabled:
		target_pitch = deg_to_rad(-22.0)
		target_distance = clampf(target_distance, 7.0, 12.0)
	else:
		target_pitch = deg_to_rad(-38.0)
		target_distance = clampf(target_distance, 10.0, 18.0)
