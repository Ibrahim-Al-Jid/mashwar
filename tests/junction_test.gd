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
	_check_traffic(street, lights)
	print("== junction test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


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
	var started := Time.get_ticks_msec()
	for i in steps:
		street.step(street.step_seconds)
		for car in street.cars:
			var seen: Variant = previous.get(car.id)
			if seen != null and int(car.a_node) == int(seen[1]) and lights.is_controlled(int(car.a_node)):
				crossings += 1
				if not lights.green_edge(int(car.a_node), int(seen[0])) and not lights.is_committed(car.id):
					red_crossings += 1
			previous[car.id] = [car.edge_id, car.b_node]
	var elapsed := Time.get_ticks_msec() - started
	print("      %d steps of %.2f s in %d ms, %d crossings" % [steps, street.step_seconds, elapsed, crossings])
	check(crossings > 50, "cars crossed controlled junctions %d times" % crossings)
	check(red_crossings == 0, "not one of them crossed on a light that was not its own (%d)" % red_crossings)
	check(lights.violations == 0, "the controller counted the same (%d)" % lights.violations)
	check(lights.held > 0, "cars did wait at a red (%d car steps held)" % lights.held)
	var closest := INF
	for i in street.cars.size():
		for j in range(i + 1, street.cars.size()):
			closest = minf(closest, street.cars[i].pos.distance_to(street.cars[j].pos))
	check(closest > 2.0, "and no two cars are inside each other (closest %.1f m)" % closest)
	var slowest := INF
	var worst_stop := 0.0
	for car in street.cars:
		slowest = minf(slowest, car.travelled)
		worst_stop = maxf(worst_stop, car.worst_stop_s)
	check(slowest > 100.0, "every car still got somewhere (worst %.0f m in ten minutes)" % slowest)
	check(worst_stop < 45.0, "and no car sat at a light for more than 45 s (worst %.1f s)" % worst_stop)
