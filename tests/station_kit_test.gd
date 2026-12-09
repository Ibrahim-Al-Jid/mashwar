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
	# And the change of lines is a walk inside the building: the path between the two platform
	# nodes stays inside the station's footprint rather than going out into the street.
	var walked := 0
	var walks: Array = []
	for id in ["downtown", "ain_shams"]:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			continue
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var graph: CityGraph = city["graph"]
		for station in view.metro.stations:
			var platforms: Array = (station as Dictionary).get("platforms", [])
			if platforms.size() < 2:
				continue
			for r in view.station_reports:
				if str((r as Dictionary).get("name", "")) == str((station as Dictionary).get("name", "")):
					var foot: Rect2 = (r as Dictionary)["footprint"]
					var walk := graph.path(int(platforms[0]), int(platforms[1]))
					if walk.is_empty():
						walks.append("%s: no way between the platforms" % str((station as Dictionary)["name"]))
						continue
					for node in walk:
						if not foot.grow(1.0).has_point(graph.node_pos(int(node))):
							walks.append("%s: the walk leaves the building at %.0f, %.0f" % [
								str((station as Dictionary)["name"]), graph.node_pos(int(node)).x, graph.node_pos(int(node)).y])
							break
					walked += 1
	# The sign has to be readable from the pavement, which is three separate claims: the lettering
	# fits the painted face in both directions, the face stands clear above the canopy instead of
	# behind it, and the band sits under the roof rather than through it.
	var fits: Array = []
	var covered: Array = []
	var roofless: Array = []
	for id in ["downtown", "ain_shams"]:
		var spec2 := DistrictSpec.load_id(id)
		if spec2.is_empty():
			continue
		var city2 := CityGenerator.generate(spec2, 555000111)
		var view2 := CityView.new()
		root.add_child(view2)
		view2.build(city2)
		var signs: Array = view2.station_signs
		var reports2: Array = view2.station_reports
		for i in mini(signs.size(), reports2.size()):
			var sign: Dictionary = signs[i]
			var rep: Dictionary = reports2[i]
			var px := float(sign.get("pixel_size", 0.0))
			var text_px: Vector2 = sign.get("text_px", Vector2.ZERO)
			var face_w := float(sign.get("face_width", 0.0))
			var face_h := float(sign.get("face_height", 0.0))
			var drawn := Vector2(text_px.x * px, text_px.y * px)
			if drawn.x > face_w + 0.02 or drawn.y > face_h + 0.02:
				fits.append("%s lettering %.1f by %.1f m on a %.1f by %.1f m face" % [String(sign.get("name", "")),
					drawn.x, drawn.y, face_w, face_h])
			# Nothing over the door may stand in front of the band, and a person has to be able to
			# walk under it: those are the two ways a name board stops being readable.
			if float(rep.get("band_out", 0.0)) < float(rep.get("canopy_out", 0.0)):
				covered.append("%s band %.2f m out behind a canopy %.2f m out" % [String(rep.get("name", "")),
					float(rep.get("band_out", 0.0)), float(rep.get("canopy_out", 0.0))])
			if float(rep.get("band_bottom", 0.0)) < float(rep.get("kerb_y", 0.0)) + 2.05:
				covered.append("%s band bottom %.2f m over the pavement" % [String(rep.get("name", "")),
					float(rep.get("band_bottom", 0.0))])
			if float(rep.get("band_top", 0.0)) > float(rep.get("roof_y", 0.0)) - 0.1:
				roofless.append("%s band top %.2f under roof %.2f" % [String(rep.get("name", "")),
					float(rep.get("band_top", 0.0)), float(rep.get("roof_y", 0.0))])
	check(fits.is_empty(), "the name fits the painted face in both directions (%s)" % str(fits.slice(0, 3)))
	check(covered.is_empty(), "the name band is the frontmost thing over the door and clears head height (%s)" % str(covered.slice(0, 3)))
	check(roofless.is_empty(), "the name band sits under the roof (%s)" % str(roofless.slice(0, 3)))

	check(built > 0, "an interchange is built in the world (%d)" % built)
	check(problems.is_empty(), "and it is built as its layout says (%s)" % str(problems))
	check(walked > 0, "an interchange can be walked between its platforms (%d)" % walked)
	# The walk has to stay inside the building, and it is wired into the build rather than printed:
	# anything that fails is a failure unless it is on the known list, and the known list is empty
	# now that the platforms are placed where the building draws them. An entry here is a defect that
	# is visible in the build and cannot grow; the list must go empty rather than being deleted.
	const KNOWN_OPEN: Array = []
	var unexpected: Array = []
	for entry in walks:
		if not KNOWN_OPEN.has(String(entry)):
			unexpected.append(String(entry))
	check(unexpected.is_empty(), "and that walk stays inside the building (%s)" % str(unexpected.slice(0, 4)))
	check(walks.is_empty() or not KNOWN_OPEN.is_empty(), "no known-failure entry outlives its defect (%s)" % str(KNOWN_OPEN))

	print("== station kit test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
