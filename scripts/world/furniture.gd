class_name Furniture
extends RefCounted
## The street furniture rule: what a street carries, how often, and why.
##
##   1. Four pieces per 100 m of street, which is a piece every 25 m on the long streets and the
##      same density on the short ones, so a street never reads as empty pavement.
##   2. Two of every four are lit: the cycle is lamp, bin, lamp, sign, so half the pieces carry a
##      light and a night street is never dark between one lamp and the next.
##   3. Nothing stands in the carriageway, in a parking bay or in a bicycle lane. Every piece is
##      offset from the edge of the carriageway into the sidewalk by half a metre, and a street
##      whose sidewalk is under 0.9 m gets nothing, because an alley has no room for a lamp post
##      and a person walking past it.
##   4. Every piece is a whole object, not a stick: a lamp has a base, a column and a head; a bin
##      has a body and a lid; a sign has a post, a frame and a face.
##
## The rule runs over the street's own cross-section, so it dresses every district the same way
## and a new district needs no furniture authored for it.

const PIECES_PER_100_M := 4.0
const SPACING_M := 100.0 / PIECES_PER_100_M
const MIN_SIDEWALK_M := 0.9
const KERB_OFFSET_M := 0.5

## Preloaded by path, not named: a script that only fails to parse prints nothing at all, which
## reads as a passing gate.
const Dressing := preload("res://scripts/world/street_dressing.gd")

const IRON := Color(0.22, 0.23, 0.24)
const LAMP_HEAD := Color(0.95, 0.86, 0.62)
const BIN_BODY := Color(0.30, 0.34, 0.31)
const SIGN_FACE := Color(0.86, 0.85, 0.80)
const SIGN_FRAME := Color(0.35, 0.36, 0.38)

## The kinds that have a shipped model, by the cycle position in `pieces_for_edge`. A kind with
## no model keeps its boxes, which is what the caller falls back to.
const PROP_KINDS := {0: "lamp", 1: "bin", 2: "lamp", 3: "sign"}


## How many pieces this street carries. The test holds the rule with it.
static func pieces_for_run(run: float, sidewalk: float) -> int:
	if run < 8.0 or sidewalk < MIN_SIDEWALK_M:
		return 0
	return maxi(1, int(ceil(run / SPACING_M)))


## The furniture for one street, as boxes in the same shape the street geometry uses.
## `lit` is set on the pieces that carry a light, so the night pass can find them.
## `props` is the district's own dressing list. The furniture rule does not depend on it; the
## dressing does, and it is placed from the same cross-section so the two cannot disagree about
## where the pavement is.
static func pieces_for_edge(a: Vector2, b: Vector2, total_width: float, out: Array,
		props: Array = []) -> int:
	var run := a.distance_to(b)
	var parts := StreetSection.of(total_width)
	var sidewalk := float(parts["sidewalk"])
	var count := pieces_for_run(run, sidewalk)
	if count == 0:
		return 0
	var direction := (b - a) / run
	var across := Vector2(direction.y, -direction.x)
	var yaw := atan2(direction.x, direction.y)
	var middle := (a + b) * 0.5
	var carriageway := float(parts["carriageway"])
	var edge := carriageway * 0.5 + float(parts["bike"]) + float(parts["parking"])
	var offset := edge + KERB_OFFSET_M
	var spacing := run / float(count)
	var lit := 0
	for i in count:
		var first := out.size()
		var along := -run * 0.5 + spacing * (float(i) + 0.5)
		var side := -1.0 if (i % 2) == 0 else 1.0
		var base: Vector2 = middle + direction * along + across * (offset * side)
		var kind := i % 4
		match kind:
			0, 2:
				# a lamp post: base, column, head, and the head is the light
				_add(out, Vector3(0.44, 0.3, 0.44), base, 0.15, yaw, IRON)
				_add(out, Vector3(0.12, 5.2, 0.12), base, 2.75, yaw, IRON)
				_add(out, Vector3(0.34, 0.16, 0.9), base - across * side * 0.35, 5.3, yaw, LAMP_HEAD, true)
				lit += 1
			1:
				_add(out, Vector3(0.45, 0.9, 0.45), base, 0.45, yaw, BIN_BODY)
				_add(out, Vector3(0.52, 0.07, 0.52), base, 0.93, yaw, IRON)
			_:
				_add(out, Vector3(0.09, 2.6, 0.09), base, 1.3, yaw, SIGN_FRAME)
				_add(out, Vector3(0.06, 0.5, 0.7), base, 2.35, yaw, SIGN_FACE)
				_add(out, Vector3(0.09, 0.56, 0.76), base, 2.35, yaw, SIGN_FRAME)
		if PROP_KINDS.has(kind):
			out[first]["prop"] = PROP_KINDS[kind]
			for j in range(first + 1, out.size()):
				out[j]["prop_part"] = true
	# The district's own dressing, placed from the same section the furniture came from.
	Dressing.pieces_for_edge(a, b, total_width, props, out)
	return lit


static func _add(out: Array, size: Vector3, at: Vector2, y: float, yaw: float, colour: Color,
		lit: bool = false) -> void:
	out.append({"size": size, "pos": Vector3(at.x, y, at.y), "yaw": yaw, "colour": colour,
		"lit": lit})
