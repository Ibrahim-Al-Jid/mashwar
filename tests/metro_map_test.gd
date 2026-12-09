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
	# MASHWAR_LANG=ar renders the same screen in Arabic, for a frame.
	Locale.shared().set_language(OS.get_environment("MASHWAR_LANG") if OS.get_environment("MASHWAR_LANG") != "" else "en")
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
	test_numbering_agrees()
	test_legs_add_up()
	test_resize()
	test_label_placement()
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
	var stops: Array = screen.journey_stations()
	var listed: Array = []
	for row in screen.journey_rows():
		if String(row).contains("  "):
			listed.append(String(row))
	check(listed.size() == stops.size(), "and every one of its %d stations is named in the column (%d)" % [stops.size(), listed.size()])
	check(String(listed[0]).ends_with(String((stops[0] as Dictionary)["name"])), "starting where he boards (%s)" % String(listed[0]))
	check(String(listed[listed.size() - 1]).ends_with(String((stops[stops.size() - 1] as Dictionary)["name"])), "and ending where he gets off (%s)" % String(listed[listed.size() - 1]))
	check(stops.size() == (long_route["path"] as Array).size() - int(long_route["interchanges"]), "the station he changes at is counted once, not twice (%d stations, %d changes)" % [stops.size(), int(long_route["interchanges"])])
	var single := screen.choose("Ain Shams", "Al-Shohadaa")
	check(screen.leg_lines().size() == 1, "a one-line journey shows one leg (%d)" % screen.leg_lines().size())
	check(String(screen.fare_text()) == "%.0f EGP" % float(single["fare"]), "at its own fare (%s)" % screen.fare_text())


## A player counting stops must get the same answer from the diagram as from the panel.
func test_numbering_agrees() -> void:
	var screen := MetroMap.open(root, 480.0)
	for pair in [["Ain Shams", "Al-Shohadaa"], ["Adly Mansour", "Helwan"]]:
		var route := screen.choose(String(pair[0]), String(pair[1]))
		var stops: Array = screen.journey_stations()
		var rows: Array = []
		for row in screen.journey_rows():
			if String(row).contains("  "):
				rows.append(String(row))
		var count_row := ""
		for row in screen.journey_rows():
			var text := String(row)
			if text.ends_with(" stations") and not text.begins_with("Line "):
				count_row = text
		check(count_row == "%d stations" % stops.size(), "%s to %s: the panel counts the stations it numbers (%s)" % [pair[0], pair[1], count_row])
		check(rows.size() == stops.size(), "with a row for each of them (%d of %d)" % [rows.size(), stops.size()])
		check(String(rows[0]).begins_with("1  "), "numbered from where he boards (%s)" % String(rows[0]))
		check(String(rows[rows.size() - 1]).begins_with("%d  " % stops.size()), "to the highest number drawn (%s)" % String(rows[rows.size() - 1]))
		check(int(route["stations"]) == stops.size() - 1, "and the way itself is one stop fewer than the stations it touches (%d stops)" % int(route["stations"]))


## Every name is drawn for its own station, inside the diagram, and no two names on the page touch
## each other, whichever lines they belong to.
func test_label_placement() -> void:
	var screen := MetroMap.open(root, 480.0)
	# the page the names are placed on is the page the game draws: the test gives the screen its size
	screen.size = Vector2(1280.0, 720.0)
	screen.choose("Adly Mansour", "Helwan")
	screen.place_labels()
	var placements: Array = screen.label_placements()
	check(placements.size() > 0, "the diagram letters some stations (%d)" % placements.size())
	var network := MetroMap.network()
	var wrong: Array = []
	var outside: Array = []
	for placement in placements:
		var at: Vector2 = placement["at"]
		var own: Vector2 = screen.station_point(int(placement["line"]), int(placement["index"]))
		var names: Array = (network[int(placement["line"])] as Dictionary)["stations"]
		if at.distance_to(own) > 0.01 or String(placement["name"]) != str(names[int(placement["index"])]):
			wrong.append(String(placement["name"]))
		if not screen.map_area().grow(1.0).encloses(screen.label_box(placement)):
			outside.append(String(placement["name"]))
	check(wrong.is_empty(), "every name is anchored on its own station (%s)" % str(wrong))
	check(outside.is_empty(), "and drawn inside the diagram (%s)" % str(outside))
	var bad_boxes: Array = []
	for placement in placements:
		var box := screen.label_box(placement)
		var width := float(placement["width"])
		var start: Vector2 = placement["anchor"]
		var end := start - Vector2(width, 0.0) if bool(placement["flat"]) else start + Vector2(width * cos(MetroMap.NAME_ANGLE), width * sin(MetroMap.NAME_ANGLE))
		if box.size.x <= 0.0 or box.size.y <= 0.0 or not box.grow(0.5).has_point(start) or not box.grow(0.5).has_point(end):
			bad_boxes.append(String(placement["name"]))
	check(bad_boxes.is_empty(), "every box covers the run of the name it stands for (%s)" % str(bad_boxes))
	var boxes: Array = screen.label_boxes()
	var touching: Array = []
	for first in boxes.size():
		for second in range(first + 1, boxes.size()):
			if (boxes[first] as Rect2).intersects(boxes[second] as Rect2):
				touching.append("%d/%d" % [first, second])
	check(touching.is_empty(), "no two names on the page touch (%s)" % str(touching))
	var over_dots: Array = []
	for placement in placements:
		var box := screen.label_box(placement)
		for stop in screen.journey_stations():
			for dot in (stop as Dictionary)["dots"]:
				var key := "%d:%d" % [int(dot["line"]), int(dot["index"])]
				if key == String(placement["key"]):
					continue
				var at: Vector2 = screen.station_point(int(dot["line"]), int(dot["index"]))
				var circle := Rect2(at - Vector2(MetroMap.JOURNEY_DOT, MetroMap.JOURNEY_DOT), Vector2(MetroMap.JOURNEY_DOT * 2.0, MetroMap.JOURNEY_DOT * 2.0))
				if circle.intersects(box):
					over_dots.append(String(placement["name"]))
					break
	check(over_dots.is_empty(), "and none of them is drawn across a numbered dot (%s)" % str(over_dots))


## A screen resized under the map: the placement pass must not choke on a page with no room in it,
## and must letter the page again once it has one.
func test_resize() -> void:
	var screen := MetroMap.open(root, 480.0)
	screen.choose("Adly Mansour", "Helwan")
	screen.size = Vector2(1280.0, 720.0)
	var wide: Array = screen.place_labels()
	check(wide.size() > 0, "a 1280 by 720 page is lettered (%d names)" % wide.size())
	for tiny in [Vector2(1.0, 1.0), Vector2(40.0, 40.0), Vector2(0.0, 0.0)]:
		screen.size = tiny
		var placed: Array = screen.place_labels()
		var bad := 0
		for box in screen.label_boxes():
			if (box as Rect2).size.x < 0.0 or (box as Rect2).size.y < 0.0:
				bad += 1
		check(placed.is_empty() and screen.label_boxes().is_empty(), "a %s page carries no names (%d)" % [str(tiny), placed.size()])
		check(bad == 0, "and no box of a negative size (%d)" % bad)
	screen.size = Vector2(900.0, 600.0)
	var small: Array = screen.place_labels()
	var outside := 0
	for placement in small:
		if not screen.map_area().grow(1.0).encloses(screen.label_box(placement)):
			outside += 1
	check(small.size() > 0 and outside == 0, "a 900 by 600 page is lettered again, inside itself (%d names, %d outside)" % [small.size(), outside])
	check(screen.label_size() == 12, "at no less than 12 px (%d)" % screen.label_size())
	screen.size = Vector2(1280.0, 720.0)
	var again: Array = screen.place_labels()
	check(again.size() == wide.size(), "and the wide page carries what it carried before (%d of %d)" % [again.size(), wide.size()])


## The header counts stations, and the leg lines add up to the header: what a player sums on the
## panel is the number above it, on one line and across a change, in both directions.
func test_legs_add_up() -> void:
	var screen := MetroMap.open(root, 480.0)
	var pairs := [
		["Ain Shams", "Al-Shohadaa"], ["Al-Shohadaa", "Ain Shams"],
		["Adly Mansour", "Helwan"], ["Helwan", "Adly Mansour"],
	]
	for pair in pairs:
		var from_name := String(pair[0])
		var to_name := String(pair[1])
		screen.choose(from_name, to_name)
		var header := -1
		var drawn_legs: Array = []
		for row in screen.journey_rows():
			var text := String(row)
			if text.begins_with("Line ") and (text.ends_with(" station") or text.ends_with(" stations")):
				drawn_legs.append(_last_number(text))
			elif text.ends_with(" stations") and not text.begins_with("Line "):
				header = _last_number(text)
		var stops: Array = screen.journey_stations()
		var counts: Array = screen.leg_station_counts()
		check(header == stops.size(), "%s to %s: the header counts the stations the panel lists (%d)" % [from_name, to_name, header])
		check(drawn_legs.size() == counts.size() and counts.size() > 0, "%s to %s: a leg line for each leg (%d of %d)" % [from_name, to_name, drawn_legs.size(), counts.size()])
		var drawn_total := 0
		for value in drawn_legs:
			drawn_total += int(value)
		var leg_total := 0
		for value in counts:
			leg_total += int(value)
		check(drawn_total == header, "%s to %s: the leg lines add up to the header (%d)" % [from_name, to_name, drawn_total])
		check(leg_total == header, "%s to %s: and so do the legs themselves (%d)" % [from_name, to_name, leg_total])
		var hops := int(screen.plan(from_name, to_name)["stations"])
		check(hops == header - 1, "%s to %s: one station fewer hops than stations (%d)" % [from_name, to_name, hops])
		if counts.size() > 1:
			var later_adds := true
			for index in range(1, screen.leg_lines().size()):
				if not String(screen.leg_lines()[index]).contains("more station"):
					later_adds = false
			check(later_adds, "%s to %s: a later leg says what it adds (%s)" % [from_name, to_name, str(screen.leg_lines())])


## The last run of digits in a panel row, which is the number a player reads in it.
func _last_number(text: String) -> int:
	var digits := ""
	var best := ""
	for character in text:
		if "0123456789".contains(character):
			digits += character
		else:
			if digits != "":
				best = digits
			digits = ""
	if digits != "":
		best = digits
	return int(best) if best != "" else -1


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
