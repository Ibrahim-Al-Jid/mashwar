extends SceneTree
## Walks a body off the platform through an open door and onto the car floor, then shuts the doors
## and asks whether he is aboard.
##
##   xvfb-run -a godot --headless --path . --script res://scripts/dev/boarding_probe.gd -- [station]

var _trains: Node3D
var _body: CharacterBody3D
var _toward := Vector2.ZERO
var _report := {}
var _started := false


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var wanted := String(args[0]) if args.size() > 0 else "Sadat"
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == wanted:
			_report = r
	if _report.is_empty():
		print("[board] no station %s" % wanted)
		quit(1)
		return
	var tracks: Array = _report.get("platform_tracks", [])
	if tracks.is_empty():
		print("[board] %s publishes no platform rails" % wanted)
		quit(1)
		return
	var track: Dictionary = tracks[0]
	_toward = track["toward_track"]
	var lip: Vector2 = track["lip"]
	var tt := Timetable.new()
	tt.load_file("res://data/time/metro_service.json")
	var service := TrainService.new()
	service.setup(tt)
	var route_index := -1
	var station_m := 0.0
	for i in service.routes.size():
		for stop_value in ((service.routes[i] as Dictionary)["stations"] as Array):
			var stop: Dictionary = stop_value
			if route_index < 0 and String(stop["name"]) == wanted:
				route_index = i
				station_m = float(stop["m"])
	var marker := Node3D.new()
	marker.position = Vector3(lip.x, 0.0, lip.y)
	root.add_child(marker)
	_trains = preload("res://scripts/metro/metro_trains.gd").new()
	root.add_child(_trains)
	_trains.setup(view.metro, service, view.station_reports, marker)
	var dwell := float((service.routes[route_index] as Dictionary)["dwell_s"])
	service.trains = [{"id": "probe", "route": route_index, "state": TrainService.State.DWELLING,
		"dir": 1, "d": station_m, "timer": dwell * 0.5}]
	_trains._process(0.0)
	var boarding := _trains.get_node_or_null("Boarding")
	print("[board] platform deck y %.2f, lip %s, toward %s" % [float(track["y"]), str(lip.round()), str(_toward)])
	var plat: Vector3 = (_report["platforms"] as Array)[0]
	var tp: PackedVector2Array = track["points"]
	print("[board] platform centre %s, track %s -> %s" % [str(plat.round()), str(tp[0].round()), str(tp[1].round())])
	print("[board] doorway %s with %d shapes" % ["present" if boarding != null else "missing",
		boarding.get_child_count() if boarding != null else 0])
	_body = CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.7
	shape.shape = capsule
	_body.add_child(shape)
	_body.collision_layer = 1
	_body.collision_mask = 1
	_body.position = Vector3(lip.x - _toward.x * 2.5, float(track["y"]) + 1.0, lip.y - _toward.y * 2.5)
	root.add_child(_body)
	_started = true
	await physics_frame


var _frames := 0


func _physics_process(delta: float) -> bool:
	if not _started:
		return false
	_frames += 1
	_body.velocity = Vector3(_toward.x, -1.0, _toward.y) * 2.2
	_body.move_and_slide()
	var lip: Vector2 = (_report["platform_tracks"][0] as Dictionary)["lip"]
	var along := Vector2(_body.global_position.x, _body.global_position.z).distance_to(lip)
	if _frames % 30 == 0:
		var names: Array[String] = []
		for i in _body.get_slide_collision_count():
			var hit := _body.get_slide_collision(i)
			names.append(String((hit.get_collider() as Node).name) if hit.get_collider() is Node else "?")
		print("[board] frame %d: %s feet %.2f, %.2f m past the lip, against %s" % [_frames,
			str(_body.global_position.round()), _body.global_position.y - 0.85, along, str(names)])
	if _frames >= 150:
		# The doors shut: whoever is standing in the doorway goes with the set.
		var service: TrainService = _trains.service
		service.trains[0]["state"] = TrainService.State.RUNNING
		service.trains[0]["d"] = float(service.trains[0]["d"]) + 1.0
		_trains._process(0.0)
		print("[board] doors shut: doorway %s, aboard %s" % [
			"gone" if _trains.get_node_or_null("Boarding") == null else "still there",
			"yes" if _trains.aboard != null else "no"])
		quit(0)
	return false
