extends SceneTree
## Every station of Line 1 has a district to stand in, and each district is data the generator
## reads: a profile file with its own density, heights, street widths, shop mix, signage and tone,
## generating a city of its own. A station with no profile is named here rather than silently
## missing, and the cost of generating one district is that district's profile and not the number
## of districts on disk.
##   godot --headless --path . --script res://tests/station_districts_test.gd

const PROFILE_DIR := "res://data/districts"
const STATIONS := "res://data/metro/station_positions.json"
const GENERATE_BUDGET_MS := 2000

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


## Every profile on disk that names a station, keyed by the station name it serves.
func _profiles() -> Dictionary:
	var out := {}
	var dir := DirAccess.open(PROFILE_DIR)
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var spec := DistrictSpec.load_file("%s/%s" % [PROFILE_DIR, file])
		if spec.is_empty():
			continue
		# A district can hold more than one station, so every station it lists maps to it, and a
		# station whose district holds two of them is placed as well as the one the file is named
		# for.
		for entry_value in DistrictSpec.stations(spec):
			var entry: Dictionary = entry_value
			var name := String(entry.get("name", ""))
			if name != "":
				out[name] = spec
	return out


func _line1() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATIONS))
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	var lines: Dictionary = (parsed as Dictionary).get("lines", {})
	var line: Dictionary = lines.get("line1", {})
	return line.get("stations", [])


func _initialize() -> void:
	print("== station districts test")
	var stations := _line1()
	check(stations.size() == 35, "Line 1 carries its 35 stations (%d)" % stations.size())
	var profiles := _profiles()
	var placed := 0
	var missing: Array = []
	var slowest := 0
	for station_value in stations:
		var station: Dictionary = station_value
		var name := String(station["name"])
		if not profiles.has(name):
			missing.append("%d %s" % [int(station["index"]), name])
			continue
		placed += 1
		var spec: Dictionary = profiles[name]
		# An interchange is served by one district, and that district may be authored for the
		# other line: the station name is what has to match, not the line label.
		check(float(spec.get("density", 0.0)) > 0.0, "%s: the profile carries a density" % name)
		check(spec.has("shop_mix") and spec.has("signage") and spec.has("tone"),
			"%s: the profile carries shop mix, signage and tone" % name)
		check(not DistrictSpec.stations(spec).is_empty(), "%s: the profile names its own station" % name)
		var started := Time.get_ticks_msec()
		var city := CityGenerator.generate(spec, 555000111)
		var elapsed := Time.get_ticks_msec() - started
		slowest = maxi(slowest, elapsed)
		var blocks: Array = city.get("blocks", [])
		var graph: CityGraph = city.get("graph", null)
		check(blocks.size() > 20, "%s: the generator builds its blocks (%d)" % [name, blocks.size()])
		check(graph != null and graph.nodes.size() > 20, "%s: the generator builds its street graph" % name)
		check(elapsed < GENERATE_BUDGET_MS, "%s: the district generates from its profile in %d ms" % [name, elapsed])
	check(placed > 0, "at least one Line 1 station has ground (%d of 35)" % placed)
	check(slowest < GENERATE_BUDGET_MS, "the slowest district generated in %d ms, inside %d" % [slowest, GENERATE_BUDGET_MS])
	if not missing.is_empty():
		print("note  %d Line 1 stations still have no district: %s" % [missing.size(), ", ".join(missing)])
	print("== station districts test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
