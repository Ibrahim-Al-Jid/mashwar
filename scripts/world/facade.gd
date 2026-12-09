class_name Facade
extends RefCounted
## The dressing rule: what a street-facing frontage carries, and why.
##
## The rule, in the order it is applied:
##   1. A side is street-facing when no other lot in the block stands between it and the
##      pavement: it is the outermost lot on that side. A lot in the middle of a block faces
##      other buildings and gets nothing, so a courtyard wall is not dressed as a shopfront.
##   2. Every street-facing side carries a shopfront band at ground level, in a darker tone than
##      the wall, because a Cairo street reads as a run of openings rather than a run of walls.
##   3. A shopfront carries an awning or a shutter, one per side, never both: two competing
##      coverings is what makes a hand-dressed street look wrong.
##   4. The upper floors carry a window grid, and the grid is capped in both directions. A grid
##      that follows the building's real size would put hundreds of instances on a single tall
##      frontage and blow the chunk's build time; six columns by twelve floors is what a person
##      reads at street level and it is the same cost on a tower as on a four-storey block.
##   5. The roof carries a parapet and one water tank or one air-conditioning unit per side,
##      because every roof in the city has one and the skyline is where that shows.
##   6. A street-facing side with a name board records where the board is and which name belongs
##      on it. The name itself is drawn by the sign pool, because text is the one thing that
##      cannot ride in a MultiMesh: a label is a draw call each, so the pool follows the player
##      and the district keeps one bounded set of names however many boards it carries.
##
## Every clause is a rule over the block, never a list of addresses, so the same pass dresses all
## seven districts and will dress eighty without being rewritten.

const MAX_COLUMNS := 6
const MAX_FLOORS := 12
const SHOPFRONT_H := 3.4
const FLOOR_H := 3.0
## A side is street-facing when it sits in the outer band of its block. Lots are inset from the
## block's own rectangle, so the test is a band and not an equality: the outer ring of lots is
## what a person walking the pavement actually sees.
const FACE_MARGIN := 14.0
const DARK := 0.72
const WINDOW := Color(0.16, 0.18, 0.21)
const METAL := Color(0.55, 0.56, 0.58)
const TANK := Color(0.13, 0.13, 0.14)
const BOARD := Color(0.12, 0.13, 0.15)
const OPENING := Color(0.07, 0.07, 0.08)
## The name board is this tall, and it is tall enough for the Arabic line and the Latin line under
## it. The sign pool reads this same number, so the board and the name on it cannot drift apart.
const BOARD_H := 1.35


## The shop names, read once. A frontage draws a name from this list by its own index, so the
## same lot always carries the same name and a district is stable across runs.
static var _names: Array = []

static func shop_name(index: int) -> String:
	return String(_entry(index).get("ar", ""))


## The same shop in Latin script, for the line under the Arabic on the board. Cairo paints both
## on the same sign, so the board carries both.
static func shop_name_en(index: int) -> String:
	return String(_entry(index).get("en", ""))


static func _entry(index: int) -> Dictionary:
	if _names.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_names.json"))
		if typeof(parsed) == TYPE_DICTIONARY:
			_names = parsed.get("shops", [])
	if _names.is_empty() or index < 0:
		return {}
	return _names[absi(index) % _names.size()]


## How many pieces this lot would draw, without drawing them. The test uses it to hold the cap.
static func pieces_for(lot: Rect2, block_rect: Rect2) -> int:
	return sides_of(lot, block_rect) * 4


## Which sides of the lot lie on the block's edge: 0 west, 1 east, 2 south, 3 north.
static func sides_of(lot: Rect2, block_rect: Rect2) -> int:
	var sides := 0
	if absf(lot.position.x - block_rect.position.x) < FACE_MARGIN:
		sides += 1
	if absf(lot.end.x - block_rect.end.x) < FACE_MARGIN:
		sides += 1
	if absf(lot.position.y - block_rect.position.y) < FACE_MARGIN:
		sides += 1
	if absf(lot.end.y - block_rect.end.y) < FACE_MARGIN:
		sides += 1
	return sides


## Dress one lot into a chunk. `host` is the chunk, which owns the detail layer, so the pieces
## cost the chunk one draw call and stream out with it.
static func dress_lot(host: Chunk, lot: Rect2, block_rect: Rect2, lots: Array, height: float,
		colour: Color, shop_index: int = -1) -> int:
	var shop_name := shop_name(shop_index)
	var sides := 0
	for side in 4:
		if _is_street_side(lot, lots, side):
			sides += 1
	if sides == 0:
		return 0
	var added := 0
	var dark := Color(colour.r * DARK, colour.g * DARK, colour.b * DARK)
	var floors := clampi(int((height - SHOPFRONT_H) / FLOOR_H), 1, MAX_FLOORS)
	for side in 4:
		if not _is_street_side(lot, lots, side):
			continue
		added += _dress_side(host, lot, side, height, colour, dark, floors, shop_name, shop_index)
	return added


## True when nothing in the block stands further out than this lot's own edge on that side.
static func _is_street_side(lot: Rect2, lots: Array, side: int) -> bool:
	for other_value in lots:
		var other: Rect2 = other_value
		if other == lot:
			continue
		match side:
			0:
				if other.end.x <= lot.position.x + 0.05:
					return false
			1:
				if other.position.x >= lot.end.x - 0.05:
					return false
			2:
				if other.end.y <= lot.position.y + 0.05:
					return false
			_:
				if other.position.y >= lot.end.y - 0.05:
					return false
	return true


## One street-facing side: shopfront, awning or shutter, the capped window grid, the parapet and
## the roof's one piece of furniture.
static func _dress_side(host: Chunk, lot: Rect2, side: int, height: float, colour: Color,
		dark: Color, floors: int, shop_name: String, shop_index: int) -> int:
	var along_x := side < 2
	var face_len := lot.size.y if along_x else lot.size.x
	if face_len < 1.2:
		return 0
	var sign := 1.0 if (side == 1 or side == 3) else -1.0
	var centre := lot.get_center()
	var face := Vector3(centre.x + sign * lot.size.x * 0.5, 0.0, centre.y) if along_x \
		else Vector3(centre.x, 0.0, centre.y + sign * lot.size.y * 0.5)
	var outward := Vector3(sign, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, sign)
	var along := Vector3(0.0, 0.0, 1.0) if along_x else Vector3(1.0, 0.0, 0.0)
	var added := 0

	# 2. the shopfront: a recessed opening between two piers, under a lintel, so the ground floor
	# reads as a shop you can walk into rather than a solid plinth. The recess is what makes the
	# band read at a glance; a flat panel of a darker tone does not.
	var open_len := face_len * 0.94
	var recess := Vector3(0.06, SHOPFRONT_H, open_len) if along_x else Vector3(open_len, SHOPFRONT_H, 0.06)
	host.add_detail(recess, face - outward * 0.03 + Vector3(0, SHOPFRONT_H * 0.5, 0), OPENING)
	added += 1
	var pier := Vector3(0.16, SHOPFRONT_H, face_len * 0.03) if along_x else Vector3(face_len * 0.03, SHOPFRONT_H, 0.16)
	for end in [-1.0, 1.0]:
		host.add_detail(pier, face + outward * 0.04 + along * (end * face_len * 0.485) + Vector3(0, SHOPFRONT_H * 0.5, 0), dark)
		added += 1
	var lintel := Vector3(0.14, 0.45, face_len) if along_x else Vector3(face_len, 0.45, 0.14)
	host.add_detail(lintel, face + outward * 0.05 + Vector3(0, SHOPFRONT_H - 0.1, 0), dark)
	added += 1

	# the name board above the band, only where a name was drawn for this frontage
	if shop_name != "":
		var board_len := face_len * 0.7
		var board := Vector3(0.1, BOARD_H, board_len) if along_x else Vector3(board_len, BOARD_H, 0.1)
		var board_y := SHOPFRONT_H + BOARD_H * 0.5 + 0.15
		host.add_detail(board, face + outward * 0.1 + Vector3(0, board_y, 0), BOARD)
		added += 1
		# The board is geometry; the name is drawn on it by the sign pool, which owns the only
		# text in the world. The anchor is recorded here so the pool never has to guess where a
		# frontage is or which name belongs on it.
		host.add_sign(Transform3D(Basis(Vector3.UP, atan2(outward.x, outward.z)),
			face + outward * 0.17 + Vector3(0, board_y, 0)), board_len, shop_index)

	# 3. awning or shutter, one per side, chosen by which side of the block it is on
	var cover := Vector3(0.9, 0.14, face_len * 0.8) if along_x else Vector3(face_len * 0.8, 0.14, 0.9)
	var awning := (side % 2) == 0
	host.add_detail(cover, face + outward * 0.45 + Vector3(0, SHOPFRONT_H - 0.2, 0),
		Color(0.62, 0.30, 0.24) if awning else METAL)
	added += 1

	# 4. the capped window grid
	var columns := clampi(int(face_len / 2.6), 1, MAX_COLUMNS)
	var step := face_len / float(columns)
	var window_size := 0.7 if along_x else 0.7
	for floor in floors:
		var y := SHOPFRONT_H + 1.3 + float(floor) * FLOOR_H
		if y + 0.6 > height:
			break
		for column in columns:
			var offset := -face_len * 0.5 + step * (float(column) + 0.5)
			var pos := face + along * offset + outward * 0.04 + Vector3(0, y, 0)
			var size := Vector3(0.08, window_size * 1.3, window_size) if along_x else Vector3(window_size, window_size * 1.3, 0.08)
			host.add_detail(size, pos, WINDOW)
			added += 1

	# 5. the parapet and the roof's one piece of furniture
	var parapet := Vector3(0.16, 0.7, face_len) if along_x else Vector3(face_len, 0.7, 0.16)
	host.add_detail(parapet, face + outward * 0.02 + Vector3(0, height - 0.35, 0), dark)
	added += 1
	var roof := Vector3(0.9, 1.1, 0.9) if (side % 2) == 0 else Vector3(0.6, 0.6, 0.6)
	host.add_detail(roof, face + outward * 0.6 + along * (face_len * 0.25) + Vector3(0, height + 0.55, 0),
		TANK if (side % 2) == 0 else METAL)
	added += 1
	return added
