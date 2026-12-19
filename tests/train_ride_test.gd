extends SceneTree
## The ride: a passenger who is aboard when the doors shut is carried by the carriage he stepped
## into, and the ride ends when the doors open at the next station.

const Trains = preload("res://scripts/metro/metro_trains.gd")
var _failures := 0
var _checks := 0
var _trains: Node3D
var _body: CharacterBody3D
var _service: TrainService
var _marker: Node3D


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
	var track: Dictionary = (report.get("platform_tracks", []) as Array)[0]
	var lip: Vector2 = track["lip"]
	var toward: Vector2 = track["toward_track"]
	var deck := float(track["y"])
	var tt := Timetable.new()
	tt.load_file("res://data/time/metro_service.json")
	_service = TrainService.new()
	_service.setup(tt)
	var route_index := -1
	var station_m := 0.0
	var next_m := 0.0
	var next_name := ""
	for i in _service.routes.size():
		var stops: Array = (_service.routes[i] as Dictionary)["stations"]
		for j in stops.size():
			var stop: Dictionary = stops[j]
			if route_index < 0 and String(stop["name"]) == "Sadat":
				route_index = i
				station_m = float(stop["m"])
				# The next station the district actually builds: a set can only open a doorway into
				# a platform that exists in the world.
				for k in range(j + 1, stops.size()):
					var ahead: Dictionary = stops[k]
					for r in view.station_reports:
						if String((r as Dictionary).get("name", "")) == String(ahead["name"]):
							next_m = float(ahead["m"])
							next_name = String(ahead["name"])
							break
					if next_m > 0.0:
						break
	_check(route_index >= 0 and next_m > station_m, "the line runs on from the station to another one")
	_marker = Node3D.new()
	_marker.position = Vector3(lip.x, 0.0, lip.y)
	root.add_child(_marker)
	_trains = Trains.new()
	root.add_child(_trains)
	_trains.setup(view.metro, _service, view.station_reports, _marker)
	var dwell := float((_service.routes[route_index] as Dictionary)["dwell_s"])
	_service.trains = [{"id": "ride", "route": route_index, "state": TrainService.State.DWELLING,
		"dir": 1, "d": station_m, "timer": dwell * 0.5}]
	_trains._process(0.0)
	_body = CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	shape.shape = capsule
	_body.add_child(shape)
	_body.collision_layer = 1
	_body.collision_mask = 1
	_body.position = Vector3(lip.x - toward.x * 2.5, deck + 1.0, lip.y - toward.y * 2.5)
	root.add_child(_body)
	for i in 150:
		_body.velocity = Vector3(toward.x, -1.0, toward.y) * 2.2
		_body.move_and_slide()
		await physics_frame
	# The doors shut with him inside.
	_service.trains[0]["state"] = TrainService.State.RUNNING
	_service.trains[0]["d"] = station_m + 1.0
	_trains._process(0.0)
	_check(_trains.aboard != null, "he is aboard when the doors shut")
	_check(_trains.riding, "and the carriage has him")
	var from := _body.global_position
	for i in 40:
		_service.trains[0]["d"] = float(_service.trains[0]["d"]) + 5.0
		_trains._process(0.0)
		_marker.position = Vector3(_body.global_position.x, 0.0, _body.global_position.z)
		await physics_frame
	var travelled := from.distance_to(_body.global_position)
	_check(travelled > 100.0, "he is carried along the line with the set (%.0f m)" % travelled)
	var feet := _body.global_position.y - 0.85
	var dropped := absf(feet - (_trains.ride_frame.origin.y + 0.85))
	_check(dropped < 0.6, "and stays on the carriage floor, %.2f m off it" % dropped)
	# The next station: the doors open and the ride ends.
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == next_name:
			var arrival: Vector3 = ((r as Dictionary)["platforms"] as Array)[0]
			_marker.position = Vector3(arrival.x, 0.0, arrival.z)
	_service.trains[0]["state"] = TrainService.State.DWELLING
	_service.trains[0]["d"] = next_m
	_service.trains[0]["timer"] = dwell * 0.5
	_trains._process(0.0)
	_check(not _trains.riding, "the ride ends when the set stands at %s with its doors open" % next_name)
	var doorway := _trains.get_node_or_null("Boarding")
	_check(doorway != null, "and there is a doorway to step out through at that station")
	_end()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL: %s" % message)


func _end() -> void:
	print("train ride test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
