extends SceneTree
## Metro signage in the line colours, with the colour read from one place. 3.8.
##
##   godot --headless --path . --script res://tests/metro_signage_test.gd
##
## The map screen, the trains and the station signage have to name a line with the same colour, or
## a rider planning a trip on the map walks to a platform painted a different blue. So the colour is
## held in data/metro/lineN.json and read through MetroAlignment.line(), and this test fails if any
## script carries a copy of it, or if a station's signage disagrees with its own line file.

const LINES := ["line1", "line2", "line3"]

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== metro signage test")

	# One reader: what MetroAlignment hands out is what the line file says, for every line.
	var colours := {}
	for id in LINES:
		var path := "res://data/metro/%s.json" % id
		var file := FileAccess.open(path, FileAccess.READ)
		check(file != null, "%s: the line file opens" % id)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		check(parsed is Dictionary, "%s: the line file parses" % id)
		if not (parsed is Dictionary):
			continue
		var written := String((parsed as Dictionary).get("colour", ""))
		var read := String(MetroAlignment.line(id).get("colour", ""))
		check(written != "", "%s: the line file names a colour (%s)" % [id, written])
		check(written == read, "%s: MetroAlignment hands out the file's colour (%s of %s)" % [id, read, written])
		colours[id] = written
	check(colours.size() == LINES.size(), "all three lines carry a colour (%d)" % colours.size())

	# And no script keeps its own copy of one. A hardcoded hex is how the two drift apart.
	var scripts := _gd_files("res://scripts")
	var copies: Array = []
	for path in scripts:
		var text := FileAccess.get_file_as_string(path)
		for id in colours:
			var hex := String(colours[id]).to_lower()
			if text.to_lower().contains(hex):
				copies.append("%s carries %s" % [path, id])
	check(copies.is_empty(), "no script copies a line colour (%s)" % str(copies))

	# The two surfaces that draw the map both ask the alignment for the lines rather than the files.
	for path in ["res://scripts/ui/map_screen.gd", "res://scripts/ui/metro_map.gd"]:
		var text := FileAccess.get_file_as_string(path)
		check(text.contains("MetroAlignment.all_lines()"),
			"%s takes its lines from MetroAlignment" % path.get_file())

	# The station signage agrees with its own line, in the world that gets built.
	for id in ["downtown", "helwan"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		check(view.station_reports.size() > 0, "%s: the district has stations (%d)" % [id, view.station_reports.size()])
		var wrong := 0
		var seen := 0
		for value in view.station_reports:
			var report: Dictionary = value
			var station: Dictionary = view.metro.station_named(String(report.get("name", "")))
			if station.is_empty():
				continue
			var lines: Array = station.get("lines", [])
			if lines.is_empty():
				continue
			seen += 1
			var want := Color(String(MetroAlignment.line(String(lines[0])).get("colour", "#888888")))
			var got: Color = report.get("line_colour", Color.BLACK)
			if not got.is_equal_approx(want):
				wrong += 1
		check(seen > 0, "%s: the stations name their lines (%d)" % [id, seen])
		check(wrong == 0, "%s: every station's band is its line's colour (%d wrong)" % [id, wrong])
		# Direction boards: one per platform, in the line's colour, naming that line's termini in the
		# Arabic the roster carries for them. This is the thing a rider reads to know which way the
		# train goes, so it is asserted on the built world rather than described.
		var boards := 0
		var wrong_colour := 0
		var wrong_names := 0
		var boards_drawn := 0
		for value in view.station_reports:
			var report: Dictionary = value
			var list: Array = report.get("platform_boards", [])
			var platforms: Array = report.get("platforms", [])
			if list.size() != maxi(platforms.size(), 1):
				wrong_names += 1
			for board_value in list:
				var board: Dictionary = board_value
				boards += 1
				var line: Dictionary = MetroAlignment.line(String(board.get("line", "")))
				if not Color(str(line.get("colour", "#000000"))).is_equal_approx(board.get("colour", Color.BLACK)):
					wrong_colour += 1
				var want: Array = []
				for terminus in (line.get("termini", []) as Array):
					var ar := MetroAlignment.arabic_name(String(terminus))
					want.append(ar if ar != "" else String(terminus))
				if str(want) != str(board.get("arabic", [])):
					wrong_names += 1
		for child in view.get_children():
			if child is Label3D and String(child.name).begins_with("StationBoard_ar_"):
				boards_drawn += 1
		check(boards > 0, "%s: the stations hang direction boards over their platforms (%d)" % [id, boards])
		check(wrong_colour == 0, "%s: every board is its line's colour (%d wrong)" % [id, wrong_colour])
		check(wrong_names == 0, "%s: every board names its line's own termini (%d wrong)" % [id, wrong_names])
		check(boards_drawn == boards, "%s: every board is drawn (%d of %d)" % [id, boards_drawn, boards])

		# One board per platform, drawn once. A second copy at a wrong transform is invisible to a
		# count of names and shows up only in the frame, so the face panel is counted too.
		var faces_drawn := 0
		for child in view.get_children():
			if child is MeshInstance3D and String(child.name).begins_with("StationBoardFace_"):
				faces_drawn += 1
		check(faces_drawn == boards, "%s: each board carries exactly one face (%d faces, %d boards)" % [
			id, faces_drawn, boards])

		# The name has to sit inside the face with a margin at each end, and the lettering has to
		# carry a real contrast against the face it is painted on: a board read from across a
		# platform is only a sign if both of those hold.
		var fitted := 0
		var tight := 0
		var flat := 0
		for child in view.get_children():
			if not (child is Label3D) or not String(child.name).begins_with("StationBoard_ar_"):
				continue
			var board_label := child as Label3D
			var face_w := 0.0
			var face_h := 0.0
			var face_colour := Color.BLACK
			var ink := Color.WHITE
			for value in view.station_reports:
				for board_value in ((value as Dictionary).get("platform_boards", []) as Array):
					var board: Dictionary = board_value
					if (board["pos"] as Vector3).distance_to(board_label.position) < 0.5:
						face_w = float(board["width"])
						face_h = float(board["height"])
						face_colour = board.get("face", Color.BLACK)
						ink = board.get("ink", Color.WHITE)
			if face_w <= 0.0 or board_label.font == null:
				continue
			fitted += 1
			var size := board_label.font.get_string_size(board_label.text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, board_label.font_size)
			var drawn_w := size.x * board_label.pixel_size
			var drawn_h := size.y * board_label.pixel_size
			if drawn_w > face_w * 0.92 or drawn_h > face_h * 0.92:
				tight += 1
			if _contrast(ink, face_colour) < 4.5:
				flat += 1
		check(fitted > 0 and tight == 0,
			"%s: every board's name fits its face with a margin (%d of %d touch the border)" % [
				id, tight, fitted])
		check(flat == 0, "%s: the lettering carries contrast against the face (%d of %d flat)" % [
			id, flat, fitted])

		# And the band, the face and the kerb roundel are all on the station.
		var parts := 0
		for value in view.station_reports:
			parts += (value as Dictionary).get("parts", []).size()
		check(parts > 0, "%s: the stations build their parts (%d)" % [id, parts])
		view.queue_free()
	print("metro_signage_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _gd_files(root: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var path := root.path_join(name)
		if dir.current_is_dir():
			out.append_array(_gd_files(path))
		elif name.ends_with(".gd"):
			out.append(path)
		name = dir.get_next()
	dir.list_dir_end()
	return out


## The WCAG contrast ratio between two colours: how far apart two things a rider has to tell
## apart actually are, in numbers rather than by eye.
static func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	var hi := maxf(la, lb)
	var lo := minf(la, lb)
	return (hi + 0.05) / (lo + 0.05)


static func _luminance(c: Color) -> float:
	var lin := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * float(lin.call(c.r)) + 0.7152 * float(lin.call(c.g)) + 0.0722 * float(lin.call(c.b))
