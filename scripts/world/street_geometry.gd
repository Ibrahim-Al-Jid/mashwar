class_name StreetGeometry
extends RefCounted
## Turns one road edge into the parts of a street: carriageway, bicycle lanes, parking bays,
## kerbs and sidewalks, all from the cross-section table. Nothing here decides a width; it
## only places what StreetSection hands it.

const ASPHALT := Color(0.23, 0.23, 0.24)
## Paving is darker than it was: at 0.63 under a low sun a pavement slab read as a blank white
## panel from any camera above it, which is what a screenshot of a junction showed. 0.52 keeps it
## lighter than the tarmac without turning it into a sheet of paper.
const SIDEWALK := Color(0.52, 0.50, 0.47)
## The joint between two paving slabs, and how far apart they are. A pavement with no joints is a
## flat colour and reads as untextured ground at any distance a player sees it from.
const PAVING_JOINT_M := 2.0
const PAVING_JOINT_WIDTH_M := 0.06
const KERB := Color(0.74, 0.72, 0.68)
const BIKE := Color(0.20, 0.40, 0.30)
const PARKING := Color(0.30, 0.30, 0.31)
const PAINT := Color(0.93, 0.93, 0.88)

const DASH_LENGTH_M := 3.0
const DASH_GAP_M := 5.0
## A painted edge line inside the kerb: the line a driver reads the road's width from at night and
## in the rain, and the one thing a tarmac street looks unfinished without.
const EDGE_LINE_M := 0.12
## The least carriageway that carries edge lines: a back lane narrower than this is kerb to kerb.
const EDGE_LINE_MIN_CARRIAGEWAY_M := 5.0
## A zebra: bars run along the road and repeat across the carriageway. The band is this long along
## the road, which is what a car drives over, and each bar is this fraction of its pitch.
const CROSSING_BAND_M := 3.0
const CROSSING_BAR_SHARE := 0.55
## How far from the junction node the band's centre sits along the arm: the pavement offset of this
## street plus a step, so the paint is where a person who walked along this pavement and stepped
## off it at the corner actually walks. Not a fixed distance: a 20 m street puts its pavement
## further from the junction than an 8 m one, and a band at 4.5 m would be in the carriageway of a
## wide street rather than on its corner.
const CROSSING_CLEAR_M := 0.9
const CROSSING_MIN_FROM_NODE_M := 3.6

static func crossing_distance(total_width: float) -> float:
	return maxf(CROSSING_MIN_FROM_NODE_M, StreetSection.sidewalk_offset(total_width) + CROSSING_CLEAR_M)
## A stop bar on each approach, this far outside the band, on the half of the road the approach
## drives in.
const STOP_BAR_M := 0.4
const STOP_BAR_GAP_M := 1.1
## A speed bump: low and long, on the residential streets. The height is a tenth of a metre, well
## under the suspension travel the vehicles use, so the bump is read from the shape of the road and
## never from the physics.
const BUMP_HEIGHT_M := 0.08
const BUMP_LENGTH_M := 3.0
const BUMP_EVERY_M := 60.0
const BUMP_FIRST_M := 25.0
## The widest carriageway that gets bumps: a main road is not calmed, its junctions are.
const BUMP_MAX_CARRIAGEWAY_M := 7.0


## Appends the boxes of one street to `out`, each as {size: Vector3, pos: Vector3,
## yaw: float, colour: Color}. The edge runs from a to b at ground level.
static func boxes_for_edge(a: Vector2, b: Vector2, total_width: float, out: Array) -> void:
	var run := a.distance_to(b)
	if run < 0.5:
		return
	var parts := StreetSection.of(total_width)
	var direction := (b - a) / run
	var across := Vector2(direction.y, -direction.x)
	var yaw := atan2(direction.x, direction.y)
	var middle := (a + b) * 0.5
	var carriageway := float(parts["carriageway"])
	var bike := float(parts["bike"])
	var parking := float(parts["parking"])
	var sidewalk := float(parts["sidewalk"])
	var kerb := float(parts["kerb_height"])

	# The carriageway itself.
	out.append({"size": Vector3(carriageway, 0.06, run),
		"pos": Vector3(middle.x, 0.03, middle.y), "yaw": yaw, "colour": ASPHALT})

	for side in [-1.0, 1.0]:
		var edge_of_carriageway := carriageway * 0.5
		if bike > 0.0:
			var bike_centre := edge_of_carriageway + bike * 0.5
			out.append({"size": Vector3(bike, 0.05, run),
				"pos": _at(middle, across, bike_centre * side, 0.05), "yaw": yaw, "colour": BIKE})
			edge_of_carriageway += bike
		if parking > 0.0:
			var parking_centre := edge_of_carriageway + parking * 0.5
			out.append({"size": Vector3(parking, 0.05, run),
				"pos": _at(middle, across, parking_centre * side, 0.05), "yaw": yaw, "colour": PARKING})
			# The lines that make the bays bays rather than a strip of tarmac.
			var bays := int(floor(run / float(parts["bay_length"])))
			for i in range(1, bays):
				var along := -run * 0.5 + float(i) * float(parts["bay_length"])
				var p: Vector2 = middle + direction * along + across * (parking_centre * side)
				out.append({"size": Vector3(parking, 0.02, 0.12),
					"pos": Vector3(p.x, 0.07, p.y), "yaw": yaw, "colour": PAINT})
			edge_of_carriageway += parking
		if sidewalk > 0.0:
			var sidewalk_centre := edge_of_carriageway + sidewalk * 0.5
			out.append({"size": Vector3(sidewalk, kerb, run),
				"pos": _at(middle, across, sidewalk_centre * side, kerb * 0.5), "yaw": yaw, "colour": SIDEWALK})
			# The joints across the paving, so the slab reads as slabs rather than as one pale sheet.
			var joints := int(floor(run / PAVING_JOINT_M))
			var joint_colour := SIDEWALK.darkened(0.18)
			for i in range(1, joints):
				var along_joint := -run * 0.5 + float(i) * PAVING_JOINT_M
				var jp: Vector2 = middle + direction * along_joint + across * (sidewalk_centre * side)
				out.append({"size": Vector3(sidewalk, 0.02, PAVING_JOINT_WIDTH_M),
					"pos": Vector3(jp.x, kerb + 0.01, jp.y), "yaw": yaw, "colour": joint_colour})
			out.append({"size": Vector3(0.18, kerb + 0.02, run),
				"pos": _at(middle, across, edge_of_carriageway * side, (kerb + 0.02) * 0.5), "yaw": yaw,
				"colour": KERB})

	# The edge lines: two strips inside the kerb, on the last metre of tarmac each side.
	if carriageway >= EDGE_LINE_MIN_CARRIAGEWAY_M:
		for side in [-1.0, 1.0]:
			var inset := carriageway * 0.5 - EDGE_LINE_M * 0.5 - 0.10
			out.append({"size": Vector3(EDGE_LINE_M, 0.02, run - 0.6),
				"pos": _at(middle, across, inset * side, 0.07), "yaw": yaw, "colour": PAINT})

	if bool(parts["centre_line"]):
		var step := DASH_LENGTH_M + DASH_GAP_M
		var dashes := int(floor(run / step))
		for i in dashes:
			var along := -run * 0.5 + float(i) * step + step * 0.5
			var p: Vector2 = middle + direction * along
			out.append({"size": Vector3(0.14, 0.02, DASH_LENGTH_M),
				"pos": Vector3(p.x, 0.07, p.y), "yaw": yaw, "colour": PAINT})


## The speed bumps along one street: low mounds across the carriageway, on the streets that are
## residential rather than through routes. Returns how many it placed.
static func speed_bumps(a: Vector2, b: Vector2, total_width: float, out: Array) -> int:
	var run := a.distance_to(b)
	var parts := StreetSection.of(total_width)
	var carriageway := float(parts["carriageway"])
	if carriageway <= 0.0 or carriageway > BUMP_MAX_CARRIAGEWAY_M or bool(parts["centre_line"]):
		return 0
	if run < BUMP_FIRST_M + BUMP_LENGTH_M:
		return 0
	var direction := (b - a) / run
	var yaw := atan2(direction.x, direction.y)
	var middle := (a + b) * 0.5
	var placed := 0
	var along := -run * 0.5 + BUMP_FIRST_M
	while along < run * 0.5 - BUMP_LENGTH_M:
		var p: Vector2 = middle + direction * along
		# The mound, then the paint on both ramps: a bump nobody can see at night is a bump that
		# breaks a wheel.
		out.append({"size": Vector3(carriageway, BUMP_HEIGHT_M, BUMP_LENGTH_M),
			"pos": Vector3(p.x, BUMP_HEIGHT_M * 0.5, p.y), "yaw": yaw,
			"colour": ASPHALT.lightened(0.10)})
		for ramp: float in [-1.0, 1.0]:
			out.append({"size": Vector3(carriageway, 0.02, 0.20),
				"pos": Vector3(p.x + direction.x * BUMP_LENGTH_M * 0.5 * ramp, BUMP_HEIGHT_M + 0.01,
					p.y + direction.y * BUMP_LENGTH_M * 0.5 * ramp), "yaw": yaw, "colour": PAINT})
		placed += 1
		along += BUMP_EVERY_M
	return placed


## A crossing: a band of white bars across the carriageway, at a junction. `pos` is the middle of
## the band and `direction` runs along the arm the band crosses, so the bars lie the way a car
## drives over them.
static func crossing(pos: Vector2, direction: Vector2, total_width: float, out: Array) -> void:
	var parts := StreetSection.of(total_width)
	var carriageway := float(parts["carriageway"])
	if carriageway < 3.0:
		return
	var across := Vector2(direction.y, -direction.x)
	# The bars run along the road and repeat across it, so a driver reads a ladder of bars rather
	# than a wall of paint, and the band is only as long as a car.
	var yaw := atan2(direction.x, direction.y)
	var bars := int(maxf(4.0, floor(carriageway / 1.1)))
	var pitch := carriageway / float(bars)
	for i in bars:
		var offset := -carriageway * 0.5 + (float(i) + 0.5) * pitch
		out.append({"size": Vector3(pitch * CROSSING_BAR_SHARE, 0.02, CROSSING_BAND_M),
			"pos": Vector3(pos.x + across.x * offset, 0.08, pos.y + across.y * offset),
			"yaw": yaw, "colour": PAINT})
	# A stop bar on each approach, outside the band, on the half of the road that approach drives
	# in: right of the centre line going one way, right of it going the other.
	var bar_yaw := atan2(across.x, across.y)
	for approach: float in [-1.0, 1.0]:
		var back: float = (CROSSING_BAND_M * 0.5 + STOP_BAR_GAP_M) * approach
		var lane: float = carriageway * 0.25 * approach
		out.append({"size": Vector3(carriageway * 0.5 - 0.15, 0.02, STOP_BAR_M),
			"pos": Vector3(pos.x + direction.x * back + across.x * lane, 0.08,
				pos.y + direction.y * back + across.y * lane),
			"yaw": bar_yaw, "colour": PAINT})


static func _at(centre: Vector2, across: Vector2, offset: float, y: float) -> Vector3:
	var p := centre + across * offset
	return Vector3(p.x, y, p.y)
