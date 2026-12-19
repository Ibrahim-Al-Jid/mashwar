class_name MetroMap
extends Control
## The metro on one screen: the three lines drawn from their own data, and a chosen journey with
## its stations, its interchanges and its fare on it.
##
## Nothing here is hand-drawn. The stations and their order are the line files', the colours are
## the operators', the interchange count comes from the way the lines actually meet, the fare is
## the tariff MetroFares prices and MetroTicket sells, and the times are MetroFares.journey's
## from the timetable's own headway, run and dwell for the hour the player is travelling in.
##
## The journey search is here rather than in the planner because it is the network's own
## question: the planner prices a leg somebody else worked out, and this works the leg out from
## the station names. It changes nothing in the planner, and `plan()` is the one call the job
## system needs to route a two-leg job through it.

signal closed
## The player asked how the journey he is looking at compares with driving it. The network page
## prices the ride; the comparison needs the fare module and the vehicle, so it is the caller's.
signal compare_requested

const SCENE_PATH := "res://scenes/metro_map.tscn"

const BACKGROUND := Color(0.09, 0.10, 0.12)
const PANEL := Color(0.14, 0.15, 0.18)
const INK := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.66, 0.68, 0.72)
const ACCENT := Color(0.95, 0.60, 0.12)
const GOOD := Color(0.55, 0.82, 0.60)
const MAP_SHARE := 0.72
const NAME_ANGLE := -0.72
## The smallest a station name is ever drawn at 1280 wide, and it grows with the window.
const MIN_LABEL_PX := 12
const JOURNEY_DOT := 9.0
const LABEL_GAP := 8.0
const FAR_CLEARANCE := 18.0
const BASE_WIDTH := 1280.0

var at_minutes := 480.0

var _lines: Array = []
var _from := ""
var _to := ""
var _route: Dictionary = {}
var _built := false
var _font: Font
var _from_button: OptionButton
var _to_button: OptionButton
var _route_box: VBoxContainer
var _scroll: ScrollContainer
var _placements: Array = []
var _placement_boxes: Array = []
var _route_title: Label


## Put the metro map on screen under `parent` and hand it back. `at_minutes` is the hour the
## player is travelling at, because the headway is a function of it.
static func open(parent: Node, the_at_minutes: float = 480.0) -> MetroMap:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("MetroMap: cannot load %s" % SCENE_PATH)
		return null
	var node: MetroMap = packed.instantiate()
	parent.add_child(node)
	node.setup(the_at_minutes)
	return node


## The three lines with their stations in line order, read from the line files.
static func network() -> Array:
	var out: Array = []
	for entry in MetroAlignment.all_lines():
		var names: Array = []
		for station in entry.get("stations", []):
			names.append(str(station["name"]))
		out.append({
			"id": str(entry["id"]),
			"name": str(entry.get("name", entry["id"])),
			"colour": str(entry.get("colour", "#888888")),
			"stations": names,
		})
	return out


## Every station on the three lines, in line order.
static func station_list() -> Array:
	var out: Array = []
	for line in network():
		var names: Array = line["stations"]
		for name in names:
			out.append({"name": str(name), "line": str(line["id"]), "colour": str(line["colour"])})
	return out


## The stations where two lines meet: the only places a journey can change trains.
static func interchanges() -> Array:
	var seen: Dictionary = {}
	for line in network():
		for name in line["stations"]:
			seen[str(name)] = int(seen.get(str(name), 0)) + 1
	var out: Array = []
	for name in seen.keys():
		if int(seen[name]) > 1:
			out.append(String(name))
	out.sort()
	return out


## Where a station name sits on each line it is served by.
static func _index() -> Dictionary:
	var out: Dictionary = {}
	var lines := network()
	for line_index in lines.size():
		var names: Array = (lines[line_index] as Dictionary)["stations"]
		for station_index in names.size():
			var name := str(names[station_index])
			var at: Array = out.get(name, [])
			at.append([line_index, station_index])
			out[name] = at
	return out


## The journey from one station to another: the way through the network that changes trains the
## fewest times, the stations it covers, the interchange it changes at, the fare for it and how
## long it takes. One call, and the job system needs nothing else.
static func plan(from_name: String, to_name: String, the_at_minutes: float = 480.0) -> Dictionary:
	var lines := network()
	var at := _index()
	if not at.has(from_name) or not at.has(to_name):
		return {"ok": false, "reason": Locale.shared().t("metro.reason.none"), "stations": 0, "interchanges": 0, "legs": []}
	if from_name == to_name:
		return {"ok": false, "reason": Locale.shared().t("metro.reason.same"), "stations": 0, "interchanges": 0, "legs": []}
	# Dijkstra over (line, station) pairs. A station travelled costs one; changing trains costs
	# a hundredth, so the shortest way wins and a way that changes fewer times wins a tie.
	var best: Dictionary = {}
	var came: Dictionary = {}
	var queue: Array = []
	for start in at[from_name]:
		var key := "%d:%d" % [int(start[0]), int(start[1])]
		best[key] = 0.0
		queue.append(key)
	var goal := ""
	var goal_cost := INF
	while not queue.is_empty():
		var pick := 0
		for index in queue.size():
			if float(best[queue[index]]) < float(best[queue[pick]]):
				pick = index
		var key: String = queue[pick]
		queue.remove_at(pick)
		var parts := key.split(":")
		var line_index := int(parts[0])
		var station_index := int(parts[1])
		var cost := float(best[key])
		if cost > goal_cost:
			continue
		var names: Array = (lines[line_index] as Dictionary)["stations"]
		var name := str(names[station_index])
		if name == to_name:
			goal = key
			goal_cost = cost
			continue
		# one station along the line, either way
		for step in [-1, 1]:
			var next_index: int = station_index + int(step)
			if next_index < 0 or next_index >= names.size():
				continue
			var next_key := "%d:%d" % [line_index, next_index]
			var next_cost := cost + 1.0
			if not best.has(next_key) or next_cost < float(best[next_key]):
				best[next_key] = next_cost
				came[next_key] = key
				queue.append(next_key)
		# the same station on another line
		for other in at[name]:
			var other_line := int(other[0])
			if other_line == line_index:
				continue
			var other_key := "%d:%d" % [other_line, int(other[1])]
			var other_cost := cost + 0.01
			if not best.has(other_key) or other_cost < float(best[other_key]):
				best[other_key] = other_cost
				came[other_key] = key
				queue.append(other_key)
	if goal.is_empty():
		return {"ok": false, "reason": Locale.shared().t("metro.reason.no_way"), "stations": 0, "interchanges": 0, "legs": []}
	# Walk the way back and turn it into legs, one per line the journey uses.
	var path: Array = []
	var walk := goal
	while true:
		var parts := walk.split(":")
		path.push_front({"line": int(parts[0]), "index": int(parts[1]), "name": str(((lines[int(parts[0])] as Dictionary)["stations"] as Array)[int(parts[1])])})
		if not came.has(walk):
			break
		walk = String(came[walk])
	var legs: Array = []
	var hops := 0
	var interchanges_count := 0
	var current: Dictionary = {}
	for step in path:
		var line_index := int(step["line"])
		if current.is_empty() or int(current["line"]) != line_index:
			if not current.is_empty():
				current["to"] = String(step["name"])
				current["to_index"] = int(step["index"])
				legs.append(current)
				interchanges_count += 1
			current = {
				"line": line_index,
				"line_id": str((lines[line_index] as Dictionary)["id"]),
				"line_name": str((lines[line_index] as Dictionary)["name"]),
				"colour": str((lines[line_index] as Dictionary)["colour"]),
				"from": String(step["name"]),
				"from_index": int(step["index"]),
				"stations": 0,
			}
		elif not current.is_empty():
			current["stations"] = int(current["stations"]) + 1
			hops += 1
	if not current.is_empty():
		var last: Dictionary = path[path.size() - 1]
		current["to"] = String(last["name"])
		current["to_index"] = int(last["index"])
		legs.append(current)
	var stations := hops
	var timetable := Timetable.new()
	timetable.load_file()
	var ride := 0.0
	for leg in legs:
		var line_id := str(leg["line_id"])
		ride += MetroFares.ride_game_minutes(int(leg["stations"]), timetable.run_minutes(line_id), _line_stations(line_id), timetable.dwell_seconds(line_id))
	var first_line := str((legs[0] as Dictionary)["line_id"])
	var wait := MetroFares.wait_game_minutes(timetable.headway_minutes(first_line, the_at_minutes))
	var walk_min := MetroFares.access_game_minutes(interchanges_count)
	var fare := MetroFares.fare(stations)
	return {
		"ok": true,
		"from": from_name,
		"to": to_name,
		"stations": stations,
		"hops": hops,
		"interchanges": interchanges_count,
		"interchange_stations": _interchange_stations(legs),
		"legs": legs,
		"path": path,
		"fare": fare,
		"ride_game_min": ride,
		"wait_game_min": wait,
		"walk_game_min": walk_min,
		"total_game_min": ride + wait + walk_min,
		"headway_min": timetable.headway_minutes(first_line, the_at_minutes),
		"reason": "",
	}


## The `metro_leg` dict MetroFares.compare_two_leg takes, built from the same plan, so the job
## system does not re-derive a station count, a hop count or a headway of its own. plan()'s
## contract is untouched by this.
##
## On a route that changes trains the run and station count are the first line's, which is what
## compare_two_leg's own ride estimate uses; a caller that wants the exact sum of the legs' rides
## reads `ride_game_min`, which is the real one.
static func metro_leg(from_name: String, to_name: String, the_at_minutes: float = 480.0) -> Dictionary:
	var route := plan(from_name, to_name, the_at_minutes)
	if not bool(route.get("ok", false)):
		return {"stations": 0, "interchanges": 0, "hops": 0, "headway_min": 0.0, "run_min": 0.0, "station_count": 0, "dwell_s": 0.0, "fare": 0.0, "ride_game_min": 0.0, "wait_game_min": 0.0, "walk_game_min": 0.0, "reason": String(route.get("reason", ""))}
	var timetable := Timetable.new()
	timetable.load_file()
	var first := str(((route["legs"] as Array)[0] as Dictionary)["line_id"])
	return {
		"stations": int(route["stations"]),
		"interchanges": int(route["interchanges"]),
		"hops": int(route["hops"]),
		"headway_min": float(route["headway_min"]),
		"run_min": timetable.run_minutes(first),
		"station_count": _line_stations(first),
		"dwell_s": timetable.dwell_seconds(first),
		"fare": float(route["fare"]),
		"ride_game_min": float(route["ride_game_min"]),
		"wait_game_min": float(route["wait_game_min"]),
		"walk_game_min": float(route["walk_game_min"]),
		"from": from_name,
		"to": to_name,
		"reason": "",
	}


static func _interchange_stations(legs: Array) -> Array:
	var out: Array = []
	for index in range(1, legs.size()):
		out.append(String((legs[index] as Dictionary)["from"]))
	return out


static func _line_stations(line_id: String) -> int:
	for line in network():
		if str(line["id"]) == line_id:
			return (line["stations"] as Array).size()
	return 1


# --- the screen -------------------------------------------------------------------------

func setup(the_at_minutes: float = 480.0) -> void:
	at_minutes = the_at_minutes
	_lines = network()
	if _font == null:
		_font = ThemeDB.fallback_font
	_build()
	resized.connect(_sync_columns)
	_sync_columns()
	choose("Ain Shams", "Al-Shohadaa")


func _ready() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	if not _built:
		_build()


## The journey the screen is showing, as plan() returns it.
func route() -> Dictionary:
	return _route


func choose(from_name: String, to_name: String) -> Dictionary:
	_from = from_name
	_to = to_name
	_route = plan(from_name, to_name, at_minutes)
	_refresh()
	return _route


## The legs, as the lines a player reads on the panel: "Line 1, Ain Shams to Al-Shohadaa".
func leg_lines() -> Array:
	var counts := leg_station_counts()
	var out: Array = []
	for index in counts.size():
		var leg: Dictionary = _route["legs"][index]
		var count := int(counts[index])
		# The first leg counts the station he boards at; a later leg counts only what it adds, so
		# what a player adds up is the number in the header, not one fewer.
		var locale := Locale.shared()
		var noun := locale.t(locale.count_key("metro.noun.", float(count)))
		var line := locale.station_line(str(leg["line_id"]))
		out.append(locale.tf("metro.leg_more" if index > 0 else "metro.leg", [line, count, noun]))
	return out


## How many stations each leg carries, counted so the legs add up to the journey. The first leg
## includes the station he boards at, and the station he changes at belongs to the leg that
## arrives there, so no station is counted twice: one line reads 11, two lines read 20 and 19, and
## 20 + 19 is the 39 in the header.
func leg_station_counts() -> Array:
	var out: Array = []
	var legs: Array = _route.get("legs", [])
	for index in legs.size():
		out.append(int((legs[index] as Dictionary)["stations"]) + (1 if index == 0 else 0))
	return out


func fare_text() -> String:
	if not bool(_route.get("ok", false)):
		return String(_route.get("reason", ""))
	return "%.0f EGP" % float(_route["fare"])


func _build() -> void:
	_built = true
	for child in get_children():
		child.queue_free()
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	column.add_child(head)
	var title := Label.new()
	title.text = Locale.shared().t("metro.title")
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", INK)
	head.add_child(title)
	var count := Label.new()
	count.text = Locale.shared().tf("map.count", [station_list().size(), _lines.size()])
	count.add_theme_font_size_override("font_size", 18)
	count.add_theme_color_override("font_color", MUTED)
	head.add_child(count)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var close := Button.new()
	close.text = Locale.shared().t("metro.close")
	close.custom_minimum_size = Vector2(110, 40)
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_stylebox_override("normal", _panel_style(PANEL, Color(0, 0, 0, 0)))
	close.add_theme_stylebox_override("hover", _panel_style(Color(0.18, 0.22, 0.27), ACCENT))
	close.pressed.connect(func() -> void: close())
	head.add_child(close)
	Locale.shared().mirror(self)
	if _from_button != null:
		_from_button.grab_focus()
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 12)
	column.add_child(picks)
	_from_button = _station_picker(picks, "from")
	_to_button = _station_picker(picks, "to")
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# The diagram is a picture and it stays where it is drawn, on the left, in both languages: the
	# map area is a rect in the page's own coordinates, and a mirrored row would put the journey
	# column on top of the lines. The words inside the column still read right to left.
	body.layout_direction = Control.LAYOUT_DIRECTION_LTR
	column.add_child(body)
	var map_spacer := Control.new()
	map_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(map_spacer)
	# The journey column scrolls: a journey across the whole network is more stops than the page
	# is tall, and every one of them is a name he may be looking for.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(size.x * (1.0 - MAP_SHARE) - 40.0, 0.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_scroll = scroll
	_route_box = VBoxContainer.new()
	_route_box.size_flags_horizontal = Control.SIZE_FILL
	_route_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_route_box)


func _station_picker(parent: Node, which: String) -> OptionButton:
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(240, 36)
	button.add_theme_font_size_override("font_size", 15)
	for station in station_list():
		button.add_item("%s  (%s)" % [Locale.shared().station(str(station["name"])), Locale.shared().station_line(str(station["line"]))])
	button.item_selected.connect(func(index: int) -> void:
		var picked := String((station_list()[index] as Dictionary)["name"])
		if which == "from":
			choose(picked, _to)
		else:
			choose(_from, picked))
	parent.add_child(button)
	return button


func _refresh() -> void:
	if not _built or _route_box == null:
		return
	_sync_pickers()
	for child in _route_box.get_children():
		# taken out of the column now, freed at the end of the frame: a reader of the column
		# between the two would otherwise see the old journey and the new one together
		_route_box.remove_child(child)
		child.queue_free()
	var ok := bool(_route.get("ok", false))
	var title := Label.new()
	title.text = Locale.shared().tf("metro.to", [Locale.shared().station(_from), Locale.shared().station(_to)])
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", INK)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route_box.add_child(title)
	if not ok:
		var refused := Label.new()
		refused.text = String(_route.get("reason", ""))
		refused.add_theme_font_size_override("font_size", 16)
		refused.add_theme_color_override("font_color", Color(0.90, 0.52, 0.46))
		refused.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_route_box.add_child(refused)
		queue_redraw()
		return
	var stops := journey_stations()
	_route_box.add_child(_line_label(Locale.shared().tf("metro.stations_count", [stops.size(), Locale.shared().t(Locale.shared().count_key("metro.noun.", float(stops.size())))]), 18, INK))
	var change := int(_route["interchanges"])
	var locale := Locale.shared()
	var at: Array = []
	for station_name in _route["interchange_stations"]:
		at.append(locale.station(String(station_name)))
	var change_text := locale.t("metro.no_change") if change == 0 else locale.tf(locale.count_key("metro.changes.", float(change)), [change, locale.t("board.list_sep").join(at)])
	_route_box.add_child(_line_label(change_text, 16, MUTED))
	_route_box.add_child(_line_label(Locale.shared().tf("metro.fare", [float(_route["fare"])]), 22, GOOD))
	var minutes := _line_label(Locale.shared().tf("metro.minutes", [int(round(float(_route["total_game_min"]))), float(_route["ride_game_min"]), float(_route["wait_game_min"]), float(_route["walk_game_min"])]), 14, MUTED)
	minutes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route_box.add_child(minutes)
	for index in leg_lines().size():
		var leg: Dictionary = _route["legs"][index]
		var label := _line_label(String(leg_lines()[index]), 16, Color(str(leg["colour"])))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_route_box.add_child(label)
	# The ride priced above is only half the decision; the other half is what driving the same trip
	# costs, and that page is one press away.
	var compare := Button.new()
	compare.text = Locale.shared().t("metro.compare")
	compare.custom_minimum_size = Vector2(0, 44)
	compare.add_theme_font_size_override("font_size", 17)
	compare.pressed.connect(func() -> void: compare_requested.emit())
	_route_box.add_child(compare)
	_route_box.add_child(_line_label(Locale.shared().t("metro.boarding"), 14, MUTED))
	for index in stops.size():
		_route_box.add_child(_line_label("%d  %s" % [index + 1, Locale.shared().station(String((stops[index] as Dictionary)["name"]))], 15, INK))
	# The journey column is rebuilt on every choice, so the mirror is applied to it every time.
	Locale.shared().mirror(self)
	queue_redraw()


## The journey column is a fixed share of the page width, taken from the page as it is now and not
## from the size it had when the screen was built.
func _sync_columns() -> void:
	if _scroll == null or _route_box == null:
		return
	var width := maxf(size.x * (1.0 - MAP_SHARE) - 40.0, 250.0)
	if absf(_scroll.custom_minimum_size.x - width) < 0.5:
		return
	_scroll.custom_minimum_size.x = width
	_route_box.custom_minimum_size.x = width


## The journey column itself. Read-only, for the tests.
## The two stations the page is showing, for the caller that prices the comparison.
func from_station() -> String:
	return _from


func to_station() -> String:
	return _to


func route_column() -> Control:
	return _route_box


## Every line the journey column is showing, top to bottom. Read-only, for the tests.
func journey_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	if _route_box == null:
		return rows
	for child in _route_box.get_children():
		if child is Label:
			rows.append((child as Label).text)
	return rows


func _line_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _sync_pickers() -> void:
	var list := station_list()
	for pair in [[_from_button, _from], [_to_button, _to]]:
		var button: OptionButton = pair[0]
		if button == null:
			continue
		for index in list.size():
			if str((list[index] as Dictionary)["name"]) == String(pair[1]):
				if button.selected != index:
					button.select(index)
				break


## The size a station name is drawn at: never below MIN_LABEL_PX at 1280 wide, and it grows with
## the window so a phone does not get a smaller diagram than a desktop.
func label_size() -> int:
	var scale := clampf(size.x / BASE_WIDTH, 1.0, 3.0)
	return maxi(MIN_LABEL_PX, int(round(float(MIN_LABEL_PX) * scale)))


## Which stations of a line get their name drawn. Every one of them when the line can hold them at
## this size without two names touching; otherwise the termini, the interchanges and every station
## of the journey being shown, because those are the names the player is reading for.
func _label_set(line_index: int, names: Array, spacing: float, label_px: int) -> Dictionary:
	var out: Dictionary = {}
	var longest := 0
	for name in names:
		longest = maxi(longest, str(name).length())
	# A name is drawn on a slant, so the room it needs across the line is its length times the
	# font's average width times the cosine of the slant. Neighbours in the same band sit two
	# stations apart, because they alternate above and below.
	var needed := float(longest) * float(label_px) * 0.58 * cos(NAME_ANGLE) * 1.15
	if spacing * 2.0 >= needed:
		for index in names.size():
			out[index] = true
		return out
	var wanted: Dictionary = {}
	wanted[0] = true
	wanted[names.size() - 1] = true
	for name in interchanges():
		var at := names.find(String(name))
		if at >= 0:
			wanted[at] = true
	for step in _route.get("path", []):
		if int(step["line"]) == line_index:
			wanted[int(step["index"])] = true
	# A run of wanted stations can still be too tight to letter, so a name is dropped when the
	# name before it in its own band would touch it. The ones dropped are numbered on the line and
	# listed in the panel, so no name on the journey is lost.
	var gap := maxi(int(ceil(needed / maxf(spacing, 1.0))), 1)
	var last_in_band := [-9999, -9999]
	for index in names.size():
		if not wanted.has(index):
			continue
		var band := index % 2
		if index - int(last_in_band[band]) < gap:
			continue
		out[index] = true
		last_in_band[band] = index
	return out


func map_area() -> Rect2:
	return Rect2(Vector2(24, 96), Vector2(maxf(size.x * MAP_SHARE - 48.0, 1.0), maxf(size.y - 132.0, 1.0)))


func station_point(line_index: int, station_index: int) -> Vector2:
	var area := map_area()
	var lines := maxi(_lines.size(), 1)
	var names: Array = (_lines[line_index] as Dictionary)["stations"]
	var band := area.size.y / float(lines)
	var y := area.position.y + band * (float(line_index) + 0.5)
	var x := area.position.x + area.size.x * (float(station_index) + 0.5) / float(maxi(names.size(), 1))
	return Vector2(x, y)


## The stations of the journey in the order he stands in them. A station he changes at is one
## station with a dot on each line, not two stops: the way through it touches two lines, and the
## player is in one place while he changes platforms.
func journey_stations() -> Array:
	var out: Array = []
	for step in _route.get("path", []):
		var name := str(step["name"])
		var dot := {"line": int(step["line"]), "index": int(step["index"])}
		if not out.is_empty() and String((out[out.size() - 1] as Dictionary)["name"]) == name:
			((out[out.size() - 1] as Dictionary)["dots"] as Array).append(dot)
			continue
		out.append({"name": name, "dots": [dot]})
	return out


## Where every station name is drawn: the station it belongs to, the point on its line it is
## anchored to, whether it sits above or below the line and how it is aligned. Read-only, for the
## tests and for anyone looking at a render.
func label_placements() -> Array:
	return _placements


## The page box each drawn name occupies, in the order the names were placed.
func label_boxes() -> Array:
	return _placement_boxes


## The page box one name occupies.
func label_box(placement: Dictionary) -> Rect2:
	return _label_box(placement, label_size())


## Place the names as the page draws them, from the journey it is showing. The drawing calls this,
## and so do the tests: a name is a fact about the page, not only about one frame of it.
func place_labels() -> Array:
	if _font == null:
		_font = ThemeDB.fallback_font
	var on_route: Dictionary = {}
	for step in _route.get("path", []):
		on_route["%d:%d" % [int(step["line"]), int(step["index"])]] = true
	return _place_labels(label_size(), map_area(), on_route)


## The names this page can carry. A name is drawn at the label size and never smaller; it stays
## inside the diagram; it never covers a numbered dot of the journey; and no two names on the page
## sit closer than LABEL_GAP, whichever lines they belong to. A name that will not fit in its own
## band is tried in the other one, then further from its line; one that will not fit anywhere is
## left out rather than squeezed, and the journey column still names it.
func _place_labels(label_px: int, area: Rect2, on_route: Dictionary) -> Array:
	var placements: Array = []
	_placements = placements
	_placement_boxes = []
	# A screen resized under the map can hand this pass a rect with no room in it, and a rect with
	# no width or height cannot be tested against another without the engine complaining. The page
	# is left unlettered until it has a size to letter.
	if area.size.x < float(label_px) * 2.0 or area.size.y < float(label_px) * 2.0:
		return placements
	var candidates: Array = []
	for line_index in _lines.size():
		var names: Array = (_lines[line_index] as Dictionary)["stations"]
		var spacing := area.size.x / float(maxi(names.size(), 1))
		var label_these := _label_set(line_index, names, spacing, label_px)
		for station_index in names.size():
			if not label_these.has(station_index):
				continue
			var name_text := str(names[station_index])
			var key := "%d:%d" % [line_index, station_index]
			# The names that carry the network's own structure keep their place first, then the ends
			# of the line, then the stations of the journey he is reading, then everything else.
			var rank := 4
			if interchanges().has(name_text):
				rank = 1
			elif station_index == 0 or station_index == names.size() - 1:
				rank = 2
			elif on_route.has(key):
				rank = 3
			candidates.append({
				"line": line_index,
				"index": station_index,
				"key": key,
				"name": name_text,
				"at": station_point(line_index, station_index),
				"width": _font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x,
				"above": station_index % 2 == 0,
				"rank": rank,
				"order": candidates.size(),
			})
	# What is on the page before any name is: the numbered dots of the journey, so a name is never
	# drawn across one.
	var taken: Array = []
	for stop in journey_stations():
		for dot in stop["dots"]:
			var at := station_point(int(dot["line"]), int(dot["index"]))
			taken.append({
				"key": "%d:%d" % [int(dot["line"]), int(dot["index"])],
				"box": Rect2(at - Vector2(JOURNEY_DOT, JOURNEY_DOT), Vector2(JOURNEY_DOT * 2.0, JOURNEY_DOT * 2.0)),
			})
	# The stations that carry the network's own structure are placed first, so a station he can
	# change at keeps its name over one he is only passing.
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["rank"]) != int(b["rank"]):
			return int(a["rank"]) < int(b["rank"])
		return int(a["order"]) < int(b["order"]))
	var placed: Array = []
	for candidate in candidates:
		var preferred := bool(candidate["above"])
		var options := [[preferred, false], [not preferred, false], [preferred, true], [not preferred, true]]
		for option in options:
			var placement := _fit_label(candidate, bool(option[0]), bool(option[1]), label_px, area, on_route)
			if placement.is_empty():
				continue
			var box := _label_box(placement, label_px)
			var clear := true
			for other in taken:
				if String((other as Dictionary)["key"]) == String(candidate["key"]):
					continue
				if ((other as Dictionary)["box"] as Rect2).intersects(box.grow(LABEL_GAP)):
					clear = false
					break
			if clear:
				placed.append(placement)
				taken.append({"key": String(candidate["key"]), "box": box})
				break
	_placements = placed
	_placement_boxes = []
	for placement in placed:
		_placement_boxes.append(_label_box(placement, label_px))
	return placed


## One name, in one band, at one distance from its line, or an empty dictionary when it cannot be
## drawn there without leaving the diagram.
func _fit_label(candidate: Dictionary, above: bool, far: bool, label_px: int, area: Rect2, on_route: Dictionary) -> Dictionary:
	var at: Vector2 = candidate["at"]
	var width := float(candidate["width"])
	var clearance := 8.0
	if on_route.has(String(candidate["key"])):
		clearance = JOURNEY_DOT + 8.0
	if far:
		clearance += FAR_CLEARANCE
	var anchor := at + Vector2(0.0, -clearance if above else clearance + float(label_px))
	var run := width * cos(NAME_ANGLE)
	# A name at the right-hand end of a line cannot run past the edge, and a slanted one drawn back
	# from its dot would slope down across the line it belongs to, so it is set level instead.
	var flat := anchor.x + run > area.end.x - 6.0
	if flat and anchor.x - width < area.position.x + 2.0:
		return {}
	var placement: Dictionary = candidate.duplicate()
	placement["above"] = above
	placement["anchor"] = anchor
	placement["flat"] = flat
	var box := _label_box(placement, label_px)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return {}
	if box.position.x < area.position.x + 2.0 or box.end.x > area.end.x - 2.0:
		return {}
	if box.position.y < area.position.y + 2.0 or box.end.y > area.end.y - 2.0:
		return {}
	return placement


## The page box a name covers, from the baseline it is drawn on. The baseline starts at the anchor
## and runs (run, rise) to its other end, the type stands lean_y above it and drops drop_y below,
## so the box is the four corners of that run turned by the slant.
func _label_box(placement: Dictionary, label_px: int) -> Rect2:
	var anchor: Vector2 = placement["anchor"]
	var width := float(placement["width"])
	var run := width * cos(NAME_ANGLE)
	var rise := width * sin(NAME_ANGLE)
	var lean_x := float(label_px) * sin(NAME_ANGLE)
	var lean_y := float(label_px) * cos(NAME_ANGLE)
	var drop_x := float(label_px) * 0.35 * sin(NAME_ANGLE)
	var drop_y := float(label_px) * 0.35 * cos(NAME_ANGLE)
	if bool(placement["flat"]):
		return Rect2(anchor.x - width, anchor.y - lean_y, width, lean_y + drop_y)
	var corners: Array = [
		Vector2(lean_x, -lean_y),
		Vector2(run + lean_x, rise - lean_y),
		Vector2(run - drop_x, rise + drop_y),
		Vector2(-drop_x, drop_y),
	]
	var low: Vector2 = anchor + (corners[0] as Vector2)
	var high: Vector2 = low
	for corner in corners:
		var point: Vector2 = anchor + (corner as Vector2)
		low = Vector2(minf(low.x, point.x), minf(low.y, point.y))
		high = Vector2(maxf(high.x, point.x), maxf(high.y, point.y))
	return Rect2(low, high - low)


func _draw() -> void:
	# The page itself is drawn here and not by a child: a Control paints its own canvas item
	# before its children, so a background node would cover everything drawn below it.
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	var area := map_area()
	draw_rect(area, Color(0.11, 0.12, 0.14))
	if _font == null:
		_font = ThemeDB.fallback_font
	var label_px := label_size()
	# the route first, so the line he is taking is the strongest thing on the page
	var on_route: Dictionary = {}
	for step in _route.get("path", []):
		on_route["%d:%d" % [int(step["line"]), int(step["index"])]] = true
	var labels := place_labels()
	for line_index in _lines.size():
		var line: Dictionary = _lines[line_index]
		var names: Array = line["stations"]
		var points := PackedVector2Array()
		for station_index in names.size():
			points.append(station_point(line_index, station_index))
		draw_polyline(points, Color(str(line["colour"])).darkened(0.35), 5.0)
		for station_index in names.size():
			var at := points[station_index]
			var lit := on_route.has("%d:%d" % [line_index, station_index])
			draw_circle(at, 4.5 if lit else 2.8, ACCENT if lit else Color(str(line["colour"])))
	# The stations where a journey can change trains are marked whether or not this journey uses
	# them: they are the network's own facts, not the route's.
	for name in interchanges():
		for line_index in _lines.size():
			var names: Array = (_lines[line_index] as Dictionary)["stations"]
			var at_index := names.find(String(name))
			if at_index < 0:
				continue
			draw_arc(station_point(line_index, at_index), 7.0, 0.0, TAU, 16, Color(0.85, 0.87, 0.90, 0.85), 1.4)
	if bool(_route.get("ok", false)):
		var path: Array = _route["path"]
		# The stations of the journey in the order he passes them, numbered on the line and
		# listed in the panel: where a name cannot be lettered on the diagram without touching
		# its neighbour, its number is what ties the two together.
		var drawn := PackedVector2Array()
		for step in path:
			drawn.append(station_point(int(step["line"]), int(step["index"])))
		if drawn.size() > 1:
			# A change of train is a walk between platforms, not a ride, so the link across it is
			# broken rather than drawn as track.
			var run := PackedVector2Array()
			run.append(drawn[0])
			for index in range(1, path.size()):
				var previous_line := int((path[index - 1] as Dictionary)["line"])
				var this_line := int((path[index] as Dictionary)["line"])
				if this_line == previous_line:
					run.append(drawn[index])
					continue
				if run.size() > 1:
					draw_polyline(run, ACCENT, 3.0)
				draw_dashed_line(drawn[index - 1], drawn[index], ACCENT, 3.0, 6.0)
				run = PackedVector2Array()
				run.append(drawn[index])
			if run.size() > 1:
				draw_polyline(run, ACCENT, 3.0)
		# One number per station he stands in. A station he changes at has a dot on each of its
		# lines and both dots carry the same number: he is in one place, changing platforms.
		var stops := journey_stations()
		for index in stops.size():
			var number := str(index + 1)
			var number_width := _font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
			for dot in (stops[index] as Dictionary)["dots"]:
				var at := station_point(int(dot["line"]), int(dot["index"]))
				# The number sits in the dot itself, so it never has to share space with a name.
				draw_circle(at, JOURNEY_DOT, ACCENT)
				draw_string(_font, at + Vector2(-number_width * 0.5, float(label_px) * 0.36), number, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px, BACKGROUND)
		for name in _route.get("interchange_stations", []):
			for line_index in _lines.size():
				var names: Array = (_lines[line_index] as Dictionary)["stations"]
				var at_index := names.find(String(name))
				if at_index < 0:
					continue
				draw_arc(station_point(line_index, at_index), JOURNEY_DOT + 2.5, 0.0, TAU, 20, INK, 1.8)
	# Names last, so no line, dot or number is ever drawn over a name.
	for placement in labels:
		var anchor: Vector2 = placement["anchor"]
		var above := bool(placement["above"])
		var lit := on_route.has(String(placement["key"]))
		var width := float(placement["width"])
		if bool(placement["flat"]):
			draw_string(_font, anchor + Vector2(-width, 0.0), Locale.shared().station(String(placement["name"])), HORIZONTAL_ALIGNMENT_RIGHT, width, label_px, INK if lit else MUTED)
			continue
		draw_set_transform(anchor, NAME_ANGLE if above else -NAME_ANGLE, Vector2.ONE)
		draw_string(_font, Vector2.ZERO, Locale.shared().station(String(placement["name"])), HORIZONTAL_ALIGNMENT_LEFT, -1, label_px, INK if lit else MUTED)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _panel_style(colour: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = border
	style.set_border_width_all(2 if border.a > 0.0 else 0)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func close() -> void:
	closed.emit()
	queue_free()
