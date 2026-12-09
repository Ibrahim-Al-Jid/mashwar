class_name Minimap
extends Control
## The same drawing at a fixed scale in the corner of the HUD (PLAN 5.8): the streets around the
## player, the route to the marker, the pickup and drop markers, and the next turn with the
## distance to it.
##
## The geometry comes from MapScreen, so the minimap and the map screen cannot draw two different
## cities: one road graph, one alignment, one route. What this file adds is the window: a fixed
## radius in metres around the player, either north-up or heading-up, with the far streets
## dropped before they are drawn so the cost of the minimap does not grow with the district.

enum Mode { NORTH_UP, HEADING_UP }

const SIZE := Vector2(220, 220)
const BACK := Color(0.07, 0.08, 0.10, 0.86)
const EDGE := Color(0.92, 0.93, 0.95, 0.35)
const ROAD := Color(0.60, 0.62, 0.66)
const ROUTE := Color(0.95, 0.60, 0.12)
const PLAYER := Color(0.20, 0.72, 0.74)
const PICKUP := Color(0.95, 0.60, 0.12)
const DROP := Color(0.20, 0.70, 0.72)
const TEXT := Color(0.92, 0.93, 0.95)

## What the window shows, in metres from the player to its edge.
## The next turn is re-read once the player has moved this far, not every frame: the route can be
## a thousand points long and the answer only changes when the driver does.
const TURN_STEP_M := 5.0

var radius_m := 160.0
var mode := Mode.NORTH_UP

var _roads := PackedVector2Array()
var _route := PackedVector2Array()
var _player := Vector2.ZERO
var _heading := 0.0
var _has_player := false
var _pickup := Vector2.INF
var _drop := Vector2.INF
var _turn := ""
var _turn_m := 0.0
var _turn_checked_at := Vector2.INF
var _font: Font


## Put a minimap under `parent` and hand it back. It reads the city once and nothing else.
static func create(parent: Node, city: Dictionary, radius: float = 160.0) -> Minimap:
	var node := Minimap.new()
	node.radius_m = radius
	node.size = SIZE
	node.clip_contents = true
	parent.add_child(node)
	node.setup(city)
	return node


func setup(city: Dictionary) -> void:
	_roads = MapScreen.road_segments(city.get("graph", null))
	if _font == null:
		# The game's own font, because the turn under the window is Arabic words with a number in
		# them and the fallback face is not the one the rest of the overlay is set in.
		_font = Locale.shared().font()
	queue_redraw()


func set_player(pos: Vector2, heading: float) -> void:
	_player = pos
	_heading = heading
	_has_player = true
	if _turn_checked_at == Vector2.INF or _turn_checked_at.distance_to(pos) > TURN_STEP_M:
		_update_turn()
	queue_redraw()


## The pickup and the drop, so the two markers the player is driving between are on it. A marker
## that is not there is Vector2.INF.
func set_markers(pickup: Vector2, drop: Vector2) -> void:
	_pickup = pickup
	_drop = drop
	queue_redraw()


## The route to the marker, as the map screen drew it: the planner's own path.
func set_route(points: PackedVector2Array) -> void:
	_route = points
	_update_turn()
	queue_redraw()


## The next turn and how far it is: "map.turn.left", 120.0. The words come from the locale table,
## so a turn is the player's own language rather than an English phrase with a number in it.
func set_next_turn(turn_key: String, distance_m: float) -> void:
	_turn = turn_key
	_turn_m = maxf(distance_m, 0.0)
	queue_redraw()


## The turn on the route ahead of the player, worked out here from the geometry the caller already
## handed over: the HUD passes a route and a position, and no second place computes a turn.
func _update_turn() -> void:
	_turn = ""
	_turn_m = 0.0
	_turn_checked_at = _player
	if not _has_player or _route.size() < 3:
		return
	var nearest := 0
	var best := INF
	for index in _route.size():
		var distance := _route[index].distance_to(_player)
		if distance < best:
			best = distance
			nearest = index
	var travelled := best
	var index := nearest + 1
	while index < _route.size():
		travelled += _route[index].distance_to(_route[index - 1])
		if index + 1 < _route.size():
			var incoming := _route[index] - _route[index - 1]
			var outgoing := _route[index + 1] - _route[index]
			if incoming.length() > 0.5 and outgoing.length() > 0.5:
				# A cross product in a plane whose y runs down the screen: positive is a turn to the
				# driver's right, which is the sign this file would otherwise get backwards.
				var cross := incoming.normalized().cross(outgoing.normalized())
				if absf(cross) > 0.35:
					_turn = "map.turn.right" if cross > 0.0 else "map.turn.left"
					_turn_m = travelled
					return
		index += 1


func next_turn_text() -> String:
	if _turn.is_empty():
		return ""
	return Locale.shared().tf("map.turn", [Locale.shared().t(_turn), int(round(_turn_m))])


## The turn as a locale key, so a caller can tell what it is showing without reading the words.
func turn_key() -> String:
	return _turn


## The two markers the window is showing, or Vector2.INF where there is none.
func pickup_point() -> Vector2:
	return _pickup


func drop_point() -> Vector2:
	return _drop


## Where a world point lands in the window: the same point in both modes, rotated so the vehicle
## points up when the mode is heading-up.
func to_window(p: Vector2) -> Vector2:
	var delta := p - _player
	if mode == Mode.HEADING_UP:
		delta = delta.rotated(_heading)
	var scale := minf(size.x, size.y) / (2.0 * radius_m)
	return size * 0.5 + delta * scale


## The segments close enough to be worth drawing. A street further away than the window is
## dropped here rather than drawn and clipped, which is what keeps a minimap cheap in a big
## district.
func visible_segments(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var limit := radius_m * 1.5
	var index := 0
	while index + 1 < points.size():
		var a := points[index]
		var b := points[index + 1]
		if a.distance_to(_player) <= limit or b.distance_to(_player) <= limit:
			out.append(a)
			out.append(b)
		index += 2
	return out


func _ready() -> void:
	# The window is a window: streets past its edge are cut at the edge rather than drawn over
	# the HUD around it.
	clip_contents = true


func _draw() -> void:
	if _font == null:
		_font = Locale.shared().font()
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, BACK)
	draw_rect(box, EDGE, false, 1.5)
	var roads := visible_segments(_roads)
	var drawn := PackedVector2Array()
	drawn.resize(roads.size())
	for index in roads.size():
		drawn[index] = to_window(roads[index])
	draw_multiline(drawn, ROAD, 1.5)
	if _route.size() > 1:
		var route := visible_segments(_route)
		var line := PackedVector2Array()
		line.resize(route.size())
		for index in route.size():
			line[index] = to_window(route[index])
		draw_multiline(line, ROUTE, 3.0)
	_draw_marker(_pickup, PICKUP)
	_draw_marker(_drop, DROP)
	if _has_player:
		var at := size * 0.5
		var forward := Vector2.UP if mode == Mode.NORTH_UP else Vector2.UP
		if mode == Mode.NORTH_UP:
			forward = Vector2.UP.rotated(_heading)
		var side := forward.orthogonal()
		var nose := at + forward * 12.0
		var tail_l := at - forward * 7.0 + side * 6.5
		var tail_r := at - forward * 7.0 - side * 6.5
		draw_colored_polygon(PackedVector2Array([nose, tail_l, tail_r]), PLAYER)
		draw_polyline(PackedVector2Array([nose, tail_l, tail_r, nose]), Color(0.05, 0.06, 0.08), 1.5)
	_draw_turn()


func _draw_marker(at: Vector2, colour: Color) -> void:
	if at == Vector2.INF or not _has_player:
		return
	if at.distance_to(_player) > radius_m * 1.5:
		return
	var p := to_window(at)
	draw_circle(p, 4.5, colour)
	draw_arc(p, 7.0, 0.0, TAU, 14, Color(0.06, 0.07, 0.09), 1.5)


func _draw_turn() -> void:
	var text := next_turn_text()
	if text.is_empty():
		return
	draw_rect(Rect2(Vector2(0.0, size.y - 24.0), Vector2(size.x, 24.0)), Color(0.05, 0.06, 0.08, 0.75))
	var baseline := Vector2(8.0, size.y - 8.0)
	draw_string(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 16.0, 12, TEXT)
	var arrow := Vector2(size.x - 18.0, size.y - 20.0)
	var left := _turn.to_lower().contains("left")
	var dir := Vector2(-1.0, 0.0) if left else Vector2(1.0, 0.0)
	draw_line(arrow, arrow + dir * 10.0, ROUTE, 2.5)
	draw_line(arrow + dir * 10.0, arrow + dir * 5.0 + Vector2(0, -4.0), ROUTE, 2.5)
	draw_line(arrow + dir * 10.0, arrow + dir * 5.0 + Vector2(0, 4.0), ROUTE, 2.5)
