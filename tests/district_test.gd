extends SceneTree
## Checks every district file: they load, they carry the stations the metro data lists,
## no two of them look the same, and each one generates a city with shops and homes in it.
##   godot --headless --path . --script res://tests/district_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== district test")
	var metro := FileAccess.get_file_as_string("res://docs/METRO.md")
	check(metro.length() > 1000, "the metro data file is readable")

	var ids := DistrictSpec.all_ids()
	var files := 0
	for file_name in DirAccess.get_files_at(DistrictSpec.DISTRICT_DIR):
		if str(file_name).get_extension().to_lower() == "json":
			files += 1
	check(ids.size() == files, "every district file is listed (%d of %d)" % [ids.size(), files])

	var signatures := {}
	var seen_ids := {}
	var total_stations := 0
	for id in ids:
		var spec := DistrictSpec.load_id(id)
		check(not spec.is_empty(), "%s loads" % id)
		if spec.is_empty():
			continue
		check(String(spec.get("id", "")) == id, "%s carries its own id" % id)
		check(not seen_ids.has(spec["id"]), "%s is not listed twice" % id)
		seen_ids[spec["id"]] = true

		var stations: Array = DistrictSpec.stations(spec)
		total_stations += stations.size()
		check(stations.size() >= 1, "%s lists at least one station (%d)" % [id, stations.size()])
		var named_in_metro := 0
		for st in stations:
			var name := String(st.get("name", ""))
			var line := String(st.get("line", ""))
			if metro.contains(name):
				named_in_metro += 1
			check(line == "1" or line == "2" or line == "3", "%s: %s is on a real line (%s)" % [id, name, line])
		check(named_in_metro == stations.size(),
			"%s: every station it lists is in the metro data (%d of %d)" % [id, named_in_metro, stations.size()])

		var sig := DistrictSpec.look_signature(spec)
		check(not signatures.has(sig), "%s looks different from the others" % id)
		signatures[sig] = id

		var city := CityGenerator.generate(spec, 1234567)
		var graph: CityGraph = city["graph"]
		check(city["blocks"].size() >= 20, "%s generates blocks (%d)" % [id, city["blocks"].size()])
		check(city["shops"].size() >= 15, "%s generates shops (%d)" % [id, city["shops"].size()])
		check(city["homes"].size() >= 10, "%s generates homes (%d)" % [id, city["homes"].size()])
		check(graph.nodes.size() > 50 and graph.edges.size() > 50,
			"%s generates a road graph (%d nodes, %d edges)" % [id, graph.nodes.size(), graph.edges.size()])
		print("      %s: %d blocks, %d shops, %d homes, %d stations" % [
			spec["name"], city["blocks"].size(), city["shops"].size(), city["homes"].size(), stations.size()])

	check(total_stations >= 30, "the districts cover %d stations between them" % total_stations)
	print("== district test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
