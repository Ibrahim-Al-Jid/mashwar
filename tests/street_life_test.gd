extends SceneTree
## Cars and people: thirty cars and sixty people running ten minutes of game time, following the
## half-hour curve, without deadlock or pile-up.
##   godot --headless --path . --script res://tests/street_life_test.gd

const TEN_MINUTES_S := 600.0

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== street life test")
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

	# The morning rush asks for thirty cars and sixty people.
	life.clock.set_minutes(480.0)
	street.tick(0.0, life.clock.minutes)
	check(street.car_count() == 30, "the morning rush puts 30 cars in the street (%d)" % street.car_count())
	check(street.people_count() == 60, "the morning rush puts 60 people on the pavement (%d)" % street.people_count())

	var started := Time.get_ticks_msec()
	var steps := int(TEN_MINUTES_S / street.step_seconds)
	for i in steps:
		street.step(street.step_seconds)
	var elapsed := Time.get_ticks_msec() - started
	print("      %d steps of %.2f s in %d ms" % [steps, street.step_seconds, elapsed])

	# No pile-up: nothing overlaps anything else.
	var closest := INF
	for i in street.cars.size():
		for j in range(i + 1, street.cars.size()):
			closest = minf(closest, street.cars[i].pos.distance_to(street.cars[j].pos))
	check(closest > 2.0, "no two cars are inside each other after ten minutes (closest %.1f m)" % closest)

	# No deadlock: every car got somewhere, and none sat still for long.
	var slowest := INF
	var worst_stop := 0.0
	for car in street.cars:
		slowest = minf(slowest, car.travelled)
		worst_stop = maxf(worst_stop, car.worst_stop_s)
	check(slowest > 120.0, "every car covered at least 120 m in ten minutes (worst %.0f m)" % slowest)
	check(worst_stop < 40.0, "no car was stopped for more than 40 s (worst %.1f s)" % worst_stop)
	check(street.stalls <= 5, "at most a handful of cars could not find a route out (%d)" % street.stalls)

	# People walk on the pavement and only leave it to cross.
	var off_pavement := 0
	var slowest_walker := INF
	for person in street.people:
		slowest_walker = minf(slowest_walker, person.travelled)
		if person.crossing():
			continue
		if person.distance_from_centreline() < 2.9:
			off_pavement += 1
	check(off_pavement == 0, "no pedestrian walks in the carriageway away from a junction (%d did)" % off_pavement)
	check(slowest_walker > 40.0, "every pedestrian covered at least 40 m in ten minutes (worst %.0f m)" % slowest_walker)

	# The quiet hours: a tenth of the traffic, and the director follows it down.
	life.clock.set_minutes(180.0)
	street.tick(0.0, life.clock.minutes)
	check(street.car_count() == 3, "03:00 leaves 3 cars in the street (%d)" % street.car_count())
	check(street.people_count() == 4, "03:00 leaves 4 people on the pavement (%d)" % street.people_count())

	# And back up again for the evening rush.
	life.clock.set_minutes(1080.0)
	street.tick(0.0, life.clock.minutes)
	check(street.car_count() == 30, "18:00 fills the street again (%d)" % street.car_count())

	# The ring: an agent far from the player is recycled rather than kept alive.
	target.position = Vector3(spawn.x + 900.0, 0.0, spawn.y + 900.0)
	street.tick(0.0, life.clock.minutes)
	check(street.despawns > 0, "agents outside the ring are despawned (%d)" % street.despawns)

	check(street.draw_calls() == 2, "the whole traffic and crowd are two draw calls (%d)" % street.draw_calls())
	check(street.triangles() <= 2000, "and inside their triangle budget (%d)" % street.triangles())

	print("== street life test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
