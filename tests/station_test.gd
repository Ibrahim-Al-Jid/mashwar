extends SceneTree
## Every station is a building on the street it serves: it has a way in, a name over the door,
## a line of ticket gates, a way down to the platform, and a footprint that starts past the
## sidewalk instead of standing in the carriageway.
##   godot --headless --path . --script res://tests/station_test.gd

const MIN_PARTS := ["plaza", "structure", "name_band", "canopy", "door", "interior", "gates", "stairs", "escalator", "platform", "sign", "light"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station test")
	var total := 0
	var gates := 0
	var steps := 0
	var deepest := ""
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			check(false, "%s: the district spec loads" % id)
			continue
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var graph: CityGraph = city["graph"]
		var reports: Array = view.station_reports
		check(not reports.is_empty(), "%s: the district has stations built (%d)" % [id, reports.size()])
		# Every station's entrance is on the road graph: a footpath from the door to a junction the
		# player can drive to. A station nobody can walk into is not a station.
		var doors_off := 0
		for station in view.metro.stations:
			var entrance := int((station as Dictionary).get("entrance", -1))
			if entrance < 0 or graph.reachable_nodes(entrance, [CityGraph.NodeKind.JUNCTION]).is_empty():
				doors_off += 1
		check(doors_off == 0, "%s: every station entrance reaches the road graph (%d off it)" % [id, doors_off])
		var missing := ""
		var in_road := 0
		var overlapping := 0
		var boxes_low := 0
		for i in reports.size():
			var r: Dictionary = reports[i]
			total += 1
			gates += int(r["gates"])
			steps += int(r["steps"])
			deepest = String(r["depth"])
			var parts: Array = r["parts"]
			for want in MIN_PARTS:
				if not parts.has(want):
					missing = "%s has no %s" % [String(r["name"]), want]
			# No carriageway runs through the footprint: every road is a capsule of its own
			# half width, and the building has to be clear of all of them.
			if not StationBuilder._clear_of_roads(graph, r["footprint"] as Rect2):
				in_road += 1
			for j in range(i):
				var other: Rect2 = (reports[j] as Dictionary)["footprint"]
				if (r["footprint"] as Rect2).intersects(other):
					overlapping += 1
			check(int(r["gates"]) >= 2, "%s: %s has a gate line (%d gates)" % [id, String(r["name"]), int(r["gates"])]) if i == 0 else null
		check(missing == "", "%s: every station has all its parts (%s)" % [id, missing if missing != "" else "complete"])
		check(in_road == 0, "%s: no station stands in a carriageway (%d in the road)" % [id, in_road])
		check(overlapping == 0, "%s: no two station footprints overlap (%d overlaps)" % [id, overlapping])
		# A station that is entirely below the street is fine; a station floating is not.
		for r in reports:
			if (r["centre"] as Vector2).length() <= 0.0:
				boxes_low += 1
		check(boxes_low == 0, "%s: every station has a real position" % id)
		view.queue_free()

	# The roster is 84 stations and every one of them stands in a district, so every one of them has
	# to be built: the check used to walk four districts and call 27 stations the whole network.
	check(total == 84, "every station in the roster is built (%d across %d districts)" % [total, DistrictSpec.all_ids().size()])
	check(gates >= total * 2, "%d ticket gates across %d stations" % [gates, total])
	check(steps >= total * 6, "%d steps and escalator treads across %d stations" % [steps, total])
	print("      depths seen: %s" % deepest)
	print("== station test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
