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
## The bumper to bumper space a stopped queue keeps. This is the number that decides how tight a
## queue reads on screen: smaller and the cars look welded together, larger and a red light leaves
## gaps a player reads as broken traffic.
const QUEUE_GAP_M := 0.4
## Half a person's shoulder, which is the body a car has to miss when someone is placed.
const PERSON_RADIUS_M := 0.35
## The baked walk the street draws people with: eight phases of the cycle in three shirt colours,
## one surface each, built by scripts/dev/bake_walk_poses.gd. The stride is the clip's own, so the
## pose a person wears is the distance they have walked and the feet do not skate.
const WALK_STRIDE_M := 1.30
const WALK_POSES := 8
const WALK_SHIRTS := 3
const WALK_POSE_DIR := "res://assets/models/characters"
## The vendors: a stall on the pavement with someone standing behind it, drawn from the baked idle
## poses. They do not walk, so they are placed once and cost no per-frame work.
const VENDORS := 4
const VENDOR_IDLE_POSES := 3
## A stall with nobody at the counter reads as a prop rather than as a shop: one customer stands at
## each cart, facing the vendor, in the idle clip. They are placed once with the stalls, in slots of
## their own past the waiting ones, so they cost no per-frame work.
const STALL_CUSTOMERS := VENDORS
## A person waiting at a kerb for the light wears the same idle clip as a vendor, and is drawn on
## the same layers rather than in a second set of them: nine layers of one shirt-and-pose each is
## already nine draw calls, and paying nine more to draw a handful of people standing still is a
## draw call the frame budget cannot spare. The vendor layers carry these extra slots.
const WAITING_CAPACITY := 24
## A transform that draws nothing: a point at the origin. An unset MultiMesh slot is an identity
## transform, which is a full-size body standing at (0, 0, 0) in the middle of the district.
const COLLAPSED := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
## How far behind the pavement's walking line a stall stands, and how far its counter is in front of
## the vendor. Together they keep the cart out of the line pedestrians walk on.
const STALL_SETBACK_M := 2.6
const STALL_COUNTER_M := 0.85
## The clearance a person keeps from a stall, measured from the vendor to the person's centre.
const STALL_KEEPOUT_M := 1.6
## How far back from a junction a held car waits: its nose stops this far short of the box, which
## is what keeps the box empty.
const ARM_CLEARANCE_M := 1.0
## The room a car needs on the arm beyond a junction before it may enter: its own nose past the box
## plus this much clear road to the nearest car standing there. Room for the body alone is not
## enough - a car that enters on exactly its own length comes to rest with its tail on the box.
const ARM_GAP_M := 0.4
## What the world costs before an agent is drawn: the worst ring tests/budget_test.gd measured,
## and the heaviest district's metro layer. The pool turns what is left into an instance cap.
const RING_DRAW_CALLS := 22
const RING_TRIANGLES := 42888
const METRO_TRIANGLES := 11520

var graph: CityGraph
var density: DensityCurve
var clock: GameClock
var life_data: Dictionary = {}
var target: Node3D
var cars: Array[TrafficAgent] = []
var people: Array[PedestrianAgent] = []
var spawns := 0
## How often a car found no clear node to appear on, and how many cars ever appeared touching
## another car. The first is the ring being full for a moment and the car waiting for the next
## tick; the second is a defect and belongs at zero.
var spawn_refusals := 0
## People refused a spot because a car was standing in it. The next tick tries again.
var person_refusals := 0
## How often a person was put on the clear stretch of a leg, and the largest move made. Not a
## defect count: it is the corner rule doing its work, and the test reads it to prove the rule
## fires instead of passing because nothing ever needed it.
var corner_clips := 0
var corner_clip_worst_m := 0.0
## Legs with no clear pavement between the mouths at both ends of them, where the corner rule
## cannot place anybody. Counted rather than hidden.
var short_legs := 0
## Whether the corner rule runs. Only a measurement turns this off, to count the street with the
## rule absent rather than take the improvement on trust.
var corner_rule := true
## How often a car was held at a give-way line because the arm beyond the junction had no room for
## its body.
var arm_holds := 0
## Whether the give-way rule runs. Only a measurement turns this off, to count the same street
## with the rule absent.
var box_rule := true
var spawn_overlaps := 0
var despawns := 0
var stalls := 0
var steps := 0
var step_seconds := STEP_SECONDS
var last_counts := Vector2i(-1, -1)
var junctions: JunctionController = null
## What may exist at once. The street keeps the one list of what exists; the pool decides how
## many may, takes back the ones that leave the ring, and hands the same objects out again.
var pool: AgentPool = null
## Asked with a junction's node id, true when the walk signal is with the people crossing there.
## Empty means the street has no lights to ask, and people cross when they reach the kerb.
var walk_allowed := Callable()

var _accum := 0.0
var _rng := RandomNumberGenerator.new()
var _kinds: Array = []
var _kind_weights: Array[int] = []
var _kind_total := 0
var _traffic: Dictionary = {}
var _pedestrian_cfg: Dictionary = {}
var _people_layers: Array = []
var _vendor_layers: Array = []
## How many people were drawn standing at a kerb on the last frame, rather than walking.
var _waiting_drawn := 0
var _cart_layer: MultiMeshInstance3D
var _vendors: Array = []
## Where each stall's customer sits: a layer index and a slot, placed once with the stalls.
var _stall_customer_slots: Array = []
var _customer_per_layer := PackedInt32Array()
var _kind_layers: Array = []
var _kind_index: Dictionary = {}
var _kind_triangles: Array = []
var _person_triangles := 12
var _next_id := 1
var _centre := Vector2.ZERO
var _node_edges: Dictionary = {}
var _leg_clips: Dictionary = {}
## Who hears the street. Set by main.gd to the ambience, as two callables rather than a reference:
## the traffic knows when a car passes the player and when a driver loses patience, and it does not
## need to know what a bus is to say so.
var on_pass: Callable = Callable()
var on_honk: Callable = Callable()
## How close a car has to come to the player to be heard passing, and how long before the same car
## can pass him again.
const PASS_M := 14.0
const PASS_GAP_S := 6.0
var _passed: Dictionary = {}
var _seconds := 0.0


func setup(city: Dictionary, density_data: DensityCurve, life: Dictionary, clock_data: GameClock,
		ring_target: Node3D, seed_value: int) -> void:
	graph = city.get("graph")
	density = density_data
	life_data = life
	clock = clock_data
	target = ring_target
	_traffic = life.get("traffic", {})
	_pedestrian_cfg = life.get("pedestrians", {})
	# The lights are their own controller so the cycle can be tested without a street.
	junctions = JunctionController.new()
	if not junctions.setup(graph, _traffic):
		junctions = null
	pool = AgentPool.new()
	if not pool.setup(RING_DRAW_CALLS, RING_TRIANGLES, METRO_TRIANGLES):
		pool = null
	_rng.seed = seed_value + 4241
	for kind in _traffic.get("kinds", []):
		_kinds.append(kind)
		_kind_weights.append(int(kind.get("share", 1)))
		_kind_total += int(kind.get("share", 1))
	_build_kind_layers()
	_build_people_layers()
	# The pool caps on what an instance costs to draw, and only the street knows that: the
	# heaviest kind of vehicle and the person it has just built. Until this call the pool assumes
	# the heavier of the two, which is conservative on purpose, because an optimistic constant in
	# a budget check stops being harmless quietly. This replaces the guess with the measurement.
	if pool != null:
		var heaviest_car := 0
		for count in _kind_triangles:
			heaviest_car = maxi(heaviest_car, int(count))
		pool.set_instance_cost(heaviest_car, _person_triangles)
	_centre = _centre_pos()
	_place_vendors()


## One MultiMesh per kind of vehicle, because a tuk-tuk, a motorcycle and a microbus are not the
## same box: at thirty metres the silhouette is what a player reads, so each kind carries its own
## body and its own draw call rather than one box scaled to a length.
func _build_kind_layers() -> void:
	_kind_layers.clear()
	_kind_index.clear()
	_kind_triangles.clear()
	for index in _kinds.size():
		var kind: Dictionary = _kinds[index]
		var id := String(kind.get("id", "car"))
		var mesh := _kind_mesh(id, kind)
		var layer := _make_mesh_layer("Traffic_%s" % id, mesh, CAR_CAPACITY)
		_kind_layers.append(layer)
		_kind_index[id] = index
		_kind_triangles.append(_mesh_triangles(mesh))


## The visible body uses semantically coloured geometry and one batch per kind.
func _kind_mesh(id: String, kind: Dictionary) -> ArrayMesh:
	return preload("res://scripts/life/traffic_body.gd").build(id, float(kind.get("length_m", 4.4)))


## How many triangles a mesh really draws. The vertex count is not that number: a merged mesh is
## indexed, so a box has twenty-four vertices and twelve triangles, and counting vertices would
## report a third of what the frame pays.
func _mesh_triangles(mesh: Mesh) -> int:
	return mesh.get_faces().size() / 3


func _make_mesh_layer(layer_name: String, mesh: Mesh, capacity: int) -> MultiMeshInstance3D:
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
	if junctions != null:
		junctions.step(delta)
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
	# Keyed by the edge and the end it is measured from: two cars on one street going opposite ways
	# are not in each other's lane, and treating them as a queue brakes one for the other and
	# compares progress values taken from opposite ends.
	var lanes := {}
	for car in cars:
		var key := Vector2i(car.edge_id, car.a_node)
		if not lanes.has(key):
			lanes[key] = []
		(lanes[key] as Array).append(car)
	for car in cars:
		var gap := INF
		var leader_speed := 0.0
		for other in lanes.get(Vector2i(car.edge_id, car.a_node), []):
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
		# At a lit junction the cycle decides who crosses, so the box rule stands down there on
		# purpose. Do not "restore" the missing box check: two rules over one junction deadlock
		# it. A car waits for the box rule while the light that would let it in turns green for
		# cross traffic that is waiting for the box in turn, and neither side ever moves.
		var lit := junctions != null and junctions.is_controlled(car.b_node)
		if not lit and goal.distance_to(car.pos) < hold:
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
			# A driver held at a junction for half his patience sounds the horn: the street's own
			# impatience, and the reason a horn belongs to the traffic rather than to the mix.
			if car.patience_s > patience * 0.5 and not car.honked:
				car.honked = true
			if car.patience_s > patience:
				blocked = false
				car.patience_s = 0.0
		else:
			car.patience_s = 0.0
		# A red light is not a junction hold that patience can release: a car waits for its turn.
		var red := junctions != null and junctions.blocks(car)
		car.advance(delta, gap, leader_speed, blocked or red)
		if car.needs_destination:
			_reroute(car)
	# A car that cannot clear a junction cannot be let into it: it may not pass the give-way line
	# unless the stretch of the next arm just past the junction holds its body. The box stays
	# clear, so nothing has to be flagged, timed out or taken off the road.
	for car in cars:
		if not box_rule or car.route_index + 1 >= car.route.size() or car.b_node < 0:
			continue
		var next_edge := graph.edge_between(car.b_node, int(car.route[car.route_index + 1]))
		if next_edge.is_empty():
			continue
		var next_id := int(next_edge["id"])
		var nearest := INF
		for other in cars:
			if other.edge_id != next_id or other.a_node != car.b_node:
				continue
			nearest = minf(nearest, other.progress - other.half_length())
		if nearest - car.half_length() - ARM_GAP_M >= 0.0:
			continue
		var limit := maxf(car.length - car.half_length() - ARM_CLEARANCE_M, 0.0)
		if car.progress > limit:
			car.hold_behind(limit, 0.0)
			arm_holds += 1
	# The brake is not a promise: a car that stops dead at a light can be closed on faster than
	# the car behind can stop. This pass is the floor under it, so the metres of a lane are never
	# shared, whatever the step size.
	var queued := {}
	for car in cars:
		var key := Vector2i(car.edge_id, car.a_node)
		if not queued.has(key):
			queued[key] = []
		(queued[key] as Array).append(car)
	for lane_cars in queued.values():
		var queue: Array = lane_cars
		queue.sort_custom(func(first: TrafficAgent, second: TrafficAgent) -> bool:
			return first.progress > second.progress)
		for k in range(1, queue.size()):
			var leader: TrafficAgent = queue[k - 1]
			var follower: TrafficAgent = queue[k]
			var floor_gap := leader.half_length() + follower.half_length() + QUEUE_GAP_M
			if follower.progress > leader.progress - floor_gap:
				follower.hold_behind(leader.progress - floor_gap, leader.speed)
	for person in people:
		person.advance(delta)
		if person.needs_destination:
			_reroute_person(person)
		if corner_rule:
			_walk_corner_to_corner(person)
	_seconds += delta
	_sound()
	# A car that cannot find a route out of where it stands would sit in the lane for ever and
	# hold up everything behind it, so it is taken off the road and the director replaces it.
	for i in range(cars.size() - 1, -1, -1):
		if cars[i].stalled:
			_release_car(cars[i])
			cars.remove_at(i)
			stalls += 1


## The two calls the traffic owns: a car passing the player, and a driver who has lost patience.
## Both are handed to whoever is listening with the place they happened, and neither is played here.
func _sound() -> void:
	if not on_pass.is_valid() and not on_honk.is_valid():
		return
	for car in cars:
		if on_honk.is_valid() and car.honked:
			car.honked = false
			on_honk.call(car.pos)
		if not on_pass.is_valid():
			continue
		if car.pos.distance_to(_centre) > PASS_M:
			continue
		var last := float(_passed.get(car.id, -1000.0))
		if _seconds - last < PASS_GAP_S:
			continue
		_passed[car.id] = _seconds
		on_pass.call(car.pos)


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
	# A person who has walked out their route is standing at the end of their last leg, so that is
	# the node the next route starts from. Planning from a_node instead re-walks the last street
	# from its far end, which puts the body half a street from where it was standing.
	if person.b_node >= 0:
		person.a_node = person.b_node
	for attempt in 4:
		var destination := _random_destination(_centre)
		if destination < 0 or destination == person.a_node:
			continue
		person.plan(destination)
		if not person.needs_destination:
			return


func _reconcile(counts: Dictionary, at_minutes: float) -> void:
	# The pool drops first, so the frame never carries an agent it has already taken back: the
	# ones outside the ring go, and if the world is heavier than the budget allows, the farthest
	# go with them. Then the street reconciles what is left against the hour.
	if pool != null:
		pool.enforce(self, _centre)
	var want_cars := int(counts.get("cars", 0))
	var want_people := int(counts.get("people", 0))
	last_counts = Vector2i(want_cars, want_people)
	while cars.size() > want_cars:
		_release_car(cars.pop_back())
	while people.size() > want_people:
		_release_person(people.pop_back())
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
	# A car appearing inside another car is the one overlap a player reads as the game glitching,
	# so the node it appears on has to be clear of other bodies first. The body is the test, not
	# the centre: two cars three metres apart at a long junction overlap if they are long enough.
	var kind := _pick_kind()
	var half := maxf(float(kind.get("length_m", 4.4)) * 0.5, 0.5)
	var node := _spawn_node(float(_traffic.get("spawn_radius_m", 120.0)))
	if node < 0:
		return false
	if not _node_clear(node, half):
		# The node already holds a body. The car waits for the next tick rather than being moved
		# to another node, so nothing about routing changes because a spawn was refused.
		spawn_refusals += 1
		return false
	var destination := _random_destination(_centre)
	if destination < 0 or destination == node:
		return false
	var agent := TrafficAgent.new() if pool == null else pool.take_car()
	agent.setup(graph, kind, node, destination, _next_id)
	if agent.route.size() < 2:
		# The car never existed, so it goes back in the store rather than being dropped.
		if pool != null:
			pool.recycle_car(agent)
		return false
	_next_id += 1
	cars.append(agent)
	spawns += 1
	if not _node_clear(node, half, agent):
		spawn_overlaps += 1
	return true


## A node is clear when the body about to appear there would not touch a body already standing
## there. The test is the body, not the centre: two cars three metres apart at a long junction
## overlap if they are long enough.
func _node_clear(node: int, half_length: float, skip: TrafficAgent = null) -> bool:
	var at: Vector2 = graph.node_pos(node)
	for car in cars:
		if car == skip:
			continue
		if car.pos.distance_to(at) < half_length + car.half_length() + QUEUE_GAP_M:
			return false
	return true


## A person is not placed where a car already stands: the rule the car spawn has, with a shoulder
## instead of a body length. A body appearing inside a car is the one kind of overlap the spawn
## itself can prevent, and it is the cheapest of the crowd's three causes.
func _person_clear(at: Vector2, radius: float) -> bool:
	for car in cars:
		if car.pos.distance_to(at) < radius + car.half_length() + QUEUE_GAP_M:
			return false
	# A stall is as solid as a car for this purpose: a person who spawns inside the counter stands in
	# it until they walk out of it, which is the one thing a box person and a walking one both do
	# badly.
	for vendor in _vendors:
		var stall: Vector2 = vendor["pos"]
		if stall.distance_to(at) < radius + STALL_KEEPOUT_M:
			return false
	return true


## Every edge that meets at a node: the mouths a body standing at that node can be walked through.
## Cached, because the graph does not change under the street and this runs for every person every
## step.
func _edges_at(node: int) -> Array:
	if _node_edges.has(node):
		return _node_edges[node]
	var ids: Array = []
	# Every edge that touches the node, not one per neighbour: two edges can join the same pair of
	# nodes, and the one edge_between() returns is not always the carriageway.
	for edge_id in graph.edges.size():
		var edge: Dictionary = graph.edges[edge_id]
		if int(edge["a"]) == node or int(edge["b"]) == node:
			ids.append(edge_id)
	_node_edges[node] = ids
	return ids


## A person walks their own street's pavement, and a leg's rail runs from node to node. A node is
## the middle of the street the person is walking past, so the first and last metres of every leg
## are inside that street's carriageway: a body standing there is a body a car drives through.
##
## So a leg is walked from corner to corner. The rail is the geometry; what the street keeps is the
## stretch of it that is clear of every other carriageway, and the person is put on that stretch.
## Progress past the far corner is not refused, it is spent finishing the leg, so a mouth is a
## corner to walk round and never a wall to stop at: the person still arrives, still crosses, and
## still gets a new destination.
func _walk_corner_to_corner(person: PedestrianAgent) -> void:
	# Only a person mid-leg: a person waiting at a kerb or walking across is on the crossing's own
	# points, and progress has already been reset for the next leg behind them.
	if person.crossing() or person.waiting():
		return
	if person.a_node < 0 or person.b_node < 0 or person.edge_id < 0:
		return
	if person.length <= 0.0:
		return
	var clip: Dictionary = _leg_clip(person)
	var first := float(clip["first"])
	var last := float(clip["last"])
	# The drawn position is clamped, the progress is not: a person who reaches the corner waits
	# there while the leg's own metres run out, and then turns the corner. Refusing the progress
	# instead would leave them walking into the same mouth for ever, which is the wall this rule
	# exists not to be.
	var drawn := clampf(person.progress, first, last)
	var was: Vector2 = person.pos
	person.pos = _rail_pos(person, drawn)
	if not is_equal_approx(person.pos.distance_to(was), 0.0):
		corner_clips += 1
		corner_clip_worst_m = maxf(corner_clip_worst_m, person.pos.distance_to(was))


## Where the rail of the person's current leg is clear of every other street's carriageway, as two
## progress values. Computed once per leg: the graph does not move, so neither does the corner.
func _leg_clip(person: PedestrianAgent) -> Dictionary:
	var key := "%d:%d:%d" % [person.id, person.edge_id, person.a_node]
	if _leg_clips.has(key):
		return _leg_clips[key]
	var first := 0.0
	var last := person.length
	for node in [person.a_node, person.b_node]:
		for edge_id in _edges_at(node):
			if edge_id == person.edge_id:
				continue
			var edge: Dictionary = graph.edges[edge_id]
			if int(edge.get("kind", CityGraph.EdgeKind.ROAD)) != CityGraph.EdgeKind.ROAD:
				continue
			var inside := _mouth_span(person, edge, node)
			if inside.is_empty():
				continue
			var lo := float(inside[0])
			var hi := float(inside[1])
			if lo <= 0.0 and hi >= 0.0:
				first = maxf(first, hi)
			if lo <= person.length and hi >= person.length:
				last = minf(last, lo)
	if first > last:
		# A leg shorter than the mouths at both ends of it: there is no pavement between the two
		# corners, so the person keeps the rail and the count says how often that happens.
		short_legs += 1
		first = person.length * 0.5
		last = first
	var clip := {"first": first, "last": last}
	if _leg_clips.size() > 512:
		_leg_clips.clear()
	_leg_clips[key] = clip
	return clip


## The stretch of the person's rail, in metres of progress, that lies inside one other street's
## carriageway. Empty when the rail never enters it.
func _mouth_span(person: PedestrianAgent, edge: Dictionary, node: int) -> Array:
	var from_pos: Vector2 = graph.node_pos(int(edge["a"]))
	var span := maxf(float(edge["length"]), 0.1)
	var along: Vector2 = (graph.node_pos(int(edge["b"])) - from_pos) / span
	var across := Vector2(-along.y, along.x)
	var band := float(edge["width"]) * 0.5 + PERSON_RADIUS_M
	var base: Vector2 = _rail_pos(person, 0.0) - from_pos
	var inside_lo := 0.0
	var inside_hi := person.length
	# Across the street: |base + p * heading| < band, two half-planes that meet in an interval.
	var rate := person.heading.dot(across)
	var offset := base.dot(across)
	if absf(rate) < 0.000001:
		if absf(offset) >= band:
			return []
	else:
		var t1 := (-band - offset) / rate
		var t2 := (band - offset) / rate
		inside_lo = maxf(inside_lo, minf(t1, t2))
		inside_hi = minf(inside_hi, maxf(t1, t2))
	# Along the street: the carriageway only exists between its own two ends.
	var along_rate := person.heading.dot(along)
	var along_offset := base.dot(along)
	if absf(along_rate) < 0.000001:
		if along_offset < 0.0 or along_offset > span:
			return []
	else:
		var t3 := (0.0 - along_offset) / along_rate
		var t4 := (span - along_offset) / along_rate
		inside_lo = maxf(inside_lo, minf(t3, t4))
		inside_hi = minf(inside_hi, maxf(t3, t4))
	# And only as far as the corner reaches: a street running alongside this one for a hundred
	# metres is not a mouth, so the rule stops at the node's own corner.
	var radius := band + 2.0
	var from_node: Vector2 = _rail_pos(person, 0.0) - graph.node_pos(node)
	var reach := person.heading.dot(from_node)
	var inside_circle := reach * reach - (from_node.length_squared() - radius * radius)
	if inside_circle <= 0.0:
		return []
	var root := sqrt(inside_circle)
	inside_lo = maxf(inside_lo, -reach - root)
	inside_hi = minf(inside_hi, -reach + root)
	if inside_hi <= inside_lo:
		return []
	return [inside_lo, inside_hi]


## The point on the leg's rail at one progress value: the same arithmetic the person uses to place
## itself, so the street and the walker agree about where the pavement is.
func _rail_pos(person: PedestrianAgent, at_progress: float = NAN) -> Vector2:
	var progress := person.progress if is_nan(at_progress) else at_progress
	var edge: Dictionary = graph.edges[person.edge_id]
	var canonical: Vector2 = graph.node_pos(int(edge["b"])) - graph.node_pos(int(edge["a"]))
	if canonical.length_squared() < 0.0001:
		canonical = person.heading
	canonical = canonical.normalized()
	# The leg's own direction, not the person's heading: a person waiting at a kerb is already
	# facing across the street, and the pavement they are standing on did not move.
	var walk: Vector2 = graph.node_pos(person.b_node) - graph.node_pos(person.a_node)
	if walk.length_squared() < 0.0001:
		walk = canonical
	return graph.node_pos(person.a_node) \
		+ Vector2(-canonical.y, canonical.x) * float(person.side) * person.offset \
		+ walk.normalized() * progress


func _spawn_person() -> bool:
	var node := _spawn_node(float(_pedestrian_cfg.get("spawn_radius_m", 110.0)))
	if node < 0:
		return false
	var destination := _random_destination(_centre)
	if destination < 0 or destination == node:
		return false
	var colours: Array = _pedestrian_cfg.get("colours", ["#3d4a3a"])
	var person := PedestrianAgent.new() if pool == null else pool.take_person()
	var side := 1 if _rng.randi() % 2 == 0 else -1
	person.setup(graph, node, destination, _next_id, float(_pedestrian_cfg.get("pavement_offset_m", 0.9)),
		float(_pedestrian_cfg.get("speed_mps", 1.3)), side, float(_pedestrian_cfg.get("cross_share", 0.35)))
	if person.route.size() < 2:
		return false
	person.light_query = walk_allowed
	person.colour = Color(String(colours[_rng.randi() % colours.size()]))
	# Placed on the corner, not in the mouth of the street the node belongs to, so the clearance
	# below is asked about the spot the body will actually stand on.
	if corner_rule:
		_walk_corner_to_corner(person)
	if not _person_clear(person.pos, PERSON_RADIUS_M):
		# Refused, not moved: the next tick tries again somewhere else, exactly as a refused car does.
		person_refusals += 1
		if pool != null:
			pool.recycle_person(person)
		return false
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
	var used: Array = []
	used.resize(_kind_layers.size())
	used.fill(0)
	for car in cars:
		var index := int(_kind_index.get(String(car.kind.get("id", "car")), -1))
		if index < 0:
			continue
		var layer: MultiMeshInstance3D = _kind_layers[index]
		var slot := int(used[index])
		if slot >= CAR_CAPACITY:
			continue
		var forward := Vector3(car.heading.x, 0.0, car.heading.y)
		var right := Vector3(-forward.z, 0.0, forward.x)
		# The body is built in metres, so the instance is turned and placed, not scaled.
		var basis := Basis(right, Vector3.UP, -forward)
		layer.multimesh.set_instance_transform(slot, Transform3D(basis, Vector3(car.pos.x, 0.0, car.pos.y)))
		layer.multimesh.set_instance_color(slot, Color(String(car.kind.get("colour", "#c9ccd1"))))
		used[index] = slot + 1
	for index in _kind_layers.size():
		var layer: MultiMeshInstance3D = _kind_layers[index]
		layer.multimesh.instance_count = maxi(layer.multimesh.instance_count, 1)
		layer.multimesh.visible_instance_count = int(used[index])

	var walking := mini(people.size(), PEOPLE_CAPACITY)
	var used_pose := PackedInt32Array()
	used_pose.resize(_people_layers.size())
	var waiting := PackedInt32Array()
	waiting.resize(_vendor_layers.size())
	_waiting_drawn = 0
	for i in walking:
		var person := people[i]
		var forward := Vector3(person.heading.x, 0.0, person.heading.y)
		var right := Vector3(-forward.z, 0.0, forward.x)
		# The body is built in metres, so the instance is turned and placed, not scaled.
		var basis := Basis(right, Vector3.UP, -forward)
		var shirt: int = person.id % WALK_SHIRTS
		# Standing at a kerb waiting for the light is not walking: that person wears the idle clip,
		# on the vendors' layers, in a slot past the vendors.
		if person.cross_state == PedestrianAgent.Cross.WAITING and not _vendor_layers.is_empty():
			var idle_phase := _idle_phase_for(person.id)
			var idle_pose: int = int(floor(idle_phase * float(VENDOR_IDLE_POSES))) % VENDOR_IDLE_POSES
			var idle_bucket: int = shirt * VENDOR_IDLE_POSES + idle_pose
			if idle_bucket < _vendor_layers.size():
				var waiting_slot: int = VENDORS + int(waiting[idle_bucket])
				var idle_layer: MultiMeshInstance3D = _vendor_layers[idle_bucket]
				if waiting_slot < int(idle_layer.multimesh.instance_count):
					var idle_basis := Basis(Vector3.UP, atan2(-person.heading.x, -person.heading.y))
					idle_layer.multimesh.set_instance_transform(waiting_slot,
						Transform3D(idle_basis, Vector3(person.pos.x, 0.0, person.pos.y)))
					waiting[idle_bucket] = int(waiting[idle_bucket]) + 1
					_waiting_drawn += 1
			continue
		var phase := fmod(person.travelled / WALK_STRIDE_M, 1.0)
		var pose: int = int(floor(phase * float(WALK_POSES))) % WALK_POSES
		var bucket: int = shirt * WALK_POSES + pose
		if bucket >= _people_layers.size():
			continue
		var layer: MultiMeshInstance3D = _people_layers[bucket]
		var slot := used_pose[bucket]
		if slot >= PEOPLE_CAPACITY:
			continue
		layer.multimesh.set_instance_transform(slot, Transform3D(basis, Vector3(person.pos.x, 0.0, person.pos.y)))
		used_pose[bucket] = slot + 1
	for b in _people_layers.size():
		var layer: MultiMeshInstance3D = _people_layers[b]
		layer.multimesh.instance_count = maxi(layer.multimesh.instance_count, 1)
		layer.multimesh.visible_instance_count = used_pose[b]
	# The vendor layers are visible up to their vendors plus whoever is waiting on them, and past
	# that the stall customers, whose slots sit above the waiting block.
	for b in _vendor_layers.size():
		var layer: MultiMeshInstance3D = _vendor_layers[b]
		var customers: int = int(_customer_per_layer[b]) if b < _customer_per_layer.size() else 0
		if customers > 0:
			layer.multimesh.visible_instance_count = VENDORS + WAITING_CAPACITY + customers
		else:
			layer.multimesh.visible_instance_count = VENDORS + int(waiting[b])


## A stall on the pavement and the person behind it. Four of them stand inside the ring, each on
## a wide street near the middle of the district, on the pavement with the counter between the
## vendor and the road. Drawn from the baked idle poses, so a vendor shifts his weight instead of
## standing in one frozen frame.
func _place_vendors() -> void:
	if graph == null or not _vendor_layers.is_empty():
		return
	_vendor_layers.clear()
	for shirt in WALK_SHIRTS:
		for pose in VENDOR_IDLE_POSES:
			var path := "%s/idle_pose_%d_%02d.res" % [WALK_POSE_DIR, shirt, pose]
			var mesh: Mesh = load(path) if ResourceLoader.exists(path) else null
			if mesh == null:
				push_error("street_life: no baked idle pose at %s" % path)
				continue
			_vendor_layers.append(_make_pose_layer("Vendor_%d_%02d" % [shirt, pose], mesh,
				VENDORS + WAITING_CAPACITY + STALL_CUSTOMERS))
	if _vendor_layers.is_empty():
		return
	_cart_layer = _make_pose_layer("VendorCarts", _vendor_cart_mesh(), VENDORS)

	# The wide streets nearest the middle, taken in a fixed order so the same district puts the
	# same stalls in the same places on every run.
	var candidates: Array = []
	for edge in graph.edges:
		if float(edge["width"]) < 7.0:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var mid := (a + b) * 0.5
		var d := mid.distance_to(_centre)
		if d > 220.0:
			continue
		candidates.append({"mid": mid, "dir": (b - a).normalized(), "d": d})
	candidates.sort_custom(func(x, y): return float(x["d"]) < float(y["d"]))
	var step := maxi(1, candidates.size() / VENDORS)
	var placed := 0
	for i in range(0, candidates.size(), step):
		if placed >= VENDORS:
			break
		var spot: Dictionary = candidates[i]
		var mid: Vector2 = spot["mid"]
		var dir: Vector2 = spot["dir"]
		var side := 1.0 if placed % 2 == 0 else -1.0
		var normal := Vector2(-dir.y, dir.x) * side
		# Set back behind the line people walk on: the cart is 0.7 m deep and the walking line is at
		# 0.9, so a stall at the walking line would put its counter through the pedestrians.
		var offset := float(_pedestrian_cfg.get("pavement_offset_m", 0.9)) + STALL_SETBACK_M
		var at := mid + normal * offset
		# Facing the road, so the counter is between the vendor and the traffic.
		var heading := -normal
		_vendors.append({"pos": at, "heading": heading, "side": side})
		placed += 1
	_place_vendor_meshes()


func _place_vendor_meshes() -> void:
	if _vendors.is_empty():
		return
	var per_pose := PackedInt32Array()
	per_pose.resize(_vendor_layers.size())
	for index in _vendors.size():
		var vendor: Dictionary = _vendors[index]
		var at: Vector2 = vendor["pos"]
		var heading: Vector2 = vendor["heading"]
		var forward := Vector3(heading.x, 0.0, heading.y)
		var right := Vector3(-forward.z, 0.0, forward.x)
		var basis := Basis(right, Vector3.UP, -forward)
		var shirt: int = index % WALK_SHIRTS
		var pose: int = index % VENDOR_IDLE_POSES
		var bucket: int = shirt * VENDOR_IDLE_POSES + pose
		if bucket < _vendor_layers.size():
			var layer: MultiMeshInstance3D = _vendor_layers[bucket]
			layer.multimesh.set_instance_transform(per_pose[bucket],
				Transform3D(basis, Vector3(at.x, 0.0, at.y)))
			per_pose[bucket] += 1
		# The cart stands a step in front of him, where a customer would stop.
		var cart_at: Vector2 = at + heading * STALL_COUNTER_M
		_cart_layer.multimesh.set_instance_transform(index, Transform3D(basis, Vector3(cart_at.x, 0.0, cart_at.y)))
	for b in _vendor_layers.size():
		var layer: MultiMeshInstance3D = _vendor_layers[b]
		layer.multimesh.instance_count = maxi(layer.multimesh.instance_count, 1)
		layer.multimesh.visible_instance_count = per_pose[b]
		# The waiting block starts past the vendors' slots; anything between is collapsed to a point
		# so a layer made visible for a waiting person does not also draw an unset instance.
		for slot in range(per_pose[b], int(layer.multimesh.instance_count)):
			layer.multimesh.set_instance_transform(slot, COLLAPSED)
	_cart_layer.multimesh.instance_count = maxi(_cart_layer.multimesh.instance_count, 1)
	_cart_layer.multimesh.visible_instance_count = _vendors.size()
	_place_stall_customers()


## One customer at each counter, on the road side of the cart and facing the vendor, which is what
## a stall looks like when it is trading. Drawn from the same idle poses and the same layers as the
## vendors, in slots past the waiting block, so the whole street still costs what it cost.
func _place_stall_customers() -> void:
	_stall_customer_slots.clear()
	var per_layer := PackedInt32Array()
	per_layer.resize(_vendor_layers.size())
	for index in _vendors.size():
		if index >= STALL_CUSTOMERS:
			break
		var vendor: Dictionary = _vendors[index]
		var at: Vector2 = vendor["pos"]
		var heading: Vector2 = vendor["heading"]
		var shirt: int = (index + 1) % WALK_SHIRTS
		var pose: int = (index + 1) % VENDOR_IDLE_POSES
		var bucket: int = shirt * VENDOR_IDLE_POSES + pose
		if bucket >= _vendor_layers.size():
			continue
		var layer: MultiMeshInstance3D = _vendor_layers[bucket]
		var slot: int = VENDORS + WAITING_CAPACITY + int(per_layer[bucket])
		if slot >= int(layer.multimesh.instance_count):
			continue
		# At the end of the counter and on the pavement, not out in the road: he stands beside the
		# cart the way a man buying from a pavement stall does, and faces it across its short side.
		var along_pavement := Vector2(-heading.y, heading.x)
		var stand: Vector2 = at + heading * (STALL_COUNTER_M * 0.55) + along_pavement * 0.95
		var facing := Basis(Vector3.UP, atan2(-along_pavement.x, -along_pavement.y))
		layer.multimesh.set_instance_transform(slot, Transform3D(facing, Vector3(stand.x, 0.0, stand.y)))
		per_layer[bucket] = int(per_layer[bucket]) + 1
		_stall_customer_slots.append({"layer": bucket, "slot": slot})
	_customer_per_layer = per_layer


## A street stall: a counter at waist height, a canopy over it on four posts, and a crate of
## produce on the counter. Built the way the people are, colours in the vertices, so the whole
## stall is one surface and one draw call for every stall in the street.
func _vendor_cart_mesh() -> ArrayMesh:
	var parts := [
		{"size": Vector3(1.30, 0.06, 0.70), "centre": Vector3(0.0, 0.95, 0.0), "colour": Color(0.62, 0.50, 0.34)},
		{"size": Vector3(1.22, 0.80, 0.62), "centre": Vector3(0.0, 0.55, 0.0), "colour": Color(0.45, 0.36, 0.26)},
		{"size": Vector3(0.34, 0.22, 0.30), "centre": Vector3(-0.30, 1.09, 0.0), "colour": Color(0.30, 0.44, 0.22)},
		{"size": Vector3(0.30, 0.18, 0.26), "centre": Vector3(0.22, 1.07, 0.02), "colour": Color(0.66, 0.38, 0.18)},
		{"size": Vector3(1.46, 0.05, 0.86), "centre": Vector3(0.0, 1.92, 0.0), "colour": Color(0.72, 0.30, 0.24)},
	]
	for side in [-1.0, 1.0]:
		for along in [-1.0, 1.0]:
			parts.append({"size": Vector3(0.05, 1.00, 0.05),
				"centre": Vector3(0.66 * side, 1.42, 0.36 * along), "colour": Color(0.35, 0.33, 0.30)})
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in parts:
		var box := BoxMesh.new()
		box.size = part["size"]
		var arrays := box.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var offset: Vector3 = part["centre"]
		var colour: Color = part["colour"]
		for i in indices:
			tool.set_color(colour)
			tool.add_vertex(vertices[i] + offset)
	tool.index()
	var mesh := tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	mesh.surface_set_material(0, material)
	return mesh


## The pavement is drawn from the baked walk poses: a person is a whole dressed body with its legs
## mid-stride rather than three boxes sliding along. Eight phases in three shirts is twenty-four
## meshes, so a full pavement is twenty-four draw calls whatever the crowd, and the pose a person
## wears comes from the distance they have walked.
func _build_people_layers() -> void:
	_people_layers.clear()
	for shirt in WALK_SHIRTS:
		for pose in WALK_POSES:
			var path := "%s/walk_pose_%d_%02d.res" % [WALK_POSE_DIR, shirt, pose]
			var mesh: Mesh = load(path) if ResourceLoader.exists(path) else null
			if mesh == null:
				push_error("street_life: no baked walk pose at %s" % path)
				continue
			if _people_layers.is_empty():
				_person_triangles = _mesh_triangles(mesh)
			_people_layers.append(_make_pose_layer("People_%d_%02d" % [shirt, pose], mesh))


func _make_pose_layer(layer_name: String, mesh: Mesh, capacity: int = PEOPLE_CAPACITY) -> MultiMeshInstance3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	var instance := MultiMeshInstance3D.new()
	instance.name = layer_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _centre_pos() -> Vector2:
	if target != null:
		return Vector2(target.position.x, target.position.z)
	return Vector2.ZERO


func car_count() -> int:
	return cars.size()


## A car or a person leaving the street goes back into the store, not into the allocator: that is
## the whole of what the pool is for.
func _release_car(car: TrafficAgent) -> void:
	despawns += 1
	if pool != null:
		pool.recycle_car(car)


func _release_person(person: PedestrianAgent) -> void:
	despawns += 1
	if pool != null:
		pool.recycle_person(person)


## How many crossings the people in the street have walked, and how many of those happened
## somewhere that is not a junction. The second number is a defect count and belongs at zero.
func crossings_made() -> int:
	var total := 0
	for person in people:
		total += person.crossings_made
	return total


func crossings_unmarked() -> int:
	var total := 0
	for person in people:
		total += person.crossings_unmarked
	return total


## How many people are standing at a kerb with the light against them.
func waiting_at_kerb() -> int:
	var total := 0
	for person in people:
		if person.waiting():
			total += 1
	return total


func people_count() -> int:
	return people.size()


func draw_calls() -> int:
	# Every kind of vehicle is its own layer, and the pavement is one layer per baked walk pose:
	# the crowd is not one draw call any more, it is twenty-four, and a counter that said otherwise
	# would under-report the street by the size of its people.
	return _kind_layers.size() + _people_layers.size() + _vendor_layers.size() + (1 if _cart_layer != null else 0)


## How many draw calls the pavement alone takes, so the test can name the number rather than
## compare against a one it used to be.
func person_layers() -> int:
	return _people_layers.size()


## The stalls this street placed, so a frame or a test can look at one instead of guessing where
## the pavement put it.
func vendors() -> Array:
	return _vendors


## Where a person is in the idle clip, from the wall clock and their own id: two people waiting at
## the same kerb do not shift their weight in step.
func _idle_phase_for(person_id: int) -> float:
	var span := float(VENDOR_IDLE_POSES) * 0.7
	var now := float(Time.get_ticks_msec()) / 1000.0
	return fmod(now + float(person_id) * 0.37, span) / span


## How many people the last frame drew waiting at a kerb instead of walking.
func waiting_drawn() -> int:
	return _waiting_drawn


## What one person costs to draw, measured from the baked mesh rather than assumed.
func person_triangles() -> int:
	return _person_triangles


func triangles() -> int:
	var total := 0
	for index in _kind_layers.size():
		var layer: MultiMeshInstance3D = _kind_layers[index]
		total += int(layer.multimesh.visible_instance_count) * int(_kind_triangles[index])
	total += mini(people.size(), PEOPLE_CAPACITY) * _person_triangles
	total += _vendors.size() * _person_triangles
	if _cart_layer != null:
		total += _vendors.size() * _mesh_triangles(_cart_layer.multimesh.mesh)
	return total


## The mesh one kind of vehicle is drawn with, for the test that asks whether two kinds read as
## the same box.
func kind_mesh(id: String) -> Mesh:
	var index := int(_kind_index.get(id, -1))
	if index < 0:
		return null
	return (_kind_layers[index] as MultiMeshInstance3D).multimesh.mesh


func kind_ids() -> Array:
	return _kind_index.keys()
