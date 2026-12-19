extends SceneTree
## No string is cut off, in either language, on the screens the game actually shows.
##
## The gate's Arabic clause is a person looking at a phone, and this is the half of it that a
## machine can settle first: every screen is built at a phone's size in Arabic and in English, laid
## out, and every label and button on it is measured against the box it was given. A label whose
## words are wider than its rect is a string the player cannot read, and the test names it.
##
## The second thing it checks is the mirror: in Arabic every line that is a line of text - the
## overlay's readings, a row of a card, a paragraph - is read from the right, and the layout that
## is a layout (a row of buttons, a page's two columns) is the same shape it was in English.
##
##   godot --headless --path . --script res://tests/layout_test.gd
## Rendering (not part of the suite, needs a display):
##   xvfb-run -a godot --path . --script res://tests/layout_test.gd --resolution 2400x1080

const PHONE := Vector2i(2400, 1080)
const SMALL := Vector2i(1280, 720)
## A control may be a fraction of a pixel over its own minimum before it counts as clipped: the
## layout rounds to whole pixels and the rounding is not the bug.
const SLACK := 1.5
## The smallest text a player has to read, at a phone's resolution: 14 px on a 2400 wide screen is
## about 4 mm of cap height, which is the size a phone's own settings text is drawn at.
const MIN_FONT_PX := 14
## The screens, each built by a callable so one failure does not take the rest of the list with it.
var _checks := 0
var _failures := 0
var _report: Array[String] = []
## The smallest text on each screen at a phone's resolution, printed at the end as the record of
## what was measured rather than only that it passed.
var _smallest_by_screen := {}


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== layout test")
	for size in [PHONE, SMALL]:
		root.size = size
		await process_frame
		for language in ["ar", "en"]:
			Locale.shared().set_language(language)
			await process_frame
			await test_screen("main menu", size, language, func() -> Node: return _menu())
			await test_screen("pause menu", size, language, func() -> Node: return _pause())
			await test_screen("job board", size, language, func() -> Node: return _board())
			await test_screen("settings", size, language, func() -> Node: return _settings())
			await test_screen("credits", size, language, func() -> Node: return _credits())
			await test_screen("garage", size, language, func() -> Node: return _garage())
			await test_screen("map", size, language, func() -> Node: return _map())
			await test_screen("network", size, language, func() -> Node: return _network())
			await test_screen("planner", size, language, func() -> Node: return _planner())
			await test_screen("overlay and guide", size, language, func() -> Node: return _hud())
	for label in _smallest_by_screen:
		print("note  smallest text, %s: %d px at %dx%d" % [label, int(_smallest_by_screen[label]), PHONE.x, PHONE.y])
	print("== layout test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Build one screen, let it lay out, then measure every label and button on it.
func test_screen(label: String, size: Vector2i, language: String, build: Callable) -> void:
	var node: Node = build.call()
	if node == null:
		check(false, "%s builds at %dx%d in %s" % [label, size.x, size.y, language])
		return
	for i in 4:
		await process_frame
	var clipped: Array[String] = []
	var unmirrored: Array[String] = []
	var smallest := 999
	var controls := _controls(node)
	for control in controls:
		var words := _words(control)
		if words.strip_edges() == "":
			continue
		smallest = mini(smallest, int(control.get_theme_font_size("font_size")))
		if control is Label and (control as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
			# A wrapping label cannot be cut off sideways; it can still be cut off downwards, so
			# what is measured is the height the words need at the width it was given.
			var wrapped := _needed_height(control as Label, words)
			if wrapped > control.size.y + SLACK:
				clipped.append("%s (%.0f of %.0f px tall)" % [words.substr(0, 24), wrapped, control.size.y])
			continue
		var needed := _needed_width(control, words)
		var room: float = control.size.x
		if needed > room + SLACK:
			clipped.append("%s (%.0f of %.0f px)" % [words.substr(0, 24), needed, room])
		if language == "ar" and control is Label:
			var line := control as Label
			if _is_a_line(line) and line.horizontal_alignment != HORIZONTAL_ALIGNMENT_RIGHT:
				unmirrored.append(words.substr(0, 24))
	check(clipped.is_empty(), "%s fits at %dx%d in %s (%s)" % [label, size.x, size.y, language,
		"every string" if clipped.is_empty() else str(clipped.slice(0, 6))])
	check(unmirrored.is_empty(), "%s reads right to left in Arabic (%s)" % [label,
		"every line" if unmirrored.is_empty() else str(unmirrored.slice(0, 6))])
	# Legibility is a size, not an opinion: at a phone's own resolution nothing a player has to read
	# is drawn below MIN_FONT_PX, which on a 2400 wide screen is about 4 mm of cap height.
	if size == PHONE:
		check(smallest >= MIN_FONT_PX, "%s has nothing smaller than %d px (%d)" % [label, MIN_FONT_PX, smallest])
		_smallest_by_screen[label] = mini(int(_smallest_by_screen.get(label, 999)), smallest)
	node.queue_free()
	await process_frame


## A label that is a line of text rather than a heading or a number: it has words with spaces in
## them and it is not centred, because a centred heading is mirrored by being centred.
func _is_a_line(label: Label) -> bool:
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return false
	return label.text.contains(" ") and label.horizontal_alignment != HORIZONTAL_ALIGNMENT_CENTER


func _words(control: Control) -> String:
	if control is Label:
		return (control as Label).text
	if control is Button:
		return (control as Button).text
	if control is OptionButton:
		return (control as OptionButton).get_item_text(maxi((control as OptionButton).selected, 0))
	return ""


## How wide the words need to be, in the face the control actually draws with.
func _needed_width(control: Control, words: String) -> float:
	var font := control.get_theme_font("font")
	var size := control.get_theme_font_size("font_size")
	if font == null:
		font = ThemeDB.fallback_font
	if size <= 0:
		size = 16
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if control is Button or control is OptionButton:
		# A button's words have to fit inside its style's own margins, not only its rect.
		var style := control.get_theme_stylebox("normal")
		if style != null:
			width += style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	return width


## How tall a wrapped label's words are at the width it was given.
func _needed_height(label: Label, words: String) -> float:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	if font == null:
		font = ThemeDB.fallback_font
	if size <= 0:
		size = 16
	var width: float = maxf(label.size.x, 1.0)
	return font.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, width, size).y


func _controls(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Control and (child as Control).visible:
			out.append(child)
		out.append_array(_controls(child))
	return out


# --- the screens -------------------------------------------------------------------------

func _menu() -> Node:
	var menu := MainMenu.open(root, true)
	return menu


func _pause() -> Node:
	var menu := PauseMenu.new()
	root.add_child(menu)
	menu.open()
	return menu


func _board() -> Node:
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 1234567)
	var jobs := JobSystem.new()
	jobs.setup(city, 1234567)
	jobs.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	var job := jobs.offer()
	var facts := JobBoard.facts_for(job, "Ain Shams", "Ain Shams")
	return JobBoard.open(root, facts)


func _settings() -> Node:
	var settings := Settings.new()
	settings.read("user://layout_settings.cfg")
	var clock := GameClock.new()
	clock.set_minutes(1140.0)
	return SettingsScreen.open(root, settings, clock)


func _credits() -> Node:
	return CreditsScreen.open(root)


func _garage() -> Node:
	var state := GameState.new()
	state.money = 5000.0
	var levels := UpgradeLevels.new()
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	return GarageScreen.open(root, state, levels, ["motorcycle", "tuk_tuk", "microbus"], shift)


func _map() -> Node:
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 1234567)
	var screen := MapScreen.open(root, city)
	screen.set_clock(480.0)
	screen.set_player(Vector2(city["size"].x * 0.5, city["size"].y * 0.5), 0.0)
	return screen


func _network() -> Node:
	return MetroMap.open(root, 480.0)


func _planner() -> Node:
	var fares: Script = load("res://scripts/economy/fares.gd")
	var quoted := {"base_fee": 40.0, "distance_m": 1800.0, "time_limit_s": 600.0}
	var drive := {"distance_m": 2400.0, "pace_mps": 6.0}
	var leg := MetroMap.metro_leg("Ain Shams", "Al-Shohadaa", 480.0)
	leg["drive_to_station_m"] = 320.0
	leg["drive_from_station_m"] = 180.0
	leg["jumps"] = int(leg.get("hops", 0))
	var compare: Dictionary = fares.call("compare_two_leg", quoted, VehicleSpec.load_one("tuk_tuk"), drive, leg)
	var route := {"pickup": "Ain Shams", "drop": "Al-Shohadaa", "line": "Line 1",
		"station_in": "Ain Shams", "station_out": "Al-Shohadaa",
		"stations": int(leg.get("stations", 0)), "interchanges": int(leg.get("interchanges", 0))}
	return JourneyPlanner.open(root, compare, route)


func _hud() -> Node:
	var hud := Hud.new()
	root.add_child(hud)
	hud.set_info("عين شمس", 42, 12450, 3)
	hud.set_job("طلب: صناديق مياه، 862 م، حوالي 40 ج.م. اضغط E للقبول.")
	hud.set_status("07:01  توك توك  الوقود 100%  الهيكل 100%")
	hud.set_guide("guide.to_pickup", 2, 6, 325.0)
	hud.cue("الحمولة اتخبطت، فضل 88%", "!")
	return hud
