extends SceneTree
## The geo data is the authority for station names, Arabic included: signage reads the real station
## and nothing generates a station label. This locks the roster before a station building exists,
## the same way the district roster was locked before the districts were placed.
##   godot --headless --path . --script res://tests/station_names_test.gd

const GEO := "res://data/metro/stations-geo.json"

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station names test")
	var file := FileAccess.open(GEO, FileAccess.READ)
	check(file != null, "the station geo data is readable")
	if file == null:
		print("== station names test: %d failures" % _failures)
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(file.get_as_text())
	file.close()
	var lines: Dictionary = data.get("lines", {})
	check(lines.size() == 3, "the data carries three lines (%d)" % lines.size())

	var arabic := RegEx.new()
	arabic.compile("[\u0600-\u06FF]")

	var total := 0
	var named := 0
	var arabic_named := 0
	var placed := 0
	var on_line := {}
	var per_line := {}
	for id in lines:
		var stations: Array = (lines[id] as Dictionary).get("stations", [])
		per_line[String(id)] = stations.size()
		total += stations.size()
		var seen := {}
		var last_km := -1.0
		var last_leg := ""
		var ordered := true
		for station in stations:
			var name := String((station as Dictionary).get("name", ""))
			var name_ar := String((station as Dictionary).get("name_ar", ""))
			if not name.is_empty():
				named += 1
			if arabic.search(name_ar) != null:
				arabic_named += 1
			if station.has("lat") and station.has("lon"):
				placed += 1
			if seen.has(name):
				check(false, "%s names %s twice" % [String(id), name])
			seen[name] = true
			if not on_line.has(name):
				on_line[name] = []
			(on_line[name] as Array).append(String(id))
			# Along a run of stations on the same leg the distance from the start of the line only
			# ever grows. A line that branches restarts its distance at the branch, so the run ends
			# where the leg changes and nowhere else.
			var leg := String((station as Dictionary).get("leg", ""))
			var km := float((station as Dictionary).get("km_from_start", 0.0))
			if leg != last_leg:
				last_km = -1.0
				last_leg = leg
			if km <= last_km:
				ordered = false
			last_km = km
		check(ordered, "%s lists its stations in order along the line" % String(id))

	check(total == 89, "the data holds the 89 stations the network has (%d)" % total)
	check(per_line.get("line1", 0) == 35 and per_line.get("line2", 0) == 20 and per_line.get("line3", 0) == 34,
		"the lines hold 35, 20 and 34 stations (%s)" % str(per_line))
	check(named == total, "every station has a name (%d of %d)" % [named, total])
	check(arabic_named == total, "every station has its Arabic name (%d of %d)" % [arabic_named, total])
	check(placed == total, "every station has its coordinates (%d of %d)" % [placed, total])

	# A name on two lines is an interchange, and the network has exactly five of them.
	var interchanges: Array = []
	for name in on_line:
		if (on_line[name] as Array).size() > 1:
			interchanges.append(String(name))
	interchanges.sort()
	var expected := ["Al-Shohadaa", "Attaba", "Cairo University", "Nasser", "Sadat"]
	check(interchanges == expected, "the five interchanges are the five the network has (%s)" % str(interchanges))

	for id in per_line:
		print("      %-6s %2d stations" % [String(id), int(per_line[id])])
	print("== station names test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
