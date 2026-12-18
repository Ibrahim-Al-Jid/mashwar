extends SceneTree
const Visual = preload("res://scripts/metro/metro_train_visual.gd")
const Stock = preload("res://scripts/metro/metro_stock.gd")
const Trains = preload("res://scripts/metro/metro_trains.gd")
var _failures := 0
var _checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for stock in Stock.PROFILES:
		var profile: Dictionary = Stock.PROFILES[stock]
		for cab in [true, false]:
			var path := "res://assets/models/trains/series_%s_%s.glb" % [profile["id"], "cab" if cab else "trailer"]
			_check(ResourceLoader.exists(path), "%s GLB is imported" % path)
			var body: ArrayMesh = Stock.body(stock, cab)
			var envelope := body.get_aabb()
			_check(body.get_surface_count() == 1, "%s is one coloured body batch" % path)
			_check(envelope.position.y >= -0.03 and envelope.position.y < 0.045, "%s rests with its wheels on the rails" % path)
			_check(envelope.size.x > 2.4 and envelope.size.x < 3.4 and envelope.size.z > 15.0, "%s has a metro carriage envelope" % path)
		var closed: ArrayMesh = Stock.doors(stock, 0.0)
		var opened: ArrayMesh = Stock.doors(stock, 1.0)
		_check(opened.get_aabb().size.z > closed.get_aabb().size.z + 1.0, "%s doors slide outward" % stock)
	var tt := Timetable.new()
	tt.load_file("res://data/time/metro_service.json")
	var service := TrainService.new()
	_check(service.setup(tt), "network timetable loads")
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 555000111)
	var alignment := MetroAlignment.new()
	alignment.build(city)
	var draws := Trains.new()
	root.add_child(draws)
	draws.setup(alignment, service)
	_check(draws.segments.size() == 1, "the Ezbet to Ain Shams segment is bound to the timetable")
	if draws.segments.size() != 1:
		_end()
		return
	var rail: Dictionary = draws.segments[0]
	_check(is_equal_approx(float(rail["length"]), 192.0), "straight local pair does not backtrack at the station")
	var running := {"id":"test", "route":rail["route"], "state":TrainService.State.DWELLING, "dir":1,
		"d":rail["from"], "timer":8.0}
	service.trains = [running]
	draws._process(0.0)
	var view = draws.get_child(0)
	_check(view != null and view.car_count == 9 and view.get_child_count() == 3, "Line 1's nine cars use three draw batches")
	if view != null:
		var doors: MultiMesh = view.get_node("SlidingDoors").multimesh
		var before := doors.get_instance_transform(0).origin
		var open := doors.mesh.get_aabb().size.z
		running["d"] = lerpf(float(rail["from"]), float(rail["to"]), 0.5)
		running["state"] = TrainService.State.RUNNING
		draws._process(0.0)
		var after := doors.get_instance_transform(0).origin
		_check(before.distance_to(after) > 80.0 and is_equal_approx(after.y, 0.48), "train moves along the set of rails, at rail height")
		_check(open > doors.mesh.get_aabb().size.z + 1.0, "doors stay shut while the set moves")
	draws.free()
	_end()

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: ", message)

func _end() -> void:
	print("== metro train visual test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if not _failures else 1)
