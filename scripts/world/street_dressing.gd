class_name StreetDressing
extends RefCounted
## What a district's own props list puts on its pavements, and where. 3.8.
##
## The district profiles have named their dressing since the first district was authored - an
## awning, a crate, a palm, a market stall - and nothing read the list. It validated when a district
## loaded and then did nothing, so the street wore the same lamp-bin-lamp-sign cycle everywhere and
## the kinds the district asked for were metadata. This is the reader.
##
## It is a rule over the street's own cross-section rather than authored positions, the way the
## furniture rule is: a district names the kinds it wants, and every street in it that has pavement
## to stand them on gets them, at a spacing and an offset measured from the section. A district that
## names nothing gets nothing, which is what a district asking for nothing means.
##
## Three constraints come first, because dressing that breaks them is worse than a bare pavement:
##
##   1. Nothing in the carriageway, a parking bay or a bicycle lane. Every piece sits in the
##      sidewalk, measured from the section, and a sidewalk too thin for the piece gets none.
##   2. Nothing on a crossing: a piece is kept clear of both ends of the street, where the zebra
##      is painted, so a person crossing does not have to walk round a crate.
##   3. Nothing that leaves a doorway unreachable: pieces sit in the middle of the pavement rather
##      than against the wall, so there is a way past on the wall side of every one of them.
##
## The kinds that belong to a wall or a roof - an awning, an air conditioner, a water tank, a
## satellite dish, laundry, a balcony, a shop sign - are not pavement dressing and are not placed
## here. They hang on a building, and the building is dressed by `Facade`.

const Library := preload("res://scripts/import/prop_library.gd")

## How many pieces this file has placed since the process started. The build and the tests read it,
## so "the dressing reached the street" is a number rather than a claim.
static var placed_total := 0

## How often a dressing piece stands along a street. Wider than the furniture's 25 m because
## dressing is the detail between the furniture, not another layer of it.
const SPACING_M := 18.0
## The phase along the street, so a crate does not land on top of the first lamp post.
const PHASE_M := 5.5
## A piece is nudged this far either way along the street, and one slot in four is left empty. A
## row of crates at an exact 18 m pitch reads as a texture rather than as a street; the nudge is
## derived from the position, so the same street comes out the same way every run.
const JITTER_M := 4.0
const SKIP_ONE_IN := 4
## A piece keeps this far from anything already standing on the street. The nudge along the street
## can otherwise land a crate on a lamp post, which the placement test caught at four pieces in
## Ain Shams and three in Helwan before this check existed.
const CLEARANCE_M := 1.3
## Clear of the zebra at each end of the street.
const END_CLEAR_M := 7.0
## The least pavement a piece needs, by how wide the piece is. A stall needs a stall's width.
const MIN_SIDEWALK_M := 1.2
const WIDE_SIDEWALK_M := 2.1
## Where in the sidewalk a piece stands, as a fraction of its depth from the kerb: the middle, so
## there is a way past on both sides of it.
const SIDEWALK_FRACTION := 0.5

## The kinds that stand on a pavement, and how much room each one needs. A kind that is not here
## belongs to a wall or a roof and is not this file's business.
const PAVEMENT := {
	"crate": {"wide": false, "facing": "across"},
	"market_stall": {"wide": true, "facing": "across"},
	"cafe_furniture": {"wide": false, "facing": "across"},
	"hedge": {"wide": false, "facing": "along"},
	"tree": {"wide": false, "facing": "any"},
	"palm": {"wide": false, "facing": "any"},
	"brick_pile": {"wide": false, "facing": "along"},
	"hand_cart": {"wide": false, "facing": "along"},
	# A donkey cart is parked along the kerb, nose to tail with the street, and it is 3 m long, so
	# it needs the wide pavement a stall needs.
	"donkey_cart": {"wide": true, "facing": "along"},
	"billboard": {"wide": true, "facing": "across"},
	"workshop": {"wide": true, "facing": "across"},
}

## Kinds the district data names under another name: the same piece, so it is mapped rather than
## modelled twice.
const ALIASES := {"streetlight": "lamp"}


## The dressing kinds a district asks for that this file can place, in the district's own order.
static func kinds_for(props: Array) -> Array:
	var out: Array = []
	for value in props:
		var kind := String(value)
		if ALIASES.has(kind):
			kind = String(ALIASES[kind])
		if not PAVEMENT.has(kind) or not Library.has_model(kind):
			continue
		if not out.has(kind):
			out.append(kind)
	return out


## True when nothing already standing on this street is within CLEARANCE_M of `at`.
##
## "Standing" is the point: a lane dash and a kerb box are street surface, and a crate that is not
## placed because a lane line is painted there is a piece of the street that will never exist. So a
## piece counts as an obstacle when it is a shipped prop or when it is tall enough to be an object
## rather than a coat of paint. Measured on Ain Shams, counting the surface as an obstacle dropped
## 8 of 75 pieces; counting only what stands drops none of them for the wrong reason.
static func _clear(at: Vector2, out: Array) -> bool:
	for value in out:
		var piece: Dictionary = value
		var stands := piece.has("prop") or float((piece.get("size", Vector3.ZERO) as Vector3).y) > 1.0
		if not stands:
			continue
		var pos: Vector3 = piece.get("pos", Vector3.ZERO)
		if Vector2(pos.x, pos.z).distance_to(at) < CLEARANCE_M:
			return false
	return true


## The dressing for one street edge, in the same piece shape the street's boxes use, so the caller
## draws them through the same batched prop path as the furniture.
##
## Returns how many pieces it added. `out` is the street's piece list, and the pieces carry their
## kind so the caller can batch them into a model instead of a box.
static func pieces_for_edge(a: Vector2, b: Vector2, total_width: float, props: Array,
		out: Array) -> int:
	var kinds := kinds_for(props)
	if kinds.is_empty():
		return 0
	var run := a.distance_to(b)
	if run < END_CLEAR_M * 2.0 + SPACING_M:
		return 0
	var parts := StreetSection.of(total_width)
	var sidewalk := float(parts["sidewalk"])
	if sidewalk < MIN_SIDEWALK_M:
		return 0
	var direction := (b - a) / run
	var across := Vector2(direction.y, -direction.x)
	var yaw := atan2(direction.x, direction.y)
	var middle := (a + b) * 0.5
	var kerb := StreetSection.sidewalk_offset(total_width)
	# Which of the district's kinds can stand on this street at all, decided before the rotation
	# starts: a workshop needs a wide pavement, and letting it take a turn it then skips made the
	# street's contents depend on which models happened to exist. Adding the workshop model to
	# Ain Shams cut its crates from 163 to 75 for exactly that reason.
	var fits: Array = []
	for kind in kinds:
		var spec: Dictionary = PAVEMENT.get(kind, {})
		if bool(spec.get("wide", false)) and sidewalk < WIDE_SIDEWALK_M:
			continue
		fits.append(kind)
	if fits.is_empty():
		return 0
	kinds = fits
	var placed := 0
	var slot := 0
	var along := -run * 0.5 + PHASE_M
	while along < run * 0.5 - END_CLEAR_M:
		var kind := String(kinds[slot % kinds.size()])
		slot += 1
		var spec: Dictionary = PAVEMENT.get(kind, {})
		var size: Vector3 = Library.scaled_size(kind)
		var side := -1.0 if (placed % 2) == 0 else 1.0
		var offset := kerb + sidewalk * SIDEWALK_FRACTION
		var here := middle + direction * along + across * (offset * side)
		var noise := absf(sin(here.x * 12.9898 + here.y * 78.233) * 43758.5453)
		var slot_noise := int(noise * 1000.0) % 1000
		if slot_noise % SKIP_ONE_IN == 0:
			along += SPACING_M
			continue
		var jitter := (float(slot_noise % 100) / 100.0 * 2.0 - 1.0) * JITTER_M
		var at: Vector2 = middle + direction * (along + jitter) + across * (offset * side)
		if not _clear(at, out):
			along += SPACING_M
			continue
		var facing := String(spec.get("facing", "across"))
		var piece_yaw := yaw
		match facing:
			"across":
				piece_yaw = yaw + PI * 0.5 * side
			"along":
				piece_yaw = yaw
			_:
				# A tree or a palm has no front: turn it by its own position so two palms in a row
				# are not the same tree twice.
				piece_yaw = fmod(absf(at.x * 7.13 + at.y * 3.71), TAU)
		out.append({
			"size": size,
			"pos": Vector3(at.x, size.y * 0.5, at.y),
			"yaw": piece_yaw,
			"colour": Color(1, 1, 1),
			"prop": kind,
			"dressing": true,
		})
		placed += 1
		placed_total += 1
		along += SPACING_M
	return placed
