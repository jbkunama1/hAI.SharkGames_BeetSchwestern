extends Node3D
## Coordinates the cozy garden dog and songbirds, grid pathfinding, perches, click reactions, and German bubbles.

const DOG_SCENE: PackedScene = preload("res://scenes/garden_dog.tscn")
const BIRD_SCENE: PackedScene = preload("res://scenes/garden_bird.tscn")

var world: Node3D = null
var sim: GardenSimulation = null
var dog: Node3D = null
var birds: Array[Node3D] = []
var _tree_positions: Array[Vector3] = []
var _bubbles: Array[Dictionary] = []

const DOG_PASSABLE_OBJECTS: Array[String] = ["", "natursteinweg"]
const DOG_INTEREST_OBJECTS: Array[String] = [
	"holzbank_kissen", "pavillon", "vogeltraenke", "gartenteich",
	"hochbeet_holz", "hochbeet_stein", "rosenbogen", "kraeuterspirale"
]


func initialize(garden_world: Node3D, garden_sim: GardenSimulation, tree_positions: Array[Vector3]) -> void:
	world = garden_world
	sim = garden_sim
	_tree_positions = tree_positions.duplicate()
	_clear_animals()
	_spawn_dog()
	_spawn_birds()


func _clear_animals() -> void:
	if dog and is_instance_valid(dog):
		dog.queue_free()
	dog = null
	for b in birds:
		if is_instance_valid(b):
			b.queue_free()
	birds.clear()
	for entry in _bubbles:
		var lbl: Node = entry.get("node")
		if is_instance_valid(lbl):
			lbl.queue_free()
	_bubbles.clear()


func _spawn_dog() -> void:
	var spawn_coord := _find_nearest_walkable_coord(Vector2i(9, 8))
	var d_inst: Node = DOG_SCENE.instantiate()
	if not (d_inst is Node3D):
		return
	dog = d_inst as Node3D
	dog.manager = self
	dog.position = _coord_to_world(spawn_coord)
	dog.rotation.y = deg_to_rad(35.0)
	add_child(dog)
	dog.reacted.connect(_spawn_bubble)


func _spawn_birds() -> void:
	var species_list: Array[String] = ["robin", "bluebird", "sparrow", "robin", "bluebird"]
	var spawn_spots: Array[Vector3] = [
		Vector3(-3.5, 0.0, 2.5),
		Vector3(4.2, 0.0, -2.8),
		Vector3(-1.8, 0.0, -4.2),
		Vector3(5.6, 0.0, 3.4),
		Vector3(-6.2, 0.0, -1.2),
	]
	for i in range(species_list.size()):
		var b_inst: Node = BIRD_SCENE.instantiate()
		if not (b_inst is Node3D):
			continue
		var bird := b_inst as Node3D
		bird.manager = self
		var sp := spawn_spots[i % spawn_spots.size()]
		var coord := _world_to_coord(sp)
		var safe_coord := _find_nearest_walkable_coord(coord)
		bird.position = _coord_to_world(safe_coord) + Vector3(randf_range(-0.2, 0.2), 0.0, randf_range(-0.2, 0.2))
		bird.rotation.y = randf_range(0.0, TAU)
		add_child(bird)
		bird.setup_species(species_list[i])
		bird.reacted.connect(_spawn_bubble)
		birds.append(bird)


func step(real_delta: float, time_speed: float) -> void:
	# Update floating reaction bubbles using real_delta so they always fade smoothly
	_update_bubbles(real_delta)

	var sim_delta := real_delta * maxf(0.0, time_speed)
	if sim_delta <= 0.0:
		return

	if dog and is_instance_valid(dog):
		dog.step(sim_delta)

	for b in birds:
		if is_instance_valid(b):
			b.step(sim_delta)


func on_object_placed(gx: int, gz: int, object_id: String) -> void:
	if sim == null:
		return

	# Excited dog trots over to inspect newly placed cozy objects (benches, beds, pavilions, etc.)
	if dog and is_instance_valid(dog) and DOG_INTEREST_OBJECTS.has(object_id):
		var adj := _find_best_adjacent_walkable(Vector2i(gx, gz))
		if adj.x >= 0:
			var from_c := _world_to_coord(dog.position)
			var path := _bfs_path(from_c, adj)
			if path.size() > 0:
				var msg := "Neuer Lieblingsplatz! ♥" if object_id == "holzbank_kissen" else "Oh, was Neues! ♥"
				dog.command_investigate(path, msg)

	# If a birdbath (Vogeltränke) is placed, invite a bird to fly right over!
	if object_id == "vogeltraenke" and birds.size() > 0:
		var wp := _coord_to_world(Vector2i(gx, gz))
		var perch := wp + Vector3(0.20, 0.72, 0.08)
		var chosen := birds[randi() % birds.size()]
		if is_instance_valid(chosen):
			chosen.fly_to(perch, true)


func on_tile_changed(_gx: int, _gz: int) -> void:
	# Dog's step() automatically checks ensure_dog_not_stuck each frame.
	pass


func try_interact_at_screen_pos(screen_pos: Vector2, cam: Camera3D) -> bool:
	if cam == null:
		return false
	var ray_orig := cam.project_ray_origin(screen_pos)
	var ray_dir := cam.project_ray_normal(screen_pos)

	if dog and is_instance_valid(dog):
		var center := dog.global_position + Vector3(0.0, 0.30, 0.0)
		if _ray_hits_sphere(ray_orig, ray_dir, center, 0.52):
			dog.trigger_happy_reaction()
			return true

	for b in birds:
		if is_instance_valid(b):
			var center := b.global_position + Vector3(0.0, 0.14, 0.0)
			if _ray_hits_sphere(ray_orig, ray_dir, center, 0.38):
				b.trigger_chirp_reaction()
				return true

	return false


func get_hovered_animal_label(screen_pos: Vector2, cam: Camera3D) -> String:
	if cam == null:
		return ""
	var ray_orig := cam.project_ray_origin(screen_pos)
	var ray_dir := cam.project_ray_normal(screen_pos)

	if dog and is_instance_valid(dog):
		var center := dog.global_position + Vector3(0.0, 0.30, 0.0)
		if _ray_hits_sphere(ray_orig, ray_dir, center, 0.52):
			return "Gartenhund %s • Klick zum Streicheln" % str(dog.dog_name)

	for b in birds:
		if is_instance_valid(b):
			var center := b.global_position + Vector3(0.0, 0.14, 0.0)
			if _ray_hits_sphere(ray_orig, ray_dir, center, 0.36):
				return "%s (Gartenvogel) • Klick zum Zwitschern" % str(b.bird_name)

	return ""


func _ray_hits_sphere(orig: Vector3, dir: Vector3, center: Vector3, radius: float) -> bool:
	var oc := orig - center
	var b := oc.dot(dir)
	var c := oc.dot(oc) - radius * radius
	var disc := b * b - c
	return disc >= 0.0 and (-b + sqrt(disc)) >= 0.0


# ==============================================================================
# WALKABILITY & GRID PATHFINDING FOR DOG
# ==============================================================================
func is_dog_tile_walkable(gx: int, gz: int) -> bool:
	if sim == null or not sim.is_valid_coord(gx, gz):
		return false
	var t := sim.get_tile(gx, gz)
	if t.is_empty():
		return false
	var oid: String = str(t.get("object_id", ""))
	var pid: String = str(t.get("plant_id", ""))
	if pid != "":
		return false
	return DOG_PASSABLE_OBJECTS.has(oid)


func is_world_pos_dog_walkable(wp: Vector3) -> bool:
	var c := _world_to_coord(wp)
	return is_dog_tile_walkable(c.x, c.y)


func is_bird_ground_clear(wp: Vector3) -> bool:
	var c := _world_to_coord(wp)
	if sim == null or not sim.is_valid_coord(c.x, c.y):
		return false
	var t := sim.get_tile(c.x, c.y)
	var oid: String = str(t.get("object_id", ""))
	return DOG_PASSABLE_OBJECTS.has(oid)


func ensure_dog_not_stuck(dog_pos: Vector3) -> Variant:
	var c := _world_to_coord(dog_pos)
	if is_dog_tile_walkable(c.x, c.y):
		return null
	var free_c := _find_nearest_walkable_coord(c)
	return _coord_to_world(free_c)


func request_dog_wander_path(dog_pos: Vector3) -> Array[Vector3]:
	if sim == null:
		return []
	var start_c := _world_to_coord(dog_pos)
	if not is_dog_tile_walkable(start_c.x, start_c.y):
		start_c = _find_nearest_walkable_coord(start_c)

	var candidates: Array[Vector2i] = []

	# 1. Points of interest: tiles adjacent to benches, pavilions, ponds, birdbaths
	var poi_tiles: Array[Vector2i] = []
	var path_tiles: Array[Vector2i] = []
	for gz in range(GardenSimulation.GRID_H):
		for gx in range(GardenSimulation.GRID_W):
			var t := sim.get_tile(gx, gz)
			var oid: String = str(t.get("object_id", ""))
			if oid == "natursteinweg":
				path_tiles.append(Vector2i(gx, gz))
			elif DOG_INTEREST_OBJECTS.has(oid):
				var adj := _find_best_adjacent_walkable(Vector2i(gx, gz))
				if adj.x >= 0:
					poi_tiles.append(adj)

	var roll := randf()
	if roll < 0.42 and poi_tiles.size() > 0:
		candidates.append(poi_tiles[randi() % poi_tiles.size()])
	elif roll < 0.68 and path_tiles.size() > 0:
		candidates.append(path_tiles[randi() % path_tiles.size()])

	# Fallback random open lawn spots within comfortable distance
	for _i in range(6):
		var rx := clampi(start_c.x + randi_range(-6, 6), 1, GardenSimulation.GRID_W - 2)
		var rz := clampi(start_c.y + randi_range(-5, 5), 1, GardenSimulation.GRID_H - 2)
		if is_dog_tile_walkable(rx, rz) and Vector2i(rx, rz) != start_c:
			candidates.append(Vector2i(rx, rz))

	for goal in candidates:
		if goal == start_c:
			continue
		var p := _bfs_path(start_c, goal)
		if p.size() > 0:
			return p

	return []


func _find_best_adjacent_walkable(coord: Vector2i) -> Vector2i:
	var dirs: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	dirs.shuffle()
	for d in dirs:
		var nc: Vector2i = coord + d
		if is_dog_tile_walkable(nc.x, nc.y):
			return nc
	return Vector2i(-1, -1)


func _find_nearest_walkable_coord(origin: Vector2i) -> Vector2i:
	var ox := clampi(origin.x, 0, GardenSimulation.GRID_W - 1)
	var oz := clampi(origin.y, 0, GardenSimulation.GRID_H - 1)
	if is_dog_tile_walkable(ox, oz):
		return Vector2i(ox, oz)
	for radius in range(1, 12):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if abs(dx) != radius and abs(dz) != radius:
					continue
				if is_dog_tile_walkable(ox + dx, oz + dz):
					return Vector2i(ox + dx, oz + dz)
	return Vector2i(ox, oz)


func _bfs_path(start_c: Vector2i, goal_c: Vector2i) -> Array[Vector3]:
	if not is_dog_tile_walkable(goal_c.x, goal_c.y):
		return []
	var queue: Array[Vector2i] = [start_c]
	var came_from: Dictionary = {start_c: start_c}
	var head := 0

	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]

	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == goal_c:
			break
		for d in dirs:
			var nxt: Vector2i = cur + d
			if came_from.has(nxt):
				continue
			if not is_dog_tile_walkable(nxt.x, nxt.y):
				continue
			# Prevent corner clipping on diagonal steps
			if d.x != 0 and d.y != 0:
				if not is_dog_tile_walkable(cur.x + d.x, cur.y) or not is_dog_tile_walkable(cur.x, cur.y + d.y):
					continue
			came_from[nxt] = cur
			queue.append(nxt)

	if not came_from.has(goal_c):
		return []

	var rev_coords: Array[Vector2i] = []
	var step_c := goal_c
	while step_c != start_c:
		rev_coords.append(step_c)
		step_c = came_from[step_c]
	rev_coords.reverse()

	var waypoints: Array[Vector3] = []
	for c in rev_coords:
		var wp := _coord_to_world(c)
		wp.x += randf_range(-0.14, 0.14)
		wp.z += randf_range(-0.14, 0.14)
		waypoints.append(wp)
	return waypoints


# ==============================================================================
# BIRD PERCH & TARGET SELECTION
# ==============================================================================
func pick_bird_target(current_pos: Vector3, prefer_perch: bool) -> Dictionary:
	var birdbath_perches: Array[Vector3] = []
	var object_perches: Array[Vector3] = []
	var grass_spots: Array[Vector3] = []

	if sim != null:
		for gz in range(GardenSimulation.GRID_H):
			for gx in range(GardenSimulation.GRID_W):
				var t := sim.get_tile(gx, gz)
				var oid: String = str(t.get("object_id", ""))
				var wp := _coord_to_world(Vector2i(gx, gz))
				if oid == "vogeltraenke":
					var ang := randf_range(0.0, TAU)
					birdbath_perches.append(wp + Vector3(cos(ang) * 0.21, 0.72, sin(ang) * 0.21))
				elif oid == "holzbank_kissen":
					object_perches.append(wp + Vector3(randf_range(-0.22, 0.22), 0.70, -0.14))
				elif oid == "staketenzaun":
					object_perches.append(wp + Vector3(randf_range(-0.2, 0.2), 0.78, 0.0))
				elif oid == "insektenhotel":
					object_perches.append(wp + Vector3(0.0, 1.15, 0.0))
				elif oid == "rosenbogen":
					object_perches.append(wp + Vector3(randf_range(-0.25, 0.25), 2.02, 0.0))
				elif DOG_PASSABLE_OBJECTS.has(oid):
					grass_spots.append(wp + Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25)))

	# Prefer birdbath whenever one exists in the garden!
	if prefer_perch and birdbath_perches.size() > 0 and randf() < 0.48:
		var p := birdbath_perches[randi() % birdbath_perches.size()]
		if p.distance_to(current_pos) > 0.5:
			return {"pos": p, "is_perch": true}

	# Other cozy perches (benches, fences, arches, perimeter apple trees)
	if prefer_perch:
		var all_perches: Array[Vector3] = []
		all_perches.append_array(object_perches)
		for tp in _tree_positions:
			# Only pick perimeter trees relatively close to the garden view
			if absf(tp.x) <= 13.5 and absf(tp.z) <= 11.5:
				all_perches.append(tp + Vector3(randf_range(-0.55, 0.55), randf_range(1.95, 2.35), randf_range(-0.55, 0.55)))
		if all_perches.size() > 0 and randf() < 0.72:
			for _attempt in range(5):
				var p := all_perches[randi() % all_perches.size()]
				var d := p.distance_to(current_pos)
				if d > 1.2 and d < 14.0:
					return {"pos": p, "is_perch": true}

	# Otherwise pick a nice open lawn spot for hopping & pecking
	if grass_spots.size() > 0:
		for _attempt in range(8):
			var g := grass_spots[randi() % grass_spots.size()]
			var d := g.distance_to(current_pos)
			if d > 1.5 and d < 10.5:
				return {"pos": g, "is_perch": false}
		return {"pos": grass_spots[randi() % grass_spots.size()], "is_perch": false}

	return {"pos": Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-4.0, 4.0)), "is_perch": false}


# ==============================================================================
# FLOATING GERMAN REACTION BUBBLES
# ==============================================================================
func _spawn_bubble(world_pos: Vector3, text: String) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 38
	lbl.pixel_size = 0.0055
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.98, 0.92, 1.0)
	lbl.outline_modulate = Color(0.24, 0.32, 0.24, 0.92)
	if GameData.body_font:
		lbl.font = GameData.body_font
	lbl.position = world_pos
	add_child(lbl)
	_bubbles.append({
		"node": lbl,
		"age": 0.0,
		"lifetime": 1.65,
	})


func _update_bubbles(real_delta: float) -> void:
	for i in range(_bubbles.size() - 1, -1, -1):
		var entry: Dictionary = _bubbles[i]
		var lbl: Label3D = entry["node"]
		if not is_instance_valid(lbl):
			_bubbles.remove_at(i)
			continue
		var age: float = float(entry["age"]) + real_delta
		var life: float = float(entry["lifetime"])
		entry["age"] = age
		lbl.position.y += real_delta * 0.42
		var alpha := 1.0 - clampf((age - life * 0.55) / (life * 0.45), 0.0, 1.0)
		lbl.modulate.a = alpha
		lbl.outline_modulate.a = alpha * 0.92
		if age >= life:
			lbl.queue_free()
			_bubbles.remove_at(i)


func _coord_to_world(c: Vector2i) -> Vector3:
	var wx := (float(c.x) - GardenSimulation.GRID_W * 0.5 + 0.5) * 1.0
	var wz := (float(c.y) - GardenSimulation.GRID_H * 0.5 + 0.5) * 1.0
	return Vector3(wx, 0.0, wz)


func _world_to_coord(wp: Vector3) -> Vector2i:
	var gx := int(floor(wp.x + GardenSimulation.GRID_W * 0.5))
	var gz := int(floor(wp.z + GardenSimulation.GRID_H * 0.5))
	return Vector2i(clampi(gx, 0, GardenSimulation.GRID_W - 1), clampi(gz, 0, GardenSimulation.GRID_H - 1))
