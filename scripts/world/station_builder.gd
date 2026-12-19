class_name StationBuilder
extends RefCounted
## One station, as a building rather than a marker.
##
## A station stands beside the street it serves: the street's own cross-section says where the
## sidewalk ends, so the footprint starts there and the road is never built over. Inside the
## footprint it is a station a passenger would recognise: a name band in the line colour over
## the door, a canopy, an open concourse with a line of ticket gates, stairs and escalators
## down to the platform, and a platform on the track side.
##
## Everything it draws is a box for the caller's MultiMesh, so a station costs one draw call
## like the rest of the chunk it stands in. Underground stations show their headhouse: the
## platform is below the street and only the way down is on the surface.

const STOREY_M := 3.4
const CONCOURSE_Y := 0.65           # concourse floor above the street
const CANOPY_Y := 3.2
const GATE_HEIGHT_M := 1.0
const GATE_WIDTH_M := 0.6
const GATE_GAP_M := 0.95
const STEP_RISE_M := 0.30
const STEP_RUN_M := 0.34
const SIGN_BAND_M := 1.15
const FRONTAGE_GAP_M := 0.4
const PLATFORM_WIDTH_M := 3.4
## How far the rails stand from the platform's lip, and how far the track runs past each end of the
## platform, so a set is seen arriving out of the tunnel and leaving into it.
const TRACK_SETBACK_M := 1.55
## How far the rails run past each end of the platform. It has to hold the whole set: a nine-car
## train is about 200 m long, and a line that stops 45 m past the platform leaves the far end of it
## extrapolated into the tunnel behind the station.
const TRACK_RUN_ON_M := 140.0
const PLATFORM_Y := 0.95
# Playable section elevations, not surveyed platform depths. The roster determines the section.
const TUNNEL_PLATFORM_Y := -4.2
const PLATFORM_SLAB_M := 0.35

const WALL := Color(0.80, 0.78, 0.73)
const WALL_DARK := Color(0.62, 0.60, 0.56)
const ROOF := Color(0.52, 0.51, 0.49)
const FLOOR := Color(0.70, 0.69, 0.65)
## The lip on each tread, dark enough to separate one step from the next in a flat-lit stair.
const NOSING := Color(0.40, 0.39, 0.36)
const GLASS := Color(0.34, 0.44, 0.50)
const STEEL := Color(0.58, 0.60, 0.62)
const DARK := Color(0.10, 0.10, 0.11)
const SIGN_FACE := Color(0.95, 0.95, 0.93)
const UNIFORM := Color(0.20, 0.28, 0.40)
## The hall's own surfaces: a tiled wall, a darker floor and a panelled ceiling, so the room reads as
## a station interior rather than as the same grey box as everything else.
const HALL_WALL := Color(0.88, 0.87, 0.83)
const HALL_TILE := Color(0.62, 0.70, 0.72)
const HALL_FLOOR := Color(0.52, 0.53, 0.55)
const HALL_CEILING := Color(0.90, 0.89, 0.85)
const TUNNEL_BORE := Color(0.30, 0.29, 0.28)
## The finishes the Cairo stations actually wear: a cream tile floor with dark joints, a yellow
## tactile strip along the platform lip, cream wall tiles to chest height and a deep green band above
## them, and a coffered ceiling with lit panels inside the grid.
const TILE_M := 1.2
const TILE := Color(0.87, 0.83, 0.74)
const GROUT := Color(0.45, 0.43, 0.40)
const TACTILE := Color(0.86, 0.72, 0.18)
const BAND := Color(0.10, 0.30, 0.26)
const CEIL_PANEL := Color(0.90, 0.89, 0.85)
const CEIL_GRID := Color(0.55, 0.54, 0.51)
const SKIN := Color(0.62, 0.46, 0.34)
## The lettering on a direction board. Near black on the white face: a board is read from across a
## platform, so the face carries the contrast and the line colour is the border around it.
const BOARD_INK := Color(0.05, 0.05, 0.06)
const LAMP := Color(1.0, 0.93, 0.74)
const PAINT := Color(0.92, 0.92, 0.88)


const KIT_PATH := "res://data/metro/station_kit.json"

## A depot yard: long enough to stable a handful of sets on three roads, wide enough for the shed
## over half of it, and set behind the station building rather than beside the carriageway.
const YARD_LONG_M := 42.0
const YARD_DEEP_M := 15.0
const YARD_SHED_H := 5.2
const ROAD_PITCH_M := 4.2
const TRACK_GAUGE_M := 1.435
const YARD_ROADS := [0, 1, 2]
const YARD_GROUND := Color(0.44, 0.43, 0.41)

static var _kit := {}


## The parts of a station and the layouts it can be built in, read once. A station is built from
## this table, so a new kind of station is a data change and not a builder change.
static func kit() -> Dictionary:
	if _kit.is_empty():
		var file := FileAccess.open(KIT_PATH, FileAccess.READ)
		if file == null:
			push_error("StationBuilder: the station kit is missing at %s" % KIT_PATH)
			return {}
		var parsed = JSON.parse_string(file.get_as_text())
		file.close()
		_kit = parsed if parsed is Dictionary else {}
	return _kit


const FLEET_PATH := "res://data/metro/fleet.json"

static var _depots := {}


## The stations the fleet data calls depots, with the lines that stable sets there. A depot is a
## fact about the fleet, not about the building, so it is read from fleet.json rather than guessed
## from a station's size or its position at the end of a line.
static func depots() -> Dictionary:
	if _depots.is_empty():
		var file := FileAccess.open(FLEET_PATH, FileAccess.READ)
		if file == null:
			push_error("StationBuilder: the fleet data is missing at %s" % FLEET_PATH)
			return {}
		var parsed = JSON.parse_string(file.get_as_text())
		file.close()
		var data: Dictionary = parsed if parsed is Dictionary else {}
		var lines: Dictionary = data.get("lines", {})
		for line_id in lines:
			var row: Dictionary = lines[line_id]
			for entry in row.get("depots", []):
				var name := String((entry as Dictionary).get("station", ""))
				if name.is_empty():
					continue
				var found: Dictionary = _depots.get(name, {"lines": [], "kinds": []})
				(found["lines"] as Array).append(String(line_id))
				(found["kinds"] as Array).append(String((entry as Dictionary).get("kind", "yard")))
				_depots[name] = found
	return _depots


static func is_depot(name: String) -> bool:
	return depots().has(name)


## The yard beside a depot station: stabling roads under a shed, buffer stops and a pair of lamps,
## laid parallel to the street the station fronts, behind the station building rather than beside
## the carriageway. Returns what it placed, so a test can check it.
static func yard(station: Dictionary, graph: CityGraph, out: Array) -> Dictionary:
	var name := String(station.get("name", ""))
	if not is_depot(name):
		return {}
	var street := _street_at(graph, station["pos"])
	var direction: Vector2 = street["direction"]
	var across := Vector2(direction.y, -direction.x)
	var width := float(street["width"])
	var parts := StreetSection.of(width)
	var sidewalk := float(parts["sidewalk"])
	var side := _side_of(street, station["pos"])
	var layout := layout_for(station)
	var deep_m := float(layout.get("deep_m", 12.0))
	var offset := width * 0.5 + sidewalk + FRONTAGE_GAP_M + deep_m + YARD_DEEP_M * 0.5
	var centre: Vector2 = (street["point"] as Vector2) + across * (offset * side)
	var yaw := atan2(direction.x, direction.y)
	var placed := 0
	_add(out, Vector3(YARD_LONG_M, 0.15, YARD_DEEP_M),
		Vector3(centre.x, 0.075, centre.y), yaw, YARD_GROUND)
	placed += 1
	for road in YARD_ROADS:
		var lateral := (float(road) - float(YARD_ROADS.size() - 1) * 0.5) * ROAD_PITCH_M
		var road_centre: Vector2 = centre + across * lateral
		for rail in [-1.0, 1.0]:
			var r: Vector2 = road_centre + across * (float(rail) * TRACK_GAUGE_M * 0.5)
			_add(out, Vector3(YARD_LONG_M * 0.92, 0.12, 0.08),
				Vector3(r.x, 0.27, r.y), yaw, STEEL)
			placed += 1
		var stop_at: Vector2 = road_centre + direction * (YARD_LONG_M * 0.46)
		_add(out, Vector3(0.6, 0.9, ROAD_PITCH_M * 0.5),
			Vector3(stop_at.x, 0.45, stop_at.y), yaw, DARK)
		placed += 1
	var shed_at: Vector2 = centre - direction * (YARD_LONG_M * 0.2)
	_add(out, Vector3(YARD_LONG_M * 0.45, YARD_SHED_H, YARD_DEEP_M * 0.86),
		Vector3(shed_at.x, YARD_SHED_H * 0.5, shed_at.y), yaw, WALL_DARK)
	placed += 1
	for lamp in [-1.0, 1.0]:
		var l: Vector2 = centre + direction * (YARD_LONG_M * 0.42) \
			+ across * (float(lamp) * YARD_DEEP_M * 0.44)
		_add(out, Vector3(0.18, 4.2, 0.18), Vector3(l.x, 2.1, l.y), yaw, STEEL)
		_add(out, Vector3(0.5, 0.16, 0.5), Vector3(l.x, 4.25, l.y), yaw, LAMP)
		placed += 2
	return {"name": name, "kind": "depot", "roads": YARD_ROADS.size(), "pieces": placed,
		"centre": centre, "direction": direction, "footprint": Rect2(centre - Vector2(
			YARD_LONG_M, YARD_DEEP_M) * 0.5, Vector2(YARD_LONG_M, YARD_DEEP_M))}


## Which layout a station is built in. An interchange is its own layout, not a bigger ordinary
## station: two lines meeting is a different building from one line passing through.
static func layout_for(station: Dictionary) -> Dictionary:
	var layouts: Dictionary = kit().get("layouts", {})
	var id := "interchange" if (station.get("lines", []) as Array).size() > 1 else "ordinary"
	var layout: Dictionary = layouts.get(id, {})
	if layout.is_empty():
		return {"id": id}
	var out := layout.duplicate(true)
	out["id"] = id
	return out


## Builds one station into `out` and returns what it placed, so a test can check it:
## {name, parts, footprint, street_width, street_class, gates, steps, door, yaw, depth}.
static func boxes(station: Dictionary, graph: CityGraph, out: Array) -> Dictionary:
	var street := _street_at(graph, station["pos"])
	var direction: Vector2 = street["direction"]
	var across := Vector2(direction.y, -direction.x)
	var width := float(street["width"])
	var parts := StreetSection.of(width)
	var sidewalk := float(parts["sidewalk"])
	var kerb := float(parts["kerb_height"])
	var side := _side_of(street, station["pos"])
	var layout := layout_for(station)
	var long_m := float(layout.get("long_m", 18.0))
	var deep_m := float(layout.get("deep_m", 12.0))
	# The building starts past the sidewalk, on the side of the street the station is on, so
	# it never stands in the carriageway it serves.
	var offset := width * 0.5 + sidewalk + FRONTAGE_GAP_M + deep_m * 0.5
	var base := (street["point"] as Vector2) + across * (offset * side)
	var yaw := atan2(-direction.y, direction.x)
	# A station near a junction would put its corner into the cross street, so it slides
	# along its own street until the whole footprint is clear of every carriageway.
	for shift in [0.0, 4.0, -4.0, 8.0, -8.0, 12.0, -12.0, 16.0, -16.0, 22.0, -22.0]:
		var try_centre: Vector2 = base + direction * float(shift)
		var try_boxes: Array = []
		var try_report := _build_into(station, graph, try_boxes, street, try_centre, direction,
			across, side, width, kerb, sidewalk, long_m, deep_m, yaw, layout)
		if _clear_of_roads(graph, try_report["footprint"] as Rect2):
			out.append_array(try_boxes)
			return try_report
	return _build_into(station, graph, out, street, base, direction, across, side, width,
		kerb, sidewalk, long_m, deep_m, yaw, layout)


## Draws one candidate placement. `boxes` decides where; this decides what.
static func _build_into(station: Dictionary, graph: CityGraph, out: Array, street: Dictionary,
		centre: Vector2, direction: Vector2, across: Vector2, side: float, width: float,
		kerb: float, sidewalk: float, long_m: float, deep_m: float, yaw: float,
		layout: Dictionary = {}) -> Dictionary:
	if layout.is_empty():
		layout = layout_for(station)
	var first_box := out.size()
	var kit_parts: Dictionary = kit().get("parts", {})
	var part := func(id: String) -> Dictionary: return kit_parts.get(id, {})
	var frame_kit: Dictionary = part.call("structure")
	var band_kit: Dictionary = part.call("name_band")
	var canopy_kit: Dictionary = part.call("canopy")
	var door_kit: Dictionary = part.call("door")
	var stair_kit: Dictionary = part.call("stairs")
	var shaft_kit: Dictionary = part.call("escalator")
	var platform_kit: Dictionary = part.call("platform")
	var sign_kit: Dictionary = part.call("sign")
	var light_kit: Dictionary = part.call("light")
	var name := str(station.get("name", ""))
	var slug := name.to_lower().replace(" ", "_").replace("'", "").replace("-", "_")
	var depth := str(station.get("depth", MetroAlignment.DEPTH_AT_GRADE))
	var lines: Array = station.get("lines", [])
	var interchange := lines.size() > 1
	var parts := StreetSection.of(width)

	var report := {
		"name": name, "parts": [], "footprint": Rect2(),
		"street_width": width, "street_class": String(parts["id"]),
		"gates": 0, "machines": 0, "steps": 0, "door": centre, "yaw": yaw, "depth": depth, "side": side,
		"fittings": [],
		"centre": centre, "long_m": long_m, "deep_m": deep_m,
		"layout": String(layout.get("id", "ordinary")), "platforms": [],
		"name_ar": str(station.get("name_ar", "")), "sign_pos": Vector3.ZERO,
		"kerb_pos": Vector3.ZERO, "face_yaw": atan2(-side * across.x, -side * across.y),
	}

	# `side` says which side of the street the plot is on, so the front of the building, the
	# door and the canopy all face the road rather than the back of the block.
	var to_street := -side
	var half_long := long_m * 0.5
	var half_deep := deep_m * 0.5
	var front := (-half_deep + 0.1) * side


	# The structure: a roof on columns, walls at the back and the sides, and an open front, so
	# the concourse and the gate line read from the street.
	var height := _height_for(depth, float(layout.get("height_storeys", 1.4)))
	# The front of the station is read from the pavement, in the order a passenger meets it: the
	# door, the canopy over it, and the name band hanging from the canopy's leading edge. The band
	# is the frontmost surface over the door on purpose: a band on the wall behind a projecting
	# canopy, or tucked under a roof that oversails it, is a sign the structure hides from the
	# pavement, which is exactly where a passenger reads it from.
	var door_h := float(door_kit.get("height_m", 2.6))
	var canopy_t := float(canopy_kit.get("thickness_m", 0.28))
	var canopy_d := float(canopy_kit.get("depth_m", 2.6))
	var canopy_w := float(canopy_kit.get("width_m", 6.0))
	var band_h := float(band_kit.get("height_m", SIGN_BAND_M))
	var canopy_clear := float(canopy_kit.get("head_clear_m", 0.3))
	# The canopy has to clear the door, and it also carries the name band on its leading edge, so it
	# has to be high enough that the band's bottom edge clears a person walking underneath it.
	var canopy_y := maxf(float(canopy_kit.get("y_m", CANOPY_Y)),
		maxf(door_h + kerb + canopy_clear + canopy_t * 0.5,
			kerb + float(band_kit.get("walk_clear_m", 2.1)) + band_h - canopy_t * 0.5))
	var roof_y := height + kerb
	var column := float(frame_kit.get("column_m", 0.55))
	var wall_m := float(frame_kit.get("wall_m", 0.35))
	var roof_m := float(frame_kit.get("roof_m", 0.35))
	var parapet := float(frame_kit.get("parapet_m", 0.5))
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_add(out, Vector3(column, height, column),
			_place(centre, direction, across, corner.x * (half_long - 0.4), corner.y * (half_deep - 0.4), height * 0.5 + kerb),
			yaw, WALL)
	# Back wall and the two side walls, with the front left open.
	_add(out, Vector3(long_m, height, wall_m),
		_place(centre, direction, across, 0.0, (half_deep - 0.2) * side, height * 0.5 + kerb), yaw, WALL)
	for s in [-1.0, 1.0]:
		_add(out, Vector3(wall_m, height, deep_m),
			_place(centre, direction, across, s * (half_long - 0.2), 0.0, height * 0.5 + kerb), yaw, WALL)
	# Roof slab and a parapet that keeps it from reading as a floating lid.
	_add(out, Vector3(long_m + 1.2, roof_m, deep_m + 1.2),
		_place(centre, direction, across, 0.0, 0.0, roof_y + 0.17), yaw, ROOF)
	for edge in [[Vector3(long_m + 1.2, parapet, 0.2), 0.0, half_deep + 0.5],
			[Vector3(long_m + 1.2, parapet, 0.2), 0.0, -half_deep - 0.5],
			[Vector3(0.2, parapet, deep_m + 1.2), half_long + 0.5, 0.0],
			[Vector3(0.2, parapet, deep_m + 1.2), -half_long - 0.5, 0.0]]:
		_add(out, edge[0] as Vector3,
			_place(centre, direction, across, float(edge[1]), float(edge[2]), roof_y + 0.55), yaw, ROOF)
	report["parts"].append("structure")

	# The name, over the door, in the line colour with a white face for the lettering.
	var line_colour := _line_colour(lines)
	var band_deep := float(band_kit.get("depth_m", 0.35))
	var band_face := float(band_kit.get("face_m", 0.1))
	var face_h := band_h * float(band_kit.get("face_fraction", 0.78))
	# The face hugs this station's own name, the way a real station fascia does: the name fills
	# most of the painted face with a margin at each end, so a five letter name gets a narrow band
	# and a nineteen letter name gets a wide one. A minimum width keeps a short name from becoming
	# a plaque, and the frontage caps it.
	var own_chars := str(station.get("name_ar", "")).length()
	var advance := float(band_kit.get("advance_em", 0.52))
	var name_m := float(own_chars) * face_h * advance
	var face_w := clampf(name_m * float(band_kit.get("hug", 1.28)), float(band_kit.get("min_m", 4.0)), long_m * 0.92)
	var band_wide := minf(0.96, (face_w + 0.7) / long_m)
	# The band hangs from the canopy's leading edge, so its top meets the canopy's top and it
	# projects as far out as the canopy does. Nothing over the door is in front of it.
	var band_y := canopy_y + canopy_t * 0.5 - band_h * 0.5
	var fascia_out := canopy_d
	var face_out := fascia_out + band_deep * 0.5 + band_face * 0.5
	# The band is handed to the view with the face, so the board and the panel painted on it are
	# placed by one piece of arithmetic. Both are drawn by the view, not the chunk, because the
	# face needs a material of its own.
	report["band_box"] = {
		"size": Vector3(long_m * band_wide, band_h, band_deep),
		"pos": _place(centre, direction, across, 0.0, front + to_street * fascia_out, band_y),
	}
	report["sign_pos"] = _place(centre, direction, across, 0.0, front + to_street * face_out, band_y)
	report["band_out"] = fascia_out + band_deep * 0.5
	report["canopy_out"] = canopy_d
	report["kerb_y"] = kerb
	report["face_width"] = face_w
	report["face_height"] = face_h
	report["band_height"] = band_h
	report["canopy_top"] = canopy_y + canopy_t * 0.5
	report["band_bottom"] = band_y - band_h * 0.5
	report["band_top"] = band_y + band_h * 0.5
	report["roof_y"] = roof_y
	# The painted face is not a chunk box: a name board is a painted panel that reads white in the
	# shade under its own canopy, so it is handed to the view to draw with a material of its own.
	# A shaded white box is only as bright as the light on it, which under a canopy is not white.
	report["face_box"] = {
		"size": Vector3(face_w, face_h, band_face),
		"pos": _place(centre, direction, across, 0.0, front + to_street * face_out, band_y),
		"yaw": yaw,
	}
	report["line_colour"] = line_colour
	report["parts"].append("name_band")

	# The door and the canopy over it.
	var door_w := float(door_kit.get("width_m", 3.4))
	# A canopy narrower than the sign it carries looks like the sign was bolted on afterwards.
	canopy_w = maxf(canopy_w, face_w + 0.8)
	var door_pos := _place(centre, direction, across, 0.0, front + to_street * 0.1, door_h * 0.5 + kerb)
	# The entrance apron connects the door to the existing sidewalk; it does not replace the block.
	var apron_depth := deep_m * 0.5 + sidewalk + FRONTAGE_GAP_M - absf(front + to_street * 0.1)
	var apron_centre := _place(centre, direction, across, 0.0,
		front + to_street * (0.1 + apron_depth * 0.5), kerb - 0.04)
	_add(out, Vector3(door_w, 0.08, apron_depth), apron_centre, yaw, FLOOR)
	report["parts"].append("plaza")
	# Share the actual frontage with the crowd simulation. The street cross-section is a total
	# width, so the centre of the sidewalk is half that width minus half the sidewalk.
	var road_centre: Vector2 = (street["point"] as Vector2) + direction * (centre - (street["point"] as Vector2)).dot(direction)
	var pavement := road_centre + across * side * (width * 0.5 - sidewalk * 0.5)
	report["frontage"] = {"street": pavement, "tangent": direction, "outward": across * side,
		"sidewalk_width": sidewalk, "span": minf(long_m, 15.0), "apron_width": door_w,
		"kerb_height": kerb, "road_centre": road_centre}
	# The opening shows a room behind it: a lit floor, a ceiling and a back wall with a lamp over it,
	# so a station door reads as a way in rather than a hole cut in the building.
	var inside_kit: Dictionary = part.call("interior")
	var vestibule := float(inside_kit.get("vestibule_m", 2.4))
	var jamb := float(inside_kit.get("jamb_m", 0.35))
	var inward := -to_street
	for side_of_door in [-1.0, 1.0]:
		_add(out, Vector3(jamb, door_h + 0.25, 0.5),
			_place(centre, direction, across, side_of_door * (door_w * 0.5 + jamb * 0.5), front,
				(door_h + 0.25) * 0.5 + kerb), yaw, WALL)
	# The frontage either side of the doorway. Without it the hall's street side was open to the
	# pavement along its whole width, and a passenger walking the concourse near the front dropped
	# off the edge of the floor onto the street below it.
	var side_wall := maxf(0.0, (deep_m - door_w - jamb * 2.0) * 0.5)
	if side_wall > 0.2:
		for side_of_door in [-1.0, 1.0]:
			_add(out, Vector3(side_wall, door_h, 0.5),
				_place(centre, direction, across,
					side_of_door * (door_w * 0.5 + jamb + side_wall * 0.5), front,
					door_h * 0.5 + kerb), yaw, WALL)
			out[out.size() - 1]["solid"] = true
		_add(out, Vector3(deep_m, 1.1, 0.5),
			_place(centre, direction, across, 0.0, front, door_h + 0.4 + kerb + 0.55), yaw, WALL)
		out[out.size() - 1]["solid"] = true
	_add(out, Vector3(door_w + jamb * 2.0, 0.3, 0.5),
		_place(centre, direction, across, 0.0, front, door_h + 0.4 + kerb), yaw, WALL)
	_add(out, Vector3(door_w, 0.08, vestibule),
		_place(centre, direction, across, 0.0, front + inward * (vestibule * 0.5), kerb + 0.08), yaw, FLOOR)
	_add(out, Vector3(door_w, 0.1, vestibule),
		_place(centre, direction, across, 0.0, front + inward * (vestibule * 0.5), door_h + kerb - 0.05), yaw, WALL_DARK)
	_add(out, Vector3(door_w + 0.5, door_h, float(inside_kit.get("back_wall_m", 0.2))),
		_place(centre, direction, across, 0.0, front + inward * vestibule, door_h * 0.5 + kerb), yaw, WALL)
	_add(out, Vector3(door_w * 0.66, float(inside_kit.get("lamp_m", 0.14)), 0.3),
		_place(centre, direction, across, 0.0, front + inward * (vestibule - 0.15), door_h - 0.3 + kerb), yaw, LAMP)
	_add(out, Vector3(canopy_w, canopy_t, canopy_d),
		_place(centre, direction, across, 0.0, front + to_street * 1.4, canopy_y), yaw, STEEL)
	for corner in [-1.0, 1.0]:
		_add(out, Vector3(0.22, canopy_y, 0.22),
			_place(centre, direction, across, corner * canopy_w * 0.45, front + to_street * 2.4, canopy_y * 0.5), yaw, STEEL)
	for i in 3:
		_add(out, Vector3(1.4, 0.14, 0.5),
			_place(centre, direction, across, -2.0 + float(i) * 2.0, front + to_street * 1.4, canopy_y - 0.2), yaw, LAMP)
	report["parts"].append("canopy")
	report["parts"].append("door")
	report["parts"].append("interior")

	# The concourse floor and the gate line across it: gates with a gap a passenger walks
	# through, which is what makes it a station and not a shed.
	# The concourse floor. At an underground station the way down to the platform is a well cut
	# through it, so the floor is laid as two slabs with the stair's own width between them: a
	# single slab over the stair is a lid, and a player walking the hall would cross it and never
	# find the descent.
	var stair_slot := 0.0
	var stair_width := float(kit().get("parts", {}).get("stairs", {}).get("width_m", 3.0))
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		stair_slot = long_m * 0.45
	# The floor runs wall to wall. Stopping short of the door wall left a strip of street slab at the
	# threshold, and a passenger hugging the wall on his way to the machines stepped off the edge of
	# the concourse and dropped to it.
	var floor_depth := deep_m
	# The threshold under the doorway, between the top of the street steps and the hall floor. The
	# hall slab stops short of the door line, and what showed through the gap was the street slab a
	# storey below it: a passenger who had climbed the steps dropped back to the pavement in the
	# doorway and could not climb out again.
	# The box is turned by the station's yaw, so its long side is written in the across axis: the
	# threshold runs from the top of the street steps to the hall slab and is a doorway wide.
	_add(out, Vector3(door_w + jamb * 2.0, 0.2, 1.7),
		_place(centre, direction, across, 0.0, front + inward * 0.05, CONCOURSE_Y), yaw, HALL_FLOOR)
	out[out.size() - 1]["walk"] = true
	if stair_slot <= 0.0:
		_add(out, Vector3(long_m - 1.2, 0.2, floor_depth),
			_place(centre, direction, across, 0.0, 0.2, CONCOURSE_Y), yaw, HALL_FLOOR)
		out[out.size() - 1]["walk"] = true
		_tile_field(out, centre, direction, across, -(long_m - 1.2) * 0.5, (long_m - 1.2) * 0.5,
			-floor_depth * 0.5 + 0.2, floor_depth * 0.5 + 0.2, CONCOURSE_Y + 0.1, yaw)
	else:
		# The slot is cut where the stair actually is: its centre is the stair's own x along the
		# hall, not half the hall away from it.
		var half_len := (long_m - 1.2) * 0.5
		var slot_centre := -half_long * 0.45
		var near_len: float = (slot_centre - stair_width * 0.5) - (-half_len)
		var far_len: float = half_len - (slot_centre + stair_width * 0.5)
		if near_len > 0.4:
			_add(out, Vector3(near_len, 0.2, floor_depth),
				_place(centre, direction, across, -half_len + near_len * 0.5, 0.2, CONCOURSE_Y), yaw, HALL_FLOOR)
			out[out.size() - 1]["walk"] = true
			_tile_field(out, centre, direction, across, -half_len, -half_len + near_len,
				-floor_depth * 0.5 + 0.2, floor_depth * 0.5 + 0.2, CONCOURSE_Y + 0.1, yaw)
		if far_len > 0.4:
			_add(out, Vector3(far_len, 0.2, floor_depth),
				_place(centre, direction, across, slot_centre + stair_width * 0.5 + far_len * 0.5,
					0.2, CONCOURSE_Y), yaw, HALL_FLOOR)
			out[out.size() - 1]["walk"] = true
			_tile_field(out, centre, direction, across, slot_centre + stair_width * 0.5,
				slot_centre + stair_width * 0.5 + far_len, -floor_depth * 0.5 + 0.2,
				floor_depth * 0.5 + 0.2, CONCOURSE_Y + 0.1, yaw)
	var gate_kit: Dictionary = kit_parts.get("gates", {})
	var gate_width := float(gate_kit.get("width_m", GATE_WIDTH_M))
	var gate_gap := float(gate_kit.get("gap_m", GATE_GAP_M))
	var gate_height := float(gate_kit.get("height_m", GATE_HEIGHT_M))
	var gate_offset := float(gate_kit.get("line_offset_m", -1.0))
	var gate_span := long_m - 6.0
	var gates := int(maxf(float(gate_kit.get("min_gates", 2)), floor(gate_span / (gate_width + gate_gap))))
	var gate_start := -gate_span * 0.5
	var gate_lines := maxi(1, int(layout.get("gate_lines", 1)))
	# One gap in the line is a passenger's gap, not a seam between two boxes: the kit's 0.2 m
	# between gates is narrower than the body that has to walk through it, so the middle opening is
	# cut to a shoulder's width and everything past it shifts along.
	var walk_gap_m := float(gate_kit.get("walk_gap_m", 0.95))
	var walk_extra := maxf(0.0, walk_gap_m - gate_gap)
	var gate_mid := int(gates * 0.5)
	var centres: Array = []
	for line_index in gate_lines:
		var row := gate_offset - float(line_index) * 2.4
		for i in gates:
			var shift := (walk_extra if i >= gate_mid else 0.0) - walk_extra * 0.5
			var x := gate_start + (float(i) + 0.5) * (gate_width + gate_gap) + shift
			if line_index == 0:
				centres.append(x)
			var gate_at := _place(centre, direction, across, x, row, CONCOURSE_Y + gate_height * 0.5 + 0.1)
			_add(out, Vector3(gate_width, gate_height, 1.1), gate_at, yaw, STEEL)
			# A gate is something a passenger walks into, not through: it carries a collider, and
			# the only way past the line is the gap between two of them.
			out[out.size() - 1]["solid"] = true
			var gate_stand := _place(centre, direction, across, x, row + to_street * 0.9, CONCOURSE_Y + 0.1)
			# A gate is published by id the way a door is: the walker reads a list, it never walks
			# the scene tree looking for a box that happens to be gate-sized.
			report["fittings"].append({
				"id": "%s.gate.%d.%d" % [slug, line_index, i], "kind": "gate",
				"station": name, "line": line_index,
				"position": Vector2(gate_at.x, gate_at.z), "y": gate_at.y, "yaw": yaw,
				"width_m": gate_width, "height_m": gate_height,
				"stand_m": Vector2(gate_stand.x, gate_stand.z),
			})
			_add(out, Vector3(gate_width * 0.5, 0.1, 0.1),
				_place(centre, direction, across, x, row, CONCOURSE_Y + gate_height + 0.15), yaw, DARK)
	# The gap between two gates, nearest the middle of the hall: a passenger walks through it, so
	# anything recording the flow - a camera, most of all - needs the gap rather than the row.
	var walk_gap := gate_start
	if centres.size() > gate_mid and gate_mid > 0:
		walk_gap = (float(centres[gate_mid - 1]) + float(centres[gate_mid])) * 0.5
	report["gate_gap"] = _place(centre, direction, across, walk_gap, gate_offset, CONCOURSE_Y + 0.12)
	report["gate_row"] = gate_offset
	report["gates"] = gates * gate_lines
	report["parts"].append("gates")

	# The ticket machines stand in the concourse on the street side of the gate line, in a bank of
	# their own beside the wall, with the staffed window in the wall next to them. Every station
	# gets the same kit; the district decides the finishes, the kit decides the structure.
	var machine_kit: Dictionary = kit_parts.get("ticket_machines", {})
	var bank := int(machine_kit.get("bank", 3))
	var machine_w := float(machine_kit.get("width_m", 0.78))
	var machine_h := float(machine_kit.get("height_m", 1.55))
	var machine_d := float(machine_kit.get("depth_m", 0.62))
	var screen_h := float(machine_kit.get("screen_m", 0.34))
	# On the street side of the gate line, which is where a passenger can reach them: a machine
	# behind the gates is a machine that sells to someone who has already got through.
	var bank_row := gate_offset + to_street * 1.6
	var bank_x := -(gate_span * 0.5 + machine_w * 1.9)
	for i in bank:
		var row := bank_row + (float(i) - float(bank - 1) * 0.5) * (machine_d + 0.5)
		var at := _place(centre, direction, across, bank_x, row, CONCOURSE_Y + machine_h * 0.5 + 0.1)
		_add(out, Vector3(machine_w, machine_h, machine_d), at, yaw, DARK)
		out[out.size() - 1]["solid"] = true
		# Where a passenger stands to use it: in front of the face, not inside the box.
		var stand := _place(centre, direction, across, bank_x - to_street * (machine_d * 0.5 + 0.45), row,
			CONCOURSE_Y + 0.1)
		report["fittings"].append({
			"id": "%s.machine.%d" % [slug, i], "kind": "machine",
			"station": name, "position": Vector2(at.x, at.z), "yaw": yaw,
			"width_m": machine_w, "height_m": machine_h,
			"stand_m": Vector2(stand.x, stand.z),
		})
		_add(out, Vector3(machine_w * 0.8, screen_h, 0.06),
			_place(centre, direction, across, bank_x, row, CONCOURSE_Y + machine_h * 0.72), yaw, GLASS)
		_add(out, Vector3(machine_w * 0.7, 0.1, 0.12),
			_place(centre, direction, across, bank_x, row, CONCOURSE_Y + machine_h * 0.45), yaw, STEEL)
	report["machines"] = bank
	report["parts"].append("ticket_machines")
	# Where a passenger stands to use the bank, so the game knows what a press near it means.
	report["machine_pos"] = _place(centre, direction, across, bank_x,
		bank_row + to_street * 0.6, CONCOURSE_Y + 1.0)
	report["gate_pos"] = _place(centre, direction, across, 0.0, gate_offset, CONCOURSE_Y + 1.0)
	var window_w := float(machine_kit.get("window_m", 2.4))
	var window_h := float(machine_kit.get("window_h_m", 1.15))
	_add(out, Vector3(window_w, window_h, 0.16),
		_place(centre, direction, across, bank_x - machine_w * 1.6, bank_row,
			CONCOURSE_Y + 1.1 + window_h * 0.5), yaw, GLASS)
	_add(out, Vector3(window_w + 0.3, 0.16, 0.5),
		_place(centre, direction, across, bank_x - machine_w * 1.6, bank_row, CONCOURSE_Y + 1.05), yaw, STEEL)
	# The clerk behind the window: a person, not an empty counter. They stand inside the wall line,
	# turned to the concourse, and the window is theirs to work.
	var clerk_x := bank_x - machine_w * 1.6
	var clerk_row := bank_row - to_street * 0.75
	_add(out, Vector3(0.42, 1.0, 0.3),
		_place(centre, direction, across, clerk_x, clerk_row, CONCOURSE_Y + 0.6), yaw, UNIFORM)
	_add(out, Vector3(0.36, 0.62, 0.28),
		_place(centre, direction, across, clerk_x, clerk_row, CONCOURSE_Y + 1.35), yaw, UNIFORM)
	_add(out, Vector3(0.24, 0.26, 0.24),
		_place(centre, direction, across, clerk_x, clerk_row, CONCOURSE_Y + 1.76), yaw, SKIN)
	# The ceiling of the hall: a panelled soffit under the roof, with a lit fitting between each pair
	# of panels. Without a surface here the room is lit on the floor and black above it.
	var hall_height := 3.5
	# The soffit covers the whole hall: a ceiling narrower than the room leaves a gap all round it,
	# and what shows through that gap is the dark roof above.
	_add(out, Vector3(long_m - 0.1, 0.30, deep_m - 0.1),
		_place(centre, direction, across, 0.0, 0.0, CONCOURSE_Y + hall_height + 0.15), yaw, CEIL_GRID)
	out[out.size() - 1]["interior"] = true
	# Coffered: panels set into the grid, each one a little below the beams, so the ceiling has depth
	# instead of being one flat lid.
	var panel := 1.5
	var cols := int(floor((long_m - 1.0) / panel))
	var rows := int(floor((deep_m - 1.0) / panel))
	for c in cols:
		for r in rows:
			var px := -(long_m - 1.0) * 0.5 + (float(c) + 0.5) * panel
			var pz := -(deep_m - 1.0) * 0.5 + (float(r) + 0.5) * panel
			_add(out, Vector3(panel - 0.16, 0.10, panel - 0.16),
				_place(centre, direction, across, px, pz, CONCOURSE_Y + hall_height - 0.18), yaw, CEIL_PANEL)
			out[out.size() - 1]["interior"] = true
	for fitting in [-1.0, -0.34, 0.34, 1.0]:
		_add(out, Vector3(1.6, 0.12, 0.9),
			_place(centre, direction, across, float(fitting) * long_m * 0.24, 0.2,
				CONCOURSE_Y + hall_height - 0.09), yaw, LAMP)
	out[out.size() - 1]["interior"] = true
	# The bore the platforms stand in. A tunnel station that stops at the end of its platform is a
	# room with a black hole either side of it: the running tunnel carries on in both directions, so
	# it is drawn as a tube - a floor, a ceiling and two walls - past the platform and into the dark.
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		var bore_reach := half_long + 34.0
		var bore_y: float = TUNNEL_PLATFORM_Y + 3.9
		_add(out, Vector3(15.0, 0.3, bore_reach * 2.0),
			_place(centre, direction, across, 0.0, 0.0, bore_y), yaw, TUNNEL_BORE)
		_add(out, Vector3(15.0, 0.3, bore_reach * 2.0),
			_place(centre, direction, across, 0.0, 0.0, TUNNEL_PLATFORM_Y - 0.35), yaw, TUNNEL_BORE)
		for bore_side in [-1.0, 1.0]:
			_add(out, Vector3(0.35, 4.2, bore_reach * 2.0),
				_place(centre, direction, across, bore_side * 7.6, 0.0, TUNNEL_PLATFORM_Y + 1.9), yaw, TUNNEL_BORE)
	# A tunnel station's hall is enclosed: its only way out is the door. The structure is built with an
	# open front so a street-level station reads from the pavement, and under the street that open
	# front looks straight out at the night sky, which no lamp can fill.
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		var door_gap := door_w * 0.5 + float(inside_kit.get("jamb_m", 0.35))
		for wall_side in [-1.0, 1.0]:
			var seg_len: float = half_long - door_gap
			if seg_len > 0.3:
				_add(out, Vector3(seg_len, hall_height, 0.24),
					_place(centre, direction, across, wall_side * (door_gap + seg_len * 0.5), front,
						CONCOURSE_Y + hall_height * 0.5), yaw, HALL_WALL)
		_add(out, Vector3(door_gap * 2.0, hall_height - door_h, 0.24),
			_place(centre, direction, across, 0.0, front,
				CONCOURSE_Y + door_h + (hall_height - door_h) * 0.5), yaw, HALL_WALL)
	# The walls: cream tiles to chest height, a deep green band above them, cream again to the ceiling.
	for wall_side in [-1.0, 1.0]:
		var wall_z: float = wall_side * (deep_m * 0.5 - 0.85)
		var tile_cols := int(floor((long_m - 1.4) / 0.6))
		for c in tile_cols:
			var tx := -(long_m - 1.4) * 0.5 + (float(c) + 0.5) * 0.6
			for row in 2:
				_add(out, Vector3(0.56, 0.56, 0.06),
					_place(centre, direction, across, tx, wall_z,
						CONCOURSE_Y + 0.9 + float(row) * 0.6), yaw, TILE)
		_add(out, Vector3(long_m - 1.4, 0.75, 0.07),
			_place(centre, direction, across, 0.0, wall_z, CONCOURSE_Y + 2.2), yaw, BAND)
		_add(out, Vector3(long_m - 1.4, 0.9, 0.06),
			_place(centre, direction, across, 0.0, wall_z, CONCOURSE_Y + 3.0), yaw, HALL_WALL)
	report["clerk"] = true
	report["window_pos"] = _place(centre, direction, across, clerk_x,
		bank_row + to_street * 0.6, CONCOURSE_Y + 1.0)
	report["parts"].append("clerk")

	# Stairs from the street up to the concourse, and the way down to the platform. A run of
	# steps reads as a stair and as an escalator at the distance the player sees it from.
	# The steps rise from the pavement the passenger is standing on, not from the kerb stone: a
	# first riser taller than the walker can step over is an entrance he cannot enter, which is
	# what the walk in found before this line was written.
	var street_steps := _stairs(out, centre, direction, across, 0.0, front + to_street * 1.7, 0.0, CONCOURSE_Y, yaw)
	report["steps"] = street_steps
	report["flight_street"] = _flight(centre, direction, across, 0.0, front + to_street * 1.7,
		kerb, CONCOURSE_Y, street_steps)
	report["parts"].append("stairs")

	var surface_elevation := float(platform_kit.get("y_m", PLATFORM_Y))
	var platform_y := _platform_elevation(depth, surface_elevation)
	# Down to the platform: below the street for a tunnel station, up the viaduct for an
	# elevated one, at street level for a station at grade.
	var platform_offset := half_deep + PLATFORM_WIDTH_M * 0.5 + 1.0
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		# The way down is a dark well with steps in it, and a lit handrail either side. The dark
		# surround stops at the mouth of the flight: a slab over the top of the steps is a lid, and
		# a passenger walking down would meet it with their head instead of walking under it.
		# The shaft: two walls and a ceiling over the flight, so the stair is a stairwell and not a
		# flight of steps hanging in the dark. The ceiling starts where a passenger on the steps has
		# headroom under it, so the top of the flight is open to the hall the way a stairwell is.
		var shaft_w := float(kit().get("parts", {}).get("escalator", {}).get("width_m", 4.6))
		var shaft_len := 0.5 + float(kit().get("parts", {}).get("stairs", {}).get("run_m", STEP_RUN_M)) * 17.0
		for shaft_side in [-1.0, 1.0]:
			_add(out, Vector3(0.3, 5.2, shaft_len),
				_place(centre, direction, across, -half_long * 0.45 + shaft_side * shaft_w * 0.5,
					0.5 + shaft_len * 0.5, (CONCOURSE_Y + platform_y) * 0.5), yaw, HALL_TILE)
			out[out.size() - 1]["interior"] = true
		var head_m := 2.30
		var well_tread_run := float(kit().get("parts", {}).get("stairs", {}).get("run_m", STEP_RUN_M))
		var flight_drop := CONCOURSE_Y - (platform_y + kerb)
		var head_run: float = 0.0
		if flight_drop > 0.1:
			var steps_needed := int(ceil(round(absf(flight_drop) / maxf(float(kit().get("parts", {}).get("stairs", {}).get("rise_m", STEP_RISE_M)), 0.05))))
			var step_rise := flight_drop / float(maxi(steps_needed, 1))
			head_run = well_tread_run * ceilf(head_m / maxf(step_rise, 0.05))
		head_run = clampf(head_run, 0.0, shaft_len * 0.6)
		_add(out, Vector3(shaft_w, 0.25, shaft_len - head_run),
			_place(centre, direction, across, -half_long * 0.45, 0.5 + head_run + (shaft_len - head_run) * 0.5,
				CONCOURSE_Y + 0.1), yaw, CEIL_GRID)
		out[out.size() - 1]["interior"] = true
		report["well_open_m"] = head_run
		var descent := _stairs(out, centre, direction, across, -half_long * 0.45, 0.5, CONCOURSE_Y, platform_y + kerb, yaw)
		report["steps"] += descent
		report["flight_platform"] = _flight(centre, direction, across, -half_long * 0.45, 0.5,
			CONCOURSE_Y, platform_y + kerb, descent)
		# Where the descent starts: the top of the well a passenger walks down to the platform.
		report["stair_pos"] = _place(centre, direction, across, -half_long * 0.45, 0.5, CONCOURSE_Y + 0.1)
		report["stair_drop_m"] = CONCOURSE_Y - (platform_y + kerb)
		# The way the flight runs: a passenger walks from the mouth of the well along this axis to
		# reach the platform, which is not the straight line to the platform's centre.
		var stair_kit_row: Dictionary = kit().get("parts", {}).get("stairs", {})
		var tread_run := float(stair_kit_row.get("run_m", STEP_RUN_M))
		var treads := int(maxi(1, int(report["steps"])))
		report["stair_dir"] = across
		report["stair_bottom"] = _place(centre, direction, across, -half_long * 0.45,
			0.5 + tread_run * float(treads), platform_y + kerb)
	else:
		var rise := _stairs(out, centre, direction, across, half_long * 0.3, 0.0, CONCOURSE_Y, platform_y + kerb, yaw)
		report["steps"] += rise
		report["flight_platform"] = _flight(centre, direction, across, half_long * 0.3, 0.0,
			CONCOURSE_Y, platform_y + kerb, rise)
		# The foot of the stair, where a passenger starts down it from the hall.
		report["stair_pos"] = _place(centre, direction, across, half_long * 0.3, 0.0, CONCOURSE_Y + 0.1)
	report["parts"].append("escalator")

	# The platform, on the track side, with the edge stripe and the line colour on the wall. An
	# interchange has two of them side by side along the building, one per line, with the change
	# hall between them: the change happens inside the footprint and never across a carriageway.
	var two := int(layout.get("platforms", 1)) > 1
	var platform_len := long_m * 0.44 if two else long_m + 4.0
	var slots: Array = [-1.0, 1.0] if two else [0.0]
	var platform_centres: Array = []
	var platform_depths: Array[String] = []
	var platform_tracks: Array = []
	var depth_by_line: Dictionary = station.get("depth_by_line", {})
	for i in slots.size():
		var along := float(slots[i]) * long_m * 0.24
		var line_id := str(lines[i]) if i < lines.size() else ""
		var this_depth := str(depth_by_line.get(line_id, depth))
		var elevation := _platform_elevation(this_depth, surface_elevation)
		var deck_top := elevation + kerb
		var slab := PLATFORM_SLAB_M if this_depth != MetroAlignment.DEPTH_AT_GRADE else elevation
		if this_depth != depth:
			report["steps"] += _stairs(out, centre, direction, across,
				along, 0.0, CONCOURSE_Y, deck_top, yaw)
		var platform_centre := _place(centre, direction, across, along, platform_offset * side, deck_top)
		_add(out, Vector3(platform_len, slab, PLATFORM_WIDTH_M),
			platform_centre - Vector3.UP * slab * 0.5, yaw, WALL_DARK)
		out[out.size() - 1]["walk"] = true
		# The platform edge stands a metre beyond the hall floor and a step above it. Without a
		# bridge the two never meet, and a passenger walking out of the hall to wait for a set fell
		# into the gap between them: half a step, then the last half onto the platform.
		_add(out, Vector3(PLATFORM_WIDTH_M, 0.2, 1.6),
			_place(centre, direction, across, along, (half_deep + 0.5) * side, deck_top - 0.175), yaw, HALL_FLOOR)
		out[out.size() - 1]["walk"] = true
		if this_depth == MetroAlignment.DEPTH_ELEVATED:
			for footing in [-0.3, 0.3]:
				var pier_height := deck_top - slab
				_add(out, Vector3(1.1, pier_height, 1.1), _place(centre, direction, across,
					along + footing * platform_len, platform_offset * side, pier_height * 0.5), yaw, WALL_DARK)
		_add(out, Vector3(platform_len, 0.06, 0.5),
			_place(centre, direction, across, along, (platform_offset - PLATFORM_WIDTH_M * 0.5 + 0.3) * side, deck_top + 0.05),
			yaw, PAINT)
		# The lip carries a yellow tactile strip, not a painted line: that is what the Cairo platforms
		# have, and it is the band a passenger reads as the edge.
		_add(out, Vector3(platform_len, 0.06, 0.45),
			_place(centre, direction, across, along, (platform_offset - PLATFORM_WIDTH_M * 0.5 + 0.28) * side,
				deck_top + 0.05), yaw, TACTILE)
		_tile_field(out, centre, direction, across, along - platform_len * 0.5, along + platform_len * 0.5,
			(platform_offset - PLATFORM_WIDTH_M * 0.5 + 0.6) * side,
			(platform_offset + PLATFORM_WIDTH_M * 0.5) * side, deck_top + 0.02, yaw, 0.9)
		# Columns, a bench and a bin: a platform with nothing on it is a corridor.
		for column_at in [-0.35, 0.0, 0.35]:
			_add(out, Vector3(0.42, 3.2, 0.42),
				_place(centre, direction, across, along + platform_len * float(column_at),
					(platform_offset + PLATFORM_WIDTH_M * 0.2) * side, deck_top + 1.6), yaw, HALL_TILE)
		_add(out, Vector3(2.2, 0.12, 0.55),
			_place(centre, direction, across, along - platform_len * 0.18,
				(platform_offset + PLATFORM_WIDTH_M * 0.28) * side, deck_top + 0.45), yaw, HALL_WALL)
		for leg in [-0.9, 0.9]:
			_add(out, Vector3(0.1, 0.45, 0.5),
				_place(centre, direction, across, along - platform_len * 0.18 + leg,
					(platform_offset + PLATFORM_WIDTH_M * 0.28) * side, deck_top + 0.22), yaw, STEEL)
		_add(out, Vector3(0.45, 0.9, 0.45),
			_place(centre, direction, across, along + platform_len * 0.3,
				(platform_offset + PLATFORM_WIDTH_M * 0.3) * side, deck_top + 0.45), yaw, BAND)
		for lamp_index in int(platform_kit.get("lamps", 4)):
			_add(out, Vector3(0.9, 0.16, 0.5),
				_place(centre, direction, across, along - platform_len * 0.3 + float(lamp_index) * platform_len * 0.2,
					platform_offset * side, deck_top + float(platform_kit.get("lamp_m", 1.6))), yaw, LAMP)
		platform_centres.append(platform_centre)
		platform_depths.append(this_depth)
		# Where the rails run beside this platform: a set is drawn on the platform's own track, not
		# on a line guessed from the street above it. The line is longer than the platform at both
		# ends so a set arrives and leaves inside the room it is arriving into.
		var track_offset := (platform_offset - PLATFORM_WIDTH_M * 0.5 - TRACK_SETBACK_M) * side
		var track_back := _place(centre, direction, across, along - platform_len * 0.5 - TRACK_RUN_ON_M,
			track_offset, deck_top)
		var track_ahead := _place(centre, direction, across, along + platform_len * 0.5 + TRACK_RUN_ON_M,
			track_offset, deck_top)
		var lip_point := _place(centre, direction, across, along,
			(platform_offset - PLATFORM_WIDTH_M * 0.5) * side, deck_top)
		# One point, one meaning. `station` is where a set stands: the point on this platform's own
		# track, level with the middle of the platform, and `station_m` is how far along that line it
		# is. The lip is not a second place - it is the kerb a passenger boards over, which sits at a
		# fixed offset from the station point (across the tracks, never along them). Publishing the
		# offset rather than a second absolute point is what stops a reader framing the platform at
		# one place and standing the set at another.
		var station_point := _place(centre, direction, across, along, track_offset, deck_top)
		var lip_offset := Vector2(lip_point.x - station_point.x, lip_point.z - station_point.z)
		# Square across the rails, pointing from the lip towards the track: the line runs past the
		# platform at both ends, so the direction to its far end is not the way onto the train.
		var rail_axis := Vector2(track_ahead.x - track_back.x, track_ahead.z - track_back.z).normalized()
		var toward_track := Vector2(-rail_axis.y, rail_axis.x)
		if toward_track.dot(Vector2(track_back.x - lip_point.x, track_back.z - lip_point.z)) < 0.0:
			toward_track = -toward_track
		platform_tracks.append({
			"name": name, "line": line_id, "y": deck_top,
			"station": Vector2(station_point.x, station_point.z),
			"lip": Vector2(station_point.x, station_point.z) + lip_offset,
			"lip_offset": lip_offset, "toward_track": toward_track,
			"points": PackedVector2Array([Vector2(track_back.x, track_back.z), Vector2(track_ahead.x, track_ahead.z)]),
			"station_m": platform_len * 0.5 + TRACK_RUN_ON_M})
	# The landing at the foot of the descent. A tunnel station's stair drops four metres and lands
	# short of the platform, so without a floor between the two the passenger reaches the bottom
	# tread and steps into nothing. It is laid from the flight's foot to the platform's own centre,
	# whichever way the two happen to lie, rather than from a guessed offset.
	if depth == MetroAlignment.DEPTH_UNDERGROUND and not platform_centres.is_empty():
		var stair_kit_land: Dictionary = kit().get("parts", {}).get("stairs", {})
		var land_run := float(stair_kit_land.get("run_m", STEP_RUN_M))
		# The foot is the last tread's own centre, not a step beyond it: a landing laid from the
		# estimated foot leaves a hole between the last tread and the slab, which is exactly the
		# gap a passenger falls through at the bottom of a flight.
		var foot := _place(centre, direction, across, -half_long * 0.45,
			0.5 + land_run * float(maxi(int(report.get("steps", 1)) - 1, 1)), platform_y + kerb)
		# The platform the flight actually lands on: the one nearest its foot, not the first one
		# built. An interchange has two platforms either side of the change hall, and a landing laid
		# to the wrong one runs diagonally across the hall and catches nobody.
		var plat: Vector3 = platform_centres[0]
		for candidate in platform_centres:
			var c: Vector3 = candidate
			if Vector2(c.x - foot.x, c.z - foot.z).length() < Vector2(plat.x - foot.x, plat.z - foot.z).length():
				plat = c
		var span := Vector2(plat.x - foot.x, plat.z - foot.z).length()
		if span > 0.4:
			var mid := (foot + plat) * 0.5
			var land_yaw := atan2(plat.x - foot.x, plat.z - foot.z)
			# A floor slab is thick enough to stop a falling body: at 0.2 m a passenger coming off the
			# flight at speed passes through it between two physics steps.
			_add(out, Vector3(float(stair_kit_land.get("width_m", 3.0)), 0.7, span),
				Vector3(mid.x, platform_y + kerb - 0.35, mid.z), land_yaw, FLOOR)
			out[out.size() - 1]["walk"] = true
			report["parts"].append("landing")
	# The platform has its own ceiling and its own back wall over the track, the way the hall has
	# walls: the bore belongs beyond the ends of the platform, not over the passenger's head.
	if depth == MetroAlignment.DEPTH_UNDERGROUND and not platform_centres.is_empty():
		for plat_value in platform_centres:
			var plat: Vector3 = plat_value
			_add(out, Vector3(platform_len + 2.0, 0.25, 9.0),
				Vector3(plat.x, plat.y + 3.35, plat.z), yaw, CEIL_GRID)
			out[out.size() - 1]["interior"] = true
			for panel_row in 5:
				for panel_col in 3:
					_add(out, Vector3(1.3, 0.10, 1.3),
						Vector3(plat.x - platform_len * 0.4 + float(panel_col) * platform_len * 0.4,
							plat.y + 3.24, plat.z - 2.6 + float(panel_row) * 1.3), yaw, CEIL_PANEL)
					out[out.size() - 1]["interior"] = true
			# Cream tiles to chest height, the line colour above them, and the station's name band over
			# the track where a passenger reads it from the platform.
			_add(out, Vector3(platform_len + 2.0, 1.5, 0.35),
				Vector3(plat.x, plat.y + 0.75, plat.z - 4.6), yaw, TILE)
			out[out.size() - 1]["interior"] = true
			_add(out, Vector3(platform_len + 2.0, 1.9, 0.35),
				Vector3(plat.x, plat.y + 2.4, plat.z - 4.6), yaw, HALL_WALL)
			out[out.size() - 1]["interior"] = true
			# The wall behind the passenger closes the room: without it the platform looks across the
			# bore at the far side of the tunnel instead of at its own tiled side.
			_add(out, Vector3(platform_len + 2.0, 1.5, 0.35),
				Vector3(plat.x, plat.y + 0.75, plat.z + 2.6), yaw, TILE)
			out[out.size() - 1]["interior"] = true
			_add(out, Vector3(platform_len + 2.0, 1.9, 0.35),
				Vector3(plat.x, plat.y + 2.4, plat.z + 2.6), yaw, HALL_WALL)
			out[out.size() - 1]["interior"] = true
			_add(out, Vector3(platform_len + 2.0, 0.8, 0.4),
				Vector3(plat.x, plat.y + 2.5, plat.z - 4.55), yaw, line_colour)
			out[out.size() - 1]["interior"] = true
	report["parts"].append("platform")
	report["platforms"] = platform_centres
	report["platform_tracks"] = platform_tracks
	report["platform_depths"] = platform_depths

	# Direction boards. A rider standing on a platform has to know which line this platform serves
	# and where that line goes, so one board hangs over each platform in the line's own colour,
	# naming the termini the line file names, in the Arabic those termini carry in the roster.
	var line_ids: Array = station.get("lines", [])
	var boards: Array = []
	for i in slots.size():
		if line_ids.is_empty():
			break
		var line_id := String(line_ids[mini(i, line_ids.size() - 1)])
		var line: Dictionary = MetroAlignment.line(line_id)
		if line.is_empty():
			continue
		var board_colour := Color(str(line.get("colour", "#888888")))
		var arabic: Array = []
		var latin: Array = []
		for terminus in (line.get("termini", []) as Array):
			latin.append(String(terminus))
			var arabic_name := MetroAlignment.arabic_name(String(terminus))
			arabic.append(arabic_name if arabic_name != "" else String(terminus))
		var board_w := minf(platform_len * 0.8, 4.6)
		# Tall enough that the longest pair of termini on the roster fits the face at a size a
		# rider reads from the far side of the platform, with a border of the line colour round it.
		var board_h := 0.9
		var board_along := float(slots[i]) * long_m * 0.24
		var board_lateral := (platform_offset - 0.4) * side
		var deck_top: float = (platform_centres[i] as Vector3).y
		var board_y := deck_top + float(platform_kit.get("lamp_m", 1.6)) + 1.2
		# Facing the platform, not the wall: the board hangs on the building side of the platform, so
		# the rider reading it stands on the platform and looks back toward the station.
		var face_dir := across * side
		var face_yaw := atan2(face_dir.x, face_dir.y)
		var board_centre := _place(centre, direction, across, board_along, board_lateral, board_y)
		# The board hangs parallel to the platform, so its long side runs along the track and its
		# thin side faces the rider. In the batched box pipeline a yaw of a quarter turn puts the
		# size's first component on the face normal and its third along the platform, so the long
		# side is the third one here: passing it first stands the board up like a fin pointing at
		# the platform, which is what the frame caught.
		_add(out, Vector3(0.14, board_h, board_w), board_centre, face_yaw, board_colour)
		# The face is not drawn here: city_view hangs it as its own lit panel, because a sign read
		# from a shaded platform has to carry its own light or the name is grey on grey. The line
		# colour stays as the frame around it.
		# It stands on two posts from the platform deck. There is no ceiling over an at grade
		# platform for a hanger to hold on to, and a board hanging from nothing reads as a bug.
		var post_top := board_y - board_h * 0.5
		var post_foot := deck_top
		for post in [-1.0, 1.0]:
			_add(out, Vector3(0.07, post_top - post_foot, 0.07),
				_place(centre, direction, across, board_along + post * board_w * 0.32, board_lateral,
					(post_top + post_foot) * 0.5), yaw, STEEL)
		boards.append({"pos": board_centre + Vector3(face_dir.x, 0.0, face_dir.y) * 0.1,
			"yaw": face_yaw, "line": line_id, "colour": board_colour,
			"arabic": arabic, "termini": latin, "face": SIGN_FACE, "ink": BOARD_INK,
			"width": board_w * 0.88, "height": board_h * 0.74})
	report["platform_boards"] = boards
	report["parts"].append("platform_boards")

	if bool(layout.get("change_hall", false)):
		var hall: Dictionary = kit_parts.get("change_hall", {})
		var hall_deep := float(hall.get("depth_m", 6.0))
		var hall_wide := long_m * float(hall.get("width_fraction", 0.8))
		# The change hall's floor leaves the same slot the concourse floor leaves. Laid whole it
		# roofs the top of the well, and a passenger standing at the head of the stair looks at a
		# grey floor instead of down the flight.
		var slot_half := stair_width * 0.5
		var slot_here := -half_long * 0.45
		var hall_x0 := -hall_wide * 0.5
		var hall_x1 := hall_wide * 0.5
		var near_w: float = (slot_here - slot_half) - hall_x0 if stair_slot > 0.0 else hall_wide
		var far_w: float = hall_x1 - (slot_here + slot_half) if stair_slot > 0.0 else 0.0
		if near_w > 0.4:
			_add(out, Vector3(near_w, 0.2, hall_deep),
				_place(centre, direction, across, hall_x0 + near_w * 0.5, 0.0, CONCOURSE_Y + 0.1), yaw, FLOOR)
		if far_w > 0.4:
			_add(out, Vector3(far_w, 0.2, hall_deep),
				_place(centre, direction, across, hall_x1 - far_w * 0.5, 0.0, CONCOURSE_Y + 0.1), yaw, FLOOR)
		_add(out, Vector3(hall_wide * 0.9, 0.3, hall_deep * 0.6),
			_place(centre, direction, across, 0.0, 0.0, CONCOURSE_Y + float(hall.get("ceiling_m", 4.2))), yaw, ROOF)
		for i in int(hall.get("benches", 4)):
			_add(out, Vector3(1.8, 0.45, 0.5),
				_place(centre, direction, across, -hall_wide * 0.35 + float(i) * hall_wide * 0.23,
					hall_deep * 0.3, CONCOURSE_Y + 0.35), yaw, STEEL)
		report["parts"].append("change_hall")

	# The sign at the kerb: a pole and the operator's roundel, so the entrance is findable
	# from the street before the building is.
	var kerb_point := centre + direction * (long_m * 0.55) + across * (-(deep_m * 0.5 + FRONTAGE_GAP_M + sidewalk * 0.5) * side)
	var pole_h := float(sign_kit.get("pole_m", 3.4))
	var roundel := float(sign_kit.get("roundel_m", 0.9))
	_add(out, Vector3(0.16, pole_h, 0.16), Vector3(kerb_point.x, pole_h * 0.5, kerb_point.y), 0.0, STEEL)
	report["kerb_pos"] = Vector3(kerb_point.x, pole_h + 0.1, kerb_point.y)
	_add(out, Vector3(roundel, roundel, 0.12), Vector3(kerb_point.x, pole_h + 0.1, kerb_point.y), 0.0, line_colour)
	_add(out, Vector3(roundel * 0.55, roundel * 0.55, 0.06), Vector3(kerb_point.x, pole_h + 0.1, kerb_point.y - 0.1), 0.0, SIGN_FACE)
	report["parts"].append("sign")

	# Two lights under the concourse roof, so a station is a lit thing at night.
	for s in [-1.0, 1.0]:
		_add(out, Vector3(float(light_kit.get("width_m", 1.6)), 0.16, float(light_kit.get("depth_m", 0.6))),
			_place(centre, direction, across, s * half_long * 0.4, -1.0, roof_y - 0.5), yaw, LAMP)
	report["parts"].append("light")
	# Everything a tunnel station draws is interior: the hall, the gate line, the machines, the stair
	# and the platform are all inside the ground, and a surface in a cavity lit only by its mouth
	# reads as a shadow however bright it is painted. Marking the whole station lets it be drawn with
	# the interior material, the same way a shop's inside is.
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		for i in range(first_box, out.size()):
			(out[i] as Dictionary)["interior"] = true

	# The footprint reaches the platform on the track side, where both of an interchange's
	# platforms stand, and no further.
	var back_extra := PLATFORM_WIDTH_M + 3.0
	var across_min := -half_deep - (back_extra if side < 0.0 else 0.6)
	var local := Rect2(Vector2(-half_long - 1.0, across_min), Vector2(long_m + 2.0, deep_m + back_extra + 0.6))
	report["footprint"] = _world_rect(centre, direction, across, local, yaw)
	report["door"] = Vector2(door_pos.x, door_pos.z)
	return report


## Where the street under this position runs, how wide it is, and which side of it the
## position is on. A station is placed from its street, not from a compass direction.
static func _street_at(graph: CityGraph, pos: Vector2) -> Dictionary:
	var best := {"width": 9.0, "direction": Vector2(1, 0), "point": pos, "along": 0.0, "distance": INF}
	for edge in graph.edges:
		if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var run := a.distance_to(b)
		if run < 1.0:
			continue
		var direction := (b - a) / run
		var to_point := pos - a
		var along := clampf(to_point.dot(direction), 0.0, run)
		var point := a + direction * along
		var distance := pos.distance_to(point)
		if distance < float(best["distance"]):
			best = {"width": float(edge["width"]), "direction": direction, "point": point,
				"along": along - run * 0.5, "distance": distance, "side_sign": _sign(to_point.dot(Vector2(direction.y, -direction.x)))}
	return best


static func _sign(value: float) -> float:
	return 1.0 if value >= 0.0 else -1.0


## Which side of the street the authored position sits on, so the building goes on the side
## the station is on rather than always on the same side.
static func _side_of(street: Dictionary, pos: Vector2) -> float:
	var direction: Vector2 = street["direction"]
	var across := Vector2(direction.y, -direction.x)
	var from_street: Vector2 = pos - (street["point"] as Vector2)
	if absf(from_street.dot(across)) < 0.5:
		return float(street.get("side_sign", 1.0))
	return _sign(from_street.dot(across))


static func _platform_elevation(depth: String, surface_elevation: float) -> float:
	match depth:
		MetroAlignment.DEPTH_UNDERGROUND: return TUNNEL_PLATFORM_Y
		MetroAlignment.DEPTH_ELEVATED: return MetroAlignment.DECK_HEIGHT_M
		_: return surface_elevation


## The height the layout asks for, in storeys: a headhouse is lower because the station itself is
## below the street, an elevated station reaches its viaduct, and an interchange is taller than
## either because the change hall sits above the concourse.
static func _height_for(depth: String, storeys: float) -> float:
	var base := STOREY_M * storeys
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		base = STOREY_M * minf(storeys, 1.15)
	elif depth == MetroAlignment.DEPTH_ELEVATED:
		base = STOREY_M * maxf(storeys, 1.6)
	return base


static func _line_colour(lines: Array) -> Color:
	for id in lines:
		var line := MetroAlignment.line(str(id))
		if not line.is_empty():
			return Color(str(line.get("colour", "#888888")))
	return Color(0.35, 0.35, 0.38)


## A run of steps from `from_y` to `to_y`. Returns how many steps it placed.
## One flight, described: where a passenger steps onto it, where it puts them down, which way it runs
## and how far it drops. A station has two - the street up to the concourse, and the concourse down
## to the platform - and a test that walks "the stair" has to be able to name which one it means.
## A field of tiles: a dark substrate with the tiles laid on it, so the joints read as joints rather
## than as a flat colour. Used for the hall floor and the platform floor.
static func _tile_field(out: Array, centre: Vector2, direction: Vector2, across: Vector2,
		x0: float, x1: float, z0: float, z1: float, y: float, yaw: float, tile_size: float = TILE_M) -> int:
	var laid := 0
	var cols := int(floor((x1 - x0) / tile_size))
	var rows := int(floor((z1 - z0) / tile_size))
	if cols <= 0 or rows <= 0:
		return 0
	_add(out, Vector3(x1 - x0, 0.05, z1 - z0),
		_place(centre, direction, across, (x0 + x1) * 0.5, (z0 + z1) * 0.5, y), yaw, GROUT)
	for c in cols:
		for r in rows:
			var tx := x0 + (float(c) + 0.5) * tile_size
			var tz := z0 + (float(r) + 0.5) * tile_size
			_add(out, Vector3(tile_size - 0.07, 0.07, tile_size - 0.07),
				_place(centre, direction, across, tx, tz, y + 0.04), yaw, TILE)
			laid += 1
	return laid


static func _flight(centre: Vector2, direction: Vector2, across: Vector2, x: float, z: float,
		from_y: float, to_y: float, steps: int) -> Dictionary:
	var stair_kit: Dictionary = kit().get("parts", {}).get("stairs", {})
	var run := float(stair_kit.get("run_m", STEP_RUN_M))
	return {
		"mouth": _place(centre, direction, across, x, z, from_y + 0.1),
		"bottom": _place(centre, direction, across, x, z + run * float(steps), to_y),
		"dir": across,
		"steps": steps,
		"drop_m": from_y - to_y,
	}


static func _stairs(out: Array, centre: Vector2, direction: Vector2, across: Vector2,
		x: float, z: float, from_y: float, to_y: float, yaw: float) -> int:
	var stair_kit: Dictionary = kit().get("parts", {}).get("stairs", {})
	var rise_step := float(stair_kit.get("rise_m", STEP_RISE_M))
	var run_step := float(stair_kit.get("run_m", STEP_RUN_M))
	var rise := to_y - from_y
	var count := int(clampf(round(absf(rise) / rise_step),
		float(stair_kit.get("min_steps", 3)), float(stair_kit.get("max_steps", 16))))
	var step_rise := rise / float(count)
	var width := float(stair_kit.get("width_m", 3.0))
	for i in count:
		var y := from_y + step_rise * (float(i) + 0.5)
		var run := float(i) * run_step
		# A stair is walked, not looked at: the tread carries a collider so the player descends it
		# step by step instead of falling through it.
		_add(out, Vector3(width, absf(step_rise), run_step),
			_place(centre, direction, across, x, z + run + run_step * 0.5, y), yaw, FLOOR)
		out[out.size() - 1]["walk"] = true
		# A nosing on the lip of each tread. Tread and riser are one colour and the interior is
		# drawn unshaded, so without it a flight reads as a single grey ramp instead of as steps.
		_add(out, Vector3(width, 0.05, 0.12),
			_place(centre, direction, across, x, z + run + run_step - 0.06,
				y + absf(step_rise) * 0.5 + 0.02), yaw, NOSING)
	# Handrails either side of the flight, which is what makes it read as an escalator.
	var length := float(count) * STEP_RUN_M
	for s in [-1.0, 1.0]:
		_add(out, Vector3(0.12, float(stair_kit.get("rail_m", 0.9)), length),
			_place(centre, direction, across, x + s * (width * 0.5), z + length * 0.5,
				(from_y + to_y) * 0.5 + float(stair_kit.get("rail_m", 0.9)) * 0.5), yaw, STEEL)
	return count


## True when no carriageway passes through this footprint: every road is treated as a
## capsule of its own half width, which is what the vehicle actually drives on.
static func _clear_of_roads(graph: CityGraph, rect: Rect2) -> bool:
	var centre := rect.get_center()
	var reach := rect.size.length() * 0.5 + 40.0
	for edge in graph.edges:
		if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		if a.distance_to(centre) > reach + a.distance_to(b) and b.distance_to(centre) > reach + a.distance_to(b):
			continue
		var grown := rect.grow(float(edge["width"]) * 0.5)
		var run := a.distance_to(b)
		var samples := int(maxf(2.0, ceil(run / 2.0)))
		for i in samples + 1:
			if grown.has_point(a.lerp(b, float(i) / float(samples))):
				return false
	return true


## A local offset (along the street, across it) turned into a world position at height y.
static func _place(centre: Vector2, direction: Vector2, across: Vector2, along: float,
		offset: float, y: float) -> Vector3:
	var p := centre + direction * along + across * offset
	return Vector3(p.x, y, p.y)


static func _add(out: Array, size: Vector3, pos: Vector3, yaw: float, colour: Color) -> void:
	out.append({"size": size, "pos": pos, "yaw": yaw, "colour": colour, "local_scale": true})


## The footprint in world space, for a test to check against the road and against its
## neighbours.
static func _world_rect(centre: Vector2, direction: Vector2, across: Vector2, local: Rect2,
		yaw: float) -> Rect2:
	var rect := Rect2(Vector2(INF, INF), Vector2.ZERO)
	for corner in [local.position, Vector2(local.end.x, local.position.y), local.end,
			Vector2(local.position.x, local.end.y)]:
		var p := centre + direction * float(corner.x) + across * float(corner.y)
		rect = rect.expand(p) if rect.position.x != INF else Rect2(p, Vector2.ZERO)
	return rect
