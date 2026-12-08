extends SceneTree
## The metro has to be the real network: 89 stations in the right order, the ones inside a
## built district standing on a street with an entrance on the road graph, and a track
## between them that follows streets instead of cutting through blocks.
##   godot --headless --path . --script res://tests/metro_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== metro test")
	MetroAlignment.reload()

	var all := MetroAlignment.every_station()
	check(all.size() == 89, "the three lines hold 89 stations (%d)" % all.size())
	var counts := {}
	for s in all:
		counts[s["line"]] = int(counts.get(s["line"], 0)) + 1
	check(int(counts.get("line1", 0)) == 35, "Line 1 has 35 stations (%d)" % int(counts.get("line1", 0)))
	check(int(counts.get("line2", 0)) == 20, "Line 2 has 20 stations (%d)" % int(counts.get("line2", 0)))
	check(int(counts.get("line3", 0)) == 34, "Line 3 has 34 stations (%d)" % int(counts.get("line3", 0)))

	var order_ok := true
	for entry in MetroAlignment.all_lines():
		var last := 0
		for s in entry["stations"]:
			if int(s["index"]) != last + 1:
				order_ok = false
			last = int(s["index"])
	check(order_ok, "every line numbers its stations 1..n in order")

	var placed_total := 0
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var metro := MetroAlignment.new()
		metro.build(city)
		var names := {}
		for entry in MetroAlignment.all_lines():
			for s in entry["stations"]:
				if str(s.get("district", "")) == id:
					names[str(s["name"])] = true
		var expected: int = names.size()
		placed_total += metro.stations.size()
		check(metro.stations.size() == expected,
			"%s: %d stations on the map, matching the line data (%d)" % [id, metro.stations.size(), expected])

		var inside := true
		var on_street := true
		var entrances := true
		var graph: CityGraph = city["graph"]
		for s in metro.stations:
			var p: Vector2 = s["pos"]
			if p.x < 0.0 or p.y < 0.0 or p.x > metro.size.x or p.y > metro.size.y:
				inside = false
			if MetroAlignment.distance_to_road(graph, p) > 1.0:
				on_street = false
			if int(s["entrance"]) < 0 or graph.node_kind(int(s["entrance"])) != CityGraph.NodeKind.STATION_ENTRANCE:
				entrances = false
			var reach := graph.reachable_nodes(int(s["entrance"]), [CityGraph.NodeKind.JUNCTION])
			if reach.is_empty():
				entrances = false
		check(inside, "%s: every station stands inside the district" % id)
		check(on_street, "%s: every station is on a street" % id)
		check(entrances, "%s: every station has an entrance on the road graph" % id)

		var straight := 0
		var ordered := true
		var depth_ok := true
		for seg in metro.segments:
			if bool(seg["straight"]):
				straight += 1
			if float(seg["length"]) <= 0.0:
				ordered = false
			if not MetroAlignment.DEPTH_RANK.has(str(seg["depth"])):
				depth_ok = false
		check(straight == 0, "%s: every track segment follows streets (%d straight fallbacks)" % [id, straight])
		check(ordered, "%s: every track segment has a length" % id)
		check(depth_ok, "%s: every segment is underground, at grade or elevated" % id)

		for entry in metro.lines:
			var ids := []
			var data := MetroAlignment.line(str(entry["id"]))
			for name in entry["stations"]:
				for s in data.get("stations", []):
					if str(s["name"]) == str(name) and str(s.get("district", "")) == id:
						ids.append({"line": str(entry["id"]), "index": int(s["index"])})
			var monotonic := true
			for i in range(1, ids.size()):
				if int(ids[i]["index"]) <= int(ids[i - 1]["index"]):
					monotonic = false
			check(monotonic, "%s: %s runs its stations in line order" % [id, entry["name"]])

	print("      stations placed across the seven districts: %d" % placed_total)

	# Downtown is where the network meets itself.
	var downtown := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var downtown_metro := MetroAlignment.new()
	downtown_metro.build(downtown)
	check(downtown_metro.interchange_count() == 4,
		"downtown has four interchanges (%d)" % downtown_metro.interchange_count())
	var shohadaa := downtown_metro.station_named("Al-Shohadaa")
	check(shohadaa.size() > 0 and (shohadaa["lines"] as Array).size() == 2,
		"Al-Shohadaa carries two lines")
	check(downtown_metro.lines.size() == 3, "all three lines run through downtown (%d)" % downtown_metro.lines.size())

	# The elevated approach into Shubra Al Khaimah and the tunnelled core are properties of
	# the segment, not decoration.
	var shubra := CityGenerator.generate(DistrictSpec.load_id("shubra"), 555000111)
	var shubra_metro := MetroAlignment.new()
	shubra_metro.build(shubra)
	var elevated := 0
	var underground := 0
	for seg in shubra_metro.segments:
		if str(seg["depth"]) == MetroAlignment.DEPTH_ELEVATED:
			elevated += 1
		if str(seg["depth"]) == MetroAlignment.DEPTH_UNDERGROUND:
			underground += 1
	check(elevated >= 1, "Shubra: the northern terminus is reached on a viaduct (%d elevated segments)" % elevated)
	check(underground >= 1, "Shubra: the line goes underground south of it (%d underground segments)" % underground)

	# An interchange is one building with a walk between platforms.
	var interchange_ok := true
	var graph_d: CityGraph = downtown["graph"]
	for s in downtown_metro.stations:
		var platforms: Array = s["platforms"]
		if (s["lines"] as Array).size() != platforms.size():
			interchange_ok = false
		if platforms.size() > 1:
			var walk: Array = graph_d.reachable_nodes(int(platforms[0]), [CityGraph.NodeKind.PLATFORM])
			if not walk.has(int(platforms[1])):
				interchange_ok = false
	check(interchange_ok, "downtown: every interchange has a platform per line and a walk between them")

	print("== metro test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
