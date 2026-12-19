class_name MapScreen
extends Control
## The map: one drawing from the road graph and the metro data (PLAN 5.8, PHASES 3.10).
##
## Nothing here is hand-drawn. The streets are the graph's own edges, so a street the player can
## drive is a street on the map and a street the graph does not carry is not drawn; the three
## lines and all 89 stations come from data/metro/*.json in line order. If the map and the street
## disagree, the map is wrong and this file is fixed.
##
## The route line is the same path the journey planner prices: `route_line` is the graph's own
## `path` between the two nodes and `route_distance_m` is that path's length, so the line on the
## map and the distance a two-leg job charges its drive leg for are one route and cannot drift.

signal closed
## The network page was asked for: the map shows this district's streets and the line that runs
## through it, and the whole three-line network is a page of its own behind this button.
signal network_requested

const SCENE_PATH := "res://scenes/map_screen.tscn"

const PAPER := Color(0.93, 0.91, 0.86)
const GROUND := Color(0.88, 0.86, 0.80)
const INK := Color(0.12, 0.12, 0.14)
const BLOCK_COLOUR := Color(0.83, 0.80, 0.73)
const ROAD_COLOUR := Color(0.17, 0.18, 0.21)
const FOOT_COLOUR := Color(0.52, 0.50, 0.46, 0.55)
const ROUTE_COLOUR := Color(0.95, 0.60, 0.12)
const PLAYER_COLOUR := Color(0.20, 0.70, 0.72)
const PANEL_COLOUR := Color(0.10, 0.11, 0.13, 0.94)
const PANEL_TEXT := Color(0.86, 0.87, 0.89)

## The map takes this much of the width; the network list has the rest.
const MAP_SHARE := 0.72

## A station name is the smallest text on this page and the one the player reads, so it is never
## drawn below this size at 1280 wide, and it grows with the screen. A name that will not fit at
## that size is left out rather than shrunk: the map's hierarchy is the route, the streets, then
## the names, and an unreadable name is worse than no name.
## A district name is a heading on the page, not a street name: larger than a station name, in the
## muted ink a map prints districts in, and never confused with the streets the player drives.
const DISTRICT_LABEL_PX := 18
const DISTRICT_INK := Color(0.35, 0.33, 0.30)
## How far inside the page a neighbour's name is pulled when its own centre is past the edge.
const DISTRICT_EDGE_PAD := 8.0
## The station finder is rebuilt after this much movement, so a walk does not re-plan every frame.
const FINDER_STEP_M := 10.0

## The band at the foot of the network panel where the district line is drawn: the station columns
## stop above it, so the line has a place of its own instead of being drawn through the last names.
const DISTRICT_BAND := 62.0
const MIN_LABEL_PX := 12
const LABEL_BASE_WIDTH := 1280.0
const LABEL_GAP := 4.0

## How far the page scales. 1 is the whole district fitted to the map area, which is what the
## screen opens at, and 8 is close enough to read a junction and the names on it. A wheel step or
## a pinch moves the scale by a ratio rather than an amount, so zooming in and back out returns
## the page to where it started.
const MIN_ZOOM := 1.0
const MAX_ZOOM := 8.0
const WHEEL_STEP := 1.12

var city: Dictionary = {}
var graph: CityGraph
var alignment: MetroAlignment

var _blocks: Array = []
var _roads := PackedVector2Array()
var _foot := PackedVector2Array()
var _lines: Array = []
var _stations: Array = []
var _station_labels: Array = []
var _network_button: Button = null
var _back_button: Button = null
var _network: Array = []
## Every district the world places, so the page can name the ones whose ground reaches it instead
## of pretending the district it is fitted to is the whole city.
var _districts: Array = []
var _world := Rect2()
var _player := Vector2.ZERO
var _heading := 0.0
var _has_player := false
var _markers: Array = []
var _route := PackedVector2Array()
var _route_m := 0.0
var _zoom := 1.0
var _pan := Vector2.ZERO
var _font: Font
var _dragging := false
var _touches := {}
## The clock the station finder reads, in game minutes, and the rows it last produced. The rows are
## rebuilt when the player has moved FINDER_STEP_M or the clock has moved a minute, not every frame.
var _at_minutes := 480.0
var _finder_rows: Array = []
var _finder_checked_at := Vector2.INF
var _finder_checked_minute := -1.0


# --- what the drawing is made of --------------------------------------------------------

## Every road in the graph, as pairs of points in world metres, so the whole street network is
## one draw call and one source.
static func road_segments(from_graph: CityGraph) -> PackedVector2Array:
	return _segments_of(from_graph, CityGraph.EdgeKind.ROAD)


static func foot_segments(from_graph: CityGraph) -> PackedVector2Array:
	return _segments_of(from_graph, CityGraph.EdgeKind.FOOTPATH)


static func _segments_of(from_graph: CityGraph, kind: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if from_graph == null:
		return out
	for edge in from_graph.edges:
		if int(edge["kind"]) != kind:
			continue
		out.append(from_graph.node_pos(int(edge["a"])))
		out.append(from_graph.node_pos(int(edge["b"])))
	return out


## The three lines with their stations in line order, read from the line files: all 89 of them,
## not only the ones whose district is built.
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


## Every station on the three lines, in line order: the list the screen draws and the list a
## player reads down a line.
static func station_list() -> Array:
	var out: Array = []
	for entry in network():
		var names: Array = entry["stations"]
		for name in names:
			out.append({"name": str(name), "line": str(entry["id"])})
	return out


static func station_count() -> int:
	return station_list().size()


## The driving route to a marker, as the planner prices it: the graph's own path, so the line on
## the map and the distance the planner charges for are the same route.
static func route_line(from_graph: CityGraph, from_node: int, to_node: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if from_graph == null or from_node < 0 or to_node < 0:
		return out
	var path := from_graph.path(from_node, to_node)
	for id in path:
		out.append(from_graph.node_pos(int(id)))
	return out


static func route_distance_m(from_graph: CityGraph, from_node: int, to_node: int) -> float:
	if from_graph == null or from_node < 0 or to_node < 0:
		return 0.0
	return from_graph.path_length(from_graph.path(from_node, to_node))


# --- the screen -------------------------------------------------------------------------

## Put the map on screen under `parent` and hand back the node.
static func open(parent: Node, the_city: Dictionary) -> MapScreen:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("MapScreen: cannot load %s" % SCENE_PATH)
		return null
	var node: MapScreen = packed.instantiate()
	parent.add_child(node)
	node.build(the_city)
	return node


## The map takes the pointer itself, and clips its streets to the page. Set here rather than in
## _ready so a screen built outside the tree behaves like one in it: without this the Control
## passes every drag and wheel up the tree, and the zoom and pan below are fields the transform
## reads and nothing in the build ever writes.
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _ready() -> void:
	_font = ThemeDB.fallback_font
	if _network.is_empty() and not city.is_empty():
		build(city)
	_build_buttons()


## Read the city once: the streets, the alignment and the line list. Nothing here writes to the
## graph or to the metro data.
## What the drawing is, so nobody later reads it as a bug: the streets are every ROAD edge of
## the graph, which is what the player can drive, and the footpaths are the FOOTPATH edges, drawn
## as light dashes under them. The stations drawn on the district are the ones that stand in it;
## the other stations of the three lines have no position in this district's plane and are not
## given invented ones, which is why all 89 are listed in the panel instead.
func build(the_city: Dictionary) -> void:
	city = the_city
	graph = city.get("graph", null)
	_roads = road_segments(graph)
	_foot = foot_segments(graph)
	_blocks.clear()
	for block in city.get("blocks", []):
		_blocks.append(block["rect"])
	_network = network()
	_districts.clear()
	for entry in WorldLayout.shared().districts:
		_districts.append({
			"id": str(entry["id"]),
			"name": str(entry["name"]),
			"centre": entry["centre"],
			"size": entry["size"],
		})
	_stations.clear()
	_lines.clear()
	alignment = MetroAlignment.new()
	alignment.build(city)
	for line in alignment.lines:
		var points := PackedVector2Array()
		for segment in alignment.segments:
			if str(segment["line"]) != str(line["id"]):
				continue
			points.append_array(segment["points"])
		_lines.append({
			"id": str(line["id"]),
			"name": str(line.get("name", line["id"])),
			"colour": Color(str(line.get("colour", "#888888"))),
			"points": points,
		})
	for station in alignment.stations:
		_stations.append({
			"name": str(station["name"]),
			"pos": station["pos"],
			"depth": str(station.get("depth", "")),
		})
	_world = _bounds()
	if _font == null:
		_font = ThemeDB.fallback_font
	queue_redraw()


func _bounds() -> Rect2:
	var out := Rect2()
	if graph == null or graph.nodes.is_empty():
		return out
	var first: Vector2 = graph.nodes[0]["pos"]
	out = Rect2(first, Vector2.ZERO)
	for node in graph.nodes:
		out = out.expand(node["pos"])
	return out.grow(24.0)


func set_player(pos: Vector2, heading: float) -> void:
	_player = pos
	_heading = heading
	_has_player = true
	if _finder_checked_at == Vector2.INF or _finder_checked_at.distance_to(pos) > FINDER_STEP_M \
			or absf(_finder_checked_minute - _at_minutes) >= 1.0:
		_refresh_finder()
	queue_redraw()


## The game clock, in minutes of the day: the next train is read at the hour the player is playing.
func set_clock(at_minutes: float) -> void:
	_at_minutes = at_minutes
	if absf(_finder_checked_minute - _at_minutes) >= 1.0:
		_refresh_finder()


func _refresh_finder() -> void:
	_finder_checked_at = _player
	_finder_checked_minute = _at_minutes
	if not _has_player or city.is_empty():
		_finder_rows = []
		return
	_finder_rows = StationFinder.rows(city, _player, _at_minutes)


## The station finder as the page lettered it: the nearest entrance, how far it is, and the next
## train on each line it serves.
func finder_rows() -> Array:
	return _finder_rows


func set_markers(list: Array) -> void:
	_markers = list.duplicate(true)
	queue_redraw()


## Draw the driving route to a node, replanned from wherever the player is now: the route line is
## replanned when the player leaves it, which is what keeps it the route he is actually driving.
func route_to(node_id: int) -> void:
	if graph == null or not _has_player:
		return
	var from_node := graph.nearest_node(_player)
	_route = route_line(graph, from_node, node_id)
	_route_m = route_distance_m(graph, from_node, node_id)
	queue_redraw()


func clear_route() -> void:
	_route = PackedVector2Array()
	_route_m = 0.0
	queue_redraw()


func route_distance_m_now() -> float:
	return _route_m


## What the screen draws, in the order it draws it: the three lines, each with its stations in
## line order. The test reads this to prove the screen and the line files agree.
func rendered_order() -> Array:
	var out: Array = []
	for line in _network:
		var names: Array = line["stations"]
		for name in names:
			out.append({"name": str(name), "line": str(line["id"])})
	return out


func drawn_station_count() -> int:
	return _stations.size()


## The stations the page draws, by name, in line order: the ones that stand in this district.
func drawn_station_names() -> Array:
	var out: Array = []
	for station in _stations:
		out.append(str(station["name"]))
	return out


func line_colours() -> Array:
	var out: Array = []
	for line in _lines:
		out.append(line["colour"])
	return out


# --- panning and zooming ----------------------------------------------------------------

## The scale the page is drawn at, 1 being the whole district fitted to the map area.
func zoom_level() -> float:
	return _zoom


## How far the page has been dragged from the district's centre, in world metres.
func pan_offset() -> Vector2:
	return _pan


## Move the drawing by a screen distance, the way a drag does: the paper stays put and the
## streets travel under the finger.
func pan_by(screen_delta: Vector2) -> void:
	var scale := _scale()
	if scale <= 0.0:
		return
	_pan -= screen_delta / scale
	_clamp_pan()
	queue_redraw()


## Scale about a point on the page: the street under that point stays under it, so a wheel or a
## pinch zooms the map instead of sliding it away from the finger.
func zoom_at(screen_point: Vector2, factor: float) -> void:
	if factor <= 0.0:
		return
	var before := _scale()
	if before <= 0.0:
		return
	var area := map_area()
	var world_at := (screen_point - area.get_center()) / before + _world.get_center() + _pan
	_zoom = clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	var after := _scale()
	if is_equal_approx(after, before):
		return
	_pan = world_at - _world.get_center() - (screen_point - area.get_center()) / after
	_clamp_pan()
	queue_redraw()


## The district's centre is never dragged out of the map area: the streets can be moved to the
## edge of the page and no further, so a pan can never leave an empty frame behind.
func _clamp_pan() -> void:
	var limit := _world.size * 0.5
	_pan.x = clampf(_pan.x, -limit.x, limit.x)
	_pan.y = clampf(_pan.y, -limit.y, limit.y)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			zoom_at(button.position, WHEEL_STEP)
			accept_event()
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			zoom_at(button.position, 1.0 / WHEEL_STEP)
			accept_event()
		elif button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging:
			pan_by(motion.relative)
			accept_event()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
		_dragging = _touches.size() == 1
		accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		var span_before := _touch_span()
		_touches[drag.index] = drag.position
		if _touches.size() >= 2:
			var span_now := _touch_span()
			if span_before > 0.0 and span_now > 0.0:
				zoom_at(_touch_centre(), span_now / span_before)
		else:
			pan_by(drag.relative)
		accept_event()


## How far apart the two fingers on the page are, or 0 with fewer than two down.
func _touch_span() -> float:
	if _touches.size() < 2:
		return 0.0
	var keys := _touches.keys()
	keys.sort()
	return (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]] as Vector2)


func _touch_centre() -> Vector2:
	var keys := _touches.keys()
	keys.sort()
	return ((_touches[keys[0]] as Vector2) + (_touches[keys[1]] as Vector2)) * 0.5


# --- the drawing ------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var area := map_area()
	draw_rect(area, GROUND)
	var block_scale := _scale()
	for rect in _blocks:
		var at := to_screen(rect.position)
		draw_rect(Rect2(at, rect.size * block_scale), BLOCK_COLOUR)
	# The hierarchy on the page is the route first, then the streets the player drives, then the
	# footpaths. A footpath is not a street the player drives, so it is dashed, thin and light:
	# it says where an alley runs without competing with the grid that is the actual information.
	var foot := _screen_points(_foot)
	var step := 0
	while step + 1 < foot.size():
		draw_dashed_line(foot[step], foot[step + 1], FOOT_COLOUR, 1.0, 4.0)
		step += 2
	draw_multiline(_screen_points(_roads), ROAD_COLOUR, 2.0)
	for line in _lines:
		var points: PackedVector2Array = line["points"]
		if points.size() > 1:
			draw_polyline(_screen_points(points), line["colour"], 3.0)
	if _route.size() > 1:
		draw_polyline(_screen_points(_route), ROUTE_COLOUR, 4.0)
	for station in _stations:
		draw_circle(to_screen(station["pos"]), 3.5, INK)
	for label in district_labels():
		var district_box: Rect2 = label["box"]
		draw_rect(district_box.grow(4.0), PAPER)
		draw_string(_font, district_box.position, Locale.shared().district(str(label["id"]), str(label["name"])), HORIZONTAL_ALIGNMENT_CENTER, district_box.size.x, DISTRICT_LABEL_PX, DISTRICT_INK)
	for label in place_station_labels():
		draw_string(_font, (label["at"] as Vector2) + Vector2(6, -4), Locale.shared().station(String(label["name"])), HORIZONTAL_ALIGNMENT_LEFT, -1, label_size(), INK)
	for marker in _markers:
		var at := to_screen(marker.get("pos", Vector2.ZERO))
		draw_circle(at, 6.0, Color(str(marker.get("colour", "#d99a1f"))))
		draw_arc(at, 9.0, 0.0, TAU, 16, INK, 1.5)
	if _has_player:
		_draw_player()
	var spec: Dictionary = city.get("spec", {})
	var name := Locale.shared().district(str(spec.get("id", "")), str(spec.get("name", "")))
	if not name.is_empty():
		var title_at := area.position + Vector2(14, 30)
		draw_rect(_text_patch(title_at, name, 22), PAPER)
		draw_string(_font, title_at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	var finder_at := area.position + Vector2(14, 76)
	for row in _finder_rows:
		var text := str(row)
		draw_rect(_text_patch(finder_at, text, 14), PAPER)
		draw_string(_font, finder_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
		finder_at.y += 20.0
	if _route.size() > 1:
		var route_text := Locale.shared().tf("map.route", [_route_m])
		var route_at := area.position + Vector2(14, 52)
		draw_rect(_text_patch(route_at, route_text, 14), PAPER)
		draw_string(_font, route_at, route_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ROUTE_COLOUR)
	_draw_network_panel()


## A patch of paper behind a line of text, so a street or the route line does not run through the
## district's name and the route's distance when the page is panned under them.
func _text_patch(baseline: Vector2, text: String, px: int) -> Rect2:
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return Rect2(baseline + Vector2(-6.0, -float(px) - 2.0), Vector2(width + 12.0, float(px) * 1.5 + 4.0))


## The world the page is showing, which moves with the pan and shrinks with the zoom: the district
## names are chosen from this, so a name appears when its ground reaches the page and leaves when
## it does not.
func visible_world() -> Rect2:
	var area := map_area()
	var scale := _scale()
	if scale <= 0.0:
		return _world
	return Rect2(_world.get_center() + _pan - area.size / (2.0 * scale), area.size / scale)


## The district names on the page: every district whose ground reaches it, except the one the page
## is fitted to, which is the heading at the top of the map. A neighbour whose centre is past the
## edge is named at the edge it lies past rather than left out.
func district_labels() -> Array:
	var out: Array = []
	if _font == null:
		_font = ThemeDB.fallback_font
	var own := str((city.get("spec", {}) as Dictionary).get("id", ""))
	var area := map_area()
	var visible := visible_world()
	for district in _districts:
		if str(district["id"]) == own:
			continue
		var size: Vector2 = district["size"]
		var centre: Vector2 = district["centre"]
		if not Rect2(centre - size * 0.5, size).intersects(visible):
			continue
		var at := to_screen(Vector2(
			clampf(centre.x, visible.position.x, visible.end.x),
			clampf(centre.y, visible.position.y, visible.end.y)))
		var text := Locale.shared().district(str(district["id"]), str(district["name"]))
		var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DISTRICT_LABEL_PX).x
		# The name is centred on the point, so it is the name's own half width that has to clear
		# the edge, not the point: a label clamped by its centre hangs off the page by half of it.
		if width > area.size.x - DISTRICT_EDGE_PAD * 2.0:
			continue
		at.x = clampf(at.x, area.position.x + DISTRICT_EDGE_PAD + width * 0.5, area.end.x - DISTRICT_EDGE_PAD - width * 0.5)
		at.y = clampf(at.y, area.position.y + DISTRICT_EDGE_PAD + float(DISTRICT_LABEL_PX), area.end.y - DISTRICT_EDGE_PAD)
		out.append({
			"id": str(district["id"]),
			"name": str(district["name"]),
			"at": at,
			"box": Rect2(Vector2(at.x - width * 0.5, at.y - float(DISTRICT_LABEL_PX)), Vector2(width, float(DISTRICT_LABEL_PX) * 1.3)),
		})
	return out


## The size a station name is drawn at: never below MIN_LABEL_PX at 1280 wide, and it grows with
## the screen.
func label_size() -> int:
	return maxi(MIN_LABEL_PX, int(round(float(MIN_LABEL_PX) * size.x / LABEL_BASE_WIDTH)))


## The station names this page can carry: inside the map, never touching each other, and never
## below the label size. A station on the drawn route is lettered before one he is only passing.
func place_station_labels() -> Array:
	if _font == null:
		_font = ThemeDB.fallback_font
	var area := map_area()
	var label_px := label_size()
	var order: Array = []
	for station in _stations:
		order.append({"station": station, "rank": 0 if _near_route(station["pos"]) else 1})
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["rank"]) < int(b["rank"]))
	var boxes: Array = []
	var labels: Array = []
	for entry in order:
		var station: Dictionary = entry["station"]
		var at := to_screen(station["pos"])
		var text := str(station["name"])
		var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
		var box := Rect2(at + Vector2(6.0, -4.0 - float(label_px)), Vector2(width, float(label_px) * 1.3))
		if box.position.x < area.position.x + 2.0 or box.end.x > area.end.x - 2.0:
			continue
		if box.position.y < area.position.y + 2.0 or box.end.y > area.end.y - 2.0:
			continue
		var clear := true
		for other in boxes:
			if (other as Rect2).intersects(box.grow(LABEL_GAP)):
				clear = false
				break
		if not clear:
			continue
		boxes.append(box)
		labels.append({"at": at, "name": text, "box": box})
	_station_labels = labels
	return labels


## The names drawn on the map, in the order they were placed. Read-only, for the tests.
func station_labels() -> Array:
	return _station_labels


## Whether a station stands on the route line the map is showing.
func _near_route(pos: Vector2) -> bool:
	for point in _route:
		if (point as Vector2).distance_to(pos) < 20.0:
			return true
	return false


func map_area() -> Rect2:
	var width := size.x * MAP_SHARE
	return Rect2(Vector2(8, 8), Vector2(maxf(width - 16.0, 1.0), maxf(size.y - 16.0, 1.0)))


## The district's own extent, in world metres: the rectangle the page is fitted to.
func world_rect() -> Rect2:
	return _world


func _scale() -> float:
	var area := map_area()
	if _world.size.x <= 0.0 or _world.size.y <= 0.0:
		return 1.0
	return minf(area.size.x / _world.size.x, area.size.y / _world.size.y) * _zoom


func to_screen(p: Vector2) -> Vector2:
	var area := map_area()
	return area.get_center() + (p - (_world.get_center() + _pan)) * _scale()


func _screen_points(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(points.size())
	for index in points.size():
		out[index] = to_screen(points[index])
	return out


## The player's arrow on the page, as three points: the nose and the two tails. Kept out of _draw
## so a check can ask where the arrow points instead of trusting that it points anywhere.
func player_shape() -> PackedVector2Array:
	var at := to_screen(_player)
	var forward := Vector2.RIGHT.rotated(-_heading)
	var side := forward.orthogonal()
	return PackedVector2Array([
		at + forward * 11.0,
		at - forward * 6.0 + side * 6.0,
		at - forward * 6.0 - side * 6.0,
	])


func player_point() -> Vector2:
	return to_screen(_player)


func _draw_player() -> void:
	var at := to_screen(_player)
	draw_colored_polygon(player_shape(), PLAYER_COLOUR)
	draw_arc(at, 13.0, 0.0, TAU, 20, INK, 1.2)


## The list of every station, in line order, one column per line: the part of 3.10 that says the
## map lists all 89 stations in line order rather than only the ones standing in this district.
## The two things a page needs to be usable with a thumb and with a pad: a way to the network and
## a way back. Both are Buttons rather than drawn text so focus and the pad's A work on them.
func _build_buttons() -> void:
	if _network_button != null:
		return
	_network_button = _page_button(Locale.shared().t("map.network"))
	_network_button.pressed.connect(func() -> void: network_requested.emit())
	add_child(_network_button)
	_back_button = _page_button(Locale.shared().t("map.back"))
	_back_button.pressed.connect(func() -> void: close())
	add_child(_back_button)
	_place_buttons()
	_network_button.grab_focus()


func _page_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 46)
	button.add_theme_font_size_override("font_size", 17)
	var normal := StyleBoxFlat.new()
	normal.bg_color = PANEL_COLOUR
	normal.set_corner_radius_all(9)
	normal.border_color = Color(0.95, 0.60, 0.12, 0.7)
	normal.set_border_width_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.18, 0.20, 0.24)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", PANEL_TEXT)
	Locale.shared().themed(button)
	return button


func _place_buttons() -> void:
	if _network_button == null:
		return
	var area := map_area()
	_network_button.position = Vector2(area.position.x + 10.0, area.position.y + 10.0)
	_back_button.position = Vector2(area.position.x + 10.0 + _network_button.size.x + 10.0, area.position.y + 10.0)


func _draw_network_panel() -> void:
	var area := map_area()
	var panel := Rect2(Vector2(area.end.x + 8.0, 8.0), Vector2(maxf(size.x - area.end.x - 16.0, 1.0), maxf(size.y - 16.0, 1.0)))
	draw_rect(panel, PANEL_COLOUR)
	var total := 0
	for line in _network:
		total += (line["stations"] as Array).size()
	draw_string(_font, panel.position + Vector2(12, 22), Locale.shared().tf("map.count", [total, _network.size()]), HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 24.0, 14, PANEL_TEXT)
	# The district line at the foot of the panel gets its own band: the station columns stop above
	# it rather than being drawn through by it.
	var blurb := _district_blurb()
	var reserve: float = DISTRICT_BAND if blurb != "" else 0.0
	var columns := maxi(_network.size(), 1)
	var column_w := (panel.size.x - 24.0) / float(columns)
	for index in _network.size():
		var line: Dictionary = _network[index]
		var x := panel.position.x + 12.0 + column_w * float(index)
		var colour := Color(str(line["colour"]))
		var names: Array = line["stations"]
		draw_string(_font, Vector2(x, panel.position.y + 46.0), "%s (%d)" % [str(line["name"]), names.size()], HORIZONTAL_ALIGNMENT_LEFT, column_w - 6.0, 12, colour)
		var top := panel.position.y + 60.0
		var room := panel.size.y - 76.0 - reserve
		var step := room / float(maxi(names.size(), 1))
		if names.size() > 1:
			draw_line(Vector2(x + 4.0, top), Vector2(x + 4.0, top + step * float(names.size() - 1)), colour, 2.0)
		for row in names.size():
			var y := top + step * float(row)
			draw_circle(Vector2(x + 4.0, y), 1.6, colour)
			draw_string(_font, Vector2(x + 10.0, y + 3.0), Locale.shared().station(str(names[row])), HORIZONTAL_ALIGNMENT_LEFT, column_w - 12.0, 9, PANEL_TEXT)
	_draw_district_line(panel)


## The district the player is standing in, and what it is like, along the bottom of the panel: the
## map answers "where am I" in words as well as in a dot. The line comes from data/content.
## The district the player is standing in, from the content file, in the language in force.
func _district_blurb() -> String:
	if not _has_player:
		return ""
	return Content.shared().blurb_for(WorldLayout.shared().district_of(_player))


func _draw_district_line(panel: Rect2) -> void:
	var blurb := _district_blurb()
	if blurb == "":
		return
	var top: float = panel.end.y - DISTRICT_BAND
	draw_line(Vector2(panel.position.x + 12.0, top), Vector2(panel.end.x - 12.0, top), Color(1, 1, 1, 0.18), 1.0)
	draw_string(_font, Vector2(panel.position.x + 12.0, top + 14.0),
		Locale.shared().tf("map.district.here", [Locale.shared().district(WorldLayout.shared().district_of(_player))]),
		HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 24.0, 12, PANEL_TEXT)
	draw_multiline_string(_font, Vector2(panel.position.x + 12.0, top + 30.0), blurb,
		HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 24.0, 10, 2, PANEL_TEXT)


func close() -> void:
	closed.emit()
	queue_free()
