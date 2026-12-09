extends SceneTree
## The depots the fleet data names are built as depots: a yard beside the station with stabling roads
## laid along the street it fronts, and no yard anywhere the fleet does not name one. The test walks
## every district, because a depot outside the district being built is not in the world to check.

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== depot test")
	var named := StationBuilder.depots()
	check(named.size() > 0, "the fleet data names depots (%d stations)" % named.size())
	var built := {}
	var present: Array = []
	var seen: Array = []
	var districts := 0
	for file in DirAccess.get_files_at("res://data/districts"):
		if not String(file).ends_with(".json"):
			continue
		var id := String(file).get_basename()
		# Only the districts that carry a depot station: building all thirty exhausts the
		# headless process, and a district with no depot in it has nothing to say here.
		var spec := DistrictSpec.load_id(id)
		var carries := false
		for entry in DistrictSpec.stations(spec):
			var station_name := String((entry as Dictionary).get("name", "")) \
				if entry is Dictionary else String(entry)
			if named.has(station_name):
				carries = true
				break
		if not carries:
			continue
		var view := CityView.new()
		root.add_child(view)
		view.build(CityGenerator.generate(spec, 555000111))
		view.streamer.build_all_full()
		districts += 1
		for report in view.depot_reports:
			var r: Dictionary = report
			built[String(r["name"])] = r
		for report in view.station_reports:
			var name := String((report as Dictionary).get("name", ""))
			if not seen.has(name):
				seen.append(name)
			if named.has(name) and not present.has(name):
				present.append(name)
		root.remove_child(view)
		view.queue_free()
	check(districts > 0, "the test walks every district (%d)" % districts)
	check(seen.size() > 0, "and builds stations in them (%d)" % seen.size())
	check(present.size() > 0, "the built districts reach %d of the fleet's %d depots (%s)" % [
		present.size(), named.size(), str(present)])
	var missing: Array = []
	for name in present:
		if not built.has(name):
			missing.append(name)
	check(missing.is_empty(), "every depot the built districts reach has a yard (%d built, missing %s)" % [
		built.size(), str(missing.slice(0, 3))])
	var short_roads: Array = []
	var skew: Array = []
	for name in built:
		var r: Dictionary = built[name]
		if int(r["roads"]) < 2:
			short_roads.append(name)
		# The roads run along the street, not across it: a set leaves the yard onto the line
		# rather than through a wall.
		var d: Vector2 = r["direction"]
		if absf(d.length() - 1.0) > 0.001:
			skew.append(name)
	check(short_roads.is_empty(), "every yard has stabling roads (%s)" % str(short_roads))
	check(skew.is_empty(), "every yard is laid along its street (%s)" % str(skew))
	var not_depot: Array = []
	for name in seen:
		if named.has(String(name)):
			continue
		if built.has(String(name)):
			not_depot.append(name)
	check(not_depot.is_empty(), "no station the fleet does not name carries a yard (%s)" % str(not_depot.slice(0, 3)))
	print("== depot test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
