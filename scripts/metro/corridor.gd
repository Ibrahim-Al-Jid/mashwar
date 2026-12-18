class_name MetroCorridor
extends RefCounted
## The Line 1 corridor, built from `data/metro/corridor.json`.
##
## A railway is not a street: the two running tracks sit inside a boundary on each side, the
## overhead line stands above them, and a main road runs beside the boundary rather than a
## building pressed against the rails. This turns the cross-section into boxes a chunk can draw,
## and nothing else: the caller owns where they go, so a test can build a corridor with no city.
##
## Everything here is a box in one array. Rails, sleepers, masts, wire, walls and road are all
## instances of the same unit box, so a hundred metres of corridor is a handful of draw calls.

const PATH := "res://data/metro/corridor.json"

const DECK := Color("625e58")
const RAIL := Color("a3a8a8")
const SLEEPER := Color("6f6a62")
const MAST := Color("565b5e")
const WIRE := Color("3a3f42")
const WALL := Color("a89c8a")
const WALL_CAP := Color("8f8577")
const ROAD := Color("4a4b4d")
const PLATFORM := Color("b9b2a4")
const HALL := Color("cfc7b6")
const HALL_ROOF := Color("8d8577")
const MACHINE := Color("3d4a52")
const GATE := Color("6a7074")
const GATE_ARM := Color("d8d3c4")
const STAIR := Color("9c968a")
const PAINT := Color("e6e2d6")

static var _table := {}


static func table() -> Dictionary:
	if _table.is_empty():
		var file := FileAccess.open(PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				_table = parsed
	return _table


## Track centres, from the gauge and the spacing the cross-section holds.
static func track_centres() -> Array:
	var spacing := float(table().get("tracks", {}).get("centre_spacing_m", 4.2))
	return [-spacing * 0.5, spacing * 0.5]


## Every box a straight run of corridor needs, in metres, in the run's own frame: the run goes
## along +Z from `start` to `start + forward * length`, the corridor's centreline is the origin of
## `across`, and the ground is y = 0.
##
## `crossings` are distances along the run where a street crosses: the boundary stops on each side
## of a crossing, because a wall across a road is a wall the traffic drives through.
static func boxes(start: Vector3, forward: Vector2, length: float,
		crossings: Array = []) -> Array:
	var cfg := table()
	if cfg.is_empty() or length < 0.5:
		return []
	var out: Array = []
	var dir := forward.normalized()
	var across := Vector2(dir.y, -dir.x)
	var yaw := atan2(dir.x, dir.y)
	var tracks: Dictionary = cfg.get("tracks", {})
	var gauge := float(cfg.get("gauge_m", 1.435))
	var spacing := float(tracks.get("centre_spacing_m", 4.2))
	var boundary: Dictionary = cfg.get("boundary", {})
	var wall_offset := float(boundary.get("offset_from_outer_rail_m", 3.0))
	var wall_h := float(boundary.get("height_m", 2.4))
	var catenary: Dictionary = cfg.get("catenary", {})
	var wire_h := float(catenary.get("contact_wire_height_m", 5.0))
	var mast_every := maxf(float(catenary.get("mast_spacing_m", 45.0)), 8.0)
	var road: Dictionary = cfg.get("parallel_road", {})
	var road_w := float(road.get("width_m", 12.0))
	var road_gap := float(road.get("offset_from_wall_m", 2.0))
	var half := spacing * 0.5 + gauge * 0.5 + wall_offset

	# The formation the track stands on, and the sleepers that hold the gauge. A sleeper every
	# 0.65 m is one instance of the same box, which is what makes the run cost one draw call.
	var ballast := 0.42
	out.append(_box(start + Vector3(0, 0.08, 0) + _along(dir, length * 0.5), Vector3(half * 2.0, 0.16, length), yaw, DECK))
	var sleepers := int(floor(length / 0.65))
	for i in sleepers:
		var at := start + _along(dir, (float(i) + 0.5) * 0.65)
		out.append(_box(at + Vector3(0, ballast * 0.5, 0), Vector3(half * 2.0 - wall_offset * 2.0, 0.1, 0.26), yaw, SLEEPER))
	for centre in track_centres():
		for side in [-1.0, 1.0]:
			var offset := float(centre) + float(side) * gauge * 0.5
			var at := start + _across(across, offset) + Vector3(0, ballast + 0.06, 0) + _along(dir, length * 0.5)
			out.append(_box(at, Vector3(0.14, 0.12, length), yaw, RAIL))

	# Overhead line equipment: a mast outside the running lines every `mast_every` metres, its
	# cantilever over the track it serves, and the contact wire itself above each track.
	var masts := int(floor(length / mast_every)) + 1
	for i in masts:
		var along := minf(float(i) * mast_every, length)
		var at := start + _along(dir, along)
		var side := -1.0 if i % 2 == 0 else 1.0
		var foot := at + _across(across, side * (half - 0.5))
		out.append(_box(foot + Vector3(0, wire_h * 0.5, 0), Vector3(0.24, wire_h, 0.24), yaw, MAST))
		out.append(_box(foot + Vector3(0, wire_h - 0.15, 0) - _across(across, side * (half - 0.5) * 0.5),
			Vector3((half - 0.5), 0.12, 0.12), yaw, MAST))
	for centre in track_centres():
		var at := start + _across(across, float(centre)) + Vector3(0, wire_h, 0) + _along(dir, length * 0.5)
		out.append(_box(at, Vector3(0.05, 0.05, length), yaw, WIRE))

	# The boundary on each side, with a gap at every crossing: a wall a road runs through is a
	# wall the traffic drives through, and a level crossing is already drawn by the street.
	var walls := _wall_runs(length, crossings)
	for run in walls:
		var from := float(run[0])
		var to := float(run[1])
		var span := to - from
		if span < 0.5:
			continue
		for side in [-1.0, 1.0]:
			var at := start + _across(across, side * half) + Vector3(0, wall_h * 0.5, 0) + _along(dir, (from + to) * 0.5)
			out.append(_box(at, Vector3(0.3, wall_h, span), yaw, WALL))
			out.append(_box(at + Vector3(0, wall_h * 0.5 + 0.06, 0), Vector3(0.42, 0.12, span), yaw, WALL_CAP))

	# The main road beyond the boundary on each side, which is what stops the corridor reading as
	# a cutting between buildings.
	if bool(road.get("present", true)) and String(road.get("side", "both")) in ["both", "left", "right"]:
		var sides: Array = [-1.0, 1.0] if String(road.get("side", "both")) == "both" else [
			-1.0 if String(road.get("side", "")) == "left" else 1.0]
		for side in sides:
			var at := start + _across(across, float(side) * (half + road_gap + road_w * 0.5)) \
				+ Vector3(0, 0.04, 0) + _along(dir, length * 0.5)
			out.append(_box(at, Vector3(road_w, 0.08, length), yaw, ROAD))
			var dashes := int(floor(length / 9.0))
			for i in dashes:
				var dash_at := start + _across(across, float(side) * (half + road_gap + road_w * 0.5)) \
					+ Vector3(0, 0.09, 0) + _along(dir, (float(i) + 0.5) * 9.0)
				out.append(_box(dash_at, Vector3(0.14, 0.02, 3.0), yaw, PAINT))
	return out


## The stretch of boundary between crossings, as [from, to] pairs along the run.
static func _wall_runs(length: float, crossings: Array) -> Array:
	if crossings.is_empty():
		return [[0.0, length]]
	var sorted_crossings: Array = crossings.duplicate()
	sorted_crossings.sort()
	var out: Array = []
	var cursor := 0.0
	for value in sorted_crossings:
		var at := float(value)
		if at > cursor:
			out.append([cursor, maxf(cursor, at - 4.0)])
		cursor = maxf(cursor, at + 4.0)
	if cursor < length:
		out.append([cursor, length])
	return out


## A station's two platforms and the stair between them, on the same frame as `boxes`: the
## platform on the outside of each track, and a stair that crosses the tracks inside the station
## so a passenger changes direction without leaving it.
static func station_boxes(start: Vector3, forward: Vector2, platform_length: float) -> Array:
	var cfg := table()
	if cfg.is_empty() or platform_length < 4.0:
		return []
	var station: Dictionary = cfg.get("station", {})
	var out: Array = []
	var dir := forward.normalized()
	var across := Vector2(dir.y, -dir.x)
	var yaw := atan2(dir.x, dir.y)
	var height := float(station.get("platform_height_m", 1.0))
	var width := float(station.get("platform_width_m", 3.0))
	var spacing := float(cfg.get("tracks", {}).get("centre_spacing_m", 4.2))
	var gauge := float(cfg.get("gauge_m", 1.435))
	var edge := spacing * 0.5 + gauge * 0.5
	var mid := start + _along(dir, platform_length * 0.5)
	for side in [-1.0, 1.0]:
		var at := mid + _across(across, float(side) * (edge + width * 0.5))
		out.append(_box(at + Vector3(0, height * 0.5, 0), Vector3(width, height, platform_length), yaw, PLATFORM))
		# The platform edge line, so the drop to the track reads from a distance.
		out.append(_box(at + Vector3(0, height + 0.01, 0) - _across(across, float(side) * (width * 0.5 - 0.25)),
			Vector3(0.2, 0.02, platform_length), yaw, PAINT))
	var stair: Dictionary = station.get("stair", {})
	if bool(stair.get("between_platforms", false)):
		var stair_w := float(stair.get("width_m", 2.4))
		# The stair crosses over the tracks: a deck from one platform to the other, with a flight
		# at each end, so it connects them inside the station instead of sending people out to the
		# street and back in through the other entrance.
		var span := (edge + width) * 2.0
		var deck_y := height + 3.2
		out.append(_box(mid + Vector3(0, deck_y, 0), Vector3(span, 0.22, stair_w), yaw, STAIR))
		var steps := 10
		for side in [-1.0, 1.0]:
			var foot := mid + _across(across, float(side) * (edge + width * 0.5))
			for step in steps:
				var t := float(step) / float(steps)
				var at := foot + Vector3(0, height + (deck_y - height) * t + 0.11, 0) \
					- _across(across, float(side) * (width * 0.5 - width * 0.5 * t))
				out.append(_box(at, Vector3(width * 0.5, 0.2, stair_w), yaw, STAIR))
	return out


static func _box(at: Vector3, size: Vector3, yaw: float, colour: Color) -> Dictionary:
	return {"size": size, "pos": at, "yaw": yaw, "colour": colour}


static func _along(dir: Vector2, distance: float) -> Vector3:
	return Vector3(dir.x * distance, 0.0, dir.y * distance)


static func _across(across: Vector2, offset: float) -> Vector3:
	return Vector3(across.x * offset, 0.0, across.y * offset)


## Half the corridor's own width: the outer rail, the boundary offset, and half the wall. This is
## the land the railway occupies, which is what a block has to keep clear of.
static func half_width() -> float:
	var cfg := table()
	if cfg.is_empty():
		return 6.0
	var spacing := float(cfg.get("tracks", {}).get("centre_spacing_m", 4.2))
	var gauge := float(cfg.get("gauge_m", 1.435))
	return spacing * 0.5 + gauge * 0.5 + float(cfg.get("boundary", {}).get("offset_from_outer_rail_m", 3.0)) + 0.15

## The station's ticket hall, built on the pavement side of one platform: the room, the machines
## along its back wall, the ticket window beside them, and the gate line across the far end with
## entry gates on one side and exit gates on the other. The hall is the step between the street and
## the platform, so it is built with the platform and not somewhere else.
static func hall_boxes(start: Vector3, forward: Vector2, side: float = 1.0) -> Array:
	var cfg := table()
	if cfg.is_empty():
		return []
	var station: Dictionary = cfg.get("station", {})
	var out: Array = []
	var dir := forward.normalized()
	var across := Vector2(dir.y, -dir.x)
	var yaw := atan2(dir.x, dir.y)
	var spacing := float(cfg.get("tracks", {}).get("centre_spacing_m", 4.2))
	var gauge := float(cfg.get("gauge_m", 1.435))
	var edge := spacing * 0.5 + gauge * 0.5
	var platform_w := float(station.get("platform_width_m", 3.0))
	var platform_h := float(station.get("platform_height_m", 1.0))
	var hall_w := 9.0
	var hall_l := 14.0
	var hall_h := 3.6
	var centre := start + _across(across, float(side) * (edge + platform_w + hall_w * 0.5 + 1.0)) \
		+ Vector3(0, platform_h + hall_h * 0.5, 0)
	# Floor, roof and the two end walls: the side facing the platform is left open, which is where
	# the gate line stands.
	out.append(_box(centre - Vector3(0, hall_h * 0.5, 0), Vector3(hall_w, 0.18, hall_l), yaw, HALL))
	out.append(_box(centre + Vector3(0, hall_h * 0.5, 0), Vector3(hall_w, 0.2, hall_l), yaw, HALL_ROOF))
	for end in [-1.0, 1.0]:
		var at := centre + _along(dir, float(end) * hall_l * 0.5)
		out.append(_box(at, Vector3(hall_w, hall_h, 0.24), yaw, HALL))
	# The back wall carries the machines and the window.
	var back := centre - _across(across, float(side) * (hall_w * 0.5 - 0.12))
	out.append(_box(back, Vector3(0.24, hall_h, hall_l), yaw, HALL))
	for i in 3:
		var at := back + _along(dir, (float(i) - 1.0) * 3.2) + _across(across, float(side) * 0.55)
		out.append(_box(at - Vector3(0, hall_h * 0.5 - 0.75, 0), Vector3(0.7, 1.5, 0.9), yaw, MACHINE))
	# The ticket window: a counter in the wall with a gap above it.
	var window_at := back - _across(across, float(side) * 0.35) + _along(dir, hall_l * 0.28)
	out.append(_box(window_at - Vector3(0, hall_h * 0.5 - 1.0, 0), Vector3(0.5, 1.1, 2.2), yaw, GATE))
	# The gate line across the platform side of the hall: entry gates on one half, exit on the other,
	# each a cabinet with an arm, and a gap between the gates a person walks through.
	var gate_line := centre + _across(across, float(side) * (hall_w * 0.5 - 0.4))
	var gates := 4
	for i in gates * 2:
		var lane := (float(i) - float(gates * 2 - 1) * 0.5) * 1.1
		var at := gate_line + _along(dir, lane)
		out.append(_box(at - Vector3(0, hall_h * 0.5 - 0.55, 0), Vector3(0.36, 1.1, 0.9), yaw, GATE))
		out.append(_box(at - Vector3(0, hall_h * 0.5 - 1.0, 0) + _across(across, float(side) * 0.42),
			Vector3(0.1, 0.1, 0.75), yaw, GATE_ARM))
	return out


## How far the corridor stands off the street its stations front on. A railway has its own land:
## the two running tracks, the boundary on each side and the road beyond each boundary, with the
## street the station serves left where it is. This is the offset that puts the corridor into the
## blocks beside that street instead of on top of it.
static func reserve_offset_m() -> float:
	var cfg := table()
	var road_w := float(cfg.get("parallel_road", {}).get("width_m", 12.0))
	var gap := float(cfg.get("parallel_road", {}).get("offset_from_wall_m", 2.0))
	return half_width() + gap + road_w + 1.0


## The land the corridor keeps clear of buildings: the tracks, both boundaries and both roads.
static func reserve_half_width() -> float:
	return reserve_offset_m()
