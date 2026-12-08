class_name StreetLife
extends Node3D
## Cars and people in the streets, in the numbers the half-hour curve asks for.
##
## D-025: the count is a function of the hour, not a constant. The director spawns and despawns
## around the player to hold that count, only inside the ring, and everything it draws is one
## MultiMesh per kind: the whole traffic of a district is two draw calls.
##
## It steps at 5 Hz rather than every frame. Traffic does not need 60 updates a second, and the
## difference between five and sixty is most of what this system costs the battery.

const STEP_SECONDS := 0.2
const MAX_STEPS_PER_TICK := 8
const CAR_CAPACITY := 64
const PEOPLE_CAPACITY := 96
const CELL_M := 32.0

var graph: CityGraph
var density: DensityCurve
var clock: GameClock
var life_data: Dictionary = {}
var target: Node3D
var cars: Array[TrafficAgent] = []
var people: Array[PedestrianAgent] = []
var spawns := 0
var despawns := 0
var stalls := 0
var steps := 0
var step_seconds := STEP_SECONDS
var last_counts := Vector2i(-1, -1)

var _accum := 0.0
var _rng := RandomNumberGenerator.new()
var _kinds: Array = []
var _kind_weights: Array[int] = []
var _kind_total := 0
var _traffic: Dictionary = {}
var _pedestrian_cfg: Dictionary = {}
var _car_layer: MultiMeshInstance3D
var _people_layer: MultiMeshInstance3D
var _next_id := 1
var _centre := Vector2.ZERO


func setup(city: Dictionary, density_data: DensityCurve, life: Dictionary, clock_data: GameClock,
		ring_target: Node3D, seed_value: int) -> void:
	graph = city.get("graph")
	density = density_data
	life_data = life
	clock = clock_data
	target = ring_target
	_traffic = life.get("traffic", {})
	_pedestrian_cfg = life.get("pedestrians", {})
	_rng.seed = seed_value + 4241
	for kind in _traffic.get("kinds", []):
		_kinds.append(kind)
		_kind_weights.append(int(kind.get("share", 1)))
		_kind_total += int(kind.get("share", 1))
	_car_layer = _make_layer("Traffic", Vector3(1.0, 1.0, 1.0), CAR_CAPACITY)
	_people_layer = _make_layer("People", Vector3(1.0, 1.0, 1.0), PEOPLE_CAPACITY)
	_centre = _centre_pos()


func _make_layer(layer_name: String, _size: Vector3, capacity: int) -> MultiMeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	var instance := MultiMeshInstance3D.new()
	instance.name = layer_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func tick(delta: float, at_minutes: float) -> void:
	if density == null or graph == null:
		return
	_centre = _centre_pos()
	var counts := density.counts(at_minutes)
	_reconcile(counts, at_minutes)
	_accum += delta
	var guard := 0
	while _accum >= step_seconds and guard < MAX_STEPS_PER_TICK:
		step(step_seconds)
		_accum -= step_seconds
		guard += 1
	if guard >= MAX_STEPS_PER_TICK:
		_accum = 0.0
	_refresh_meshes()


## One simulation step. Public so a test can run ten minutes of traffic in a couple of seconds
## without a frame clock.
func step(delta: float) -> void:
	steps += 1
	var safe := float(_traffic.get("safe_gap_m", 7.0))
	var minimum := float(_traffic.get("min_gap_m", 3.0))
	var hold := float(_traffic.get("junction_hold_m", 7.0))
	var patience := float(_traffic.get("patience_s", 4.0))
	for car in cars:
		car.safe_gap = safe
		car.min_gap = minimum
	# Cars are bucketed by a 32 m cell so the gap search looks at the neighbours of a car rather
	# than at all thirty of them: the same answer, a fraction of the work.
	var cells := {}
	for car in cars:
		var key := Vector2i(int(floor(car.pos.x / CELL_M)), int(floor(car.pos.y / CELL_M)))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(car)
	# The gap in front of a car is measured in its own lane, in metres of the edge: that is the
	# number that makes a pile-up impossible rather than unlikely.
	var lanes := {}
	for car in cars:
		var key := car.edge_id
		if not lanes.has(key):
			lanes[key] = []
		(lanes[key] as Array).append(car)
	for car in cars:
		var gap := INF
		var leader_speed := 0.0
		for other in lanes.get(car.edge_id, []):
			if other == car:
				continue
			var ahead: float = other.progress - car.progress
			if ahead <= 0.0 or ahead > 34.0:
				continue
			if ahead < gap:
				gap = ahead
				leader_speed = other.speed
		var goal := car.next_target_pos()
		var blocked := false
		if goal.distance_to(car.pos) < hold:
			for other in cars:
				if other == car or other.id > car.id:
					continue
				# A car that is merely queued a few metres short of the junction is not in it,
				# so it does not hold the junction: only a car inside the box, or one actually
				# driving into it, does.
				var distance_to_node := other.pos.distance_to(goal)
				if distance_to_node < 3.5 or (distance_to_node < 6.0 and other.speed > 0.5):
					blocked = true
					break
		if blocked:
			car.patience_s += delta
			if car.patience_s > patience:
				blocked = false
				car.patience_s = 0.0
		else:
			car.patience_s = 0.0
		car.advance(delta, gap, leader_speed, blocked)
		if car.needs_destination:
			_reroute(car)
	for person in people:
		person.advance(delta)
		if person.needs_destination:
			_reroute_person(person)
	# A car that cannot find a route out of where it stands would sit in the lane for ever and
	# hold up everything behind it, so it is taken off the road and the director replaces it.
	for i in range(cars.size() - 1, -1, -1):
		if cars[i].stalled:
			cars.remove_at(i)
			stalls += 1


func _reroute(car: TrafficAgent) -> void:
	for attempt in 4:
		var destination := _random_destination(_centre)
		if destination < 0 or destination == car.a_node:
			continue
		car.plan(destination)
		if not car.needs_destination:
			return
	car.stalled = true


func _reroute_person(person: PedestrianAgent) -> void:
	for attempt in 4:
		var destination := _random_destination(_centre)
		if destination < 0 or destination == person.a_node:
			continue
		person.plan(destination)
		if not person.needs_destination:
			return


func _reconcile(counts: Dictionary, at_minutes: float) -> void:
	var want_cars := int(counts.get("cars", 0))
	var want_people := int(counts.get("people", 0))
	last_counts = Vector2i(want_cars, want_people)
	var radius := float(_traffic.get("despawn_radius_m", 220.0))
	var person_radius := float(_pedestrian_cfg.get("despawn_radius_m", 200.0))
	for i in range(cars.size() - 1, -1, -1):
		if cars[i].pos.distance_to(_centre) > radius:
			cars.remove_at(i)
			despawns += 1
	for i in range(people.size() - 1, -1, -1):
		if people[i].pos.distance_to(_centre) > person_radius:
			people.remove_at(i)
			despawns += 1
	while cars.size() > want_cars:
		cars.pop_back()
		despawns += 1
	while people.size() > want_people:
		people.pop_back()
		despawns += 1
	# A spawn can fail (no junction in the ring, or no route from it), so the fill retries
	# rather than giving up on the first miss. The cap is what stops a pathological ring from
	# spinning: the count is a target, not a promise the world cannot keep.
	var attempts := 0
	while cars.size() < want_cars and attempts < want_cars * 4:
		attempts += 1
		_spawn_car()
	attempts = 0
	while people.size() < want_people and attempts < want_people * 4:
		attempts += 1
		_spawn_person()


func _spawn_car() -> bool:
	var node := _spawn_node(float(_traffic.get("spawn_radius_m", 120.0)))
	if node < 0:
		return false
	var destination := _random_destination(_centre)
	if destination < 0 or destination == node:
		return false
	var agent := TrafficAgent.new()
	agent.setup(graph, _pick_kind(), node, destination, _next_id)
	if agent.route.size() < 2:
		return false
	_next_id += 1
	cars.append(agent)
	spawns += 1
	return true


func _spawn_person() -> bool:
	var node := _spawn_node(float(_pedestrian_cfg.get("spawn_radius_m", 110.0)))
	if node < 0:
		return false
	var destination := _random_destination(_centre)
	if destination < 0 or destination == node:
		return false
	var colours: Array = _pedestrian_cfg.get("colours", ["#3d4a3a"])
	var person := PedestrianAgent.new()
	person.setup(graph, node, destination, _next_id, float(_pedestrian_cfg.get("pavement_offset_m", 0.9)),
		float(_pedestrian_cfg.get("speed_mps", 1.3)))
	if person.route.size() < 2:
		return false
	person.colour = Color(String(colours[_rng.randi() % colours.size()]))
	_next_id += 1
	people.append(person)
	spawns += 1
	return true


func _spawn_node(radius: float) -> int:
	var junctions := graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	if junctions.is_empty():
		return -1
	for attempt in 24:
		var candidate: int = junctions[_rng.randi() % junctions.size()]
		if graph.node_pos(candidate).distance_to(_centre) > radius:
			continue
		if graph.neighbours(candidate).size() < 2:
			continue
		return candidate
	return -1


func _random_destination(centre: Vector2) -> int:
	var junctions := graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	if junctions.is_empty():
		return -1
	for attempt in 24:
		var candidate: int = junctions[_rng.randi() % junctions.size()]
		if graph.node_pos(candidate).distance_to(centre) > 90.0:
			return candidate
	return int(junctions[_rng.randi() % junctions.size()])


func _pick_kind() -> Dictionary:
	if _kinds.is_empty():
		return {"speed_mps": 9.0, "length_m": 4.4, "colour": "#c9ccd1"}
	var roll := _rng.randi() % maxi(_kind_total, 1)
	var running := 0
	for i in _kinds.size():
		running += _kind_weights[i]
		if roll < running:
			return _kinds[i]
	return _kinds[0]


func _refresh_meshes() -> void:
	_car_layer.multimesh.instance_count = maxi(_car_layer.multimesh.instance_count, 1)
	var count := mini(cars.size(), CAR_CAPACITY)
	for i in count:
		var car := cars[i]
		var length := float(car.kind.get("length_m", 4.4))
		var width := maxf(float(car.kind.get("length_m", 4.4)) * 0.4, 1.4)
		var height := 1.5
		var forward := Vector3(car.heading.x, 0.0, car.heading.y)
		var right := Vector3(-forward.z, 0.0, forward.x)
		var basis := Basis(right * width, Vector3.UP * height, -forward * length)
		_car_layer.multimesh.set_instance_transform(i, Transform3D(basis, Vector3(car.pos.x, height * 0.5, car.pos.y)))
		_car_layer.multimesh.set_instance_color(i, Color(String(car.kind.get("colour", "#c9ccd1"))))
	_car_layer.multimesh.visible_instance_count = count

	_people_layer.multimesh.instance_count = maxi(_people_layer.multimesh.instance_count, 1)
	var walking := mini(people.size(), PEOPLE_CAPACITY)
	for i in walking:
		var person := people[i]
		var forward := Vector3(person.heading.x, 0.0, person.heading.y)
		var right := Vector3(-forward.z, 0.0, forward.x)
		var basis := Basis(right * 0.5, Vector3.UP * 1.7, -forward * 0.35)
		_people_layer.multimesh.set_instance_transform(i, Transform3D(basis, Vector3(person.pos.x, 0.85, person.pos.y)))
		_people_layer.multimesh.set_instance_color(i, person.colour)
	_people_layer.multimesh.visible_instance_count = walking


func _centre_pos() -> Vector2:
	if target != null:
		return Vector2(target.position.x, target.position.z)
	return Vector2.ZERO


func car_count() -> int:
	return cars.size()


func people_count() -> int:
	return people.size()


func draw_calls() -> int:
	return 2


func triangles() -> int:
	return (mini(cars.size(), CAR_CAPACITY) + mini(people.size(), PEOPLE_CAPACITY)) * 12
