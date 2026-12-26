extends Node3D
## Cozy low-poly pastel songbird that hops on grass, perches on birdbaths/benches/trees, and flies short arcs.

signal reacted(world_pos: Vector3, text: String)

enum State { HOPPING, PERCHED, FLYING }

@export var species: String = "robin" # "robin", "bluebird", "sparrow"
@export var bird_name: String = "Rotkehlchen"
@export var model_scale: float = 1.25

var manager: Node = null
var state: int = State.PERCHED
var _state_timer: float = 2.0

# Hopping state
var _hop_start: Vector3 = Vector3.ZERO
var _hop_end: Vector3 = Vector3.ZERO
var _hop_t: float = 1.0
var _hop_duration: float = 0.28
var _hops_remaining: int = 0
var _hop_pause: float = 0.0
var _peck_timer: float = 0.0

# Flying arc state
var _fly_start: Vector3 = Vector3.ZERO
var _fly_end: Vector3 = Vector3.ZERO
var _fly_t: float = 0.0
var _fly_duration: float = 1.6
var _fly_arc_height: float = 1.8
var _landing_is_perch: bool = true

# Animation
var _flap_phase: float = 0.0
var _look_timer: float = 1.2
var _desired_yaw: float = 0.0

var _model_root: Node3D
var _body_pivot: Node3D
var _wing_l: Node3D
var _wing_r: Node3D

const BIRD_BUBBLES: Array[String] = [
	"Zwitscher! ♪",
	"Tschilp! ♥",
	"Piep! ♪",
	"Tirili! ♪",
]


func _ready() -> void:
	_load_bird_model()
	_desired_yaw = rotation.y
	_state_timer = randf_range(1.5, 4.5)


func setup_species(sp: String) -> void:
	species = sp
	match sp:
		"bluebird":
			bird_name = "Blaumeise"
		"sparrow":
			bird_name = "Spatz"
		_:
			bird_name = "Rotkehlchen"
	if is_inside_tree():
		_load_bird_model()


func _load_bird_model() -> void:
	if _model_root and is_instance_valid(_model_root):
		_model_root.queue_free()
		_model_root = null

	var path := "res://assets/models/bird_%s.glb" % species
	if not ResourceLoader.exists(path):
		path = "res://assets/models/bird_robin.glb"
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
			_wing_l = _find_node_by_name(_model_root, "WingL") as Node3D
			_wing_r = _find_node_by_name(_model_root, "WingR") as Node3D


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

	match state:
		State.PERCHED:
			_step_perched(sim_delta)
		State.HOPPING:
			_step_hopping(sim_delta)
		State.FLYING:
			_step_flying(sim_delta)


func _step_perched(sim_delta: float) -> void:
	_state_timer -= sim_delta
	_look_timer -= sim_delta
	if _look_timer <= 0.0:
		_look_timer = randf_range(0.9, 2.4)
		_desired_yaw += randf_range(-1.1, 1.1)
		if randf() < 0.35:
			_peck_timer = 0.38

	rotation.y = lerp_angle(rotation.y, _desired_yaw, clampf(sim_delta * 7.5, 0.0, 1.0))

	if _peck_timer > 0.0:
		_peck_timer = maxf(0.0, _peck_timer - sim_delta)
		if _body_pivot:
			var p := sin((_peck_timer / 0.38) * PI)
			_body_pivot.rotation.x = p * 0.45
	elif _body_pivot:
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, clampf(sim_delta * 8.0, 0.0, 1.0))

	_tuck_wings(sim_delta)

	if _state_timer <= 0.0:
		_choose_next_activity()


func _step_hopping(sim_delta: float) -> void:
	_tuck_wings(sim_delta)

	if _hop_t < 1.0:
		_hop_t = minf(1.0, _hop_t + sim_delta / _hop_duration)
		var horiz := _hop_start.lerp(_hop_end, _hop_t)
		var arc := sin(_hop_t * PI) * 0.14
		position = Vector3(horiz.x, horiz.y + arc, horiz.z)
		if _body_pivot:
			_body_pivot.rotation.x = -0.14 * sin(_hop_t * PI)
	else:
		if _hop_pause > 0.0:
			_hop_pause -= sim_delta
			# Cute occasional peck while paused on grass
			if _peck_timer > 0.0:
				_peck_timer = maxf(0.0, _peck_timer - sim_delta)
				if _body_pivot:
					_body_pivot.rotation.x = sin((_peck_timer / 0.32) * PI) * 0.52
			elif _body_pivot:
				_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, clampf(sim_delta * 9.0, 0.0, 1.0))
			return

		if _hops_remaining > 0:
			_hops_remaining -= 1
			_start_next_local_hop()
		else:
			_choose_next_activity()


func _start_next_local_hop() -> void:
	var best_pos := position
	var found := false
	for _attempt in range(6):
		var ang := randf_range(0.0, TAU)
		var dist := randf_range(0.35, 0.72)
		var cand := Vector3(
			clampf(position.x + cos(ang) * dist, -9.2, 9.2),
			0.0,
			clampf(position.z + sin(ang) * dist, -7.2, 7.2)
		)
		if manager == null or not manager.has_method("is_bird_ground_clear") or bool(manager.is_bird_ground_clear(cand)):
			best_pos = cand
			found = true
			break

	if not found:
		_choose_next_activity()
		return

	_hop_start = position
	_hop_end = best_pos
	_hop_t = 0.0
	_hop_duration = randf_range(0.22, 0.32)
	_hop_pause = randf_range(0.35, 1.05)
	if randf() < 0.48:
		_peck_timer = 0.32
	var d := _hop_end - _hop_start
	if d.length_squared() > 0.001:
		rotation.y = atan2(d.x, d.z)
		_desired_yaw = rotation.y


func _step_flying(sim_delta: float) -> void:
	_fly_t = minf(1.0, _fly_t + sim_delta / _fly_duration)
	var ease_t := _fly_t
	var horiz := _fly_start.lerp(_fly_end, ease_t)
	var arc := sin(_fly_t * PI) * _fly_arc_height
	position = Vector3(horiz.x, horiz.y + arc, horiz.z)

	var dir := Vector3(_fly_end.x - _fly_start.x, 0.0, _fly_end.z - _fly_start.z)
	if dir.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(sim_delta * 10.0, 0.0, 1.0))
		_desired_yaw = rotation.y

	# Rapid wing flapping
	_flap_phase += sim_delta * 26.0
	var flap := sin(_flap_phase) * 0.95
	if _wing_l:
		_wing_l.rotation.z = flap - 0.15
	if _wing_r:
		_wing_r.rotation.z = -flap + 0.15

	# Gentle pitch along flight arc (up on climb, down on descent)
	if _body_pivot:
		var slope_pitch := -cos(_fly_t * PI) * 0.28
		_body_pivot.rotation.x = slope_pitch

	if _fly_t >= 1.0:
		position = _fly_end
		if _body_pivot:
			_body_pivot.rotation.x = 0.0
		if _landing_is_perch:
			state = State.PERCHED
			_state_timer = randf_range(3.2, 7.2)
		else:
			state = State.HOPPING
			_hops_remaining = randi_range(2, 5)
			_hop_t = 1.0
			_hop_pause = randf_range(0.3, 0.8)


func _tuck_wings(sim_delta: float) -> void:
	var t := clampf(sim_delta * 12.0, 0.0, 1.0)
	if _wing_l:
		_wing_l.rotation.z = lerpf(_wing_l.rotation.z, 0.0, t)
	if _wing_r:
		_wing_r.rotation.z = lerpf(_wing_r.rotation.z, 0.0, t)


func _choose_next_activity() -> void:
	if manager == null or not manager.has_method("pick_bird_target"):
		state = State.PERCHED
		_state_timer = 3.0
		return
	var prefer_perch := (position.y < 0.08) or (randf() < 0.58)
	var target: Dictionary = manager.pick_bird_target(position, prefer_perch)
	var dest: Vector3 = target.get("pos", Vector3.ZERO)
	var is_perch: bool = bool(target.get("is_perch", true))
	fly_to(dest, is_perch)


func fly_to(dest: Vector3, is_perch: bool) -> void:
	_fly_start = position
	_fly_end = dest
	var dist := _fly_start.distance_to(_fly_end)
	_fly_duration = clampf(dist / 3.4, 0.75, 3.0)
	_fly_arc_height = clampf(0.9 + dist * 0.16, 1.1, 2.8)
	_fly_t = 0.0
	_landing_is_perch = is_perch
	state = State.FLYING


func trigger_chirp_reaction() -> void:
	AudioManager.play_sfx("bird_chirp", 0.12)
	var txt := BIRD_BUBBLES[randi() % BIRD_BUBBLES.size()]
	reacted.emit(global_position + Vector3(0.0, 0.42, 0.0), txt)
	# Flutter joyfully to a new nearby perch or grass spot
	if state != State.FLYING:
		_choose_next_activity()
