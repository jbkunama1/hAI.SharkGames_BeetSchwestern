extends Node3D
## Cozy low-poly pastel garden dog that roams paths & lawn, rests, wags its tail, and reacts to the player.

signal reacted(world_pos: Vector3, text: String)

enum State { WALKING, SNIFFING, SITTING, HAPPY }

@export var dog_name: String = "Bello"
@export var walk_speed: float = 1.45
@export var trot_speed: float = 2.15
@export var model_scale: float = 1.25

var manager: Node = null
var state: int = State.SITTING
var _state_timer: float = 2.0
var _path: Array[Vector3] = []
var _path_idx: int = 0
var _is_trotting: bool = false
var _arrival_bubble: String = ""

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

const HAPPY_BUBBLES: Array[String] = [
	"Wuff! ♥",
	"Hallo! ♥",
	"Gemütlich hier!",
	"Spielzeit? ♥",
	"Wuff wuff! ★",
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
			_happy_phase += sim_delta * 2.4
			_state_timer -= sim_delta
			if _state_timer <= 0.0:
				_happy_phase = 0.0
				if _path_idx < _path.size():
					state = State.WALKING
				else:
					state = State.SITTING
					_state_timer = randf_range(2.5, 4.5)

	_update_animation(sim_delta)


func _step_walking(sim_delta: float) -> void:
	if _path_idx >= _path.size():
		_is_trotting = false
		if _arrival_bubble != "":
			reacted.emit(global_position + Vector3(0.0, 0.72, 0.0), _arrival_bubble)
			_arrival_bubble = ""
			state = State.HAPPY
			_happy_phase = 0.0
			_state_timer = 1.15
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
	_walk_phase += sim_delta * (11.5 if _is_trotting else 8.2)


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
	_arrival_bubble = bubble_text
	state = State.WALKING


func trigger_happy_reaction() -> void:
	state = State.HAPPY
	_happy_phase = 0.0
	_state_timer = 1.35
	AudioManager.play_sfx("dog_woof", 0.08)
	var txt := HAPPY_BUBBLES[randi() % HAPPY_BUBBLES.size()]
	reacted.emit(global_position + Vector3(0.0, 0.78, 0.0), txt)


func _update_animation(sim_delta: float) -> void:
	var target_sit := 1.0 if state == State.SITTING else 0.0
	var target_sniff := 1.0 if state == State.SNIFFING else 0.0
	_sit_blend = lerpf(_sit_blend, target_sit, clampf(sim_delta * 7.0, 0.0, 1.0))
	_sniff_blend = lerpf(_sniff_blend, target_sniff, clampf(sim_delta * 6.5, 0.0, 1.0))

	# Tail wag speed varies by mood
	var wag_speed := 6.0
	var wag_amp := 0.35
	if state == State.HAPPY:
		wag_speed = 18.0
		wag_amp = 0.72
	elif state == State.WALKING:
		wag_speed = 11.5 if _is_trotting else 9.0
		wag_amp = 0.52
	elif state == State.SNIFFING:
		wag_speed = 7.5
		wag_amp = 0.38
	_wag_phase += sim_delta * wag_speed

	if _tail_pivot:
		_tail_pivot.rotation.y = sin(_wag_phase) * wag_amp
		_tail_pivot.rotation.z = sin(_wag_phase) * wag_amp * 0.25

	# Happy hop vertical offset
	var hop_y := 0.0
	if state == State.HAPPY:
		var hop_cycle := fmod(_happy_phase, 1.0)
		hop_y = sin(hop_cycle * PI) * 0.18
	elif state == State.WALKING:
		hop_y = absf(sin(_walk_phase)) * (0.045 if _is_trotting else 0.028)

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
			head_tilt = sin(_happy_phase * PI * 2.0) * 0.18
		elif state == State.SITTING:
			head_tilt = sin(_wag_phase * 0.25) * 0.09
		_head_pivot.rotation.x = head_pitch
		_head_pivot.rotation.z = head_tilt

	# Leg animations (gait vs sitting fold)
	var stride := 0.0
	if state == State.WALKING:
		stride = sin(_walk_phase) * (0.58 if _is_trotting else 0.44)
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
