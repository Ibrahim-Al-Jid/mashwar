extends SceneTree
## The road graph has to be a real network: every junction reachable from the garage, one-way
## streets respected by routing, lanes that follow the carriageway width, and a junction
## record for every junction.
##   godot --headless --path . --script res://tests/graph_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== graph test")
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 987654321)
		var graph: CityGraph = city["graph"]
		var garage := int(city["garage"]["node"])

		var junction_ratio := graph.reachable_ratio(garage, [CityGraph.NodeKind.JUNCTION])
		check(junction_ratio >= 0.98,
			"%s: %.1f percent of junctions are reachable from the garage without breaking a one-way" % [id, junction_ratio * 100.0])

		var places: Array = [CityGraph.NodeKind.SHOP, CityGraph.NodeKind.HOME]
		var place_ratio := graph.reachable_ratio(garage, places)
		check(place_ratio >= 0.98,
			"%s: %.1f percent of shops and homes are reachable from the garage" % [id, place_ratio * 100.0])

		var wrong_way := 0
		var one_ways := 0
		for edge in graph.edges:
			if not bool(edge["one_way"]) or int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			one_ways += 1
			var against := graph.path(int(edge["b"]), int(edge["a"]))
			for i in range(1, against.size()):
				if int(against[i - 1]) == int(edge["b"]) and int(against[i]) == int(edge["a"]):
					wrong_way += 1
					break
		check(one_ways > 0, "%s: the district has one-way streets (%d)" % [id, one_ways])
		check(wrong_way == 0, "%s: no route drives the wrong way up a one-way (%d did)" % [id, wrong_way])

		var lane_problems := 0
		var wide_ok := true
		for edge in graph.edges:
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			var lanes: Dictionary = graph.lanes(int(edge["id"]))
			if int(lanes.get("total", 0)) < 1:
				lane_problems += 1
			if bool(edge["one_way"]) and int(lanes.get("reverse", 1)) != 0:
				lane_problems += 1
			if float(edge["width"]) >= 13.0 and int(lanes.get("total", 0)) < 4:
				wide_ok = false
		check(lane_problems == 0, "%s: every road edge has lanes, and a one-way has none against it" % id)
		check(wide_ok, "%s: a main street 13 m or wider carries four lanes or more" % id)
		check(CityGraph.lanes_for_width(7.0, false)["total"] < CityGraph.lanes_for_width(20.0, false)["total"],
			"%s: a wider street carries more lanes than a narrow one" % id)

		var arms_total := 0
		var bad_junctions := 0
		for node_id in graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION):
			var record := graph.junction_record(int(node_id))
			arms_total += int(record["degree"])
			if int(record["degree"]) < 2:
				bad_junctions += 1
		check(bad_junctions == 0, "%s: every junction has at least two arms (%d did not)" % [id, bad_junctions])
		var road_arms := 0
		for edge in graph.edges:
			if int(edge["kind"]) == CityGraph.EdgeKind.ROAD:
				road_arms += 2
		check(arms_total >= road_arms, "%s: junction arms cover every road end (%d arms, %d road ends)" % [id, arms_total, road_arms])

		print("      %s: %.1f%% junctions, %.1f%% places, %d one-ways, %d junctions" % [
			spec["name"], junction_ratio * 100.0, place_ratio * 100.0, one_ways,
			graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION).size()])

	print("== graph test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
