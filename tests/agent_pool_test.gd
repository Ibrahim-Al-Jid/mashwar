extends SceneTree
## What may exist at once: the cap comes out of the frame budget rather than out of the air, the
## ring takes agents back by distance from the player, and the store hands them out again instead
## of building new ones. Then a full shift at the top speed of the tuk-tuk.
##   godot --headless --path . --script res://tests/agent_pool_test.gd

const TOP_SPEED_MPS := 55.0 / 3.6    # the tuk-tuk's top speed, from data/vehicle_specs.json
const RING_DRAW_CALLS := 22          # what tests/budget_test.gd measured for the worst ring
const RING_TRIANGLES := 42888
const METRO_TRIANGLES := 11520       # the heaviest district's metro layer
const SHIFT_FROM := 300.0            # 05:00
const SHIFT_TO := 1440.0             # 24:00
const STEP_SECONDS := 0.2
const SECONDS_PER_HALF_HOUR := 10.0

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== agent pool test")
	var pool := AgentPool.new()
	check(pool.setup(RING_DRAW_CALLS, RING_TRIANGLES, METRO_TRIANGLES),
		"the pool takes the ring's measured cost")
	check(pool.instances_cap == (AgentPool.FRAME_TRIANGLES - RING_TRIANGLES) / pool.heaviest_instance(),
		"the instance cap is what the frame budget leaves after the ring (%d)" % pool.instances_cap)
	check(pool.instances_cap * pool.heaviest_instance() + RING_TRIANGLES <= AgentPool.FRAME_TRIANGLES,
		"and the cap fits inside the frame triangle budget (%d of %d)"
		% [pool.instances_cap * pool.heaviest_instance() + RING_TRIANGLES, AgentPool.FRAME_TRIANGLES])
	check((pool.instances_cap + 1) * pool.heaviest_instance() + RING_TRIANGLES > AgentPool.FRAME_TRIANGLES,
		"and one more would not")
	check(pool.person_triangles == 3 * AgentPool.BOX_TRIANGLES,
		"a person is three boxes, not one (%d triangles)" % pool.person_triangles)
	check(pool.car_triangles >= pool.person_triangles,
		"and a car is at least as heavy as a person (%d triangles)" % pool.car_triangles)
	var measured := AgentPool.new()
	measured.setup(RING_DRAW_CALLS, RING_TRIANGLES, METRO_TRIANGLES)
	measured.set_instance_cost(2 * AgentPool.BOX_TRIANGLES, 3 * AgentPool.BOX_TRIANGLES)
	check(measured.instances_cap == (AgentPool.FRAME_TRIANGLES - RING_TRIANGLES) / measured.heaviest_instance(),
		"the cap follows the bodies the street measured (%d at %d triangles)" % [measured.instances_cap, measured.heaviest_instance()])
	check(pool.draw_room >= 0, "the agent layers fit in the frame draw calls (%d left)" % pool.draw_room)
	check(pool.trains_cap == (AgentPool.METRO_TRIANGLES - METRO_TRIANGLES) / pool.heaviest_instance(),
		"the train cap is what the metro layer's own budget leaves (%d)" % pool.trains_cap)
	check(is_equal_approx(pool.car_radius, 280.0) and is_equal_approx(pool.person_radius, 260.0),
		"the ring radii come from the city's own file (%.0f m cars, %.0f m people)" % [pool.car_radius, pool.person_radius])

	# The ring takes back what has left it, and only that.
	var street := StreetLife.new()
	var near_car := TrafficAgent.new()
	near_car.pos = Vector2(279.0, 0.0)
	var far_car := TrafficAgent.new()
	far_car.pos = Vector2(281.0, 0.0)
	var near_person := PedestrianAgent.new()
	near_person.pos = Vector2(0.0, 259.0)
	var far_person := PedestrianAgent.new()
	far_person.pos = Vector2(0.0, 261.0)
	street.cars.append(near_car)
	street.cars.append(far_car)
	street.people.append(near_person)
	street.people.append(far_person)
	pool.enforce(street, Vector2.ZERO)
	check(street.cars.size() == 1 and street.cars[0] == near_car, "a car at 281 m is taken back, one at 279 m stays")
	check(street.people.size() == 1 and street.people[0] == near_person, "a person at 261 m is taken back, one at 259 m stays")
	check(pool.released == 2, "and both went into the store rather than the bin (%d)" % pool.released)
	street.free()

	# The cap binds when the budget is tight, and it takes the farthest first.
	var tight := AgentPool.new()
	check(tight.setup(0, AgentPool.FRAME_TRIANGLES - 10 * (AgentPool.HEAVIEST_CAR_BOXES * AgentPool.BOX_TRIANGLES), 0),
		"a ring that leaves room for ten agents")
	check(tight.instances_cap == 10, "the cap is ten (%d)" % tight.instances_cap)
	var crowded := StreetLife.new()
	for i in 60:
		var car := TrafficAgent.new()
		car.pos = Vector2(float(i + 1), 0.0)
		crowded.cars.append(car)
	for i in 30:
		var person := PedestrianAgent.new()
		person.pos = Vector2(0.0, float(i + 1))
		crowded.people.append(person)
	tight.enforce(crowded, Vector2.ZERO)
	check(tight.live(crowded) == 10, "ninety agents are cut to the ten the budget allows (%d left)" % tight.live(crowded))
	check(tight.dropped_for_budget == 80, "and eighty were dropped for the budget (%d)" % tight.dropped_for_budget)
	var farthest_left := 0.0
	for car in crowded.cars:
		farthest_left = maxf(farthest_left, car.pos.length())
	for person in crowded.people:
		farthest_left = maxf(farthest_left, person.pos.length())
	check(farthest_left <= 10.0, "the ones that survived are the ten nearest the player (farthest %.0f m)" % farthest_left)
	check(tight.inside_budget(crowded), "and the frame they leave is inside the budget")
	crowded.free()

	# The store hands the same objects out again.
	var store := AgentPool.new()
	store.setup(RING_DRAW_CALLS, RING_TRIANGLES, METRO_TRIANGLES)
	var taken: Array[TrafficAgent] = []
	for i in 30:
		taken.append(store.take_car())
	check(store.allocated == 30 and store.reused == 0, "thirty cars built from nothing (%d built)" % store.allocated)
	for car in taken:
		store.recycle_car(car)
	taken.clear()
	for i in 30:
		taken.append(store.take_car())
	check(store.allocated == 30 and store.reused == 30, "thirty handed out again without building any (%d built, %d reused)" % [store.allocated, store.reused])
	check(store.free_count() == 0, "and the store is empty again (%d)" % store.free_count())

	# A full shift at the top speed of the tuk-tuk, on a pool of its own so its counters are
	# the shift's counters and nothing else.
	_shift()

	print("== agent pool test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


## 05:00 to 24:00, half an hour at a time, with the player driving the ring through the district
## at the tuk-tuk's top speed the whole way. The pool trims the street every fifth of a second,
## and a store is driven at the street's live count so that the count of objects built is what
## the street would build with the pool wired in.
func _shift() -> void:
	var pool := AgentPool.new()
	pool.setup(RING_DRAW_CALLS, RING_TRIANGLES, METRO_TRIANGLES)
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var graph: CityGraph = city["graph"]
	var spawn: Vector2 = city["spawn"]
	var density := DensityCurve.new()
	if not density.load_file():
		check(false, "the density curve loads")
		return
	var life_data := _read_json("res://data/time/city_life.json")
	var clock := GameClock.new()
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var street := StreetLife.new()
	root.add_child(street)
	street.setup(city, density, life_data, clock, target, 555000111)
	clock.set_minutes(SHIFT_FROM)

	var junctions := graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	var from_node: int = junctions[0]
	var to_node: int = _next_node(graph, from_node, -1)
	var at := spawn
	var live_cars: Array = []
	var live_people: Array = []
	var worst := {}
	var peak_cars := 0
	var peak_people := 0
	var over := 0
	var beyond_ring := 0
	var samples := 0
	var minutes := SHIFT_FROM
	while minutes < SHIFT_TO:
		for i in int(SECONDS_PER_HALF_HOUR / STEP_SECONDS):
			at = _advance(at, graph.node_pos(to_node), TOP_SPEED_MPS * STEP_SECONDS)
			target.position = Vector3(at.x, 0.0, at.y)
			if at.distance_to(graph.node_pos(to_node)) < 0.5:
				var next_node: int = _next_node(graph, to_node, from_node)
				from_node = to_node
				to_node = next_node
			street.tick(STEP_SECONDS, minutes)
			pool.enforce(street, at)
			for car in street.cars:
				if car.pos.distance_to(at) > pool.car_radius:
					beyond_ring += 1
			for person in street.people:
				if person.pos.distance_to(at) > pool.person_radius:
					beyond_ring += 1
			# The store, driven at the street's live count: this is what the street would build
			# with the pool wired into its spawn and its despawn.
			while live_cars.size() < street.cars.size():
				live_cars.append(pool.take_car())
			while live_cars.size() > street.cars.size():
				pool.recycle_car(live_cars.pop_back())
			while live_people.size() < street.people.size():
				live_people.append(pool.take_person())
			while live_people.size() > street.people.size():
				pool.recycle_person(live_people.pop_back())
			peak_cars = maxi(peak_cars, street.cars.size())
			peak_people = maxi(peak_people, street.people.size())
			var account := pool.account(street)
			samples += 1
			if int(account["instances"]) > int(worst.get("instances", -1)):
				worst = account
			if not bool(account["inside"]):
				over += 1
		minutes += 30.0
	var spawns := street.spawns
	var despawns := street.despawns
	var peak := pool.peak
	print("      %d samples, %d spawns, %d despawns, peak %d live (%d cars, %d people)"
		% [samples, spawns, despawns, peak, peak_cars, peak_people])
	print("      worst frame: %d instances, %d triangles, %d draw calls of %d, %d triangles of %d"
		% [int(worst.get("instances", 0)), int(worst.get("triangles", 0)),
			int(worst.get("frame_draw_calls", 0)), AgentPool.FRAME_DRAW_CALLS,
			int(worst.get("frame_triangles", 0)), AgentPool.FRAME_TRIANGLES])
	print("      objects built with the pool: %d, reused: %d, taken back: %d, free now: %d"
		% [pool.allocated, pool.reused, pool.released, pool.free_count()])
	check(beyond_ring == 0, "no agent was left outside the ring at the end of a fifth of a second (%d)" % beyond_ring)
	check(over == 0, "no sample of the shift went over the frame budget (%d over)" % over)
	check(peak <= pool.instances_cap, "the most that ever existed was inside the cap (%d of %d)" % [peak, pool.instances_cap])
	check(spawns > 0, "the street did put agents out during the shift (%d)" % spawns)
	check(peak == 90, "the busiest half hour put the curve's peak in the ring, 30 cars and 60 people (%d)" % peak)
	check(pool.allocated <= peak_cars + peak_people,
		"the store never built more objects than ever existed at once, per kind (%d built, %d + %d)"
		% [pool.allocated, peak_cars, peak_people])
	check(pool.reused > 0, "and handed objects back out instead of building them (%d reused)" % pool.reused)
	print("      built %d objects where the street builds one per spawn: %d spawns, %.0f%% of the churn"
		% [pool.allocated, spawns, 100.0 * float(pool.allocated) / maxf(1.0, float(spawns))])
	street.queue_free()
	target.queue_free()


func _advance(from: Vector2, to: Vector2, step: float) -> Vector2:
	var delta := to - from
	if delta.length() <= step:
		return to
	return from + delta.normalized() * step


func _next_node(graph: CityGraph, node: int, came_from: int) -> int:
	var options := graph.neighbours(node)
	for candidate in options:
		if candidate != came_from:
			return candidate
	if options.size() > 0:
		return options[0]
	return node


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return data if typeof(data) == TYPE_DICTIONARY else {}
