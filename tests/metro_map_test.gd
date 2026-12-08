extends SceneTree
## The metro map (PLAN 5.8, PHASES 8.3): the network drawn from the line data, and a chosen
## journey with its stations, its interchanges and its fare, priced by the one tariff.
##   godot --headless --path . --script res://tests/metro_map_test.gd
## Rendering (not part of the suite, needs a display):
##   MASHWAR_PREVIEW=/tmp/metro.png xvfb-run -a godot --path . --script res://tests/metro_map_test.gd --resolution 1280x720

var _checks := 0
var _failures := 0
var _frames := 0
var preview: Control = null


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	if OS.has_environment("MASHWAR_PREVIEW"):
		root.size = Vector2i(1280, 720)
		preview = MetroMap.open(root, 480.0)
		# MASHWAR_PREVIEW_LONG=1 draws the longest journey instead, to look at the column when the
		# stops do not all fit on the page
		if OS.has_environment("MASHWAR_PREVIEW_LONG"):
			preview.choose("Adly Mansour", "Helwan")
		return
	print("== metro map test")
	test_network()
	test_interchanges()
	test_one_line()
	test_across_lines()
	test_refusals()
	test_metro_leg_adapter()
	test_screen()
	print("== metro map test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_network() -> void:
	var lines := MetroMap.network()
	check(lines.size() == 3, "three lines (%d)" % lines.size())
	var expected := {"line1": 35, "line2": 20, "line3": 34}
	var total := 0
	for line in lines:
		var id := str(line["id"])
		var names: Array = line["stations"]
		total += names.size()
		check(names.size() == int(expected.get(id, -1)), "%s has its %d stations (%d)" % [id, int(expected.get(id, -1)), names.size()])
		var file_line: Dictionary = MetroAlignment.line(id)
		check(str(line["colour"]) == str(file_line.get("colour", "")), "%s is drawn in the operator's colour (%s)" % [id, str(line["colour"])])
		check(str(names[0]) == str(((file_line.get("stations", []) as Array)[0] as Dictionary)["name"]), "%s starts where its file starts (%s)" % [id, str(names[0])])
	check(total == 89, "89 stations in all (%d)" % total)
	check(MetroMap.station_list().size() == 89, "and the list is the same 89 (%d)" % MetroMap.station_list().size())


func test_interchanges() -> void:
	var shared := MetroMap.interchanges()
	check(shared.size() == 5, "five stations are served by two lines (%d)" % shared.size())
	for name in ["Al-Shohadaa", "Nasser", "Sadat", "Attaba", "Cairo University"]:
		check(shared.has(name), "%s is one of them" % name)


func test_one_line() -> void:
	var route := MetroMap.plan("Ain Shams", "Al-Shohadaa", 480.0)
	check(bool(route["ok"]), "a journey down one line is planned")
	check(int(route["interchanges"]) == 0, "with no change of train (%d)" % int(route["interchanges"]))
	check((route["legs"] as Array).size() == 1, "and one leg (%d)" % (route["legs"] as Array).size())
	var stations := int(route["stations"])
	check(stations > 0, "covering %d stations" % stations)
	check(absf(float(route["fare"]) - MetroFares.fare(stations)) < 0.005, "at the tariff's price for %d stations (%.0f)" % [stations, float(route["fare"])])
	check(absf(float(route["fare"]) - MetroTicket.price_for(stations)) < 0.005, "which is the price the window sells at (%.0f)" % MetroTicket.price_for(stations))
	check(absf(float(route["total_game_min"]) - (float(route["ride_game_min"]) + float(route["wait_game_min"]) + float(route["walk_game_min"]))) < 0.005, "and the minutes add up (%.1f)" % float(route["total_game_min"]))
	check(float(route["ride_game_min"]) > 0.0, "with the ride timed from the timetable (%.1f min)" % float(route["ride_game_min"]))
	var leg: Dictionary = (route["legs"] as Array)[0]
	check(String(leg["line_id"]) == "line1", "on line 1 (%s)" % String(leg["line_id"]))
	check(String(leg["from"]) == "Ain Shams" and String(leg["to"]) == "Al-Shohadaa", "from Ain Shams to Al-Shohadaa (%s to %s)" % [String(leg["from"]), String(leg["to"])])


func test_across_lines() -> void:
	var route := MetroMap.plan("Ain Shams", "Dokki", 480.0)
	check(bool(route["ok"]), "a journey across two lines is planned")
	check(int(route["interchanges"]) == 1, "with one change of train (%d)" % int(route["interchanges"]))
	check((route["legs"] as Array).size() == 2, "and two legs (%d)" % (route["legs"] as Array).size())
	var change: Array = route["interchange_stations"]
	check(change.size() == 1, "at one station (%d)" % change.size())
	check(MetroMap.interchanges().has(str(change[0])), "which is a real interchange (%s)" % str(change[0]))
	var legs: Array = route["legs"]
	check(int((legs[0] as Dictionary)["stations"]) + int((legs[1] as Dictionary)["stations"]) == int(route["stations"]), "the legs cover the stations the journey does (%d)" % int(route["stations"]))
	check(String((legs[0] as Dictionary)["to"]) == str(change[0]), "the first leg ends where he changes (%s)" % String((legs[0] as Dictionary)["to"]))
	check(String((legs[1] as Dictionary)["from"]) == str(change[0]), "and the second starts there (%s)" % String((legs[1] as Dictionary)["from"]))
	check(absf(float(route["fare"]) - MetroFares.fare(int(route["stations"]))) < 0.005, "the fare is the tariff's for the whole journey (%.0f)" % float(route["fare"]))
	var ride := 0.0
	for leg in legs:
		ride += float(route["ride_game_min"]) * 0.0
	check(float(route["ride_game_min"]) > 0.0, "and the ride is timed (%0.1f min)" % float(route["ride_game_min"]))
	var far := MetroMap.plan("New El Marg", "Adly Mansour", 480.0)
	check(bool(far["ok"]), "the two ends of the network are joined")
	check(int(far["interchanges"]) >= 1, "with at least one change (%d)" % int(far["interchanges"]))
	check(int(far["stations"]) > int(route["stations"]), "and it is the longer journey (%d against %d)" % [int(far["stations"]), int(route["stations"])])


func test_refusals() -> void:
	var same := MetroMap.plan("Ain Shams", "Ain Shams", 480.0)
	check(not bool(same["ok"]), "a journey to where he already is is refused")
	check(not String(same["reason"]).is_empty(), "with a reason (%s)" % String(same["reason"]))
	var nowhere := MetroMap.plan("Ain Shams", "Narnia", 480.0)
	check(not bool(nowhere["ok"]), "and so is a station that does not exist")
	check(String(nowhere["reason"]) == "There is no such station.", "with that reason (%s)" % String(nowhere["reason"]))


func test_metro_leg_adapter() -> void:
	var leg := MetroMap.metro_leg("Ain Shams", "Al-Shohadaa", 480.0)
	check(int(leg["stations"]) == 10, "the adapter carries the station count (%d)" % int(leg["stations"]))
	check(int(leg["interchanges"]) == 0, "and the changes (%d)" % int(leg["interchanges"]))
	check(absf(float(leg["fare"]) - 12.0) < 0.005, "and the fare it was planned at (%.0f)" % float(leg["fare"]))
	check(float(leg["headway_min"]) > 0.0 and float(leg["run_min"]) > 0.0 and float(leg["dwell_s"]) > 0.0, "and the timetable numbers a ticket is priced from (%.1f min headway, %.1f min run, %.0f s dwell)" % [float(leg["headway_min"]), float(leg["run_min"]), float(leg["dwell_s"])])
	var needed := ["stations", "interchanges", "hops", "headway_min", "run_min", "station_count", "dwell_s"]
	var missing: Array = []
	for key in needed:
		if not leg.has(key):
			missing.append(key)
	check(missing.is_empty(), "with every field compare_two_leg reads (%s)" % str(missing))
	var across := MetroMap.metro_leg("Adly Mansour", "Helwan", 480.0)
	check(int(across["stations"]) == 38 and int(across["interchanges"]) == 1, "a journey that changes trains carries its changes (%d stations, %d changes)" % [int(across["stations"]), int(across["interchanges"])])
	var refused := MetroMap.metro_leg("Ain Shams", "Narnia", 480.0)
	check(int(refused["stations"]) == 0 and not String(refused["reason"]).is_empty(), "and a station that does not exist comes back refused (%s)" % String(refused["reason"]))


func test_screen() -> void:
	var screen := MetroMap.open(root, 480.0)
	check(screen != null, "the screen opens")
	var route := screen.choose("Ain Shams", "Dokki")
	check(bool(route["ok"]), "and shows the journey it is given")
	check(screen.leg_lines().size() == 2, "with two legs on the panel (%d)" % screen.leg_lines().size())
	check(String(screen.leg_lines()[0]).begins_with("Line 1"), "the first on line 1 (%s)" % String(screen.leg_lines()[0]))
	check(String(screen.leg_lines()[1]).begins_with("Line 2"), "and the second on line 2 (%s)" % String(screen.leg_lines()[1]))
	check(screen.fare_text() == "%.0f EGP" % float(route["fare"]), "the fare it shows is the fare it planned (%s)" % screen.fare_text())
	var planned := MetroMap.plan("Ain Shams", "Dokki", 480.0)
	check(absf(float(route["fare"]) - float(planned["fare"])) < 0.005, "and the screen and the plan agree (%.0f)" % float(route["fare"]))
	var long_route := screen.choose("Adly Mansour", "Helwan")
	check(bool(long_route["ok"]), "a journey across the whole network is shown")
	var stops: Array = long_route["path"]
	var listed: Array = []
	for row in screen.journey_rows():
		if String(row).contains("  "):
			listed.append(String(row))
	check(listed.size() == stops.size(), "and every one of its %d stops is named in the column (%d)" % [stops.size(), listed.size()])
	check(String(listed[0]).ends_with(String((stops[0] as Dictionary)["name"])), "starting where he boards (%s)" % String(listed[0]))
	check(String(listed[listed.size() - 1]).ends_with(String((stops[stops.size() - 1] as Dictionary)["name"])), "and ending where he gets off (%s)" % String(listed[listed.size() - 1]))
	var single := screen.choose("Ain Shams", "Al-Shohadaa")
	check(screen.leg_lines().size() == 1, "a one-line journey shows one leg (%d)" % screen.leg_lines().size())
	check(String(screen.fare_text()) == "%.0f EGP" % float(single["fare"]), "at its own fare (%s)" % screen.fare_text())


func _process(_delta: float) -> bool:
	if not OS.has_environment("MASHWAR_PREVIEW"):
		return false
	_frames += 1
	if _frames < 5:
		return false
	if _frames == 5:
		var column: Control = preview.route_column()
		print("journey column %s on a %s page" % [str(column.size), str(preview.size)])
	var image := root.get_texture().get_image()
	var path := OS.get_environment("MASHWAR_PREVIEW")
	var error := image.save_png(path)
	print("saved %dx%d, error %d, draw calls %d" % [image.get_width(), image.get_height(), error, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	quit(0)
	return false
