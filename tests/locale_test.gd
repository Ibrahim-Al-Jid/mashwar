extends SceneTree
## The two languages, the table behind them and the font they are drawn in.
##
## Three things this proves rather than says: the game opens in Arabic and the theme in force at
## that moment is the Cairo face with Arabic glyphs in it, a mirrored language puts the overlay's
## lines on the right edge without moving them, and no line in the table is wider than the control
## that shows it in either language.
##   godot --headless --path . --script res://tests/locale_test.gd

const SCRIPTS := "res://scripts"
## The widest a line may be at its control's font size, by the box it has to fit in.
## Keys whose last part is chosen at run time, and the code that chooses it.
const DYNAMIC := ["stats.row.", "stats.across.", "stats.delivered.", "summary.row.", "summary.hours.", "metro.line.", "metro.noun.", "metro.changes.", "journey.row.", "journey.changes.", "journey.stations.", "board.row.", "guide.", "settings.quality.", "settings.language.", "vehicle."]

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
	# A phone held sideways is the box these strings have to fit in.
	root.size = Vector2i(1280, 720)
	await process_frame
	print("== locale test")
	Locale.reset()
	var locale := Locale.shared()
	check(locale.language == "ar", "the game opens in Arabic (%s)" % locale.language)
	check(TranslationServer.get_locale() == "ar", "and the layout is told so (%s)" % TranslationServer.get_locale())
	check(locale.is_rtl(), "Arabic runs right to left")

	test_font(locale)
	test_table(locale)
	test_asks(locale)
	test_game_lines(locale)
	test_generated_cargo(locale)
	test_fallback(locale)
	await test_mirroring(locale)
	test_widths(locale)
	await test_screens(locale)
	print("== locale test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The theme in force at boot is the Cairo face, and that face has the letters Arabic needs.
func test_font(locale: Locale) -> void:
	var theme: Theme = root.theme
	check(theme != null, "the root window carries a theme")
	var font: Font = theme.default_font if theme != null else null
	check(font != null, "the theme carries a font")
	check(font != null and font.resource_path.ends_with("assets/fonts/Cairo.ttf"),
		"and it is the Cairo face, not the engine's built-in one (%s)" % (font.resource_path if font != null else "none"))
	var letters := ["ب", "ش", "و", "ا", "ر", "ة", "،", "0", "A"]
	var missing: Array[String] = []
	for letter in letters:
		if font == null or not font.has_char(letter.unicode_at(0)):
			missing.append(letter)
	check(missing.is_empty(), "the face has the Arabic letters the table uses (%s)" % ("all of them" if missing.is_empty() else str(missing)))
	# The overlay and the board sit under a CanvasLayer, where the root theme does not reach.
	var hud := Hud.new()
	root.add_child(hud)
	var board := JobBoard.open(root, {"cargo_name": "x"})
	var stray: Array[String] = []
	for holder in [hud, board]:
		for child in holder.get_children():
			if child is Label and (child as Label).get_theme_font("font").resource_path != Locale.FONT_PATH:
				stray.append(str(holder.name))
	check(stray.is_empty(), "and the overlay and the board draw in it too, not the fallback (%s)" % ("all of them" if stray.is_empty() else str(stray)))
	hud.queue_free()
	board.queue_free()
	check(locale.text_width("مشوار", 22) > 0.0, "and an Arabic word measures wider than nothing (%.1f px)" % locale.text_width("مشوار", 22))


## Every key has words in both languages, and no row is half written.
func test_table(locale: Locale) -> void:
	var keys := locale.keys()
	check(keys.size() >= 80, "the table carries the screens' words (%d keys)" % keys.size())
	var half: Array[String] = []
	var blank: Array[String] = []
	for key in keys:
		if locale.languages_for(key).size() != Locale.LANGUAGES.size():
			half.append(key)
		for code in Locale.LANGUAGES:
			if locale.t_language(key, code).strip_edges() == "":
				blank.append("%s (%s)" % [key, code])
	check(half.is_empty(), "every key is in both languages (%s)" % ("all of them" if half.is_empty() else str(half.slice(0, 6))))
	check(blank.is_empty(), "and no line is empty (%s)" % ("none" if blank.is_empty() else str(blank.slice(0, 6))))
	var sorted := keys.duplicate()
	sorted.sort()
	check(sorted == keys, "the keys come back in one order, so a diff reads")


## The code asks for keys the table has, and the table holds no row nothing asks for.
func test_asks(locale: Locale) -> void:
	var bad_names: Array[String] = []
	var code := _all_scripts()
	var asked := _asked_keys(code)
	check(asked.size() >= 40, "the scripts ask for their words by key (%d of them)" % asked.size())
	var unknown: Array[String] = []
	for key in asked:
		if locale.has(key) or DYNAMIC.has(key):
			continue
		unknown.append(key)
	check(unknown.is_empty(), "every key the scripts ask for is in the table (%s)" % ("all of them" if unknown.is_empty() else str(unknown)))

	# The three families whose last part is chosen at run time: the words have to exist for every
	# value the code can choose, not only for the one a test happened to walk.
	var generated: Array[String] = []
	for row in JobBoard.ROW_ORDER:
		generated.append("board.row." + String(row))
	for key in JourneyPlanner.ROW_ORDER:
		generated.append("journey.row." + String(key))
	for family in ["journey.changes.", "journey.stations.", "metro.changes.", "metro.noun.", "stats.across.", "stats.delivered."]:
		for form in ["one", "two", "many"]:
			generated.append(family + form)
	for line_id in ["1", "2", "3"]:
		generated.append("metro.line." + line_id)
	for form in ["one", "two", "many"]:
		generated.append("summary.hours." + form)
	for row in StatsScreen.ROW_ORDER:
		generated.append("stats.row." + String(row))
	for row in DaySummary.ROW_ORDER:
		generated.append("summary.row." + String(row))
	for step in Onboarding.STEPS:
		generated.append("guide." + String(step))
	for name in Settings.QUALITY_NAMES:
		generated.append("settings.quality." + String(name).to_lower())
	for code_name in Locale.LANGUAGES:
		generated.append("settings.language." + String(code_name))
	var gaps: Array[String] = []
	for key in generated:
		if not locale.has(key):
			gaps.append(key)
	check(gaps.is_empty(), "and the rows it builds at run time all exist (%d checked, %s)" % [generated.size(), "none missing" if gaps.is_empty() else str(gaps)])

	# Every district the game has a data file for has a name in both languages.
	for vehicle_id in ["motorcycle", "tuk_tuk", "microbus"]:
		if locale.languages_for("vehicle." + vehicle_id).size() != Locale.LANGUAGES.size():
			bad_names.append("vehicle." + vehicle_id)
	for upgrade_id in Upgrades.ids():
		if locale.languages_for("upgrade." + String(upgrade_id)).size() != Locale.LANGUAGES.size():
			bad_names.append("upgrade." + String(upgrade_id))
	check(bad_names.is_empty(), "every vehicle and every upgrade has a name in both languages (%s)" % ("all of them" if bad_names.is_empty() else str(bad_names)))
	var nameless: Array[String] = []
	var dir := DirAccess.open("res://data/districts")
	for file in dir.get_files():
		if file.ends_with(".json"):
			var id := file.trim_suffix(".json")
			if locale.languages_for("district." + id).size() != Locale.LANGUAGES.size():
				nameless.append(id)
	check(nameless.is_empty(), "every district has a name in both languages (%s)" % ("all of them" if nameless.is_empty() else str(nameless)))
	var unused: Array[String] = []
	var waiting := 0
	for key in locale.keys():
		if _is_asked(code, key):
			continue
		# The in-game lines are asked for by scripts/main.gd, which lane A owns and has not yet
		# switched over; they are counted, not hidden, and the format check below still runs them.
		if key.begins_with("district.") or key.begins_with("vehicle.") or key.begins_with("upgrade."):
			continue
		if key.begins_with("game."):
			waiting += 1
			continue
		unused.append(key)
	print("note  %d game.* rows wait for main.gd to ask for them" % waiting)
	check(unused.is_empty(), "and the table holds no row nothing asks for (%s)" % ("none" if unused.is_empty() else str(unused.slice(0, 8))))


## Every in-game line fills with the arguments main.gd will give it, in both languages, and the
## filled line carries each value: a row with the wrong number of slots is an error at runtime.
func test_game_lines(locale: Locale) -> void:
	var cases := {
		"game.tank_full": [], "game.repair.short": [120, 85], "game.repair.done": [120],
		"game.rest.none": [], "game.rest.too_early": [4, 4], "game.tow": ["x", 90],
		"game.job.offer": ["Fruit", 800, 85], "game.job.collect": ["Fruit", 640, "4:10 left"],
		"game.job.deliver": [300, "4:10 left"], "game.job.none": [], "game.time_left": [4, 5],
		"game.delivered": [85], "game.refused.slots": ["Fruit", 3, 2],
		"game.status": ["07:00", "Tuk-tuk", 62.0, 94.0, "", ""], "game.status.cargo": [98.0],
		"game.status.repair": [40],
	}
	var bad: Array[String] = []
	for code in Locale.LANGUAGES:
		locale.set_language(code)
		for key in cases:
			var args: Array = cases[key]
			var out := locale.tf(key, args) if not args.is_empty() else locale.t(key)
			if out.strip_edges() == "" or out.contains("%"  + "d") or out.contains("%s"):
				bad.append("%s (%s)" % [key, code])
			for a in args:
				if a is int and not out.contains(str(a)) and not (a is int and str(a) == "0"):
					bad.append("%s lost %s (%s)" % [key, str(a), code])
	locale.set_language("ar")
	check(bad.is_empty(), "every in-game line fills with its arguments in both languages (%d lines, %s)" % [cases.size(), "all of them" if bad.is_empty() else str(bad.slice(0, 5))])


func test_generated_cargo(locale: Locale) -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cargo.json"))
	for cargo in table["cargo"]:
		var job := Job.new()
		job.cargo = cargo
		locale.set_language("en")
		check(job.cargo_name() == str(cargo["name"]), "English cargo title retains its name: %s" % cargo["id"])
		locale.set_language("ar")
		var line := locale.tf("game.job.offer", [job.cargo_name(), 471, 37])
		check(not line.contains(str(cargo["name"])) and line.contains("471 م") and line.contains("37 ج.م"),
			"Arabic cargo, distance and payout keep their meaning and numbers: %s" % cargo["id"])


## A key that is not in the table is a fault that is recorded, not a blank on the screen.
func test_fallback(locale: Locale) -> void:
	locale.clear_missed()
	var words := locale.t("board.row.nowhere")
	check(words == "board.row.nowhere", "an unknown key reads as the key itself (%s)" % words)
	check(locale.missed().size() == 1, "and the miss is recorded (%d)" % locale.missed().size())
	check(locale.tf("hud.money", ["1,200"]).contains("1,200"),
		"a filled line keeps the values it was given")
	locale.clear_missed()
	check(locale.missed().is_empty(), "and the record can be cleared")


## A mirrored language puts the overlay's lines on the right edge; nothing moves, only the side
## they are read from.
func test_mirroring(locale: Locale) -> void:
	var hud := Hud.new()
	root.add_child(hud)
	await process_frame
	var wide := root.size.x
	hud.set_info("عين شمس", 40, 12450, 3)
	await process_frame
	var right: Array[String] = []
	var spans: Array[String] = []
	for child in hud.get_children():
		if not (child is Label):
			continue
		var label := child as Label
		if label.horizontal_alignment != HORIZONTAL_ALIGNMENT_RIGHT:
			right.append(label.text.substr(0, 12))
		if absf(label.offset_left - Hud.MARGIN) > 0.5 or absf(label.offset_right + Hud.MARGIN) > 0.5:
			spans.append(label.text.substr(0, 12))
	check(right.is_empty(), "in Arabic every line is read from the right (%s)" % ("all of them" if right.is_empty() else str(right)))
	check(spans.is_empty(), "and every line spans the screen minus its margin (%s)" % ("all of them" if spans.is_empty() else str(spans)))
	# The overlay is a game HUD now, not a block of lines: the balance is its own chip and the
	# objective its own card, so what is asserted is that the money still reads and that both the
	# chip and the card are read from the right in Arabic.
	var money := _label_with(hud, "12,450")
	check(money != null, "the balance is on the HUD (%s)" % (money.text if money != null else "none"))
	check(money != null and money.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
		"and it is read from the right in Arabic")
	hud.set_job("توصيل: صناديق مياه")
	await process_frame
	var objective := _label_with(hud, "توصيل")
	check(objective != null, "the objective is on the HUD (%s)" % (objective.text if objective != null else "none"))
	check(objective != null and objective.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
		"and it is read from the right too")
	check(wide > 0.0, "the window has a width to mirror against (%.0f px)" % wide)

	locale.set_language("en")
	await process_frame
	var left: Array[String] = []
	for label in _all_labels(hud):
		if (label as Label).horizontal_alignment != HORIZONTAL_ALIGNMENT_LEFT:
			left.append((label as Label).text.substr(0, 12))
	check(left.is_empty(), "in English every line is read from the left (%s)" % ("all of them" if left.is_empty() else str(left)))
	check(_label_with(hud, "12,450") != null, "and the balance is still on the HUD in English")
	locale.set_language("ar")
	hud.queue_free()
	await process_frame


## No line that cannot wrap is wider than the box it is drawn in, in either language. The
## descriptive lines that wrap are not measured here: they are wrapped, and the screens' own check
## below measures what the wrapping leaves.
func test_widths(locale: Locale) -> void:
	var was := locale.language
	var screen := root.get_visible_rect().size.x
	check(screen > 300.0, "the window has a width to fit against (%.0f px)" % screen)
	var over: Array[String] = []
	var measured := 0
	for code in Locale.LANGUAGES:
		locale.set_language(code)
		for spec in _specs(locale, screen):
			var words := String(spec["text"])
			var width := locale.text_width(words, int(spec["size"]))
			measured += 1
			if width > float(spec["limit"]):
				over.append("%s (%s) %.0f > %.0f" % [spec["key"], code, width, float(spec["limit"])])
	check(over.is_empty(), "every line that cannot wrap fits its box in both languages (%d lines, %s)" % [measured, "all of them" if over.is_empty() else str(over.slice(0, 6))])
	locale.set_language(was)


## The two phase-8 screens built in Arabic: nothing that cannot wrap is drawn wider than the box
## it sits in, which is what a clipped string looks like before a player sees it.
func test_screens(locale: Locale) -> void:
	locale.set_language("ar")
	var store := Settings.new()
	store.language = "ar"
	var screen := SettingsScreen.open(root, store, null, null)
	await process_frame
	await process_frame
	var clipped := _clipped(screen)
	check(clipped.is_empty(), "the settings screen clips nothing in Arabic (%s)" % ("nothing" if clipped.is_empty() else str(clipped.slice(0, 6))))
	check(screen.content_height() <= screen.size.y or screen.scrolls(),
		"and its rows fit or scroll rather than run off the bottom (%.0f of %.0f px)" % [screen.content_height(), screen.size.y])
	check(screen.language_text() == "العربية", "and it reads the language it is in (%s)" % screen.language_text())
	var next := screen.cycle_language()
	check(next == "en", "pressing it moves to the other language (%s)" % next)
	await process_frame
	check(screen.language_text() == "English", "and the row reads the one now in force (%s)" % screen.language_text())
	check(store.language == "en", "and the store keeps it (%s)" % store.language)
	screen.close()
	await process_frame

	locale.set_language("ar")
	var board := JobBoard.open(root, {
		"cargo_name": "Fruit crates", "pickup": "El Baraka", "pickup_district": "Ain Shams",
		"drop": "El Nasr", "drop_district": "Matariya", "distance_km": 4.2, "fee_egp": 85.0,
		"minutes": 12.0, "slots": 2, "fragile": true, "metro_leg": true,
	})
	await process_frame
	await process_frame
	var board_clipped := _clipped(board)
	check(board_clipped.is_empty(), "the job board clips nothing in Arabic (%s)" % ("nothing" if board_clipped.is_empty() else str(board_clipped.slice(0, 6))))
	check(board.row_text("fee") == "85 ج.م", "and its money reads in Arabic (%s)" % board.row_text("fee"))
	check(board.row_text("cargo_hold") == "مكانين، قابل للكسر", "and the cargo line too (%s)" % board.row_text("cargo_hold"))
	board.close()
	await process_frame

	locale.set_language("ar")
	var day := DaySummary.new()
	root.add_child(day)
	day.show_summary({"day": 2, "started_at": "07:00", "ended_at": "00:00", "game_hours": 17.0,
		"deliveries": 6, "distance_km": 21.4, "earned": 930.04, "spent": 168.72, "net": 761.32,
		"reputation_change": 3, "reputation_by_district": {"matariya": 3}},
		{"next": "el_marg", "remaining": 4})
	await process_frame
	await process_frame
	check(day.get_rect().size == root.get_visible_rect().size, "the day summary fills the screen in Arabic (%s against %s)" % [day.get_rect().size, root.get_visible_rect().size])
	var half := root.get_visible_rect().size.x * 0.5
	var panel_middle := day.get_panel_rect().get_center().x
	check(absf(panel_middle - half) < 8.0, "the day summary's panel is centred on the screen (%.1f against %.1f)" % [panel_middle, half])
	var day_clipped := _clipped(day)
	check(day_clipped.is_empty(), "the day summary clips nothing in Arabic (%s)" % ("nothing" if day_clipped.is_empty() else str(day_clipped.slice(0, 6))))
	check(day.row_text("earned").replace("\u2066", "").replace("\u2069", "") == "930.04 ج.م", "and its money reads in Arabic (%s)" % day.row_text("earned"))
	var owed := locale.money("-", 1520, 52)
	check(owed.contains("\u2066-1520.52\u2069"), "a negative amount keeps its sign in front of the digits (%s)" % owed)
	check(locale.t_language("summary.money", "en").contains("%s"), "and the row takes the finished number, so the sign cannot drift")
	locale.set_language("en")
	check(locale.money("-", 1520, 52) == "EGP -1520.52", "the English reads the same way (%s)" % locale.money("-", 1520, 52))
	locale.set_language("ar")
	check(locale.station("El Marg") == "المرج", "and every metro station it can name comes back in Arabic (%s)" % locale.station("El Marg"))
	var unnamed: Array[String] = []
	for name in MetroMap.station_list():
		if locale.station(String(name["name"])) == String(name["name"]):
			unnamed.append(String(name["name"]))
	check(unnamed.is_empty(), "and none of the 89 stations is left in Latin (%s)" % ("none" if unnamed.is_empty() else str(unnamed.slice(0, 5))))
	check(locale.tf(locale.count_key("summary.hours.", 3.0), ["3"]) == "3 ساعات لعب", "and three hours takes the plural (%s)" % locale.tf(locale.count_key("summary.hours.", 3.0), ["3"]))
	check(locale.tf(locale.count_key("summary.hours.", 17.0), ["17"]) == "17 ساعة لعب", "and seventeen the singular (%s)" % locale.tf(locale.count_key("summary.hours.", 17.0), ["17"]))
	check(locale.tf(locale.count_key("summary.hours.", 2.0), ["2"]) == "ساعتان", "and two the dual (%s)" % locale.tf(locale.count_key("summary.hours.", 2.0), ["2"]))
	check(day.row_text("next") == "المرج والمرج الجديدة، النقاط المتبقية: 4", "and the next district line is in Arabic (%s)" % day.row_text("next"))
	day.queue_free()
	await process_frame

	locale.set_language("ar")
	var shop_state := GameState.new()
	shop_state.money = 5000.0
	var garage := GarageScreen.open(root, shop_state, UpgradeLevels.new(), ["motorcycle", "tuk_tuk", "microbus"])
	await process_frame
	await process_frame
	check(garage.get_rect().size == root.get_visible_rect().size, "the garage fills the screen in Arabic (%s against %s)" % [garage.get_rect().size, root.get_visible_rect().size])
	var garage_clipped := _clipped(garage)
	check(garage_clipped.is_empty(), "the garage clips nothing in Arabic (%s)" % ("nothing" if garage_clipped.is_empty() else str(garage_clipped.slice(0, 6))))
	var names: Array[String] = []
	for card in garage.cards():
		names.append(String(card["name"]))
	check(names == ["موتوسيكل", "توك توك", "ميكروباص"], "and its vehicles are named in Arabic (%s)" % str(names))
	check(garage.rows()["engine"]["name"] == "ضبط المحرك", "and its upgrades too (%s)" % str(garage.rows()["engine"]["name"]))
	garage.queue_free()
	await process_frame


## Every label and button whose text cannot wrap, and the ones drawn wider than the box they sit
## in, as "the words (needed of had)".
func _clipped(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child in node.get_children():
		if child is Label:
			var label := child as Label
			if label.autowrap_mode == TextServer.AUTOWRAP_OFF and label.get_minimum_size().x > label.size.x + 0.5:
				out.append("%s (%.0f of %.0f)" % [label.text.substr(0, 18), label.get_minimum_size().x, label.size.x])
		elif child is Button:
			var button := child as Button
			if button.get_minimum_size().x > button.size.x + 0.5:
				out.append("%s (%.0f of %.0f)" % [button.text.substr(0, 18), button.get_minimum_size().x, button.size.x])
		out.append_array(_clipped(child))
	return out


## The lines that cannot wrap, with the words they will actually show and the box they have to fit.
func _specs(locale: Locale, screen: float) -> Array:
	var out: Array = []
	# The menu and the pause panel grow to fit their widest line, so the box they have to stay
	# inside is the screen; the board's grid and the settings buttons sit in fixed panels, which is
	# where a line that is too long actually gets clipped.
	var room := screen - 2.0 * Hud.MARGIN
	var fixed := [
		["menu.title", 64, room], ["menu.premise", 18, room], ["menu.continue", 22, room],
		["menu.new_game", 22, room], ["menu.settings", 22, room], ["menu.quit", 22, room],
		["pause.title", 34, room], ["pause.resume", 22, room], ["pause.board", 22, room],
		["pause.map", 22, room], ["pause.settings", 22, room], ["pause.quit", 22, room],
		["board.take", 20, 180.0], ["board.leave", 20, 180.0], ["board.empty", 16, 220.0],
		["board.unknown", 16, 220.0], ["board.note.none", 16, 220.0], ["board.note.metro", 16, 220.0],
		["board.value.distance", 18, 220.0], ["board.value.minutes", 18, 220.0],
		["settings.back", 21, 420.0], ["settings.language.en", 21, 300.0], ["settings.language.ar", 21, 300.0],
	]
	for key in JobBoard.ROW_ORDER:
		fixed.append(["board.row." + String(key), 16, 220.0])
	for row in fixed:
		out.append({"key": row[0], "text": locale.t(String(row[0])), "size": row[1], "limit": row[2]})
	# The hint and the guide share the overlay's bottom line, which is the width of the screen.
	out.append({"key": "hud.hint.drive", "text": locale.t("hud.hint.drive"), "size": 16, "limit": screen - 2.0 * Hud.MARGIN})
	for step in Onboarding.STEPS:
		var key := "guide." + String(step)
		out.append({"key": key, "text": locale.t(key), "size": 16, "limit": screen - 2.0 * Hud.MARGIN})
	# The settings buttons carry a value, so the longest value each one can carry is the measurement.
	var carried := {
		"settings.clock.button": ["settings.clock.game", "settings.clock.phone"],
		"settings.sound.button": ["settings.sound.on", "settings.sound.off"],
		"settings.quality.button": ["settings.quality.low", "settings.quality.medium", "settings.quality.high", "settings.quality.auto"],
		"settings.controls.button": [],
		"settings.steering.button": ["settings.steering.inverted", "settings.steering.normal"],
		"settings.vibration.button": ["settings.vibration.on", "settings.vibration.off"],
		"settings.language.button": ["settings.language.en", "settings.language.ar"],
	}
	for key in carried:
		var longest := "gamepad"
		for option in carried[key]:
			if locale.t(String(option)).length() > longest.length():
				longest = locale.t(String(option))
		out.append({"key": key, "text": locale.tf(key, [longest]), "size": 21, "limit": 300.0})
	return out


func _label_named(hud: Hud, index: int) -> Label:
	var labels: Array[Label] = []
	for child in hud.get_children():
		if child is Label:
			labels.append(child as Label)
	return labels[index] if index < labels.size() else null


## Every script's text in one string, so a key can be looked for the way the code writes it.
func _all_scripts() -> String:
	var out := ""
	for path in _gd_files(SCRIPTS):
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		out += file.get_as_text()
		file.close()
	return out


func _gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for name in dir.get_files():
		if name.ends_with(".gd"):
			out.append(dir_path.path_join(name))
	for sub in dir.get_directories():
		out.append_array(_gd_files(dir_path.path_join(sub)))
	return out


## The keys written as literals in t() and tf() calls.
func _asked_keys(code: String) -> Array[String]:
	var out: Array[String] = []
	var regex := RegEx.new()
	regex.compile("\\bt(?:f)?\\(\"([a-z0-9_.]+)\"")
	for found in regex.search_all(code):
		var key := found.get_string(1)
		if not out.has(key):
			out.append(key)
	return out


func _is_asked(code: String, key: String) -> bool:
	if code.contains("\"%s\"" % key):
		return true
	for prefix in DYNAMIC:
		if key.begins_with(prefix) and code.contains("\"%s\"" % prefix):
			return true
	return false


## The label whose text contains a fragment, at any depth: the overlay's readings live inside panels.
func _label_with(node: Node, fragment: String) -> Label:
	for label in _all_labels(node):
		if (label as Label).text.contains(fragment):
			return label as Label
	return null


func _all_labels(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Label:
			out.append(child)
		out.append_array(_all_labels(child))
	return out
