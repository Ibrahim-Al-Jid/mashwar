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


## Every station of all three lines, with the line it stands on: the note at the end of this test
## used to cover Line 1 only, which is how 25 stations stood in no district without anything failing.
func _all_stations() -> Array:
	var out: Array = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATIONS))
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	var lines: Dictionary = (parsed as Dictionary).get("lines", {})
	for line_id in lines.keys():
		for station in (lines[line_id] as Dictionary).get("stations", []):
			out.append({"name": String(station["name"]), "line": String(line_id), "index": int(station.get("index", 0))})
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
	check(missing.is_empty(), "every station of Line 1 has a district (%s)" % str(missing))
	# The same question for the whole network, and it is a failure rather than a note: a station
	# standing in no district is a hole in the world, and a note line is how 25 of them stayed
	# invisible while every run went green.
	var unplaced: Array = []
	for station_value in _all_stations():
		var station: Dictionary = station_value
		if not profiles.has(String(station["name"])):
			unplaced.append("%s %s" % [String(station["line"]), String(station["name"])])
	check(unplaced.is_empty(), "every station on the three lines has a district (%s)" % str(unplaced))
	# Every station's profile builds a city. That is the property that matters, and it holds however
	# the profile was made: one carrying `_derivation` was written from the rule in
	# data/districts/README.md and one without it was authored by hand, and a count of the first kind
	# measures the authoring rather than the world. A hand-authored profile that does not build is
	# exactly as broken as a generated one that does not, so every one of them is built here.
	var built := 0
	var broken: Array = []
	var seen := {}
	for station_value in _all_stations():
		var station: Dictionary = station_value
		var name := String(station["name"])
		if seen.has(name):
			continue
		seen[name] = true
		var spec: Dictionary = profiles.get(name, {})
		if spec.is_empty():
			continue
		var city := CityGenerator.generate(spec, 555000111)
		built += 1
		var blocks: Array = city.get("blocks", [])
		var graph: CityGraph = city.get("graph", null)
		if blocks.size() <= 20 or graph == null or graph.nodes.size() <= 20:
			broken.append(name)
	check(broken.is_empty(), "every station's profile builds a city of its own (%d built, broken %s)" % [built, str(broken)])
	check(built == seen.size(), "and every station with a profile was built, not sampled (%d of %d)" % [built, seen.size()])
	# The cross-check, standing: a station whose position falls inside a district that is already
	# on the map has to name that district in its own file. 24 stations stood inside written
	# ground with nothing in their file and every run went green, so this is measured here rather
	# than looked at once: the count of stations inside someone's ground is printed with the
	# result, and an unnamed one is a failure.
	var layout := WorldLayout.shared()
	var named := {}
	for line_id in MetroAlignment.LINE_IDS:
		for station_value in MetroAlignment.line(line_id).get("stations", []):
			var station: Dictionary = station_value
			named[String(station["name"])] = String(station.get("district", ""))
	var inside := {}
	var unnamed: Array = []
	for district_value in layout.districts:
		var district: Dictionary = district_value
		var rect := Rect2((district["centre"] as Vector2) - (district["size"] as Vector2) * 0.5, district["size"])
		for station_value in layout.stations:
			var station: Dictionary = station_value
			if not rect.has_point(station["pos"]):
				continue
			var name := String(station["name"])
			inside[name] = true
			if String(named.get(name, "")) == "":
				unnamed.append(name)
	check(inside.size() > 0, "the cross-check finds stations standing in written ground (%d of %d)" % [inside.size(), layout.stations.size()])
	check(unnamed.is_empty(), "and every one of them names a district in its own file (%s)" % str(unnamed))
	print("== station districts test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
