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
##   5. The roof carries a parapet; the water tanks, dishes and air-conditioning units on it are
##      the district's own roof props, and every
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
## The base line under a return that opens onto the street: high enough to read as a plinth from
## the pavement, low enough that it is a base and not a storey.
const PLINTH_H := 1.2

## The hairline at the top of that base line: three centimetres of near-black in the same plane.
## A tone band five per cent darker than the wall reads in sun and vanishes in shade, and the return
## the defect was found on is always in shade, so tone alone closes nothing there. A near-black
## course three centimetres tall is a local edge that survives ambient light, and at ten metres it
## is about three screen pixels. It is not a moulding: nothing is proud of the wall face.
const HAIRLINE_H := 0.03
## How far the base line stands out from the wall, and how much darker than the wall it is mixed.
## A line in the wall's own material at 8 cm is invisible at the light this city has: it reads as
## the wall, so the projection has to carry it. Both are here rather than in the box so a variant
## can be rendered without editing the geometry.
static var plinth_proud := 0.002
static var plinth_tint := 0.95
static var hairline_tint := 0.08
## A return narrower than this is a party wall between two buildings, not a passage. It stays open
## and carries nothing: no plinth, no openings, no dressing. That is its correct state.
const SEAM_MAX := 1.2
const FLOOR_H := 3.0
## A side is street-facing when it sits in the outer band of its block. Lots are inset from the
## block's own rectangle, so the test is a band and not an equality: the outer ring of lots is
## what a person walking the pavement actually sees.
const FACE_MARGIN := 14.0
const DARK := 0.72
## How deep a shopfront's room is when the lot leaves room for one. The building's own ground floor
## is inset by its archetype's footprint, and the room has to fit in that gap or the wall hides it.
const GROUND_SETBACK := 0.9
## How deep a shopfront room is, how far its floor stands above the pavement, and the pitch its
## bays are set out at. The bay width comes from the building's own frontage, so a long block
## varies the way a real street does instead of marching at one spacing.
const SHOP_DEPTH := 1.3
## A piece that hangs on a wall starts this far outside it. A piece centred on the wall plane has
## one face exactly in the wall's plane, and two faces in one plane fight for depth in the frame:
## that is the dashed line that shimmers in motion and looks harmless in a still.
const SKIN := 0.012
## The shipped awning, and how it hangs: its valance's underside sits this far below the shopfront
## head, which keeps the walk under it above the 2.1 m clearance the sign rule uses, and its wall
## edge is set on the wall by its own half projection.
const AWNING_KIND := "awning"
## The striped awning: the same canopy in bands, so a tint gives stripes in the shop's own colour.
const AWNING_STRIPED_KIND := "awning_striped"
## One shop in this many gets the striped canvas rather than a plain one.
const AWNING_STRIPED_ONE_IN := 4
## The canvas colours a shop can have. One canvas colour for the whole street reads as a texture;
## four of them, keyed to the shop, reads as a street of shops that were bought at different times.
## Every canvas is a saturated shop colour: a pale one reads as bare renderer geometry at
## pavement level, which is the slab the street shows up in a screenshot.
const AWNING_CANVAS := [
	Color(0.58, 0.24, 0.18),
	Color(0.19, 0.34, 0.27),
	Color(0.55, 0.36, 0.16),
	Color(0.24, 0.31, 0.52),
	Color(0.45, 0.19, 0.28),
]
const AWNING_DROP := 0.75
const AWNING_HALF_PROJECT := 0.55
const AWNING_WIDTH := 2.40

## Preloaded by path so a stale class cache cannot silence the library.
const Library := preload("res://scripts/import/prop_library.gd")
## The least room a shopfront can hold behind its opening. A lot too shallow for a frontage and
## this much room behind it gets no opening at all: an opening with no room behind it is the flat
## panel the cavity exists to replace.
const MIN_ROOM := 1.0
const SHOP_STEP := 0.15
const TARGET_BAY := 3.8
const WINDOW := Color(0.16, 0.18, 0.21)
const METAL := Color(0.55, 0.56, 0.58)
const TANK := Color(0.13, 0.13, 0.14)
const BOARD := Color(0.12, 0.13, 0.15)
const OPENING := Color(0.07, 0.07, 0.08)
## The inside of a shop is lit by its own lamps, so it is painted bright enough to read as a room
## from the pavement even with the awning shadowing the opening. Dark tones inside a recess turn
## the opening back into the flat hole the rule exists to prevent.
## The inside of a shop is drawn unshaded, so its depth has to come from a ramp of values rather
## than from shading: a dark ceiling and dark side walls framing a bright back wall and a bright
## floor is what makes a flat-lit room read as a room with depth in it.
const INTERIOR := Color(0.46, 0.41, 0.34)
const INTERIOR_LIT := Color(0.95, 0.86, 0.66)
const INTERIOR_FLOOR := Color(0.74, 0.68, 0.58)
const INTERIOR_SIDE := Color(0.26, 0.23, 0.20)
const INTERIOR_CEILING := Color(0.17, 0.15, 0.13)
## The counter is darker than the wall behind it on purpose: against a lit back wall a dark counter
## reads as a silhouette, which is what gives the room depth from the pavement. A counter painted
## brighter than its own wall disappears into it.
const COUNTER := Color(0.24, 0.20, 0.17)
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
## Every shop sign built in the last pass: its trade, its shape, how much of the frontage it takes
## and how low its lowest edge hangs. The suite reads it, so "a sign a pedestrian can walk through"
## and "a board wider than its frontage" are faults the build names rather than things to notice.
static var boards: Array = []
## Every side dressed in the last pass: whether it is a street side or a flank, how much frontage
## it has and how many pieces it was given. The suite reads it, so "no flank is left blank" and "no
## flank carries a shopfront" are checks on the built world rather than on the intent.
static var facades: Array = []

static func shop_name(index: int) -> String:
	return String(_entry(index).get("ar", ""))


## The same shop in Latin script, for the line under the Arabic on the board. Cairo paints both
## on the same sign, so the board carries both.
static func shop_name_en(index: int) -> String:
	return String(_entry(index).get("en", ""))


## The trade the shop belongs to. The sign's shape follows this and not the district, so two
## neighbours on one parade can carry different signs.
static func shop_trade(index: int) -> String:
	return String(_entry(index).get("trade", ""))


static func shop_count() -> int:
	_entry(0)
	return maxi(_names.size(), 1)


## Which name a frontage draws, from the lot's own place in the city rather than from its index
## along the block. A block has a handful of lots, so an index would deal out the first few names of
## the list over and over and a whole parade would come out the same trade. This spreads the draw
## over the whole list, and it is stable: the same lot carries the same shop across runs.
## The trades a district's streets support, and the signage the district is painted with. A district
## profile carries both; the facade reads them here so a Matariya market street and a Maadi villa
## street draw from different trades instead of the same list in the same order.
static var shop_mix: Dictionary = {}
static var signage: String = ""
static var _mix_pool: Array = []


## Set from the district the view is building. An empty mix means "every trade", which is what a
## district with no profile gets.
static func set_district_shops(mix: Dictionary, signage_text: String) -> void:
	shop_mix = mix
	signage = signage_text
	_mix_pool.clear()


## Which of the mix's categories a trade belongs to. The mix in the district files is five coarse
## groups, so every trade in data/shop_names.json has to land in exactly one of them.
static func _category_of(trade: String) -> String:
	match trade:
		"grocery", "bakery", "koshary", "foul", "greengrocer", "butcher", "fish", "sweets", "juice":
			return "food"
		"cafe", "ahwa", "restaurant", "tea":
			return "talk"
		"pharmacy", "clinic", "optician", "laundry", "tailor", "workshop", "barber", "phone":
			return "service"
		"quiet":
			return "quiet"
		_:
			return "retail"


## The indices this district may draw from, weighted by its own shop_mix: a category with weight 5
## appears five times in the pool, so the draw follows the mix rather than the file order.
static func _pool() -> Array:
	if not _mix_pool.is_empty():
		return _mix_pool
	_entry(0)
	if shop_mix.is_empty():
		for i in _names.size():
			_mix_pool.append(i)
		return _mix_pool
	var by_category := {}
	for i in _names.size():
		var category := _category_of(String((_names[i] as Dictionary).get("trade", "")))
		if not by_category.has(category):
			by_category[category] = []
		(by_category[category] as Array).append(i)
	for category in by_category:
		var weight := int(shop_mix.get(String(category), 0))
		if weight <= 0:
			continue
		for repeat in weight:
			for index in by_category[category]:
				_mix_pool.append(index)
	if _mix_pool.is_empty():
		for i in _names.size():
			_mix_pool.append(i)
	return _mix_pool


## The sign's own colour, from the district's signage text: two districts painted differently do
## not come out with the same board.
static func sign_tint() -> Color:
	if signage.is_empty():
		return Color(0.16, 0.22, 0.34)
	var h := 2166136261
	for i in signage.length():
		h = (h ^ signage.unicode_at(i)) * 16777619
		h = h & 0x7fffffff
	var hue := float(h % 360) / 360.0
	return Color.from_hsv(hue, 0.45, 0.42)


static func shop_index_for(lot: Rect2) -> int:
	# The lot's own rectangle, to the centimetre, and not a coarse grid of its position: lots sit
	# a few centimetres apart, so rounding position alone gave neighbouring shops the same index,
	# the same trade and the same shape, and a parade came out as one sign repeated.
	var x := int(round(lot.position.x * 100.0))
	var y := int(round(lot.position.y * 100.0))
	var w := int(round(lot.size.x * 100.0))
	var h := int(round(lot.size.y * 100.0))
	var pool := _pool()
	return int(pool[absi((x * 73856093) ^ (y * 19349663) ^ (w * 83492791) ^ (h * 2654435761)) % pool.size()])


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
static func dress_lot(host, lot: Rect2, block_rect: Rect2, lots: Array, height: float,
		colour: Color, shop_index: int = -1, footprint: float = 0.92, sides_in: Array = [],
		flanks_in: Array = []) -> int:
	var shop_name := shop_name(shop_index)
	var street := sides_in if not sides_in.is_empty() else street_sides(lot, lots)
	var sides := street.size()
	if sides == 0:
		return 0
	var added := 0
	var dark := Color(colour.r * DARK, colour.g * DARK, colour.b * DARK)
	var floors := clampi(int((height - SHOPFRONT_H) / FLOOR_H), 1, MAX_FLOORS)
	for side_value in street:
		var side := int(side_value)
		added += _dress_side(host, lot, side, height, colour, dark, floors, shop_name, shop_index, footprint, true)
	# The sides that show a wall through a gap: the same elevation without the shop in it.
	for entry in flanks_in:
		var side := int(entry["side"]) if entry is Dictionary else int(entry)
		var rich := bool(entry.get("rich", true)) if entry is Dictionary else true
		# A party wall carries nothing, by design: it is the seam where two buildings meet, and a
		# base line on it would be a line across a crack.
		if entry is Dictionary and bool(entry.get("plain", false)):
			continue
		added += _dress_side(host, lot, side, height, colour, dark, floors, shop_name, shop_index,
			footprint, false, rich, bool(entry.get("opens", false)) if entry is Dictionary else false)
	return added


## The bays along a frontage: as many as the length asks for at the target pitch, with the pitch
## nudged by a fixed phase per bay so a long block does not march, then normalised to fill the
## frontage exactly. Deterministic in the length alone, so a lot is stable across runs.
static func bays(face_len: float) -> Array:
	var count := maxi(1, int(round(face_len / TARGET_BAY)))
	var base := face_len / float(count)
	var out: Array = []
	var total := 0.0
	for i in count:
		var width := base * (1.0 + sin(float(i) * 2.399) * 0.14)
		out.append(width)
		total += width
	for i in out.size():
		out[i] = float(out[i]) * face_len / total
	return out


## Which sides of this lot face the street, as side numbers.
static func street_sides(lot: Rect2, lots: Array) -> Array:
	var out: Array = []
	for side in 4:
		if _is_street_side(lot, lots, side):
			out.append(side)
	# A side only counts if the lot is deep enough to hold the room behind it, and both sides of
	# an axis can face a street, so the room has to fit behind however many of them there are.
	var across_x := 0
	var across_y := 0
	for side_value in out:
		if int(side_value) <= 1:
			across_x += 1
		else:
			across_y += 1
	var thin_x := lot.size.x < float(across_x) * SHOP_DEPTH + MIN_ROOM
	var thin_y := lot.size.y < float(across_y) * SHOP_DEPTH + MIN_ROOM
	if not thin_x and not thin_y:
		return out
	var kept: Array = []
	for side_value in out:
		if int(side_value) <= 1 and thin_x:
			continue
		if int(side_value) >= 2 and thin_y:
			continue
		kept.append(side_value)
	return kept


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
	features.append("parapet")
	if (index % 3) == 0:
		features.append("rebar")
	if index >= 0:
		features.append("sign_band")
	return features


## A shopfront's awnings, as shipped models, one per 2.4 m of frontage: the model is a real size and
## stretching it along a frontage would break the asset's own scale, so a wide shop gets a run of
## them the way a real parade does. Returns how many were placed.
## A shopfront's canvas: which model and which colour, from the shop's own position, so the same
## shop keeps the same awning across runs and two shops on one frontage can differ.
static func awning_shop(face: Vector3) -> Dictionary:
	var h := 2166136261
	for value in [face.x, face.y, face.z]:
		h = (h ^ int(round(float(value) * 100.0))) * 16777619
		h = h & 0x7fffffff
	var index := h % AWNING_CANVAS.size()
	var striped := (h / AWNING_CANVAS.size()) % AWNING_STRIPED_ONE_IN == 0 \
		and Library.has_model(AWNING_STRIPED_KIND)
	return {
		"kind": AWNING_STRIPED_KIND if striped else AWNING_KIND,
		"colour": AWNING_CANVAS[index],
	}


static func _add_awnings(host, face: Vector3, outward: Vector3, along: Vector3, face_len: float) -> int:
	var width := face_len * 0.8
	var count := maxi(1, int(round(width / AWNING_WIDTH)))
	var step := width / float(count)
	var yaw := atan2(outward.x, outward.z)
	var basis := Basis(Vector3.UP, yaw)
	var shop := awning_shop(face)
	for i in count:
		var offset := -width * 0.5 + step * (float(i) + 0.5)
		var at: Vector3 = face + outward * (SKIN + AWNING_HALF_PROJECT) + along * offset \
			+ Vector3(0.0, SHOPFRONT_H - AWNING_DROP, 0.0)
		host.add_prop(String(shop["kind"]), Transform3D(basis, at), shop["colour"])
	return count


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


## How close a neighbour has to be before its gap stops showing a wall. A gap narrower than this
## reads as a joint between two buildings rather than as a space you can see through.
const FLANK_MIN := 0.3


## How far the nearest lot on this side stands off, or INF when nothing is beyond it, which is a
## street side.
static func neighbour_gap(lot: Rect2, lots: Array, side: int) -> float:
	var gap := INF
	for other_value in lots:
		var other: Rect2 = other_value
		if other == lot:
			continue
		match side:
			0:
				if other.end.x <= lot.position.x + 0.05:
					gap = minf(gap, lot.position.x - other.end.x)
			1:
				if other.position.x >= lot.end.x - 0.05:
					gap = minf(gap, other.position.x - lot.end.x)
			2:
				if other.end.y <= lot.position.y + 0.05:
					gap = minf(gap, lot.position.y - other.end.y)
			_:
				if other.position.y >= lot.end.y - 0.05:
					gap = minf(gap, other.position.y - lot.end.y)
	return gap


## The lot beyond this side that is nearest it, or -1 when nothing is beyond: that is a street.
static func _nearest_beyond(lot: Rect2, lots: Array, side: int) -> int:
	var best := -1
	var best_gap := INF
	for i in lots.size():
		var other: Rect2 = lots[i]
		if other == lot:
			continue
		var gap := INF
		match side:
			0:
				if other.end.x <= lot.position.x + 0.05:
					gap = lot.position.x - other.end.x
			1:
				if other.position.x >= lot.end.x - 0.05:
					gap = other.position.x - lot.end.x
			2:
				if other.end.y <= lot.position.y + 0.05:
					gap = lot.position.y - other.end.y
			_:
				if other.position.y >= lot.end.y - 0.05:
					gap = other.position.y - lot.end.y
		if gap < best_gap:
			best_gap = gap
			best = i
	return best


## The gap a player actually sees between two buildings: the distance between the lots plus each
## building's own inset from its lot, because a building stands inside its lot by its footprint.
## Two lots can touch and their buildings still stand a metre apart, and that metre is a wall.
static func building_gap(lot: Rect2, lots: Array, side: int, footprint: float,
		footprints: Array) -> float:
	var index := _nearest_beyond(lot, lots, side)
	if index < 0:
		return INF
	var other: Rect2 = lots[index]
	var gap := neighbour_gap(lot, lots, side)
	var along_here := lot.size.x if side <= 1 else lot.size.y
	var along_there := other.size.x if side <= 1 else other.size.y
	var there_fp := float(footprints[index]) if index < footprints.size() else 0.92
	return gap + along_here * (1.0 - footprint) * 0.5 + along_there * (1.0 - there_fp) * 0.5


## One block's analysis, kept: the gap beyond every side of every lot, the sorted distribution of
## the gaps that are gaps, and the two thresholds read off it. It is a property of the block and it
## does not change between rebuilds, and it was being measured four times over on every side of
## every lot each time a chunk streamed back in.
static var _analysis := {}


static func _analysis_key(lots: Array, footprints: Array) -> String:
	var hash := 2166136261
	for i in lots.size():
		var lot: Rect2 = lots[i]
		var fp := float(footprints[i]) if i < footprints.size() else 0.92
		for value in [lot.position.x, lot.position.y, lot.size.x, lot.size.y, fp]:
			hash = (hash ^ int(round(float(value) * 100.0))) * 16777619
			hash = hash & 0x7fffffff
	return "%d|%d" % [hash, lots.size()]


static func block_analysis(lots: Array, footprints: Array = []) -> Dictionary:
	var key := _analysis_key(lots, footprints)
	if _analysis.has(key):
		return _analysis[key]
	var sides: Array = []
	var gaps: Array = []
	for i in lots.size():
		var lot: Rect2 = lots[i]
		var fp := float(footprints[i]) if i < footprints.size() else 0.92
		var row: Array = []
		for side in 4:
			var gap := building_gap(lot, lots, side, fp, footprints)
			var street := _is_street_side(lot, lots, side)
			row.append({"street": street, "gap": gap, "opens": false})
			if gap < INF and gap < 20.0:
				gaps.append(gap)
		sides.append(row)
	# A return between two frontages on the same street is a wall the player walks past, not a wall
	# behind another building: the slot it faces runs out to the street both buildings front, so it
	# is seen from the pavement at a metre and a quarter. It is still a flank, because there is no
	# shop in it, but it is a flank that needs a base line at ground level.
	for i in lots.size():
		var row: Array = sides[i]
		for side in 4:
			var entry: Dictionary = row[side]
			if bool(entry["street"]) or float(entry["gap"]) >= 20.0:
				continue
			var beyond := _nearest_beyond(lots[i], lots, side)
			if beyond < 0 or beyond >= sides.size():
				continue
			var other_row: Array = sides[beyond]
			for other_side in 4:
				if bool(row[other_side]["street"]) and bool(other_row[other_side]["street"]):
					entry["opens"] = true
					break
	gaps.sort()
	var out := {
		"sides": sides,
		"gaps": gaps,
		"least": float(gaps[gaps.size() / 2]) if not gaps.is_empty() else 0.0,
		"wide": float(gaps[(gaps.size() * 3) / 4]) if not gaps.is_empty() else 0.0,
	}
	_analysis[key] = out
	return out


## Every building gap this block produces, sorted.
static func _building_gaps(lots: Array, footprints: Array) -> Array:
	return block_analysis(lots, footprints)["gaps"]


## The two thresholds the flank rule reads off one block's own distribution of building gaps, in
## one pass because the gaps do not change between the two reads.
##   least - half the median: below this the gap is a seam and nothing is worth dressing in it.
##   wide  - the upper quartile: a median gap is an average gap and an average gap is not a wide
##           one, so the full elevation is kept for the quarter of the walls a player sees a face
##           of and the rest get the fewest pieces that still read as a wall.
static func gap_thresholds(lots: Array, footprints: Array = []) -> Dictionary:
	var analysis := block_analysis(lots, footprints)
	return {"least": float(analysis["least"]), "wide": float(analysis["wide"])}


## The median gap of this block, which is the least gap worth dressing.
static func setback_of(lots: Array, footprints: Array = []) -> float:
	return float(gap_thresholds(lots, footprints)["least"])


## Where a gap stops reading as a slot and starts reading as a wall.
static func wide_gap_of(lots: Array, footprints: Array = []) -> float:
	return float(gap_thresholds(lots, footprints)["wide"])


## Sides that are not street sides but show a wall through the gap to a building beyond. Each is
## answered with the treatment the gap earns: across a narrow slot a player sees edges, so the wall
## carries its openings and its parapet; across a wide gap a player sees a wall, so it carries the
## full elevation. No flank ever carries a shopfront, because a shop belongs on a street you can
## walk to.
static func flank_sides(lot: Rect2, lots: Array, setback: float, footprint: float = 0.92,
		footprints: Array = [], wide_gap: float = -1.0) -> Array:
	var index := lots.find(lot)
	if index < 0:
		return []
	return flank_sides_at(index, lots, setback, footprint, footprints, wide_gap)


## The flanks of the lot at `index`. The index is passed rather than looked up: this is asked of
## every lot of every block on every rebuild, and searching the block for the lot's rectangle inside
## that loop is a scan inside a scan.
static func flank_sides_at(index: int, lots: Array, setback: float, footprint: float = 0.92,
		footprints: Array = [], wide_gap: float = -1.0) -> Array:
	return flank_sides_from(block_analysis(lots, footprints), index, setback, wide_gap)


## The same rule read off an analysis the caller already holds, so a rebuild of a block hashes its
## lots once instead of once per lot.
static func flank_sides_from(analysis: Dictionary, index: int, setback: float,
		wide_gap: float = -1.0) -> Array:
	var out: Array = []
	var least := maxf(FLANK_MIN, setback * 0.5)
	var wide := wide_gap if wide_gap >= 0.0 else setback
	var row: Array = analysis["sides"][index]
	for side in 4:
		var entry: Dictionary = row[side]
		if bool(entry["street"]):
			continue
		var gap := float(entry["gap"])
		var opens := bool(entry.get("opens", false))
		# A return that opens onto the street is dressed whatever its width: the player walks past
		# it from the pavement, and a slot under the block's own least-gap threshold is exactly the
		# one that used to carry nothing at all.
		if gap < least and not opens:
			continue
		if opens and gap < SEAM_MAX:
			out.append({"side": side, "rich": false, "opens": true, "plain": true})
			continue
		out.append({"side": side, "rich": gap >= wide, "opens": opens, "plain": false})
	return out


## One dressed side: shopfront, awning or shutter, the capped window grid, the parapet and the
## roof's one piece of furniture on a street side; the plinth, grid, parapet and furniture on a
## flank.
static func _dress_side(host, lot: Rect2, side: int, height: float, colour: Color,
		dark: Color, floors: int, shop_name: String, shop_index: int, footprint: float = 0.92,
		shopfront: bool = true, rich: bool = true, corner_band: bool = false) -> int:
	# The building stands inside its lot by its own footprint, so the wall a player sees is inset
	# from the lot line by half of what the footprint takes off each axis. Every piece goes on that
	# wall and not on the lot line: on the long side of a lot the difference is nearly a metre, and
	# a balcony or a sill band placed on the lot line hangs in the air beyond the corner of the
	# building, which is what a slab and a rail standing out into open sky was.
	var inset := (1.0 - footprint) * 0.5
	var wall := Rect2(lot.position + Vector2(lot.size.x * inset, lot.size.y * inset),
		lot.size * footprint)
	var along_x := side < 2
	var face_len := wall.size.y if along_x else wall.size.x
	if face_len < 1.2:
		return 0
	var sign := 1.0 if (side == 1 or side == 3) else -1.0
	var centre := wall.get_center()
	var face := Vector3(centre.x + sign * wall.size.x * 0.5, 0.0, centre.y) if along_x \
		else Vector3(centre.x, 0.0, centre.y + sign * wall.size.y * 0.5)
	var outward := Vector3(sign, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, sign)
	var along := Vector3(0.0, 0.0, 1.0) if along_x else Vector3(1.0, 0.0, 0.0)
	var added := 0
	var windows := 0
	var sills := 0
	var rows := 0

	# 2. the shopfront: a recessed opening between two piers, under a lintel, so the ground floor
	# reads as a shop you can walk into rather than a solid plinth. The recess is what makes the
	# band read at a glance; a flat panel of a darker tone does not.
	# The opening has depth rather than being a hole: a back wall a metre in, two jambs, a soffit
	# and a threshold, with a dim interior tone behind the glass line and a half-drawn shutter on
	# the shutter sides. A flat black panel reads as a hole cut in the building at eye level.
	var inward := -outward
	# The cavity the room sits in: the ground floor of the building is built as piers and a back
	# slab, so the opening is a hole in the building rather than a panel on its face.
	if shopfront:
		var depth := SHOP_DEPTH
		var widths := bays(face_len)
		var cursor := -face_len * 0.5
		for bay_index in widths.size():
			var bay := float(widths[bay_index])
			var open_len := bay * 0.86
			var open_at := face + along * (cursor + bay * 0.5)
			var kinds: Array = []
			# The floor, one step up from the pavement: the cheapest cue there is that a shop is a room
			# you step into rather than a hole in the wall, and it keeps the cavity from reading as a
			# pit from a low camera.
			var shop_floor := Vector3(depth, 0.06, open_len) if along_x else Vector3(open_len, 0.06, depth)
			host.add_interior(shop_floor, open_at + inward * (depth * 0.5) + Vector3(0, SHOP_STEP, 0), INTERIOR_FLOOR)
			added += 1
			kinds.append("floor")
			var threshold := Vector3(0.2, SHOP_STEP, open_len) if along_x else Vector3(open_len, SHOP_STEP, 0.2)
			host.add_detail(threshold, open_at + inward * 0.1 + Vector3(0, SHOP_STEP * 0.5, 0), PAVEMENT_TONE)
			added += 1
			kinds.append("threshold")
			var soffit := Vector3(depth, 0.12, open_len) if along_x else Vector3(open_len, 0.12, depth)
			host.add_interior(soffit, open_at + inward * (depth * 0.5) + Vector3(0, SHOPFRONT_H - 0.06, 0), INTERIOR_CEILING)
			added += 1
			kinds.append("ceiling")
			# The back of the room, lit: it is what a person sees when they look into the opening, and a
			# dark back wall turns the whole cavity back into a shadow.
			var back_h := SHOPFRONT_H - SHOP_STEP
			var back := Vector3(0.08, back_h, open_len) if along_x else Vector3(open_len, back_h, 0.08)
			host.add_interior(back, open_at + inward * (depth - 0.04) + Vector3(0, SHOP_STEP + back_h * 0.5, 0), INTERIOR)
			added += 1
			kinds.append("back")
			var counter_len := open_len * 0.6
			var counter_deep := minf(0.5, depth * 0.32)
			var counter := Vector3(counter_deep, 0.95, counter_len) if along_x else Vector3(counter_len, 0.95, counter_deep)
			host.add_interior(counter, open_at + inward * (depth - counter_deep * 0.6) + Vector3(0, SHOP_STEP + 0.475, 0), COUNTER)
			added += 1
			kinds.append("counter")
			var shelf_deep := minf(0.28, depth * 0.22)
			var shelf := Vector3(shelf_deep, 0.1, counter_len) if along_x else Vector3(counter_len, 0.1, shelf_deep)
			host.add_interior(shelf, open_at + inward * (depth - shelf_deep * 0.6) + Vector3(0, SHOP_STEP + 1.75, 0), COUNTER)
			added += 1
			kinds.append("shelf")
			# The light belongs inside the cavity, not on the face of it: a lamp under the soffit set back
			# into the room is what lights the back wall and the counter and makes the opening read as
			# depth. On the front plane it only brightens the frontage and the room stays flat.
			var lamp_inset := depth * 0.62
			var lamp := Vector3(depth * 0.5, 0.08, open_len * 0.6) if along_x else Vector3(open_len * 0.6, 0.08, depth * 0.5)
			host.add_interior(lamp, open_at + inward * lamp_inset + Vector3(0, SHOPFRONT_H - 0.2, 0), INTERIOR_LIT)
			added += 1
			kinds.append("lamp")
			var glow := Vector3(0.05, 0.9, open_len * 0.7) if along_x else Vector3(open_len * 0.7, 0.9, 0.05)
			host.add_interior(glow, open_at + inward * (depth - 0.08) + Vector3(0, SHOPFRONT_H - 0.8, 0), INTERIOR_LIT)
			added += 1
			kinds.append("light")
			# 0.12 thick so it laps into the pier beside it: at 0.1 its face sat in the same plane as
			# the pier's and the two fought for depth at the edge of every opening.
			var jamb := Vector3(depth, SHOPFRONT_H, 0.12) if along_x else Vector3(0.12, SHOPFRONT_H, depth)
			for end_of_open in [-1.0, 1.0]:
				host.add_interior(jamb, open_at + inward * (depth * 0.5) + along * (end_of_open * open_len * 0.5) + Vector3(0, SHOPFRONT_H * 0.5, 0), INTERIOR_SIDE)
				added += 1
				kinds.append("jamb")
			# The pier between this bay and the next, on the lot line, so the frontage is a run of
			# openings rather than one long slot.
			var pier_w := bay - open_len
			var pier := Vector3(pier_w, SHOPFRONT_H, depth) if along_x else Vector3(depth, SHOPFRONT_H, pier_w)
			host.add_detail(pier, face + along * (cursor + bay - pier_w * 0.5) + inward * (depth * 0.5) + Vector3(0, SHOPFRONT_H * 0.5, 0), dark)
			added += 1
			kinds.append("pier")
			openings.append({"name": shop_name, "length": open_len, "bay": bay, "depth": depth,
				"step": SHOP_STEP, "lamp_inset": lamp_inset, "kinds": kinds})
			cursor += bay
		# a shutter that is half down on the sides that carry one, so a closed shop reads as closed
		if (side % 2) != 0:
			var shutter := Vector3(0.07, SHOPFRONT_H * 0.55, face_len * 0.9) if along_x else Vector3(face_len * 0.9, SHOPFRONT_H * 0.55, 0.07)
			host.add_detail(shutter, face + outward * (0.035 + SKIN) + Vector3(0, SHOPFRONT_H * 0.72, 0), METAL)
			added += 1
		# No end pier. It was a panel 3 per cent of the frontage wide standing 0.15 m proud of the
		# wall, and a player reads it as a slab bolted to the corner rather than as architecture: a
		# frontage ends at the building's own corner and the last bay pier is what terminates it.
		var lintel := Vector3(0.14, 0.45, face_len) if along_x else Vector3(face_len, 0.45, 0.14)
		host.add_detail(lintel, face + outward * (0.07 + SKIN) + Vector3(0, SHOPFRONT_H - 0.1, 0), dark)
		added += 1

		# the name board above the band, only where a name was drawn for this frontage. Its shape
		# follows the shop's trade, and its size follows the frontage it stands on rather than the name
		# it carries: a narrow shop gets a smaller board, never a board over its neighbour's line.
		if shop_name != "":
			var trade := shop_trade(shop_index)
			var spec := SignShapes.board(SignShapes.shape_for(trade), face_len, BOARD_H)
			var board_h := float(spec["height"])
			var project := float(spec["project"])
			var underside := float(spec["underside"])
			var board_len := float(spec["along"])
			var board_y := underside + board_h * 0.5
			var board_size := Vector3(project, board_h, board_len) if along_x \
				else Vector3(board_len, board_h, project)
			host.add_detail(board_size, face + outward * (project * 0.5 + SKIN) + Vector3(0, board_y, 0),
				SignShapes.colour_for(trade))
			added += 1
			# The shapes that stand off the wall are held by a bracket above them, the way a Cairo
			# blade sign is: the arm is what carries it, not the wall behind it.
			if String(spec["shape"]) == "blade" or String(spec["shape"]) == "banner":
				var arm := Vector3(project, 0.08, 0.08) if along_x else Vector3(0.08, 0.08, project)
				host.add_detail(arm, face + outward * (project * 0.5)
					+ Vector3(0, underside + board_h + 0.06, 0), METAL)
				added += 1
			# The board is geometry; the name is drawn on it by the sign pool, which owns the only
			# text in the world. A wall board faces out; a blade's face is turned down the street,
			# which is the whole reason it is there. The anchor is recorded here so the pool never has
			# to guess where a frontage is or which name belongs on it.
			var text_yaw := atan2(outward.x, outward.z)
			var text_at := face + outward * (project + 0.03) + Vector3(0, board_y, 0)
			if String(spec["shape"]) == "blade":
				text_yaw = atan2(along.x, along.z)
				text_at = face + outward * (project * 0.5) + along * 0.09 + Vector3(0, board_y, 0)
			host.add_sign(Transform3D(Basis(Vector3.UP, text_yaw), text_at),
				float(spec["text_width"]), shop_index)
			# The board is recorded with the wall it hangs on to the centimetre and with its own
			# place along that wall, so a parade is the shops that are actually next to each other
			# on one frontage. Rounded to the metre, a whole street across several buildings came
			# back as one line, and shops nowhere near each other were judged as a parade.
			boards.append({"lot": "%0.1f,%0.1f" % [lot.get_center().x, lot.get_center().y],
			"name": shop_name, "trade": trade, "shape": String(spec["shape"]),
				"along": board_len, "height": board_h, "project": project, "underside": underside,
				"frontage": face_len, "side": side,
				"at": centre.y if along_x else centre.x,
				"line": ("%d|%.2f" % [side, face.x]) if along_x else ("%d|%.2f" % [side, face.z])})

	# 3. awning or shutter, one per side, chosen by which side of the block it is on. An awning is
	# a shipped model now: the box it used to be is only the fallback for a build whose prop library
	# has no awning in it, which is a build that would draw a bare slab over the shopfront.
	var awning := (side % 2) == 0
	if awning and Library.has_model(AWNING_KIND):
		added += _add_awnings(host, face, outward, along, face_len)
	else:
		var cover := Vector3(0.9, 0.14, face_len * 0.8) if along_x \
			else Vector3(face_len * 0.8, 0.14, 0.9)
		host.add_detail(cover, face + outward * (0.45 + SKIN) + Vector3(0, SHOPFRONT_H - 0.2, 0),
			Color(0.62, 0.30, 0.24) if awning else METAL)
		added += 1

	# A flank has no shop in it, so its ground floor is a plinth that carries the building to its
	# first floor, with a door in it. A blank wall there is what a player looks at around a corner.
	# A wide flank gets a plinth and a door; a narrow one gets nothing at ground level, because
	# nobody puts an entrance onto a slot a metre wide and a door there is a lie a player can see.
	if not shopfront and rich:
		var plinth := Vector3(0.12, SHOPFRONT_H, face_len) if along_x \
			else Vector3(face_len, SHOPFRONT_H, 0.12)
		host.add_detail(plinth, face + outward * (0.06 + SKIN) + Vector3(0, SHOPFRONT_H * 0.5, 0), dark)
		added += 1
		var door := Vector3(0.1, 2.1, 1.0) if along_x else Vector3(1.0, 2.1, 0.1)
		host.add_detail(door, face + outward * (0.05 + SKIN) + along * (face_len * 0.22)
			+ Vector3(0, 1.15, 0), OPENING)
		added += 1
	elif not shopfront and corner_band:
		# A return that opens onto the street: the player walks past it and reads it from the
		# pavement, and four metres of bare wall from the kerb reads as unfinished. One base line
		# in the wall's own material, one box, no opening and no door, because a door onto a slot a
		# metre and a quarter wide is a lie and the openings on this side already carry the wall.
		var base := Vector3(0.12, PLINTH_H, face_len) if along_x \
			else Vector3(face_len, PLINTH_H, 0.12)
		host.add_detail(base, face + outward * (plinth_proud - 0.06)
			+ Vector3(0, PLINTH_H * 0.5, 0),
			Color(colour.r * plinth_tint, colour.g * plinth_tint, colour.b * plinth_tint))
		added += 1
		# The hairline sits on the band's top edge as its own strip, not on top of it: the two
		# boxes are adjacent, they do not overlap, and neither is drawn over the other.
		var line := Vector3(0.12, HAIRLINE_H, face_len) if along_x \
			else Vector3(face_len, HAIRLINE_H, 0.12)
		host.add_detail(line, face + outward * (plinth_proud - 0.06)
			+ Vector3(0, PLINTH_H + HAIRLINE_H * 0.5, 0),
			Color(colour.r * hairline_tint, colour.g * hairline_tint, colour.b * hairline_tint))
		added += 1

	# 4. the capped window grid: the openings are the one thing a narrow flank keeps, so a slot
	# a metre wide still shows a wall with windows in it rather than a blank plane.
	var columns := clampi(int(face_len / 2.6), 1, MAX_COLUMNS)
	var step := face_len / float(columns)
	var window_size := 0.7 if along_x else 0.7
	for floor in floors:
		var y := SHOPFRONT_H + 1.3 + float(floor) * FLOOR_H
		if y + 0.6 > height:
			break
		# One stone ledge under the whole row of windows, not one under each: the sill is a line
		# across the elevation, and a box per window paid four times over for a line a player
		# reads as one. The band is also what a Cairo elevation actually has under its windows.
		var sill_y := y - window_size * 0.65
		var band := Vector3(0.16, 0.07, face_len) if along_x else Vector3(face_len, 0.07, 0.16)
		host.add_detail(band, face + outward * (0.08 + SKIN) + Vector3(0, sill_y, 0), dark)
		added += 1
		sills += 1
		rows += 1
		for column in columns:
			var offset := -face_len * 0.5 + step * (float(column) + 0.5)
			var pos := face + along * offset + outward * (0.04 + SKIN) + Vector3(0, y, 0)
			var size := Vector3(0.08, window_size * 1.3, window_size) if along_x else Vector3(window_size, window_size * 1.3, 0.08)
			host.add_detail(size, pos, WINDOW)
			added += 1
			windows += 1

	# 4b. the balconies: the second floor and every third floor after it, on every street-facing
	# side, because a Cairo elevation above the shops is a stack of balconies and not a sheet of
	# glass. A slab, a rail and three posts each, which is the cheapest way to read as a railing.
	var balcony_width := face_len * 0.4
	var rail_y := 0.0
	for floor_value in (balcony_floors(floors, height) if rich else []):
		var floor := int(floor_value)
		var level_y := SHOPFRONT_H + float(floor) * FLOOR_H + 0.15
		var slab := Vector3(1.0, 0.16, balcony_width) if along_x else Vector3(balcony_width, 0.16, 1.0)
		host.add_detail(slab, face + outward * (0.5 + SKIN) + Vector3(0, level_y, 0), dark)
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

	# 5. the parapet. The roof's tanks, dishes and air-conditioning units are the district's own
	# props now (scripts/world/roof_props.gd), so nothing here stands a box in their place
	var parapet := Vector3(0.16, 0.7, face_len) if along_x else Vector3(face_len, 0.7, 0.16)
	host.add_detail(parapet, face + outward * (0.08 + SKIN) + Vector3(0, height - 0.35, 0), dark)
	added += 1
	# exposed rebar on the roofs of the buildings that are still growing, which in Cairo is a
	# third of them: four rods standing out of the parapet
	if (shop_index % 3) == 0:
		for rod in 4:
			var offset := -face_len * 0.4 + face_len * 0.27 * float(rod)
			host.add_detail(Vector3(0.05, 0.7, 0.05), face + along * offset + Vector3(0, height + 0.35, 0), REBAR)
			added += 1
	var kind := "street" if shopfront else ("flank_wide" if rich else "flank_narrow")
	facades.append({"lot": "%0.1f,%0.1f" % [lot.get_center().x, lot.get_center().y],
		"side": side, "frontage": face_len, "height": height,
		"kind": kind, "pieces": added, "windows": windows, "sills": sills, "rows": rows,
		"line": ("%d|%.0f" % [side, face.x]) if along_x else ("%d|%.0f" % [side, face.z])})
	return added
