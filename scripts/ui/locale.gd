class_name Locale
extends RefCounted
## The game's two languages, in one table beside the code: English and Arabic, keyed by what the
## string is for rather than by the words.
##
## A screen asks for a key and gets the words in the language the player chose. Nothing in here
## decides what a screen looks like: the language is set once, the containers are told so they
## mirror themselves, and the font is put on the root window so Arabic has glyphs to draw with.
##
## A key that is not in the table is a fault, not a shrug: the fallback is the English line where
## there is one, the key itself where there is not, and either way the miss is recorded so a test
## can say the table and the code have drifted apart instead of a player reading "board.row.fee".

signal changed(language: String)

const LANGUAGES := ["en", "ar"]
## The languages the layout runs right to left for. Arabic is the only one today.
const RIGHT_TO_LEFT := ["ar"]
const FALLBACK := "en"
## The language the game opens in. Arabic is the default; English is a choice in the settings.
const DEFAULT := "ar"

const TABLE_PATH := "res://data/locale/%s.csv"
## Cairo carries both scripts, so one font draws the Arabic and the Latin under it.
const FONT_PATH := "res://assets/fonts/Cairo.ttf"

static var _instance: Locale

var language := DEFAULT

## key -> {language: words}, so a language with no line for a key falls back rather than blanks.
var _strings := {}
## Every key asked for that the table could not answer, as "key (language)".
var _missed: Array[String] = []
var _stations: Dictionary = {}
var _font: Font = null


## The one table the game reads from. Built and loaded on first use, so a headless test and the
## running game read the same rows.
static func shared() -> Locale:
	if _instance == null:
		_instance = Locale.new()
		_instance.load_tables()
		_instance.set_language(DEFAULT)
	return _instance


## Throw the table away, for a test that wants to start from nothing.
static func reset() -> void:
	_instance = null


func load_tables() -> void:
	_strings.clear()
	for code in LANGUAGES:
		var path := TABLE_PATH % code
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_error("Locale: cannot read %s" % path)
			continue
		var header := file.get_csv_line()
		if header.size() < 2 or header[0].strip_edges() != "key":
			push_error("Locale: %s does not start with a key,<language> header" % path)
		while not file.eof_reached():
			var row := file.get_csv_line()
			if row.size() < 2:
				continue
			var key := row[0].strip_edges()
			if key == "" or key.begins_with("#"):
				continue
			if not _strings.has(key):
				_strings[key] = {}
			_strings[key][code] = row[1]
		file.close()


## The words for a key in the language the player chose. A missing translation reads as the
## English line and a missing key reads as the key, and both are remembered rather than hidden.
func t(key: String) -> String:
	var entry: Dictionary = _strings.get(key, {})
	if entry.has(language):
		return String(entry[language])
	_missed.append("%s (%s)" % [key, language])
	if entry.has(FALLBACK):
		return String(entry[FALLBACK])
	return key


## An amount of money with its sign in front of the digits. In Arabic the number is isolated as one
## left-to-right run, because otherwise the bidi order moves a leading minus to the far side of the
## digits and "minus 1520.52" reads as a range.
func money(sign_text: String, whole: int, cents: int) -> String:
	var number := "%s%d.%02d" % [sign_text, whole, cents]
	if language == "ar":
		number = "\u2066" + number + "\u2069"
	return tf("summary.money", [number])


## A metro station's name in the language in force. The station files carry both spellings, so
## this reads them rather than keeping a second list that could drift.
func station(name: String) -> String:
	if _stations.is_empty():
		_load_stations()
	if language != "ar":
		return name
	return String(_stations.get(name, name))


## A line's name ("Line 1") in the language in force, from its id.
func station_line(id: String) -> String:
	# The line files key their lines "line1" and the map keys them "1"; both name the same row.
	var key := "metro.line." + id.trim_prefix("line")
	if has(key):
		return t(key)
	_missed.append("%s (%s)" % [key, language])
	return "Line " + id


func _load_stations() -> void:
	_stations[""] = ""
	var file := FileAccess.open("res://data/metro/stations-geo.json", FileAccess.READ)
	if file == null:
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not (data is Dictionary):
		return
	var lines: Variant = (data as Dictionary).get("lines", {})
	var entries: Array = []
	if lines is Array:
		entries = lines
	elif lines is Dictionary:
		entries = (lines as Dictionary).values()
	for line in entries:
		if not (line is Dictionary):
			continue
		for entry in (line as Dictionary).get("stations", []):
			if not (entry is Dictionary):
				continue
			var latin := str((entry as Dictionary).get("name", ""))
			var arabic := str((entry as Dictionary).get("name_ar", ""))
			if not latin.is_empty() and not arabic.is_empty():
				_stations[latin] = arabic


## Which of a counted row's forms a number takes: `<prefix>one`, `<prefix>two`, `<prefix>many`, so
## the prefix ends in a dot ("summary.hours."). English has two
## forms; Arabic counts 1 alone, 2 in the dual, 3 to 10 with the plural, and 11 and up with the
## singular, which is why the choice belongs here and not in the screen.
func count_key(prefix: String, count: float) -> String:
	var whole := is_equal_approx(count, roundf(count))
	if is_equal_approx(count, 1.0):
		return prefix + "one"
	if language != "ar":
		return prefix + "many"
	if is_equal_approx(count, 2.0):
		return prefix + "two"
	if whole and count >= 3.0 and count <= 10.0:
		return prefix + "many"
	return prefix + "one"


## A named thing from the data files (a vehicle, an upgrade) in the language in force, falling back
## to the name the file carries so a new entry with no row yet reads as itself.
func named(prefix: String, id: String, fallback: String = "") -> String:
	var key := "%s.%s" % [prefix, id]
	if has(key):
		return t(key)
	_missed.append("%s (%s)" % [key, language])
	return fallback if fallback != "" else id


## "one place", "two places", "5 places": the count words the cargo lines share.
func slots(count: int) -> String:
	if count == 1:
		return t("board.value.slot_one").replace("%d", str(count))
	if count == 2:
		return t("board.value.slot_two").replace("%d", str(count))
	return t("board.value.slot_many").replace("%d", str(count))


## A district's name in the language in force. The id is the data file's; `fallback` is the name
## the file carries, so a district added to data/districts before it has a row here reads as its
## English name rather than as a key.
func district(id: String, fallback: String = "") -> String:
	var key := "district." + id
	if has(key):
		return t(key)
	_missed.append("%s (%s)" % [key, language])
	return fallback if fallback != "" else id.capitalize()


## A key's words in a named language, which is how a test walks both columns of the table rather
## than only the one the game happens to be in.
func t_language(key: String, code: String) -> String:
	var entry: Dictionary = _strings.get(key, {})
	return String(entry.get(code, ""))


## The words with values filled in, the way a HUD line needs a district and a speed.
func tf(key: String, values: Array) -> String:
	return t(key) % values


func has(key: String) -> bool:
	return _strings.has(key)


## Every key in the table, sorted, so a test can walk the whole thing.
func keys() -> Array[String]:
	var out: Array[String] = []
	for key in _strings:
		out.append(String(key))
	out.sort()
	return out


## The languages a key has words in, so a test can name the row that is half written.
func languages_for(key: String) -> Array[String]:
	var out: Array[String] = []
	var entry: Dictionary = _strings.get(key, {})
	for code in LANGUAGES:
		if entry.has(code):
			out.append(String(code))
	return out


func missed() -> Array[String]:
	return _missed.duplicate()


func clear_missed() -> void:
	_missed.clear()


## Choose a language. The translation server is told as well as the table, because that is what
## mirrors a container's rows and a label's alignment; a screen that reversed its own rows by
## hand would be a second copy of the same decision.
func set_language(code: String) -> String:
	language = code if LANGUAGES.has(code) else FALLBACK
	TranslationServer.set_locale(language)
	install_font()
	changed.emit(language)
	return language


func is_rtl() -> bool:
	return RIGHT_TO_LEFT.has(language)


## Put every line of text under `root` on the side the language reads from. A centred heading stays
## centred, because centring is the layout and not the reading direction; everything else - a row's
## value, a paragraph, a card's title - is read from the right in Arabic.
##
## Screens call this once after they are built and again when the language changes, so the mirror
## is one rule in one place rather than a `horizontal_alignment` line in every file that draws a
## label and forgets it in the next one.
func mirror(root: Node) -> void:
	if root == null:
		return
	var alignment := HORIZONTAL_ALIGNMENT_RIGHT if is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	for node in _text_controls(root):
		var label := node as Label
		if label == null or label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			continue
		label.horizontal_alignment = alignment


func _text_controls(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Label:
			out.append(child)
		out.append_array(_text_controls(child))
	return out


## Put the font on the root window so every control draws in it. Called on every language change
## and safe to call again: the theme is made once and the font set once.
func install_font() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	if _font == null:
		_font = load(FONT_PATH) as Font
	if _font == null:
		push_error("Locale: cannot load %s" % FONT_PATH)
		return false
	var theme := tree.root.theme
	if theme == null:
		theme = Theme.new()
		tree.root.theme = theme
	if theme.default_font != _font:
		theme.default_font = _font
	return true


## A CanvasLayer is not a Control, so the root window's theme stops at it and everything under one
## (the overlay, the board, the menus) would draw in the engine's built-in face. A screen built
## on a CanvasLayer passes its top-level controls through here, and the theme travels down.
func themed(control: Control) -> Control:
	var theme := Theme.new()
	theme.default_font = font()
	control.theme = theme
	return control


## The font the game draws with, loaded on demand so a caller can measure a string.
func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH) as Font
	return _font


## How wide a string is in the game's own font at a given size, which is what "cut off" means.
func text_width(text: String, font_size: int) -> float:
	var the_font := font()
	if the_font == null:
		return 0.0
	return the_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Whether a key's words fit a control of this width at this size, in the current language.
func fits(key: String, font_size: int, width: float) -> bool:
	return text_width(t(key), font_size) <= width
