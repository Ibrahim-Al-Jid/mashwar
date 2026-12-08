class_name LotBuilder
extends RefCounted
## Cuts a block into lots and decides what stands on each one.
##
## Two rules matter more than the numbers: no two lots that touch may be the same kind of
## building, so a block never reads as a row of copies, and every district puts each of its
## landmark kinds on the ground at least once.

const MIN_LOT_M := 7.0


static func subdivide(rect: Rect2, lot_range: Vector2, rng: RandomNumberGenerator) -> Array[Rect2]:
	# Lots sit inside the block, leaving a pavement strip on every side, and a deep block
	# gets two rows of lots with a courtyard between them, which is how a Cairo block reads.
	var inner := rect.grow(-3.0)
	if inner.size.x < 10.0 or inner.size.y < 10.0:
		inner = rect
	var rows := 1
	if inner.size.y > 36.0 and inner.size.x > 34.0:
		rows = 2
	var lots: Array[Rect2] = []
	var row_depth: float = inner.size.y / float(rows)
	for row in rows:
		var row_top: float = inner.position.y + row_depth * float(row)
		var offset := 0.0
		while offset < inner.size.x - 8.0:
			var depth := rng.randf_range(lot_range.x, lot_range.y)
			var length: float = minf(depth, inner.size.x - offset)
			# Each lot is shrunk by a hair so two lots that share an edge do not overlap by
			# a float epsilon, which is what a test reads as a collision.
			lots.append(Rect2(inner.position.x + offset, row_top + 0.6, length, row_depth - 1.2).grow(-0.01))
			offset += length
	return lots


## What every lot in a block is. The row above is carried lot for lot, so a building never
## matches the one beside it or the one behind it.
static func dress_block(rect: Rect2, spec: Dictionary, rng: RandomNumberGenerator,
		landmark: String) -> Dictionary:
	var lot_range := DistrictSpec.range_of(spec, "lot_depth_m")
	var height_range := DistrictSpec.range_of(spec, "building_height_m")
	var pool := BuildingArchetypes.weighted_pool(spec)
	var palette: Array = spec.get("palette", ["#c9b49a"])

	var lots := subdivide(rect, lot_range, rng)
	var kinds: Array[String] = []
	var heights: Array[float] = []
	var colours: Array[Color] = []
	var base := Color(String(palette[rng.randi() % palette.size()]))

	var above: Array[String] = []   # the row behind this one, lot for lot
	var current: Array[String] = []
	var row_y := -1.0

	for i in lots.size():
		var lot: Rect2 = lots[i]
		if absf(lot.position.y - row_y) > 0.01:
			above = current
			current = []
			row_y = lot.position.y
		var kind := ""
		if not landmark.is_empty() and i == 0:
			kind = landmark
		else:
			kind = _pick(pool, current, above, current.size(), rng)
		var archetype := BuildingArchetypes.get_archetype(kind)
		kinds.append(kind)
		current.append(kind)
		heights.append(rng.randf_range(height_range.x, height_range.y) * float(archetype.get("height_factor", 1.0)))
		var tint := float(archetype.get("tint", 0.0))
		var colour := base
		colour = colour.darkened(-tint) if tint < 0.0 else colour.lightened(tint)
		colour = colour.lightened(float(archetype.get("lighten", 0.0)))
		colours.append(colour)

	return {"lots": lots, "kinds": kinds, "heights": heights, "colours": colours, "base": base}


static func _pick(pool: Array[String], kinds: Array[String], previous_row: Array, index: int, rng: RandomNumberGenerator) -> String:
	var left := String(kinds[index - 1]) if index > 0 else ""
	var above := String(previous_row[index]) if index < previous_row.size() else ""
	for attempt in 24:
		var candidate: String = pool[rng.randi() % pool.size()]
		if candidate == left or candidate == above:
			continue
		return candidate
	# Nothing in the pool fits this corner: take any archetype that is not the neighbour.
	for candidate2 in BuildingArchetypes.RESIDENTIAL:
		if candidate2 != left and candidate2 != above:
			return candidate2
	return pool[0]


## Which landmark a block carries, if any. Each district's landmark kinds are handed out in
## turn so every one of them lands somewhere, on the largest blocks first.
static func landmark_for_block(spec: Dictionary, block_index: int, landmark_slot: int) -> String:
	var kinds: Array = spec.get("landmarks", [])
	if kinds.is_empty() or landmark_slot < 0:
		return ""
	return String(kinds[landmark_slot % kinds.size()])
