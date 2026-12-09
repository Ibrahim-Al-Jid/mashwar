extends SceneTree
## Junctions and traffic lights: one approach green at a time, cars that wait at a red, and no
## car crossing a light that was not its own in ten minutes of traffic.
##   godot --headless --path . --script res://tests/junction_test.gd

const TEN_MINUTES_S := 600.0

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== junction test")
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	check(life.setup(city, target, "ain_shams"), "the street life builds against a generated city")
	var street := life.street
	life.clock.set_minutes(480.0)
	street.tick(0.0, life.clock.minutes)
	var lights: JunctionController = street.junctions
	check(lights != null, "the street has a junction controller")
	if lights == null:
		quit(1)
		return
	check(lights.junctions.size() > 0, "%d junctions carry lights" % lights.junctions.size())

	_check_cycle(lights)
	_check_walk(lights)
	_check_traffic(street, lights)
	print("== junction test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


## What a person may cross: a crossing is walkable exactly when nothing moving shares its axis,
## which is the arm itself and the arm opposite it. Checked against the bearings rather than
## against the predicate's own arithmetic, at every point of a full cycle.
func _check_walk(lights: JunctionController) -> void:
	var graph: CityGraph = lights.graph
	var agree := 0
	var disagree := 0
	var walkable_samples := 0
	var green_samples := 0
	var stuck := 0
	for node in lights.junctions:
		var record: Dictionary = graph.junction_record(node)
		var bearings := {}
		for arm in record["arms"]:
			if bool(arm["can_enter"]) and int(arm["kind"]) == CityGraph.EdgeKind.ROAD:
				bearings[int(arm["edge"])] = float(arm["bearing"])
		var arms := lights.approaches(node)
		var samples := int(lights.phase_seconds() * float(lights.phases(node).size()) / 0.25)
		for i in samples:
			lights.step(0.25)
			var moving: Array = []
			for edge in arms:
				if lights.green_edge(node, edge):
					moving.append(edge)
			var open := 0
			for edge in arms:
				# A person may step off the kerb when their own street is the one flowing: the
				# street they walk across is then the one standing.
				var expected := lights.light(node) == JunctionController.Light.GREEN
				if expected:
					var flowing := moving.has(edge)
					if not flowing:
						for other in moving:
							var gap := absf(angle_difference(float(bearings[edge]), float(bearings[other])))
							if gap < JunctionController.WALK_AXIS_RAD or gap > PI - JunctionController.WALK_AXIS_RAD:
								flowing = true
								break
					expected = flowing
				if lights.walkable(node, edge) == expected:
					agree += 1
				else:
					disagree += 1
				if lights.walkable(node, edge):
					open += 1
			if lights.light(node) == JunctionController.Light.GREEN:
				green_samples += 1
				if open > 0:
					walkable_samples += 1
				else:
					stuck += 1
	check(disagree == 0, "a crossing is walkable exactly when the person's own street is the one flowing (%d agreed, %d did not)" % [agree, disagree])
	check(walkable_samples > 0, "and on green there is always something to cross (%d of %d green samples)" % [walkable_samples, green_samples])
	check(stuck == 0, "no green phase left every crossing closed (%d)" % stuck)
	var uncontrolled := -1
	for node in graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION):
		if not lights.is_controlled(node):
			uncontrolled = node
			break
	if uncontrolled >= 0:
		var edges: Array = graph.junction_record(uncontrolled)["arms"]
		var any_walkable := false
		for arm in edges:
			if lights.walkable(uncontrolled, int(arm["edge"])):
				any_walkable = true
		check(any_walkable, "a junction without lights is walkable: there is no phase to wait for")


## The cycle: approaches that do not cross each other share a phase, every approach gets its
## turn, and the junction is never dark.
func _check_cycle(lights: JunctionController) -> void:
	var node: int = lights.junctions[0]
	var arms := lights.approaches(node)
	var phases := lights.phases(node)
	check(arms.size() >= 3, "a controlled junction has at least three approaches (%d)" % arms.size())
	check(phases.size() >= 1 and phases.size() <= 2, "and runs %d phase(s), not one arm at a time" % phases.size())
	var ever_green := {}
	var crossing_pair := false
	var green_steps := 0
	var steps := int(lights.phase_seconds() * float(phases.size()) * 3.0 / 0.1)
	for i in steps:
		lights.step(0.1)
		var green: Array = []
		for edge in arms:
			if lights.green_edge(node, edge):
				green.append(edge)
				ever_green[edge] = true
		if not green.is_empty():
			green_steps += 1
		for a in green:
			for b in green:
				if a == b:
					continue
				if lights.bearing_gap(node, a, b) < JunctionController.CLEAR_BEARING_RAD:
					crossing_pair = true
	check(not crossing_pair, "two approaches are never green together when their paths cross")
	check(ever_green.size() == arms.size(), "and every approach gets its turn (%d of %d)" % [ever_green.size(), arms.size()])
	check(green_steps * 2 > steps, "the junction is green for someone more often than not (%d of %d tenths)" % [green_steps, steps])


## Ten minutes of traffic: the crossings counted from the outside, and the flow that survives
## the lights.
func _check_traffic(street: StreetLife, lights: JunctionController) -> void:
	var steps := int(TEN_MINUTES_S / street.step_seconds)
	var previous := {}
	var crossings := 0
	var red_crossings := 0
	var walked_into := 0
	var started := Time.get_ticks_msec()
	for i in steps:
		street.step(street.step_seconds)
		for car in street.cars:
			var seen: Variant = previous.get(car.id)
			if seen != null and int(car.a_node) == int(seen[1]) and lights.is_controlled(int(car.a_node)):
				crossings += 1
				if not lights.green_edge(int(car.a_node), int(seen[0])) and not lights.is_committed(car.id):
					red_crossings += 1
				# A car must not drive over a crossing that a person has been told they may walk:
				# that is the person walking along an arm across this car's street, so the two arms
				# do not share an axis. The car yields to whoever is already in the road.
				for arm in lights.approaches(int(car.a_node)):
					if lights.walkable(int(car.a_node), int(arm)) and not lights.shares_axis(int(car.a_node), int(arm), int(seen[0])):
						walked_into += 1
			previous[car.id] = [car.edge_id, car.b_node]
	var elapsed := Time.get_ticks_msec() - started
	print("      %d steps of %.2f s in %d ms, %d crossings" % [steps, street.step_seconds, elapsed, crossings])
	check(crossings > 50, "cars crossed controlled junctions %d times" % crossings)
	check(red_crossings == 0, "not one of them crossed on a light that was not its own (%d)" % red_crossings)
	check(walked_into == 0, "and none drove over a crossing that was open to people (%d)" % walked_into)
	check(lights.violations == 0, "the controller counted the same (%d)" % lights.violations)
	check(lights.held > 0, "cars did wait at a red (%d car steps held)" % lights.held)
	var closest := INF
	for i in street.cars.size():
		for j in range(i + 1, street.cars.size()):
			closest = minf(closest, street.cars[i].pos.distance_to(street.cars[j].pos))
	check(closest > 2.0, "and no two cars are inside each other (closest %.1f m)" % closest)
	# The floor's own guarantee: two cars on one edge never share the metres between them.
	# Keyed by edge and the end the car set off from: progress runs from `a_node`, so two cars
	# waiting at opposite give-way lines are far apart in the world and adjacent in progress.
	var lanes := {}
	for car in street.cars:
		var key := Vector2i(car.edge_id, car.a_node)
		if not lanes.has(key):
			lanes[key] = []
		(lanes[key] as Array).append(car)
	var queued := INF
	for lane in lanes.values():
		var queue: Array = lane
		queue.sort_custom(func(first: TrafficAgent, second: TrafficAgent) -> bool:
			return first.progress > second.progress)
		for k in range(1, queue.size()):
			queued = minf(queued, float(queue[k - 1].progress) - float(queue[k].progress))
	check(queued == INF or queued > 3.5, "and no car on one edge is inside the queue gap (closest %.1f m)" % queued)
	var slowest := INF
	var worst_stop := 0.0
	for car in street.cars:
		slowest = minf(slowest, car.travelled)
		worst_stop = maxf(worst_stop, car.worst_stop_s)
	check(slowest > 100.0, "every car still got somewhere (worst %.0f m in ten minutes)" % slowest)
	check(worst_stop < 45.0, "and no car sat at a light for more than 45 s (worst %.1f s)" % worst_stop)

	# The box rule on its own, with two cars placed by hand: an entrant holds at the line only
	# while the car in the box is still going somewhere, and the hold expires when it stops.
	var g: CityGraph = street.graph
	var node := -1
	var arm_in := -1
	var arm_cross := -1
	for candidate in lights.junctions:
		var arms := lights.approaches(candidate)
		for i in arms.size():
			for j in range(i + 1, arms.size()):
				if node < 0 and not lights.shares_axis(candidate, int(arms[i]), int(arms[j])):
					node = candidate
					arm_in = int(arms[i])
					arm_cross = int(arms[j])
	check(node >= 0, "a lit junction has two arms that cross each other")
	var turned := 0
	while not lights.green_edge(node, arm_cross) and turned < 400:
		lights.step(0.2)
		turned += 1
	check(lights.green_edge(node, arm_cross), "the crossing arm can be given a green")
	var at: Vector2 = g.node_pos(node)
	var occupant := TrafficAgent.new()
	occupant.id = 9001
	occupant.b_node = node
	occupant.edge_id = arm_in
	occupant.pos = at
	occupant.speed = 6.0
	var entrant := TrafficAgent.new()
	entrant.id = 9002
	entrant.b_node = node
	entrant.edge_id = arm_cross
	entrant.pos = at + Vector2(6.0, 0.0)
	entrant.speed = 0.0
	check(not lights.blocks(entrant), "a car on a green arm goes while the box is empty")
	lights.blocks(occupant)
	check(lights.is_committed(9001), "a car that close commits through the box instead of stopping in it")
	check(lights.blocks(entrant), "and a car that would cross its path waits at the line")
	check(not lights.blocks(occupant), "while the car in the box is never held by the rule")
	occupant.speed = 0.0
	for k in JunctionController.BOX_PATIENCE_STEPS:
		lights.blocks(occupant)
	check(not lights.blocks(entrant), "the hold expires once the occupant has stood still, so it cannot deadlock")
