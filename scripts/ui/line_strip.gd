class_name LineStrip
extends Control
## The metro, at a glance, while driving: one line drawn flat along the bottom of the screen, the
## stations on it as ticks, where the player is on that line, which way he is going, and the
## districts either side of him. The shape is the one a player already knows from an open-world
## game: a strip, not a diagram, because it is read in the half second between two junctions.
##
## It shows the line the player is nearest to and hides when no line is near, so a street far from
## the metro keeps the screen to itself. Everything it draws comes from the alignment the game
## already built, so a station that moves moves here too.

const HEIGHT := 76.0
const PAD := 14.0
const SHOW_WITHIN_M := 450.0
const BACK := Color(0.07, 0.08, 0.10, 0.84)
const EDGE := Color(0.92, 0.93, 0.95, 0.22)
const INK := Color(0.93, 0.94, 0.96, 0.92)
const MUTED := Color(0.78, 0.80, 0.84, 0.72)
const PLAYER := Color(0.98, 0.86, 0.30)
const RAIL := Color(0.30, 0.32, 0.36)

## One entry per line: its name, its colour, and its stations in line order with the district each
## stands in and how far along the line it is.
var lines: Array = []
var line_id := ""
var station_name := ""
var along := 0.0
var direction := 1
var left_district := ""
var right_district := ""
var distance_to_line := INF

var _font: Font


func setup(metro: MetroAlignment) -> void:
	lines.clear()
	if metro == null:
		return
	if _font == null:
		_font = load(Locale.FONT_PATH) as Font
	for entry in MetroAlignment.all_lines():
		var id := str(entry.get("id", ""))
		var colour := Color.html(str(entry.get("colour", "#888888")))
		var rows: Array = []
		var run := 0.0
		var previous := Vector2.INF
		for station in entry.get("stations", []):
			var name := str(station.get("name", ""))
			var built: Dictionary = metro.station_named(name)
			if built.is_empty():
				continue
			var pos: Vector2 = built["pos"]
			if previous != Vector2.INF:
				run += previous.distance_to(pos)
			previous = pos
			rows.append({"name": name, "district": str(station.get("district", "")),
				"pos": pos, "at_m": run})
		if rows.is_empty():
			continue
		# The whole line's roster, in line order and across every district, so the two names either
		# side of the player are the two places the line joins even when only one district of it is
		# built in this city.
		var roster: Array = []
		for station in entry.get("stations", []):
			roster.append({"name": str(station.get("name", "")),
				"district": str(station.get("district", ""))})
		var tangent := Vector2.ZERO
		if rows.size() == 1:
			tangent = _single_station_heading(roster, str(rows[0]["name"]))
			run = SHOW_WITHIN_M * 2.0
			rows[0]["at_m"] = run * 0.5
		lines.append({"id": id, "name": str(entry.get("name", id)), "colour": colour,
			"stations": rows, "length_m": run, "roster": roster, "tangent": tangent})
	visible = false


## A one-station district still has a direction. Read it from the real neighbouring station
## positions, never from invented track geometry in the playable district.
func _single_station_heading(roster: Array, name: String) -> Vector2:
	var points := {}
	for station in WorldLayout.shared().stations:
		points[station["name"]] = station["pos"]
	for i in roster.size():
		if str(roster[i]["name"]) != name:
			continue
		var here: Vector2 = points.get(name, Vector2.ZERO)
		var before: Vector2 = points.get(roster[maxi(0, i - 1)]["name"], here)
		var next: Vector2 = points.get(roster[mini(roster.size() - 1, i + 1)]["name"], here)
		return (next - before).normalized()
	return Vector2.ZERO


## Where the player is: the nearest line wins, his place on it is the point of the polyline he is
## closest to, and the direction he is facing says which way the arrow points.
func set_player(pos: Vector2, facing: Vector2) -> void:
	if lines.is_empty():
		visible = false
		return
	var best: Dictionary = {}
	var best_distance := INF
	for line in lines:
		var found := _project(line, pos)
		if float(found["distance"]) < best_distance:
			best_distance = float(found["distance"])
			best = found
			best["line"] = line
	distance_to_line = best_distance
	if best.is_empty() or best_distance > SHOW_WITHIN_M:
		visible = false
		return
	var line: Dictionary = best["line"]
	line_id = str(line["id"])
	along = float(best["along"])
	var stations: Array = line["stations"]
	station_name = str(best["station"])
	# The districts either side of him are the two the nearest station joins: the one behind and
	# the one ahead on the line, so the strip reads as "between these two places".
	var roster: Array = line.get("roster", [])
	var at_roster := 0
	for i in roster.size():
		if str((roster[i] as Dictionary)["name"]) == station_name:
			at_roster = i
			break
	if roster.size() >= 2:
		var behind: Dictionary = roster[maxi(at_roster - 1, 0)]
		var ahead: Dictionary = roster[mini(at_roster + 1, roster.size() - 1)]
		left_district = str(behind["district"])
		right_district = str(ahead["district"])
	else:
		var index := int(best["index"])
		left_district = str((stations[maxi(index - 1, 0)] as Dictionary)["district"])
		right_district = str((stations[mini(index + 1, stations.size() - 1)] as Dictionary)["district"])
	# Which way along the line he is facing, from the segment's own direction.
	var tangent: Vector2 = best["tangent"]
	direction = 1 if facing.dot(tangent) >= 0.0 else -1
	visible = true
	queue_redraw()


## The nearest point on a line to a place: how far away it is, how far along the line, the station
## it belongs to and the direction the line runs there.
func _project(line: Dictionary, pos: Vector2) -> Dictionary:
	var stations: Array = line["stations"]
	if stations.size() == 1:
		var station: Dictionary = stations[0]
		var offset: Vector2 = pos - (station["pos"] as Vector2)
		var tangent: Vector2 = line["tangent"]
		var length_m := float(line["length_m"])
		return {"distance": offset.length(), "along": clampf(float(station["at_m"]) + offset.dot(tangent), 0.0, length_m),
			"index": 0, "station": station["name"], "tangent": tangent}
	var best := {"distance": INF, "along": 0.0, "index": 0, "station": "", "tangent": Vector2.RIGHT}
	for i in range(1, stations.size()):
		var a: Dictionary = stations[i - 1]
		var b: Dictionary = stations[i]
		var pa: Vector2 = a["pos"]
		var pb: Vector2 = b["pos"]
		var ab := pb - pa
		var length_sq := ab.length_squared()
		if length_sq <= 0.0001:
			continue
		var t: float = clampf((pos - pa).dot(ab) / length_sq, 0.0, 1.0)
		var closest := pa + ab * t
		var distance := pos.distance_to(closest)
		if distance < float(best["distance"]):
			var at_m := float(a["at_m"]) + ab.length() * t
			best = {"distance": distance, "along": at_m,
				"index": i - 1 if t < 0.5 else i,
				"station": str(a["name"]) if t < 0.5 else str(b["name"]),
				"tangent": ab.normalized()}
	return best


## The strip's own text, so a test reads what a player reads.
func summary() -> String:
	if not visible:
		return ""
	return "%s | %s %s | %s / %s" % [line_id, station_name,
		"→" if direction > 0 else "←", left_district, right_district]


func _draw() -> void:
	if not visible or lines.is_empty():
		return
	var slab := StyleBoxFlat.new()
	slab.bg_color = BACK
	slab.set_corner_radius_all(16)
	slab.set_border_width_all(1)
	slab.border_color = EDGE
	draw_style_box(slab, Rect2(Vector2.ZERO, size))
	var line: Dictionary = {}
	for entry in lines:
		if str(entry["id"]) == line_id:
			line = entry
	if line.is_empty():
		return
	var colour: Color = line["colour"]
	var stations: Array = line["stations"]
	var total := maxf(float(line["length_m"]), 0.1)
	# The rail runs from under the line's name to the right edge, and a station sits where it is
	# along the line rather than evenly spaced: the strip is a distance, not a list.
	var rail_left := 116.0
	var rail_right := size.x - PAD - 10.0
	var rail_y := size.y * 0.60
	draw_rect(Rect2(rail_left, rail_y - 3.0, rail_right - rail_left, 6.0), RAIL)
	draw_rect(Rect2(rail_left, rail_y - 3.0, rail_right - rail_left, 6.0), Color(colour.r, colour.g,
		colour.b, 0.35))
	var x_of := func(at_m: float) -> float:
		return rail_left + clampf(at_m / total, 0.0, 1.0) * (rail_right - rail_left)
	# Every station is a tick; the three nearest him get their names, because a name on a strip is
	# read once and a wall of names is read never.
	var nearest := 0
	var best := INF
	for i in stations.size():
		var at_m := float((stations[i] as Dictionary)["at_m"])
		if absf(at_m - along) < best:
			best = absf(at_m - along)
			nearest = i
	for i in stations.size():
		var station: Dictionary = stations[i]
		var x: float = x_of.call(float(station["at_m"]))
		var near := absi(i - nearest) <= 1
		draw_rect(Rect2(x - 2.0, rail_y - (12.0 if near else 7.0), 4.0,
			(24.0 if near else 14.0)), INK if near else MUTED)
		if near:
			var label := Locale.shared().station(str(station["name"]))
			var width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(_font, Vector2(clampf(x - width * 0.5, rail_left, rail_right - width),
				rail_y - 16.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
	# His place on the line, as an arrow pointing the way he is going.
	var px: float = x_of.call(along)
	var arrow := PackedVector2Array([
		Vector2(px + 9.0 * float(direction), rail_y),
		Vector2(px - 6.0 * float(direction), rail_y - 8.0),
		Vector2(px - 6.0 * float(direction), rail_y + 8.0)])
	draw_colored_polygon(arrow, PLAYER)
	draw_circle(Vector2(px, rail_y), 3.0, Color(1, 1, 1, 0.9))
	# The line's own name, in its own colour, at the left end of the strip.
	draw_rect(Rect2(PAD, size.y * 0.5 - 9.0, 6.0, 18.0), colour)
	draw_string(_font, Vector2(PAD + 12.0, size.y * 0.5 + 5.0), Locale.shared().station_line(str(line["id"])),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	# The districts either side of him, under the rail: what is on his left and what is ahead.
	if not left_district.is_empty() or not right_district.is_empty():
		var text := "%s · %s" % [_district_word(left_district), _district_word(right_district)]
		draw_string(_font, Vector2(rail_left, size.y - 6.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MUTED)


func _district_word(id: String) -> String:
	if id.is_empty():
		return "-"
	var pretty := id.replace("_", " ").capitalize()
	return Locale.shared().district(id, pretty)
