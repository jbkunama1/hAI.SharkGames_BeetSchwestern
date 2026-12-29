extends Node3D
## Cozy low-poly pastel garden dog that roams paths & lawn, rests, wags its tail, and reacts to the player.

signal reacted(world_pos: Vector3, text: String)
signal hearts_requested(world_pos: Vector3, count: int, warm_gold: bool)

enum State { WALKING, SNIFFING, SITTING, HAPPY, PERKED }

@export var dog_name: String = "Bello"
@export var walk_speed: float = 1.45
@export var trot_speed: float = 2.45
@export var model_scale: float = 1.25

var manager: Node = null
var state: int = State.SITTING
var _state_timer: float = 2.0
var _path: Array[Vector3] = []
var _path_idx: int = 0
var _is_trotting: bool = false
var _is_called: bool = false
var _pending_treat_on_arrival: bool = false
var _arrival_bubble: String = ""
var _pet_count: int = 0

# Animation phases
var _walk_phase: float = 0.0
var _wag_phase: float = 0.0
var _happy_phase: float = 0.0
var _sit_blend: float = 1.0 # 0 = standing, 1 = sitting
var _sniff_blend: float = 0.0

# Model joint references
var _model_root: Node3D
var _body_pivot: Node3D
var _head_pivot: Node3D
var _tail_pivot: Node3D
var _leg_fl: Node3D
var _leg_fr: Node3D
var _leg_bl: Node3D
var _leg_br: Node3D
var _body_base_y: float = 0.24

const PET_BUBBLES: Array[String] = [
	"Wuff! Das tut gut! ♥",
	"Mehr kraulen! ♥",
	"Bello liebt dich! ♥",
	"Glücklicher Wuff! ♥",
	"Oh ja, hinterm Ohr! ♥",
]

const CALL_START_BUBBLES: Array[String] = [
	"Wuff! Komme schon! ★",
	"Bin unterwegs! ♥",
	"Schon auf dem Weg!",
]

const CALL_ARRIVE_BUBBLES: Array[String] = [
	"Hier bin ich! ♥",
	"Wuff! Streichelst du mich? ♥",
	"Hallo! Was machen wir? ★",
]

const TREAT_BUBBLES: Array[String] = [
	"Mjam! Leckerli! ♥",
	"Knusprig! Danke! ★",
	"Mein Lieblingskeks! ♥",
	"Wuff wuff! Lecker! ♥",
]


func _ready() -> void:
	_load_dog_model()


func _load_dog_model() -> void:
	var path := "res://assets/models/garden_dog.glb"
	if not ResourceLoader.exists(path):
		return
	var res: Variant = load(path)
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		if inst is Node3D:
			_model_root = inst as Node3D
			_model_root.scale = Vector3(model_scale, model_scale, model_scale)
			add_child(_model_root)
			_body_pivot = _find_node_by_name(_model_root, "BodyPivot") as Node3D
			_head_pivot = _find_node_by_name(_model_root, "HeadPivot") as Node3D
			_tail_pivot = _find_node_by_name(_model_root, "TailPivot") as Node3D
			_leg_fl = _find_node_by_name(_model_root, "LegFL") as Node3D
			_leg_fr = _find_node_by_name(_model_root, "LegFR") as Node3D
			_leg_bl = _find_node_by_name(_model_root, "LegBL") as Node3D
			_leg_br = _find_node_by_name(_model_root, "LegBR") as Node3D
			if _body_pivot:
				_body_base_y = _body_pivot.position.y


func _find_node_by_name(root: Node, target_name: String) -> Node:
	if root.name == target_name:
		return root
	for child in root.get_children():
		var found := _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null


func is_actively_responding() -> bool:
	return state == State.HAPPY or state == State.PERKED or _is_called


func step(sim_delta: float) -> void:
	if sim_delta <= 0.0:
		return

	# Ensure we are not trapped inside a newly placed obstacle
	if manager != null and manager.has_method("ensure_dog_not_stuck"):
		var escape_pos: Variant = manager.ensure_dog_not_stuck(position)
		if escape_pos is Vector3:
			_path = [escape_pos as Vector3]
			_path_idx = 0
			_is_trotting = true
			state = State.WALKING

	match state:
		State.PERKED:
			_happy_phase += sim_delta * 3.0
			_state_timer -= sim_delta
			if _path_idx < _path.size():
				var first_wp: Vector3 = _path[_path_idx]
				var to_wp := Vector3(first_wp.x - position.x, 0.0, first_wp.z - position.z)
				if to_wp.length_squared() > 0.01:
					var yaw := atan2(to_wp.x, to_wp.z)
					rotation.y = lerp_angle(rotation.y, yaw, clampf(sim_delta * 10.0, 0.0, 1.0))
			if _state_timer <= 0.0:
				_happy_phase = 0.0
				if _path_idx < _path.size():
					state = State.WALKING
				else:
					_is_called = false
					state = State.HAPPY
					_state_timer = 1.4
		State.WALKING:
			_step_walking(sim_delta)
		State.SNIFFING:
			_state_timer -= sim_delta
			if _state_timer <= 0.0:
				if randf() < 0.42:
					state = State.SITTING
					_state_timer = randf_range(3.5, 6.8)
				else:
					_pick_next_wander()
		State.SITTING:
			_state_timer -= sim_delta
			if _state_timer <= 0.0:
				_pick_next_wander()
		State.HAPPY:
			_happy_phase += sim_delta * 2.6
			_state_timer -= sim_delta
			if _state_timer <= 0.0:
				_happy_phase = 0.0
				if _path_idx < _path.size():
					state = State.WALKING
				else:
					state = State.SITTING
					_state_timer = randf_range(3.0, 5.2)

	_update_animation(sim_delta)


func _step_walking(sim_delta: float) -> void:
	if _path_idx >= _path.size():
		_is_trotting = false
		var was_called := _is_called
		_is_called = false
		if _pending_treat_on_arrival:
			_pending_treat_on_arrival = false
			give_treat()
			return
		if _arrival_bubble != "":
			reacted.emit(global_position + Vector3(0.0, 0.78, 0.0), _arrival_bubble)
			_arrival_bubble = ""
			state = State.HAPPY
			_happy_phase = 0.0
			_state_timer = 1.55 if was_called else 1.2
			if was_called:
				AudioManager.play_sfx("dog_woof", 0.08)
				hearts_requested.emit(global_position + Vector3(0.0, 0.56, 0.0), 7, false)
		elif randf() < 0.45:
			state = State.SITTING
			_state_timer = randf_range(4.0, 7.5)
		else:
			state = State.SNIFFING
			_state_timer = randf_range(1.6, 3.0)
		return

	var target: Vector3 = _path[_path_idx]
	# Re-verify target tile is still clear
	if manager != null and manager.has_method("is_world_pos_dog_walkable"):
		if not bool(manager.is_world_pos_dog_walkable(target)):
			_path.clear()
			_path_idx = 0
			_is_called = false
			_pending_treat_on_arrival = false
			_pick_next_wander()
			return

	var to_target := Vector3(target.x - position.x, 0.0, target.z - position.z)
	var dist := to_target.length()
	var spd := trot_speed if _is_trotting else walk_speed
	var move_step := spd * sim_delta

	if dist <= maxf(0.08, move_step):
		position.x = target.x
		position.z = target.z
		_path_idx += 1
	else:
		var dir := to_target / dist
		position.x += dir.x * move_step
		position.z += dir.z * move_step
		var desired_yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(sim_delta * 8.5, 0.0, 1.0))

	# Keep strictly inside the garden border
	position.x = clampf(position.x, -9.35, 9.35)
	position.z = clampf(position.z, -7.35, 7.35)
	_walk_phase += sim_delta * (12.2 if _is_trotting else 8.2)


func _pick_next_wander() -> void:
	if manager == null or not manager.has_method("request_dog_wander_path"):
		state = State.SITTING
		_state_timer = 3.0
		return
	var new_path: Array[Vector3] = manager.request_dog_wander_path(position)
	if new_path.size() > 0:
		_path = new_path
		_path_idx = 0
		_is_trotting = false
		_is_called = false
		_arrival_bubble = ""
		state = State.WALKING
	else:
		state = State.SITTING
		_state_timer = randf_range(2.5, 4.5)


func command_investigate(path: Array[Vector3], bubble_text: String = "") -> void:
	if path.is_empty():
		return
	_path = path
	_path_idx = 0
	_is_trotting = true
	_is_called = false
	_pending_treat_on_arrival = false
	_arrival_bubble = bubble_text
	state = State.WALKING


func command_come_here(path: Array[Vector3], with_treat: bool = false) -> void:
	_path = path
	_path_idx = 0
	_is_trotting = true
	_is_called = true
	_pending_treat_on_arrival = with_treat
	_arrival_bubble = CALL_ARRIVE_BUBBLES[randi() % CALL_ARRIVE_BUBBLES.size()]
	state = State.PERKED
	_happy_phase = 0.0
	_state_timer = 0.36
	AudioManager.play_sfx("dog_woof", 0.07)
	var start_msg := "Leckerli?! Komme schon! ★" if with_treat else CALL_START_BUBBLES[randi() % CALL_START_BUBBLES.size()]
	reacted.emit(global_position + Vector3(0.0, 0.78, 0.0), start_msg)


func trigger_happy_reaction(custom_text: String = "") -> void:
	_pet_count += 1
	state = State.HAPPY
	_happy_phase = 0.0
	_state_timer = 1.85
	AudioManager.play_sfx("dog_woof", 0.08)
	var txt := custom_text
	if txt == "":
		if _pet_count % 4 == 0:
			txt = "Bester Gartenfreund! ♥♥"
		else:
			txt = PET_BUBBLES[randi() % PET_BUBBLES.size()]
	reacted.emit(global_position + Vector3(0.0, 0.80, 0.0), txt)
	hearts_requested.emit(global_position + Vector3(0.0, 0.56, 0.0), 9, false)


func give_treat() -> void:
	state = State.HAPPY
	_happy_phase = 0.0
	_state_timer = 2.1
	AudioManager.play_sfx("dog_woof", 0.10)
	var txt := TREAT_BUBBLES[randi() % TREAT_BUBBLES.size()]
	reacted.emit(global_position + Vector3(0.0, 0.82, 0.0), txt)
	hearts_requested.emit(global_position + Vector3(0.0, 0.58, 0.0), 12, true)


func _update_animation(sim_delta: float) -> void:
	var target_sit := 1.0 if state == State.SITTING else 0.0
	var target_sniff := 1.0 if state == State.SNIFFING else 0.0
	_sit_blend = lerpf(_sit_blend, target_sit, clampf(sim_delta * 7.5, 0.0, 1.0))
	_sniff_blend = lerpf(_sniff_blend, target_sniff, clampf(sim_delta * 6.5, 0.0, 1.0))

	# Tail wag speed varies by mood
	var wag_speed := 6.0
	var wag_amp := 0.35
	if state == State.HAPPY:
		wag_speed = 22.0
		wag_amp = 0.85
	elif state == State.PERKED:
		wag_speed = 18.0
		wag_amp = 0.72
	elif state == State.WALKING:
		wag_speed = 13.0 if _is_trotting else 9.0
		wag_amp = 0.58 if _is_trotting else 0.48
	elif state == State.SNIFFING:
		wag_speed = 7.5
		wag_amp = 0.38
	_wag_phase += sim_delta * wag_speed

	if _tail_pivot:
		_tail_pivot.rotation.y = sin(_wag_phase) * wag_amp
		_tail_pivot.rotation.z = sin(_wag_phase) * wag_amp * 0.28

	# Happy hop vertical offset
	var hop_y := 0.0
	if state == State.HAPPY:
		var hop_cycle := fmod(_happy_phase, 1.0)
		hop_y = sin(hop_cycle * PI) * 0.20
	elif state == State.PERKED:
		var perk_cycle := clampf(_happy_phase, 0.0, 1.0)
		hop_y = sin(perk_cycle * PI) * 0.14
	elif state == State.WALKING:
		hop_y = absf(sin(_walk_phase)) * (0.052 if _is_trotting else 0.028)

	if _model_root:
		_model_root.position.y = hop_y

	# Body pitch (sitting tilts nose up, rump down)
	if _body_pivot:
		_body_pivot.rotation.x = lerpf(0.0, -0.34, _sit_blend) + lerpf(0.0, 0.10, _sniff_blend)
		_body_pivot.position.y = _body_base_y - _sit_blend * 0.038

	# Head tilt & sniff
	if _head_pivot:
		var head_pitch := lerpf(0.0, 0.26, _sit_blend) + lerpf(0.0, 0.38, _sniff_blend)
		var head_tilt := 0.0
		if state == State.HAPPY:
			head_pitch = -0.14 + sin(_happy_phase * PI * 2.0) * 0.08
			head_tilt = sin(_happy_phase * PI * 2.0) * 0.22
		elif state == State.PERKED:
			head_pitch = -0.20
			head_tilt = 0.16
		elif state == State.SITTING:
			head_tilt = sin(_wag_phase * 0.25) * 0.09
		_head_pivot.rotation.x = head_pitch
		_head_pivot.rotation.z = head_tilt

	# Leg animations (gait vs sitting fold)
	var stride := 0.0
	if state == State.WALKING:
		stride = sin(_walk_phase) * (0.62 if _is_trotting else 0.44)
	var sit_back_leg := lerpf(0.0, -1.12, _sit_blend)
	var sit_front_leg := lerpf(0.0, 0.12, _sit_blend)

	if _leg_fl:
		_leg_fl.rotation.x = lerpf(stride, sit_front_leg, _sit_blend)
	if _leg_fr:
		_leg_fr.rotation.x = lerpf(-stride, sit_front_leg, _sit_blend)
	if _leg_bl:
		_leg_bl.rotation.x = lerpf(-stride, sit_back_leg, _sit_blend)
	if _leg_br:
		_leg_br.rotation.x = lerpf(stride, sit_back_leg, _sit_blend)
