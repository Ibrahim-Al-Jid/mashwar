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

const SCENE_PATH := "res://scenes/metro_map.tscn"

const BACKGROUND := Color(0.09, 0.10, 0.12)
const PANEL := Color(0.14, 0.15, 0.18)
const INK := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.66, 0.68, 0.72)
const ACCENT := Color(0.95, 0.60, 0.12)
const GOOD := Color(0.55, 0.82, 0.60)
const MAP_SHARE := 0.62
const NAME_ANGLE := -1.15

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
		return {"ok": false, "reason": "There is no such station.", "stations": 0, "interchanges": 0, "legs": []}
	if from_name == to_name:
		return {"ok": false, "reason": "That is the station he is already standing in.", "stations": 0, "interchanges": 0, "legs": []}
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
		return {"ok": false, "reason": "There is no way between those two on the metro.", "stations": 0, "interchanges": 0, "legs": []}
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
	var out: Array = []
	for leg in _route.get("legs", []):
		out.append("%s, %s to %s, %d stations" % [String(leg["line_name"]), String(leg["from"]), String(leg["to"]), int(leg["stations"])])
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
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	title.text = "Metro"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", INK)
	head.add_child(title)
	var count := Label.new()
	count.text = "%d stations on %d lines" % [station_list().size(), _lines.size()]
	count.add_theme_font_size_override("font_size", 18)
	count.add_theme_color_override("font_color", MUTED)
	head.add_child(count)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(110, 40)
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_stylebox_override("normal", _panel_style(PANEL, Color(0, 0, 0, 0)))
	close.add_theme_stylebox_override("hover", _panel_style(Color(0.18, 0.22, 0.27), ACCENT))
	close.pressed.connect(func() -> void: close())
	head.add_child(close)
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 12)
	column.add_child(picks)
	_from_button = _station_picker(picks, "from")
	_to_button = _station_picker(picks, "to")
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	var map_spacer := Control.new()
	map_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(map_spacer)
	_route_box = VBoxContainer.new()
	_route_box.custom_minimum_size = Vector2(size.x * (1.0 - MAP_SHARE) - 40.0, 0.0)
	_route_box.add_theme_constant_override("separation", 8)
	body.add_child(_route_box)


func _station_picker(parent: Node, which: String) -> OptionButton:
	var button := OptionButton.new()
	button.custom_minimum_size = Vector2(240, 36)
	button.add_theme_font_size_override("font_size", 15)
	for station in station_list():
		button.add_item("%s  (%s)" % [str(station["name"]), str(station["line"])])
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
		child.queue_free()
	var ok := bool(_route.get("ok", false))
	var title := Label.new()
	title.text = "%s to %s" % [_from, _to]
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
	_route_box.add_child(_line_label("%d stations" % int(_route["stations"]), 18, INK))
	var change := int(_route["interchanges"])
	var change_text := "no change of train" if change == 0 else "%d change%s at %s" % [change, "" if change == 1 else "s", ", ".join(_route["interchange_stations"])]
	_route_box.add_child(_line_label(change_text, 16, MUTED))
	_route_box.add_child(_line_label("fare %.0f EGP" % float(_route["fare"]), 22, GOOD))
	_route_box.add_child(_line_label("%d min: %.1f riding, %.1f waiting, %.1f walking" % [int(round(float(_route["total_game_min"]))), float(_route["ride_game_min"]), float(_route["wait_game_min"]), float(_route["walk_game_min"])], 15, MUTED))
	for index in leg_lines().size():
		var leg: Dictionary = _route["legs"][index]
		var label := _line_label(String(leg_lines()[index]), 16, Color(str(leg["colour"])))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_route_box.add_child(label)
	queue_redraw()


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


func _draw() -> void:
	# The page itself is drawn here and not by a child: a Control paints its own canvas item
	# before its children, so a background node would cover everything drawn below it.
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	var area := map_area()
	draw_rect(area, Color(0.11, 0.12, 0.14))
	if _font == null:
		_font = ThemeDB.fallback_font
	# the route first, so the line he is taking is the strongest thing on the page
	var on_route: Dictionary = {}
	for step in _route.get("path", []):
		on_route["%d:%d" % [int(step["line"]), int(step["index"])]] = true
	for line_index in _lines.size():
		var line: Dictionary = _lines[line_index]
		var names: Array = line["stations"]
		var points := PackedVector2Array()
		for station_index in names.size():
			points.append(station_point(line_index, station_index))
		draw_polyline(points, Color(str(line["colour"])).darkened(0.35), 4.0)
		for station_index in names.size():
			var at := points[station_index]
			var lit := on_route.has("%d:%d" % [line_index, station_index])
			draw_circle(at, 4.0 if lit else 2.5, ACCENT if lit else Color(str(line["colour"])))
			draw_set_transform(at + Vector2(0, 8), NAME_ANGLE, Vector2.ONE)
			draw_string(_font, Vector2.ZERO, str(names[station_index]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK if lit else MUTED)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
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
		var drawn := PackedVector2Array()
		for step in path:
			drawn.append(station_point(int(step["line"]), int(step["index"])))
		if drawn.size() > 1:
			draw_polyline(drawn, ACCENT, 3.0)
		for name in _route.get("interchange_stations", []):
			for line_index in _lines.size():
				var names: Array = (_lines[line_index] as Dictionary)["stations"]
				var at_index := names.find(String(name))
				if at_index < 0:
					continue
				draw_arc(station_point(line_index, at_index), 9.0, 0.0, TAU, 18, INK, 1.6)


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
