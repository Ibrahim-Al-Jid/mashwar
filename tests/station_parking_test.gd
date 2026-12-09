extends SceneTree
## A station a rider can leave from: every station entrance in a district has a bay beside it, on
## the road the station stands on, with the vehicle facing the way the street runs.
##   godot --headless --path . --script res://tests/station_parking_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station parking test")
	var total := 0
	for district in ["ain_shams", "matariya", "shubra", "downtown", "heliopolis"]:
		var spec := DistrictSpec.load_file("res://data/districts/%s.json" % district)
		var city := CityGenerator.generate(spec, 20260501)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var graph: CityGraph = city["graph"]
		var entrances: Array = graph.nodes_of_kind(CityGraph.NodeKind.STATION_ENTRANCE)
		var places: Array = []
		for id in entrances:
			var spot := graph.node_pos(int(id))
			var known := false
			for other in places:
				if (other as Vector2).distance_to(spot) < 1.0:
					known = true
			if not known:
				places.append(spot)
		check(view.station_parking.size() == places.size(),
			"%s: every station entrance has a bay (%d of %d)" % [district, view.station_parking.size(), places.size()])
		var far := 0
		var crooked := 0
		var points: Array = []
		for bay in view.station_parking:
			var pos: Vector2 = bay["pos"]
			var entrance: Vector2 = bay["entrance"]
			if pos.distance_to(entrance) > 25.0:
				far += 1
			var heading := float(bay["heading_deg"])
			if heading != 0.0 and heading != 90.0:
				crooked += 1
			for other in points:
				if pos.distance_to(other) < 4.0:
					crooked += 1
			points.append(pos)
		check(far == 0, "%s: and every bay is beside its entrance (%d too far)" % [district, far])
		check(crooked == 0, "%s: and faces the street, clear of the next bay (%d wrong)" % [district, crooked])
		total += view.station_parking.size()
		view.queue_free()
	check(total > 0, "the districts have bays at all (%d)" % total)
	if _failures == 0:
		print("== station parking test: 0 failures")
	else:
		print("== station parking test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
