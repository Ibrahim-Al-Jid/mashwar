extends SceneTree
## The kit is where a station's parts and layouts live, and the builder builds what the kit says.
## So this checks both: the table is complete, and a station in the world is built in the layout
## its lines ask for. An interchange is its own layout with a platform on each side and a change
## hall between them, and the change of lines happens inside one footprint.
##   godot --headless --path . --script res://tests/station_kit_test.gd

const INTERCHANGES := ["Al-Shohadaa", "Attaba", "Cairo University", "Nasser", "Sadat"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station kit test")
	var kit := StationBuilder.kit()
	check(not kit.is_empty(), "the station kit loads")
	if kit.is_empty():
		print("== station kit test: %d failures" % _failures)
		quit(1)
		return
	var parts: Dictionary = kit.get("parts", {})
	var order: Array = kit.get("part_order", [])
	var layouts: Dictionary = kit.get("layouts", {})
	check(order.size() == parts.size(), "every part is in the order (%d of %d)" % [order.size(), parts.size()])
	var unlisted := []
	for id in parts:
		if not order.has(id):
			unlisted.append(String(id))
	check(unlisted.is_empty(), "no part is missing from the order (%s)" % str(unlisted))
	check(layouts.has("ordinary") and layouts.has("interchange"), "the kit carries an ordinary layout and an interchange layout")

	var layout_gaps := []
	for id in layouts:
		var layout: Dictionary = layouts[id]
		for want in ["long_m", "deep_m", "height_storeys", "platforms", "gate_lines", "parts"]:
			if not layout.has(want):
				layout_gaps.append("%s has no %s" % [String(id), want])
		for part in layout.get("parts", []):
			if not parts.has(part):
				layout_gaps.append("%s uses %s, which the kit has no part for" % [String(id), String(part)])
	check(layout_gaps.is_empty(), "every layout is complete (%s)" % str(layout_gaps))
	var interchange_layout: Dictionary = layouts.get("interchange", {})
	check(int(interchange_layout.get("platforms", 0)) == 2, "an interchange has a platform on each side (%d)" % int(interchange_layout.get("platforms", 0)))
	check(bool(interchange_layout.get("change_hall", false)), "and a change hall")
	check((interchange_layout.get("parts", []) as Array).has("change_hall"), "the change hall is one of its parts")
	check(float(interchange_layout.get("long_m", 0.0)) > float((layouts.get("ordinary", {}) as Dictionary).get("long_m", 0.0)),
		"and it is its own shape, not the ordinary one scaled")

	# Every station in the network resolves to a layout, and the five interchanges are the five.
	# The roster lists a station once per line it serves, so a name on two lines is an interchange.
	var every: Array = MetroAlignment.every_station()
	check(every.size() == 89, "the network has 89 stations (%d)" % every.size())
	var by_name := {}
	for station in every:
		var station_name := String((station as Dictionary).get("name", ""))
		if not by_name.has(station_name):
			by_name[station_name] = []
		(by_name[station_name] as Array).append(String((station as Dictionary).get("line", "")))
	var found: Array = []
	var unknown := 0
	for station_name in by_name:
		var layout := StationBuilder.layout_for({"name": station_name, "lines": by_name[station_name]})
		if String(layout.get("id", "")) == "":
			unknown += 1
		if String(layout.get("id", "")) == "interchange":
			found.append(String(station_name))
	found.sort()
	var expected := INTERCHANGES.duplicate()
	expected.sort()
	check(found == expected, "the stations with two lines are the five interchanges (%s)" % str(found))
	check(unknown == 0, "every station resolves to a layout")

	# And the building in the world matches the layout: two platforms, a change hall, and the
	# change of lines inside the footprint.
	var built := 0
	var problems: Array = []
	for id in ["downtown", "ain_shams"]:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			continue
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var graph: CityGraph = city["graph"]
		for r in view.station_reports:
			var report: Dictionary = r
			var stations: int = (report["platforms"] as Array).size()
			if String(report["layout"]) == "interchange":
				built += 1
				if stations != 2:
					problems.append("%s has %d platforms" % [String(report["name"]), stations])
				if not (report["parts"] as Array).has("change_hall"):
					problems.append("%s has no change hall" % String(report["name"]))
				var a: Vector3 = (report["platforms"] as Array)[0]
				var b: Vector3 = (report["platforms"] as Array)[1]
				var foot: Rect2 = report["footprint"]
				if not foot.grow(0.5).has_point(Vector2(a.x, a.z)) or not foot.grow(0.5).has_point(Vector2(b.x, b.z)):
					problems.append("%s has a platform outside its footprint" % String(report["name"]))
				var mid := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
				if not foot.grow(0.5).has_point(mid):
					problems.append("%s cannot be changed at without leaving the footprint" % String(report["name"]))
				if not StationBuilder._clear_of_roads(graph, foot):
					problems.append("%s stands in a carriageway" % String(report["name"]))
			elif stations != 1:
				problems.append("%s is an ordinary station with %d platforms" % [String(report["name"]), stations])
	check(built > 0, "an interchange is built in the world (%d)" % built)
	check(problems.is_empty(), "and it is built as its layout says (%s)" % str(problems))

	print("== station kit test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
