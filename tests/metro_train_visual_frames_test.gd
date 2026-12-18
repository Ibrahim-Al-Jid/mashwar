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
	# Downtown, because it is the district that holds several adjacent pairs of its own: a line
	# through one station proves nothing about how a segment is bound to the timetable.
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var alignment := MetroAlignment.new()
	alignment.build(city)
	var draws := Trains.new()
	root.add_child(draws)
	draws.setup(alignment, service)
	var pairs := _adjacent_pairs_in("downtown")
	_check(pairs.size() >= 2, "downtown holds more than one adjacent pair of stations (%d)" % pairs.size())
	var bound := {}
	for segment in draws.segments:
		var route: Dictionary = service.routes[int(segment["route"])]
		bound["%s|%s" % [_name_at(route, float(segment["from"])), _name_at(route, float(segment["to"]))]] = true
	var unbound: Array = []
	for pair in pairs:
		if not bound.has("%s|%s" % [String(pair[0]), String(pair[1])]):
			unbound.append(pair)
	_check(unbound.is_empty(),
		"every adjacent pair of stations in downtown is bound to the timetable (%d segments, %d pairs, unbound %s)" % [
			draws.segments.size(), pairs.size(), str(unbound)])
	if draws.segments.is_empty():
		_end()
		return
	# Each segment is the straight run between the two stations the alignment placed. A path that
	# doubled back at a station would come out longer than the distance between them.
	# A segment follows the street between its two stations, so it is never shorter than the
	# straight line between them and never more than a street's detour longer: a segment that came
	# out at twice the distance would be a path that ran past one station and doubled back.
	var shortest := INF
	var longest := 0.0
	var rail: Dictionary = {}
	for segment in draws.segments:
		var route: Dictionary = service.routes[int(segment["route"])]
		var straight := _pos_of(alignment, _name_at(route, float(segment["from"]))).distance_to(
			_pos_of(alignment, _name_at(route, float(segment["to"]))))
		var ratio := float(segment["length"]) / maxf(straight, 1.0)
		shortest = minf(shortest, ratio)
		longest = maxf(longest, ratio)
		# Line 1's segment, because the car count and the batch count below are Line 1's nine.
		if String(route["line"]) == "line1" and (rail.is_empty() or float(segment["length"]) > float(rail["length"])):
			rail = segment
	_check(shortest >= 0.999, "no segment is shorter than the stations it joins (shortest %.3f of the straight line)" % shortest)
	_check(longest < 2.0, "and none doubles back past a station (longest %.3f of the straight line)" % longest)
	_check(not rail.is_empty(), "Line 1 has a segment in downtown to put a set on")
	var running := {"id":"test", "route":rail["route"], "state":TrainService.State.DWELLING, "dir":1,
		"d":rail["from"], "timer":8.0}
	service.trains = [running]
	draws._process(0.0)
	var view = draws.get_child(0)
	# Nine cars in a handful of batches rather than nine. The handful has grown with the carriage:
	# three for the body, the doors and the set's layer, a fourth when the carriage got an inside,
	# and a fifth when a posed set's bounds had to be rebuilt so it could not be culled away. Five
	# is the ceiling this test holds; a sixth is a question for whoever adds it, because the point
	# of batching a nine car set is that it does not cost nine.
	_check(view != null and view.car_count == 9 and view.get_child_count() <= 5,
		"Line 1's nine cars are drawn in %d batches, no more than five" % (view.get_child_count() if view != null else -1))
	if view != null:
		var doors: MultiMesh = view.get_node("SlidingDoors").multimesh
		var before := doors.get_instance_transform(0).origin
		var open := doors.mesh.get_aabb().size.z
		running["d"] = lerpf(float(rail["from"]), float(rail["to"]), 0.5)
		running["state"] = TrainService.State.RUNNING
		draws._process(0.0)
		var after := doors.get_instance_transform(0).origin
		# The height is the segment's own: downtown's Line 1 runs in tunnel, so a set there rides at
		# the depth of the tunnel and not at the 0.48 m of an at grade line.
		_check(before.distance_to(after) > float(rail["length"]) * 0.4 \
				and absf(after.y - float(rail["y"])) < 0.01,
			"train moves along the set of rails, at the height of its own segment (%.0f m of %.0f m, y %.2f)" % [
				before.distance_to(after), float(rail["length"]), after.y])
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


## The adjacent pairs of stations that both stand in this district, counted from the line rosters
## rather than from what the alignment happened to build.
func _adjacent_pairs_in(district_id: String) -> Array:
	var out: Array = []
	for line_id in MetroAlignment.LINE_IDS:
		var stations: Array = MetroAlignment.line(line_id).get("stations", [])
		for i in range(1, stations.size()):
			if String((stations[i - 1] as Dictionary).get("district", "")) == district_id \
					and String((stations[i] as Dictionary).get("district", "")) == district_id:
				out.append([String((stations[i - 1] as Dictionary)["name"]), String((stations[i] as Dictionary)["name"])])
	return out


func _name_at(route: Dictionary, metres: float) -> String:
	for stop in route.get("stations", []):
		if absf(float((stop as Dictionary)["m"]) - metres) <= 0.5:
			return String((stop as Dictionary)["name"])
	return ""


func _pos_of(alignment: MetroAlignment, name: String) -> Vector2:
	for station in alignment.stations:
		if String((station as Dictionary)["name"]) == name:
			return (station as Dictionary)["pos"]
	return Vector2.ZERO
