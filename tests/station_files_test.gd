extends SceneTree
## The station roster lives in three places: one file per station, the line files that say who
## stands on each line and where, and the geo data that carries the Arabic name and the
## coordinates. The alignment reads the station files, so this is an agreement check across all
## three: a name, an Arabic name, a coordinate or a position on a line that differs between them
## is a drift, and a drift is a failure here rather than a station that quietly moves.
##   godot --headless --path . --script res://tests/station_files_test.gd

const STATION_DIR := "res://data/metro/stations"
const LINE_IDS := ["line1", "line2", "line3"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}


func _initialize() -> void:
	print("== station files test")
	var files := {}
	var dir := DirAccess.open(STATION_DIR)
	check(dir != null, "the station directory is readable")
	if dir == null:
		print("== station files test: %d failures" % _failures)
		quit(1)
		return
	for name in dir.get_files():
		if not name.ends_with(".json"):
			continue
		var data := _read("%s/%s" % [STATION_DIR, name])
		check(not data.is_empty() and data.has("name"), "%s is a station file" % name)
		if data.has("name"):
			files[str(data["name"])] = data

	# The line files: who stands on each line, at which index, where, and how deep.
	var on_line := {}
	var line_entries := 0
	for id in LINE_IDS:
		var line := _read("res://data/metro/%s.json" % id)
		check(not line.is_empty(), "%s loads" % id)
		for station in line.get("stations", []):
			var s: Dictionary = station
			line_entries += 1
			on_line["%s|%s" % [id, str(s["name"])]] = s
	check(line_entries == 89, "the lines carry 89 station entries (%d)" % line_entries)
	check(files.size() == 84, "and the roster holds 84 stations, five of them on two lines (%d)" % files.size())

	# The geo data: the Arabic name and the coordinates.
	var geo := _read("res://data/metro/stations-geo.json")
	var geo_by_name := {}
	for id in (geo.get("lines", {}) as Dictionary):
		for station in ((geo["lines"][id] as Dictionary).get("stations", [])):
			var s: Dictionary = station
			geo_by_name[str(s["name"])] = s
	check(geo_by_name.size() == 84, "the geo data carries the same 84 stations (%d)" % geo_by_name.size())

	var problems: Array = []
	var interchanges: Array = []
	for name in files:
		var station: Dictionary = files[name]
		var g: Dictionary = geo_by_name.get(name, {})
		if g.is_empty():
			problems.append("%s is not in the geo data" % String(name))
			continue
		if str(station.get("name_ar", "")) != str(g.get("name_ar", "")):
			problems.append("%s: Arabic name differs (%s vs %s)" % [String(name), str(station.get("name_ar", "")), str(g.get("name_ar", ""))])
		if absf(float(station.get("lat", 0.0)) - float(g.get("lat", 0.0))) > 0.000001:
			problems.append("%s: latitude differs" % String(name))
		if absf(float(station.get("lon", 0.0)) - float(g.get("lon", 0.0))) > 0.000001:
			problems.append("%s: longitude differs" % String(name))
		var lines: Array = station.get("lines", [])
		if lines.size() > 1:
			interchanges.append(String(name))
		if bool(station.get("interchange", false)) != (lines.size() > 1):
			problems.append("%s: interchange flag disagrees with its lines" % String(name))
		var want_layout := "interchange" if lines.size() > 1 else "ordinary"
		if str(station.get("layout", "")) != want_layout:
			problems.append("%s: layout is %s, its lines ask for %s" % [String(name), str(station.get("layout", "")), want_layout])
		for entry in lines:
			var e: Dictionary = entry
			var key := "%s|%s" % [str(e.get("id", "")), String(name)]
			var line_station: Dictionary = on_line.get(key, {})
			if line_station.is_empty():
				problems.append("%s: %s does not list it" % [String(name), str(e.get("id", ""))])
				continue
			if int(e.get("index", -1)) != int(line_station.get("index", -2)):
				problems.append("%s: index differs on %s" % [String(name), str(e.get("id", ""))])
			if str(e.get("district", "")) != str(line_station.get("district", "")):
				problems.append("%s: district differs on %s" % [String(name), str(e.get("id", ""))])
			if str(e.get("depth", "")) != str(line_station.get("depth", "at_grade")):
				problems.append("%s: depth differs on %s" % [String(name), str(e.get("id", ""))])
			var at: Array = e.get("at", [])
			var line_at: Array = line_station.get("at", [])
			if at.size() != 2 or line_at.size() != 2 or absf(float(at[0]) - float(line_at[0])) > 0.000001 \
					or absf(float(at[1]) - float(line_at[1])) > 0.000001:
				problems.append("%s: position on %s differs" % [String(name), str(e.get("id", ""))])
	# And nothing on a line may be missing from the roster.
	for key in on_line:
		var parts := String(key).split("|")
		if not files.has(parts[1]):
			problems.append("%s stands on %s but has no station file" % [parts[1], parts[0]])

	interchanges.sort()
	check(interchanges == ["Al-Shohadaa", "Attaba", "Cairo University", "Nasser", "Sadat"],
		"the five interchanges agree across the three sources (%s)" % str(interchanges))
	check(problems.is_empty(), "every station file agrees with the line data and the geo data (%s)" % str(problems.slice(0, 8)))

	print("== station files test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
