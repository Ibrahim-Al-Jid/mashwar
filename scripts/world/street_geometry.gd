class_name StreetGeometry
extends RefCounted
## Turns one road edge into the parts of a street: carriageway, bicycle lanes, parking bays,
## kerbs and sidewalks, all from the cross-section table. Nothing here decides a width; it
## only places what StreetSection hands it.

const ASPHALT := Color(0.23, 0.23, 0.24)
const SIDEWALK := Color(0.63, 0.61, 0.57)
const KERB := Color(0.74, 0.72, 0.68)
const BIKE := Color(0.20, 0.40, 0.30)
const PARKING := Color(0.30, 0.30, 0.31)
const PAINT := Color(0.93, 0.93, 0.88)

const DASH_LENGTH_M := 3.0
const DASH_GAP_M := 5.0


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
			out.append({"size": Vector3(0.18, kerb + 0.02, run),
				"pos": _at(middle, across, edge_of_carriageway * side, (kerb + 0.02) * 0.5), "yaw": yaw,
				"colour": KERB})

	if bool(parts["centre_line"]):
		var step := DASH_LENGTH_M + DASH_GAP_M
		var dashes := int(floor(run / step))
		for i in dashes:
			var along := -run * 0.5 + float(i) * step + step * 0.5
			var p: Vector2 = middle + direction * along
			out.append({"size": Vector3(0.14, 0.02, DASH_LENGTH_M),
				"pos": Vector3(p.x, 0.07, p.y), "yaw": yaw, "colour": PAINT})


## A crossing: a band of white stripes across the carriageway, at a junction.
static func crossing(pos: Vector2, direction: Vector2, total_width: float, out: Array) -> void:
	var parts := StreetSection.of(total_width)
	var carriageway := float(parts["carriageway"])
	if carriageway < 3.0:
		return
	var across := Vector2(direction.y, -direction.x)
	var yaw := atan2(across.x, across.y)
	var stripes := int(maxf(4.0, floor(carriageway / 1.1)))
	for i in stripes:
		var offset := -carriageway * 0.5 + (float(i) + 0.5) * (carriageway / float(stripes))
		out.append({"size": Vector3(carriageway / float(stripes) * 0.55, 0.02, 3.0),
			"pos": Vector3(pos.x + direction.x * offset, 0.08, pos.y + direction.y * offset),
			"yaw": yaw, "colour": PAINT})


static func _at(centre: Vector2, across: Vector2, offset: float, y: float) -> Vector3:
	var p := centre + across * offset
	return Vector3(p.x, y, p.y)
