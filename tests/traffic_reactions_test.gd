extends SceneTree
## How the street answers the way the player drives: a near miss, a honk and a hit, each with a
## different mark on the player, and nothing at all when he is nowhere near anyone.
##   godot --headless --path . --script res://tests/traffic_reactions_test.gd

var _failures := 0
var _ready_to_run := false
var _done := false


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	_ready_to_run = true


func _process(_delta: float) -> bool:
	if not _ready_to_run or _done:
		return false
	_done = true
	_run()
	return true


func _run() -> void:
	print("== traffic reactions test")
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	life.setup(city, target, "ain_shams")
	var street := life.street
	life.clock.set_minutes(480.0)
	street.tick(0.0, life.clock.minutes)
	var vehicle := Vehicle.new()
	vehicle.setup(VehicleSpec.load_one("tuk_tuk"))
	root.add_child(vehicle)
	var reputation := Reputation.new()
	var reactions := TrafficReactions.new()
	check(reactions.setup(street, vehicle, reputation, "ain_shams"), "the reactions take the street, the player and the reputation")

	check(street.cars.size() > 0, "there are cars in the street to react (%d)" % street.cars.size())
	var car: TrafficAgent = street.cars[0]
	var health_before: float = vehicle.body_health

	vehicle.global_position = Vector3(car.pos.x + 60.0, 0.05, car.pos.y)
	vehicle.speed = 12.0
	var quiet := reactions.events.size()
	reactions.step(0.2)
	check(reactions.events.size() == quiet, "a player sixty metres from the traffic causes nothing")

	vehicle.global_position = Vector3(car.pos.x + 3.0, 0.05, car.pos.y)
	vehicle.speed = 9.0
	reactions.step(0.2)
	var near_event := _last_for(reactions, car.id)
	check(String(near_event.get("kind", "")) == "near_miss", "a pass at three metres is a near miss (%s)" % near_event.get("kind", ""))
	check(reactions.hits == 0 and reactions.near_misses == 1, "and it is not counted as a hit (%d hits, %d near misses)" % [reactions.hits, reactions.near_misses])
	check(reactions.honks >= 1, "the car sounds its horn (%d)" % reactions.honks)
	check(reactions.damage == 0.0 and is_equal_approx(vehicle.body_health, health_before), "and the bodywork is untouched")

	var rep_before := reactions.reputation_delta
	vehicle.global_position = Vector3(car.pos.x + 1.2, 0.05, car.pos.y)
	vehicle.speed = 8.0
	reactions.step(0.2)
	var hit_event := _last_for(reactions, car.id)
	check(String(hit_event.get("kind", "")) == "hit", "contact is a hit (%s)" % hit_event.get("kind", ""))
	check(reactions.hits == 1, "and it is counted as one (%d)" % reactions.hits)
	check(reactions.damage > 0.0 and vehicle.body_health < health_before, "it costs bodywork (%.3f lost, health %.3f)" % [reactions.damage, vehicle.body_health])
	check(reactions.reputation_delta < rep_before, "and reputation, more than a near miss did (%d against %d)" % [reactions.reputation_delta, rep_before])
	check(reactions.near_misses == 1, "the near miss is still its own count (%d)" % reactions.near_misses)

	var events_before := reactions.events.size()
	reactions.step(0.2)
	check(reactions.events.size() == events_before, "standing in the same place does not register again")

	# A pedestrian he only just misses is its own count, and its own mark. Pick one standing
	# clear of the crowd and of the traffic, so the pass touches exactly one of them.
	check(street.people.size() > 0, "there are people on the street (%d)" % street.people.size())
	var person: PedestrianAgent = null
	var spot := Vector2.ZERO
	for candidate in street.people:
		var near_spot: Vector2 = candidate.pos + Vector2(1.4, 0.0)
		var clean := true
		for other in street.people:
			if other.id != candidate.id and other.pos.distance_to(near_spot) <= 4.6:
				clean = false
				break
		if clean:
			for other_car in street.cars:
				if other_car.pos.distance_to(near_spot) <= 6.0:
					clean = false
					break
		if clean:
			person = candidate
			spot = near_spot
			break
	check(person != null, "a pedestrian standing clear of the crowd and the traffic is found")
	if person != null:
		var person_rep := reactions.reputation_delta
		vehicle.global_position = Vector3(spot.x, 0.05, spot.y)
		vehicle.speed = 6.0
		reactions.step(0.2)
		check(reactions.person_near_misses == 1, "a pedestrian missed at a metre and a half is counted on its own (%d)" % reactions.person_near_misses)
		check(reactions.hits == 1 and reactions.near_misses == 1, "and it is neither a hit nor a car near miss (%d hits, %d car near misses)" % [reactions.hits, reactions.near_misses])
		check(reactions.reputation_delta == person_rep + TrafficReactions.PERSON_NEAR_REP, "it costs its own reputation (%d -> %d)" % [person_rep, reactions.reputation_delta])

	var blocked: TrafficAgent = street.cars[1]
	blocked.speed = 0.0
	var behind := blocked.pos - blocked.heading.normalized() * 6.0
	vehicle.global_position = Vector3(behind.x, 0.05, behind.y)
	vehicle.speed = 0.0
	var honks_before := reactions.honks
	for i in 12:
		reactions.step(0.2)
	check(reactions.honks > honks_before, "a car the player has held up sounds its horn (%d)" % (reactions.honks - honks_before))
	var snapshot := reactions.snapshot()
	check(int(snapshot["hits"]) == 1 and int(snapshot["near_misses"]) == 1 and int(snapshot["person_near_misses"]) == 1, "the counters a screen would read agree (%s)" % str(snapshot))
	print("== traffic reactions test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


func _last_for(reactions: TrafficReactions, other: int) -> Dictionary:
	for i in range(reactions.events.size() - 1, -1, -1):
		if int(reactions.events[i]["other"]) == other:
			return reactions.events[i]
	return {}
