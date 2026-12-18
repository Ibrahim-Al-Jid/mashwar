extends SceneTree
## The doorway is a threshold, not a painted panel: a passenger walks off the platform, through an
## open door and onto the car floor, and the doors shut behind him with him inside.

const Trains = preload("res://scripts/metro/metro_trains.gd")
var _failures := 0
var _checks := 0
var _trains: Node3D
var _body: CharacterBody3D
var _toward := Vector2.ZERO
var _lip := Vector2.ZERO
var _deck := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == "Sadat":
			report = r
	_check(not report.is_empty(), "the district has the station the test walks through")
	var tracks: Array = report.get("platform_tracks", [])
	_check(tracks.size() > 0, "the platform publishes the rails beside it")
	if tracks.is_empty():
		_end()
		return
	var track: Dictionary = tracks[0]
	_lip = track["lip"]
	_toward = track["toward_track"]
	_deck = float(track["y"])
	_check(absf(_toward.length() - 1.0) < 0.01, "the way onto the train is a unit direction")
	var platform: Vector3 = (report["platforms"] as Array)[0]
	var centre2 := Vector2(platform.x, platform.z)
	var rail: PackedVector2Array = track["points"]
	var rail_axis := (rail[1] - rail[0]).normalized()
	var to_rail := absf((centre2 - rail[0]).cross(rail_axis))
	# A carriage is 2.87 m wide: its near side has to clear the platform edge, and its floor has to
	# be close enough that a passenger steps across rather than jumps.
	_check(to_rail - 1.435 > 1.6 and to_rail - 1.435 < 2.0,
		"the carriage's near side stands %.2f m from the platform's centre line" % (to_rail - 1.435))
	var tt := Timetable.new()
	tt.load_file("res://data/time/metro_service.json")
	var service := TrainService.new()
	service.setup(tt)
	var route_index := -1
	var station_m := 0.0
	for i in service.routes.size():
		for stop_value in ((service.routes[i] as Dictionary)["stations"] as Array):
			var stop: Dictionary = stop_value
			if route_index < 0 and String(stop["name"]) == "Sadat":
				route_index = i
				station_m = float(stop["m"])
	_check(route_index >= 0, "a route calls at the station")
	var marker := Node3D.new()
	marker.position = Vector3(_lip.x, 0.0, _lip.y)
	root.add_child(marker)
	_trains = Trains.new()
	root.add_child(_trains)
	_trains.setup(view.metro, service, view.station_reports, marker)
	var dwell := float((service.routes[route_index] as Dictionary)["dwell_s"])
	service.trains = [{"id": "test", "route": route_index, "state": TrainService.State.DWELLING,
		"dir": 1, "d": station_m, "timer": dwell * 0.5}]
	_trains._process(0.0)
	var boarding := _trains.get_node_or_null("Boarding")
	_check(boarding != null, "a set standing with its doors open has a doorway to walk through")
	_check(boarding != null and boarding.get_child_count() == 4, "the doorway has a floor, two jambs and a back")
	_body = CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	shape.shape = capsule
	_body.add_child(shape)
	_body.collision_layer = 1
	_body.collision_mask = 1
	_body.position = Vector3(_lip.x - _toward.x * 2.5, _deck + 1.0, _lip.y - _toward.y * 2.5)
	root.add_child(_body)
	for i in 150:
		_body.velocity = Vector3(_toward.x, -1.0, _toward.y) * 2.2
		_body.move_and_slide()
		await physics_frame
	var past := Vector2(_body.global_position.x, _body.global_position.z).distance_to(_lip)
	_check(past > 1.6, "he walks off the platform and onto the car floor (%.2f m past the lip)" % past)
	_check(absf(_body.global_position.y - 0.85 - _deck) < 0.25, "and stands on the car floor, not in it")
	service.trains[0]["state"] = TrainService.State.RUNNING
	service.trains[0]["d"] = float(service.trains[0]["d"]) + 1.0
	_trains._process(0.0)
	_check(_trains.aboard != null, "the doors shut on a passenger who is inside, and he is aboard")
	_end()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL: %s" % message)


func _end() -> void:
	print("train boarding test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
