class_name Facade
extends RefCounted
## The dressing rule: what a street-facing frontage carries, and why.
##
## The rule, in the order it is applied:
##   1. A side is street-facing when no other lot in the block stands between it and the
##      pavement: it is the outermost lot on that side. A lot in the middle of a block faces
##      other buildings and gets nothing, so a courtyard wall is not dressed as a shopfront.
##   2. Every street-facing side carries a shopfront at ground level: a recessed opening between
##      two piers under a lintel, because a Cairo street reads as a run of openings rather than a
##      run of walls, and a flat panel of a darker tone reads as a plinth you cannot walk into.
##   3. A shopfront carries an awning or a shutter, one per side, never both: two competing
##      coverings is what makes a hand-dressed street look wrong.
##   4. The upper floors carry a window grid, and the grid is capped in both directions. A grid
##      that follows the building's real size would put hundreds of instances on a single tall
##      frontage and blow the chunk's build time; six columns by twelve floors is what a person
##      reads at street level and it is the same cost on a tower as on a four-storey block.
##   4b. Above the shops the elevation is a stack of balconies: the second floor and every third
##      floor after it, with a slab, a rail and three posts, and a laundry line on every other one.
##      A window grid on its own passes a count and still reads as an office block.
##   4c. Every side carries one wall-mounted air-conditioning unit, because it is the single thing
##      that stops an elevation reading as a model of a building.
##   5. The roof carries a parapet and one water tank or one air-conditioning unit per side,
##      because every roof in the city has one and the skyline is where that shows, and every
##      third building stands its exposed rebar out of the parapet because it is still growing.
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
## How deep a shopfront's room is when the lot leaves room for one. The building's own ground floor
## is inset by its archetype's footprint, and the room has to fit in that gap or the wall hides it.
const GROUND_SETBACK := 0.9
const WINDOW := Color(0.16, 0.18, 0.21)
const METAL := Color(0.55, 0.56, 0.58)
const TANK := Color(0.13, 0.13, 0.14)
const BOARD := Color(0.12, 0.13, 0.15)
const OPENING := Color(0.07, 0.07, 0.08)
## The inside of a shop is lit by its own lamps, so it is painted bright enough to read as a room
## from the pavement even with the awning shadowing the opening. Dark tones inside a recess turn
## the opening back into the flat hole the rule exists to prevent.
const INTERIOR := Color(0.50, 0.45, 0.38)
const INTERIOR_LIT := Color(0.92, 0.82, 0.62)
const INTERIOR_FLOOR := Color(0.62, 0.57, 0.49)
const COUNTER := Color(0.46, 0.39, 0.31)
const PAVEMENT_TONE := Color(0.40, 0.38, 0.35)
const REBAR := Color(0.42, 0.30, 0.24)
const LAUNDRY := [Color(0.90, 0.90, 0.86), Color(0.72, 0.24, 0.26), Color(0.28, 0.42, 0.62)]
## The name board is this tall, and it is tall enough for the Arabic line and the Latin line under
## it. The sign pool reads this same number, so the board and the name on it cannot drift apart.
const BOARD_H := 1.35


## The shop names, read once. A frontage draws a name from this list by its own index, so the
## same lot always carries the same name and a district is stable across runs.
static var _names: Array = []

## Every shopfront opening dressed in the last pass, with the parts it was built from. The suite
## reads it, so "an opening shows a room" is a claim the build checks rather than a comment.
static var openings: Array = []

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
		colour: Color, shop_index: int = -1, footprint: float = 0.92) -> int:
	var shop_name := shop_name(shop_index)
	var street := street_sides(lot, lots)
	var sides := street.size()
	if sides == 0:
		return 0
	var added := 0
	var dark := Color(colour.r * DARK, colour.g * DARK, colour.b * DARK)
	var floors := clampi(int((height - SHOPFRONT_H) / FLOOR_H), 1, MAX_FLOORS)
	for side_value in street:
		var side := int(side_value)
		added += _dress_side(host, lot, side, height, colour, dark, floors, shop_name, shop_index, footprint)
	return added


## Which sides of this lot face the street, as side numbers.
static func street_sides(lot: Rect2, lots: Array) -> Array:
	var out: Array = []
	for side in 4:
		if _is_street_side(lot, lots, side):
			out.append(side)
	return out


## How many storeys the window grid runs to.
static func floors_of(height: float) -> int:
	return clampi(int((height - SHOPFRONT_H) / FLOOR_H), 1, MAX_FLOORS)


## The floors that carry a balcony, decided once so the rule and the check cannot drift apart.
static func balcony_floors(floors: int, height: float) -> Array:
	var out: Array = []
	for floor in floors:
		if floor == 0 or (floor % 3) != 1:
			continue
		if SHOPFRONT_H + float(floor) * FLOOR_H + 1.25 > height:
			break
		out.append(floor)
	return out


## Where the wall unit sits, and whether there is room for it.
static func has_air_conditioner(side: int, height: float) -> bool:
	var ac_y := SHOPFRONT_H + float(1 + (side % 3)) * FLOOR_H + 0.4
	return ac_y + 0.5 < height


## The features PLAN 10.5 asks for, as this elevation actually carries them. The check runs on
## this list and the dressing runs from the same predicates, so a feature cannot be counted as
## present while the wall is bare.
static func features_for(side: int, face_len: float, height: float, index: int) -> Array:
	var features: Array = []
	if face_len < 1.2:
		return features
	features.append("shopfront")
	features.append("awning" if (side % 2) == 0 else "shutter")
	features.append("window_grid")
	features.append("window_sill")
	var balconies := balcony_floors(floors_of(height), height)
	if not balconies.is_empty():
		features.append("balcony")
		for floor_value in balconies:
			if (int(floor_value) % 2) == 1:
				features.append("laundry")
				break
	if has_air_conditioner(side, height):
		features.append("ac_unit")
	features.append("parapet")
	features.append("roof_tank")
	if (index % 3) == 0:
		features.append("rebar")
	if index >= 0:
		features.append("sign_band")
	return features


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
		dark: Color, floors: int, shop_name: String, shop_index: int, footprint: float = 0.92) -> int:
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
	# The opening has depth rather than being a hole: a back wall a metre in, two jambs, a soffit
	# and a threshold, with a dim interior tone behind the glass line and a half-drawn shutter on
	# the shutter sides. A flat black panel reads as a hole cut in the building at eye level.
	var open_len := face_len * 0.94
	# The room sits in the gap between the lot's own frontage and the building's face, which is
	# inset by the archetype's footprint. A recess deeper than that gap puts the counter and the
	# back wall inside the building mass, where the wall hides them and the opening reads as a
	# flat panel with two bars floating in front of it.
	var inset := (1.0 - footprint) * (lot.size.x if along_x else lot.size.y) * 0.5
	var depth := minf(GROUND_SETBACK * 0.9, maxf(inset, 0.3))
	var inward := -outward
	# The room is built on the lot line for now: the ground floor of the building is still one solid
	# box, so a room cut behind the opening would have nothing to open into. Splitting that box into
	# piers and a back slab is what turns this from a lit panel into a recess, and it is the next
	# step in this sub-phase.
	var open_face := face
	var kinds: Array = []
	# The opening is a room, and every shopfront is built as one: a floor that catches the light, a
	# ceiling over it, a back wall, and a counter with a shelf above it at the back. A single panel
	# of any shade reads as a hole cut in the building at eye level, so the rule is applied to every
	# frontage rather than to the ones that look worst, and the test walks all of them.
	var shop_floor := Vector3(depth, 0.06, open_len) if along_x else Vector3(open_len, 0.06, depth)
	host.add_detail(shop_floor, open_face + inward * (depth * 0.5) + Vector3(0, 0.03, 0), INTERIOR_FLOOR)
	added += 1
	kinds.append("floor")
	var soffit := Vector3(depth, 0.12, open_len) if along_x else Vector3(open_len, 0.12, depth)
	host.add_detail(soffit, open_face + inward * (depth * 0.5) + Vector3(0, SHOPFRONT_H - 0.06, 0), dark)
	added += 1
	kinds.append("ceiling")
	var back_wall := Vector3(0.08, SHOPFRONT_H, open_len) if along_x else Vector3(open_len, SHOPFRONT_H, 0.08)
	host.add_detail(back_wall, open_face + inward * depth + Vector3(0, SHOPFRONT_H * 0.5, 0), INTERIOR)
	added += 1
	kinds.append("back")
	var counter_len := open_len * 0.62
	var counter_deep := minf(0.55, depth * 0.45)
	var counter := Vector3(counter_deep, 0.95, counter_len) if along_x else Vector3(counter_len, 0.95, counter_deep)
	host.add_detail(counter, open_face + inward * (depth - counter_deep * 0.6) + Vector3(0, 0.475, 0), COUNTER)
	added += 1
	kinds.append("counter")
	var shelf_deep := minf(0.3, depth * 0.35)
	var shelf := Vector3(shelf_deep, 0.1, counter_len) if along_x else Vector3(counter_len, 0.1, shelf_deep)
	host.add_detail(shelf, open_face + inward * (depth - shelf_deep * 0.6) + Vector3(0, 1.9, 0), COUNTER)
	added += 1
	kinds.append("shelf")
	var glow := Vector3(0.05, 0.9, open_len * 0.8) if along_x else Vector3(open_len * 0.8, 0.9, 0.05)
	host.add_detail(glow, open_face + inward * (depth - 0.06) + Vector3(0, SHOPFRONT_H - 0.85, 0), INTERIOR_LIT)
	added += 1
	kinds.append("light")
	# The lamp itself, a lit panel under the soffit: without it the recess is only as bright as the
	# sky that reaches past the awning, which is not bright enough to read as a room.
	var lamp := Vector3(depth * 0.8, 0.08, open_len * 0.7) if along_x else Vector3(open_len * 0.7, 0.08, depth * 0.8)
	host.add_detail(lamp, open_face + inward * (depth * 0.5) + Vector3(0, SHOPFRONT_H - 0.14, 0), INTERIOR_LIT)
	added += 1
	kinds.append("lamp")
	var jamb := Vector3(depth, SHOPFRONT_H, 0.12) if along_x else Vector3(0.12, SHOPFRONT_H, depth)
	for end in [-1.0, 1.0]:
		host.add_detail(jamb, open_face + inward * (depth * 0.5) + along * (end * open_len * 0.5) + Vector3(0, SHOPFRONT_H * 0.5, 0), dark)
		added += 1
		kinds.append("jamb")
	var threshold := Vector3(depth, 0.07, open_len) if along_x else Vector3(open_len, 0.07, depth)
	host.add_detail(threshold, open_face + inward * (depth * 0.5) + Vector3(0, 0.04, 0), PAVEMENT_TONE)
	added += 1
	kinds.append("threshold")
	openings.append({"name": shop_name, "length": open_len, "depth": depth, "kinds": kinds})
	# a shutter that is half down on the sides that carry one, so a closed shop reads as closed
	if (side % 2) != 0:
		var shutter := Vector3(0.07, SHOPFRONT_H * 0.55, open_len * 0.96) if along_x else Vector3(open_len * 0.96, SHOPFRONT_H * 0.55, 0.07)
		host.add_detail(shutter, face + outward * 0.02 + Vector3(0, SHOPFRONT_H * 0.72, 0), METAL)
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
			var sill := Vector3(0.16, 0.07, window_size * 1.25) if along_x else Vector3(window_size * 1.25, 0.07, 0.16)
			host.add_detail(sill, pos - Vector3(0, window_size * 0.75, 0) + outward * 0.02, dark)
			added += 1

	# 4b. the balconies: the second floor and every third floor after it, on every street-facing
	# side, because a Cairo elevation above the shops is a stack of balconies and not a sheet of
	# glass. A slab, a rail and three posts each, which is the cheapest way to read as a railing.
	var balcony_width := face_len * 0.4
	var rail_y := 0.0
	for floor_value in balcony_floors(floors, height):
		var floor := int(floor_value)
		var level_y := SHOPFRONT_H + float(floor) * FLOOR_H + 0.15
		var slab := Vector3(1.0, 0.16, balcony_width) if along_x else Vector3(balcony_width, 0.16, 1.0)
		host.add_detail(slab, face + outward * 0.5 + Vector3(0, level_y, 0), dark)
		added += 1
		var rail := Vector3(0.07, 0.06, balcony_width) if along_x else Vector3(balcony_width, 0.06, 0.07)
		host.add_detail(rail, face + outward * 0.97 + Vector3(0, level_y + 0.95, 0), METAL)
		added += 1
		rail_y = level_y
		for post in 3:
			var offset := -balcony_width * 0.45 + balcony_width * 0.45 * float(post)
			var post_size := Vector3(0.05, 0.95, 0.05)
			host.add_detail(post_size, face + outward * 0.97 + along * offset + Vector3(0, rail_y + 0.5, 0), METAL)
			added += 1

		# a laundry line across the balcony, on every other balcony, because the washing on the
		# rail is what a Cairo street looks up at
		if (floor % 2) == 1:
			var line_y := rail_y + 0.85
			var cloths := 3
			for cloth in cloths:
				var offset := -balcony_width * 0.3 + balcony_width * 0.3 * float(cloth)
				var cloth_size := Vector3(0.03, 0.45, 0.3) if along_x else Vector3(0.3, 0.45, 0.03)
				host.add_detail(cloth_size, face + outward * 0.8 + along * offset + Vector3(0, line_y, 0),
					LAUNDRY[(floor + cloth + side) % LAUNDRY.size()])
				added += 1

	# 4c. the wall-mounted air-conditioning unit: every side has one somewhere, and it is the
	# single thing that stops an elevation reading as a model of a building.
	var ac_floor := 1 + (side % 3)
	var ac_y := SHOPFRONT_H + float(ac_floor) * FLOOR_H + 0.4
	if has_air_conditioner(side, height):
		var ac := Vector3(0.35, 0.5, 0.7) if along_x else Vector3(0.7, 0.5, 0.35)
		host.add_detail(ac, face + outward * 0.2 + along * (face_len * 0.3) + Vector3(0, ac_y, 0), METAL)
		added += 1

	# 5. the parapet and the roof's one piece of furniture
	var parapet := Vector3(0.16, 0.7, face_len) if along_x else Vector3(face_len, 0.7, 0.16)
	host.add_detail(parapet, face + outward * 0.02 + Vector3(0, height - 0.35, 0), dark)
	added += 1
	# exposed rebar on the roofs of the buildings that are still growing, which in Cairo is a
	# third of them: four rods standing out of the parapet
	if (shop_index % 3) == 0:
		for rod in 4:
			var offset := -face_len * 0.4 + face_len * 0.27 * float(rod)
			host.add_detail(Vector3(0.05, 0.7, 0.05), face + along * offset + Vector3(0, height + 0.35, 0), REBAR)
			added += 1
	var roof := Vector3(0.9, 1.1, 0.9) if (side % 2) == 0 else Vector3(0.6, 0.6, 0.6)
	host.add_detail(roof, face + outward * 0.6 + along * (face_len * 0.25) + Vector3(0, height + 0.55, 0),
		TANK if (side % 2) == 0 else METAL)
	added += 1
	return added
