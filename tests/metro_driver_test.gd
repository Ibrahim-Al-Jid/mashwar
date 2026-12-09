extends SceneTree
## A train exists in the running game: CityLife builds the service, steps it with the clock, and
## the sets move. Until this test passed, nothing outside the train tests ever stepped a train.

var _failures := 0


func _initialize() -> void:
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	check(life.setup(city, target, "ain_shams"), "the city sets up")
	check(life.metro != null, "the metro service is built by the city itself")
	if life.metro == null:
		finish()
		return
	life.clock.set_minutes(480.0)
	var first_frame := -1
	var first_active := 0
	var furthest := {}
	var steps := 3000
	for step in steps:
		life.tick(0.2)
		var active := 0
		for train in life.metro.trains:
			var state: int = int(train["state"])
			if state == TrainService.State.RUNNING or state == TrainService.State.DWELLING or state == TrainService.State.TURNING:
				active += 1
				var id := int(train["id"])
				var route: Dictionary = life.metro.routes[int(train["route"])]
				var d := float(train["d"])
				if not furthest.has(id):
					furthest[id] = {"start": d, "moved": 0.0, "line": String(route["line"])}
				var seen: Dictionary = furthest[id]
				seen["moved"] = maxf(float(seen["moved"]), absf(d - float(seen["start"])))
		if active > 0 and first_frame < 0:
			first_frame = step
			first_active = active
	check(first_frame >= 0, "a train exists in the game, first at frame %d of %d" % [first_frame, steps])
	check(first_active > 0, "and there are sets on the rails (%d at that frame)" % first_active)
	# The scene carries the whole fleet, spares included, not only the sets that happen to be
	# moving at one frame: the published service count per line plus the spares the fleet data
	# states for it. A set that cannot stand in its yard would be a set missing from the city.
	var fleet: Dictionary = life.metro.fleet.get("lines", {})
	var expected_total := 0
	var by_line := {}
	for line_id in fleet:
		var row: Dictionary = fleet[line_id]
		var service := int(life.metro.sets_for_line(String(line_id)))
		var wanted := service + int(row.get("spares", 0))
		expected_total += wanted
		var have := 0
		for train in life.metro.trains:
			var route: Dictionary = life.metro.routes[int(train["route"])]
			if String(route["line"]) == String(line_id):
				have += 1
		by_line[String(line_id)] = [have, wanted]
		check(have == wanted, "%s carries its %d sets, the published %d in service and %d spares (%d in the scene)" % [
			String(line_id), wanted, service, int(row.get("spares", 0)), have])
	check(life.metro.trains.size() == expected_total, "the scene carries the whole fleet (%d of %d)" % [
		life.metro.trains.size(), expected_total])
	var moved := 0
	var best := 0.0
	var best_line := ""
	for id in furthest:
		var seen: Dictionary = furthest[id]
		if float(seen["moved"]) > 100.0:
			moved += 1
		if float(seen["moved"]) > best:
			best = float(seen["moved"])
			best_line = String(seen["line"])
	check(moved > 0, "and they run: %d sets moved more than 100 m, furthest %.0f m on %s" % [moved, best, best_line])
	life.clock.set_minutes(120.0)
	var shut := 0
	for step in 300:
		life.tick(0.2)
	for train in life.metro.trains:
		if int(train["state"]) == TrainService.State.RUNNING:
			shut += 1
	check(shut == 0, "and no set runs when the metro is shut (%d running at 2 AM)" % shut)
	finish()


func check(ok: bool, what: String) -> void:
	if ok:
		print("ok    %s" % what)
	else:
		print("FAIL  %s" % what)
		_failures += 1


func finish() -> void:
	if _failures == 0:
		print("== metro driver test: all green")
	else:
		print("== metro driver test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
