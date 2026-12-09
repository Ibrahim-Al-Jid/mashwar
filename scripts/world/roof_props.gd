class_name RoofProps
extends RefCounted
## The roof and wall furniture a district asks for, placed from that district's own list and
## weights. 3.8.
##
## Three kinds belong to a building rather than to a street - the split air conditioner on the wall,
## the water tank on the roof, the dish on the parapet - and every district profile names which of
## them it wants. Until this file nothing read that: `Facade` drew one box per side on every roof in
## the city, so El Marg's roofs and Heliopolis's roofs were dressed by the same clause and neither
## was dressed by its own data.
##
## The district's `props` list says which kinds it asks for and `roof_props` says how heavily, so a
## district that names only a water tank gets tanks and a district that names all three gets all
## three in its own proportion. A kind the profile does not name is never placed here, whatever its
## weight, which is what makes the list the contract rather than a suggestion.
##
## How many of each stand on one building sits inside the counts PLAN 10.2.3 gives for a building's
## dressing: 2 to 10 air conditioners, 3 to 8 dishes, 1 to 3 tanks. The lower half of each range is
## used, because the whole ring is what pays for it: the budget test counts every placed instance,
## and a building dressed at the top of all three ranges would spend the frame's triangle budget on
## roof furniture.
##
## Every kind is a shipped model, placed through the same props channel the street's dressing and the
## awnings go through, so a chunk draws all of a kind in one MultiMesh and the whole roof costs one
## draw call per kind.

const Library := preload("res://scripts/import/prop_library.gd")

## The kinds this file places, in a fixed order so the same district always draws the same ones in
## the same sequence.
const KINDS := ["water_tank", "satellite", "ac"]

## How many of each stand on one building, inclusive. Inside PLAN 10.2.3's ranges.
const COUNTS := {
	"water_tank": Vector2i(1, 2),
	"satellite": Vector2i(3, 5),
	"ac": Vector2i(2, 4),
}

## The range PLAN 10.2.3 states for a building, which is what the suite holds these counts against.
const PLAN_COUNTS := {
	"water_tank": Vector2i(1, 3),
	"satellite": Vector2i(3, 8),
	"ac": Vector2i(2, 10),
}

## The weight a kind carries when a district names it in `props` and states no weight of its own.
const DEFAULT_WEIGHT := {"water_tank": 3, "satellite": 2, "ac": 2}

## How far inside the parapet a roof piece stands, so a tank does not hang over the street.
const PARAPET_MARGIN := 0.55
## How far out of the wall an air conditioner's back sits.
const WALL_STANDOFF := 0.06
## Where the lowest unit's underside sits above the shopfront head, and how much wall is kept clear
## under the parapet so a unit never stands in the roof.
const AC_LIFT := 0.35
const AC_HEADROOM := 0.40


## How many storeys of wall this building has that can hold a split unit. Zero is a single-storey
## shop with no upper wall, and the suite reads this so a building that carries fewer units than the
## plan's range asks for is only a fault when it had the room for them.
static func ac_room(height: float) -> int:
	var unit_h := Library.scaled_size("ac").y
	var room := 0
	for floor_index in 3:
		var bottom := Facade.SHOPFRONT_H + AC_LIFT + float(floor_index) * Facade.FLOOR_H
		if bottom + unit_h <= height - AC_HEADROOM:
			room += 1
	return room


## The roof kinds this district asks for, with their weights: `props` decides membership and
## `roof_props` decides the weight, so the two cannot disagree about what a district wants.
##
## A district that names a kind in `roof_props` but not in `props` gets nothing of it, and the suite
## reports that as a profile that disagrees with itself rather than placing a piece the district
## never asked for.
static func weights_for(spec: Dictionary) -> Dictionary:
	var named := {}
	for value in spec.get("props", []):
		named[String(value)] = true
	var stated: Dictionary = spec.get("roof_props", {})
	var out := {}
	for kind in KINDS:
		if not named.has(kind) or not Library.has_model(kind):
			continue
		var weight := int(stated.get(kind, 0))
		if weight <= 0:
			weight = int(DEFAULT_WEIGHT.get(kind, 1))
		out[kind] = weight
	return out


## How many of one kind stand on one building: the low end of the range plus a spread that depends
## on the building and not on the build order.
static func count_for(kind: String, seed_value: int) -> int:
	var span: Vector2i = COUNTS.get(kind, Vector2i(1, 1))
	var spread := span.y - span.x + 1
	return span.x + int(_hash(seed_value, String(kind).hash()) % spread)


## A district's weights as a pool to draw from: one entry per unit of weight, in a fixed order. A
## district with no roof kinds draws an empty pool and its roofs stay bare, which is what a profile
## asking for nothing means.
static func pool(weights: Dictionary) -> Array:
	var out: Array = []
	for kind in KINDS:
		var weight := int(weights.get(kind, 0))
		for i in weight:
			out.append(kind)
	return out


## One building's roof and wall furniture. `roof` is the building's own rectangle - the walls stand
## on it - and `street_sides` are the sides a player reads, which is where an air conditioner hangs.
## `counts` is filled with how many of each kind were placed, so the build can report a district's
## dressing as numbers instead of as an intention.
static func place_building(host, roof: Rect2, street_sides: Array, height: float,
		weights: Dictionary, seed_value: int, counts: Dictionary) -> int:
	if weights.is_empty():
		return 0
	var added := 0
	for kind in KINDS:
		if not weights.has(kind):
			continue
		var many := count_for(kind, seed_value)
		var placed := 0
		for i in many:
			var at: Variant = null
			if kind == "ac":
				at = _wall_unit(roof, street_sides, height, seed_value, i)
			else:
				at = _roof_unit(roof, height, kind, seed_value, i)
			if at == null:
				continue
			host.add_prop(kind, at)
			placed += 1
			added += 1
		if placed > 0:
			counts[kind] = int(counts.get(kind, 0)) + placed
	return added


## A unit on the roof deck: standing on the deck, turned by its own place on it. The position is
## inside the parapet by the model's own size, so a tank never overhangs the street, and it is
## derived from the building's seed so a rebuild puts it back where it was.
static func _roof_unit(roof: Rect2, height: float, kind: String, seed_value: int, index: int) -> Variant:
	var size := Library.scaled_size(kind)
	if size == Vector3.ZERO:
		return null
	var margin := maxf(PARAPET_MARGIN, size.x * 0.5 + 0.25)
	var span_x := roof.size.x - margin * 2.0
	var span_z := roof.size.y - margin * 2.0
	if span_x < 0.2 or span_z < 0.2:
		return null
	var fx := _fraction(_hash(seed_value, kind.hash() + index * 7919))
	var fz := _fraction(_hash(seed_value + 104729, kind.hash() + index * 6271))
	var turn := _fraction(_hash(seed_value + 7, kind.hash() + index * 3571))
	var pos := Vector3(roof.position.x + margin + fx * span_x, height,
		roof.position.y + margin + fz * span_z)
	# A dish is aimed, not spun: it faces the same quarter of the sky with a wobble, the way the
	# dishes on one block all point the same way because they all want the same satellite.
	var yaw := turn * TAU
	if kind == "satellite":
		yaw = 2.4 + (turn - 0.5) * 0.5
	return Transform3D(Basis(Vector3.UP, yaw), pos)


## A split unit on a street-facing wall, at a storey height, hanging out of the wall by its own
## depth. It is a model with its pivot on its base, so the position is the bottom of the unit.
static func _wall_unit(roof: Rect2, street_sides: Array, height: float, seed_value: int, index: int) -> Variant:
	if street_sides.is_empty():
		return null
	var side := int(street_sides[index % street_sides.size()])
	var face_data := WallKinds.face_of(roof, side)
	if face_data.is_empty():
		return null
	var size := Library.scaled_size("ac")
	if size == Vector3.ZERO:
		return null
	# The unit hangs on the first storey that has room under the parapet, and the index walks up
	# from there: a four metre shop has no upper wall to hang one on and carries none, which is what
	# the street looks like, rather than a unit pushed through the roof to make a count.
	var room := ac_room(height)
	if room <= 0:
		return null
	var floor_index := index % room
	var bottom := Facade.SHOPFRONT_H + AC_LIFT + float(floor_index) * Facade.FLOOR_H
	if bottom + size.y > height - AC_HEADROOM:
		return null
	var face: Vector3 = face_data["face"]
	var outward: Vector3 = face_data["outward"]
	var along: Vector3 = face_data["along"]
	var face_len := float(face_data["face_len"])
	var shift := (_fraction(_hash(seed_value + 3, index * 977)) - 0.5) * (face_len - size.x - 0.6)
	var pos: Vector3 = face + outward * (size.z * 0.5 + WALL_STANDOFF) + along * shift \
		+ Vector3(0.0, bottom, 0.0)
	var yaw := atan2(outward.x, outward.z)
	return Transform3D(Basis(Vector3.UP, yaw), pos)


static func _hash(h: int, value: int) -> int:
	return ((h ^ value) * 16777619) & 0x7fffffff


static func _fraction(h: int) -> float:
	return float(h % 10000) / 10000.0
