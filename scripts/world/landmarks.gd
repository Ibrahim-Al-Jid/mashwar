class_name Landmarks
extends RefCounted
## The two places the player comes back to - the garage he starts at and the station he rides from -
## built as buildings rather than as coloured boxes.
##
## They were a green block and a red slab from phase 1: markers you could find from a moving vehicle
## and nothing else. Phase 6 replaces them with the things a player recognises, and the geometry is
## returned as a plain list of boxes so a test can read it without a scene: a workshop with a roller
## door and a sign over it, and a canopy on columns with a fascia in the line's own colour.

const WALL := Color(0.78, 0.76, 0.71)
const ROOF := Color(0.52, 0.51, 0.49)
const SHUTTER := Color(0.36, 0.37, 0.38)
const SIGN_BOARD := Color(0.16, 0.17, 0.18)
const CANOPY_ROOF := Color(0.66, 0.65, 0.62)
const COLUMN := Color(0.62, 0.60, 0.56)
## The garage keeps the colour it had as a marker, as the stripe over its door: the player learned
## that green means "home", so it stays, on a sign instead of on the whole building.
const GARAGE_STRIPE := Color(0.24, 0.55, 0.28)


## Every box of both landmarks. Each row is {size, pos, colour, collide}.
static func build(city: Dictionary) -> Array:
	var out: Array = []
	if city.has("garage"):
		out.append_array(garage(city["garage"]["rect"]))
	if city.has("station"):
		out.append_array(station_canopy(city["station"]["rect"], city["station"].get("colour", null)))
	return out


## A workshop: four walls, a flat roof with a parapet, a roller door facing the street and a sign
## band over it with the green stripe the player already knows.
static func garage(rect: Rect2) -> Array:
	var out: Array = []
	var centre := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var width := rect.size.x * 0.5
	var depth := rect.size.y * 0.5
	var height := 5.0
	var wall := 0.35
	out.append({"size": Vector3(width, height, wall), "pos": centre + Vector3(0, height * 0.5, -depth * 0.5), "colour": WALL, "collide": true})
	out.append({"size": Vector3(wall, height, depth), "pos": centre + Vector3(-width * 0.5, height * 0.5, 0), "colour": WALL, "collide": true})
	out.append({"size": Vector3(wall, height, depth), "pos": centre + Vector3(width * 0.5, height * 0.5, 0), "colour": WALL, "collide": true})
	out.append({"size": Vector3(width, 0.3, depth), "pos": centre + Vector3(0, height, 0), "colour": ROOF, "collide": true})
	out.append({"size": Vector3(width, 0.7, 0.25), "pos": centre + Vector3(0, height + 0.35, depth * 0.5 - 0.12), "colour": ROOF, "collide": false})
	var door_w := minf(width * 0.6, 4.6)
	out.append({"size": Vector3(door_w, 3.6, 0.18), "pos": centre + Vector3(0, 1.8, depth * 0.5 - 0.05), "colour": SHUTTER, "collide": false})
	for side in [-1.0, 1.0]:
		out.append({"size": Vector3(0.25, 3.6, 0.25), "pos": centre + Vector3(side * door_w * 0.5, 1.8, depth * 0.5 - 0.05), "colour": SIGN_BOARD, "collide": false})
	out.append({"size": Vector3(door_w + 1.2, 1.1, 0.22), "pos": centre + Vector3(0, 4.35, depth * 0.5 - 0.05), "colour": SIGN_BOARD, "collide": false})
	out.append({"size": Vector3(door_w + 1.2, 0.22, 0.26), "pos": centre + Vector3(0, 3.72, depth * 0.5 - 0.03), "colour": GARAGE_STRIPE, "collide": false})
	return out


## A station canopy: a thin roof over the plaza on four columns, with a fascia along its edge in the
## line's colour and a sign band under it, instead of a solid slab hanging in the air.
static func station_canopy(rect: Rect2, line_colour = null) -> Array:
	var out: Array = []
	var centre := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	var long_m := rect.size.x * 0.62
	var deep_m := rect.size.y * 0.5
	var height := 7.0
	var colour: Color = line_colour if line_colour is Color else Color(0.72, 0.18, 0.16)
	out.append({"size": Vector3(long_m, 0.28, deep_m), "pos": centre + Vector3(0, height, 0), "colour": CANOPY_ROOF, "collide": true})
	for side in [-1.0, 1.0]:
		out.append({"size": Vector3(long_m, 0.42, 0.16), "pos": centre + Vector3(0, height - 0.18, side * deep_m * 0.5), "colour": colour, "collide": false})
	out.append({"size": Vector3(long_m * 0.7, 0.9, 0.18), "pos": centre + Vector3(0, height - 0.9, deep_m * 0.5), "colour": SIGN_BOARD, "collide": false})
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
		out.append({"size": Vector3(0.8, height, 0.8),
			"pos": centre + Vector3(corner.x * long_m * 0.42, height * 0.5, corner.z * deep_m * 0.40),
			"colour": COLUMN, "collide": true})
	return out
