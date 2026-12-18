extends SceneTree
## Validate the geometry and pavement queue on every named station's generated district.

func _initialize() -> void:
	var coverage := {}
	var failed := []
	var errors := []
	# One check per station line entry for the frontage, one per pavement queue slot for where it
	# stands, and one for the playable lots: the same shape as the rest of the suite, so the summary
	# is a count of what was asserted rather than a claim.
	var checks := 0
	for id in DistrictSpec.all_ids():
		var city := CityGenerator.generate(DistrictSpec.load_id(id), 555000111)
		var graph: CityGraph = city["graph"]
		var metro := MetroAlignment.new()
		metro.build(city)
		for station in metro.stations:
			var report := StationBuilder.boxes(station, graph, [])
			for line in station["lines"]:
				coverage["%s:%s" % [line, station["name"]]] = true
				checks += 1
			var frontage: Dictionary = report["frontage"]
			var sw := float(frontage["sidewalk_width"])
			if sw <= 0.6 or float(frontage["apron_width"]) <= 0.0 or str(report["name_ar"]).is_empty():
				failed.append(station["name"])
				continue
			var road: Vector2 = frontage["road_centre"]
			var kerb: Vector2 = frontage["street"]
			var outward: Vector2 = frontage["outward"]
			var width := float(report["street_width"])
			for slot in StationCrowd.CAP:
				var p := kerb + StationCrowd.pavement_offset({"frontage": frontage}, slot)
				var signed_offset := (p - road).dot(outward)
				checks += 1
				if signed_offset < width * 0.5 - sw or signed_offset > width * 0.5:
					errors.append(station["name"])
					break
	var anchors_ok := _check_playable_lots()
	checks += 1
	var expected := MetroAlignment.every_station().size()
	if coverage.size() != expected or not failed.is_empty() or not errors.is_empty() or not anchors_ok:
		print("FAIL frontage coverage %d/%d; missing sidewalk, apron or Arabic name: %s; queue off sidewalk: %s" % [coverage.size(), expected, failed, errors])
		quit(1)
		return
	print("== station frontage test: %d line entries have a named entrance, apron and pavement queue, %d checks, 0 failures" % [coverage.size(), checks])
	quit(0)


func _check_playable_lots() -> bool:
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 1234567)
	var graph: CityGraph = city["graph"]
	var nodes_before := graph.nodes.size()
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	if graph.nodes.size() < nodes_before or view.station_reports.size() < 1:
		return false
	for id in (city["shops"] as Array) + (city["homes"] as Array):
		var node: Dictionary = graph.nodes[int(id)]
		var block: Dictionary = city["blocks"][int(node["tags"]["block"])]
		var lot := int(block.get("anchor_lot", -1))
		if lot < 0 or not (block["lots"][lot] as Rect2).has_point(node["pos"]):
			print("FAIL displaced job anchor %s in block %s" % [id, block["index"]])
			return false
	for station in view.station_reports:
		var parcel: Rect2 = station["footprint"]
		for block in city["blocks"]:
			for lot in block.get("lots", []):
				if parcel.intersects(lot):
					print("FAIL occupied station parcel %s" % station["name"])
					return false
	print("== %d shop anchors and %d home anchors still have lots" % [city["shops"].size(), city["homes"].size()])
	return true
