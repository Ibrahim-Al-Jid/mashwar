class_name BuildingDressing
extends RefCounted
## The wall kind, the roof kind and the roof props of every building in a block, applied in one
## pass. 3.8.
##
## `Facade` dresses an elevation: the shopfront, the windows, the balconies, the awning, the parapet.
## What it does not decide is what the wall is made of or what stands on the roof, because those two
## answers come from the district rather than from the wall: the district's archetype weights decide
## how many brick houses, painted blocks, tiled facades and villas stand in it, and its props list
## decides whether its roofs carry tanks, dishes and split units. That is this pass.
##
## It runs per block, from the chunk that is building the block, because the chunk owns the detail
## layer and the props batch: everything here lands in the chunk's second MultiMesh or in its prop
## batch, so a wall treatment and a roof full of tanks cost the chunk instances and no draw call of
## their own, and both stream out with the chunk.
##
## It is deterministic in the building's own rectangle and the district's id, never in the build
## order, so a chunk rebuilt from the cache gets the same walls and the same tank in the same corner
## as the build it replaced.

## Set by a test that wants to read what was applied to every building. Off in the game: the records
## cost memory and nothing reads them.
static var record := false
static var records: Array = []
## How many buildings of each wall kind and roof kind the last build dressed. The suite reads these
## sets, so "a district's buildings wear the walls its archetype mix asks for" is a check rather
## than a claim about a picture.
static var wall_kinds_applied := {}
static var roof_kinds_applied := {}
## How many pieces the pass added, in total, since the last reset.
static var pieces_added := 0


static func reset() -> void:
	records.clear()
	wall_kinds_applied.clear()
	roof_kinds_applied.clear()
	pieces_added = 0


## One block's buildings. Returns how many pieces were added, so the build can report the cost.
static func dress_block(host, block: Dictionary, spec: Dictionary) -> int:
	var lots: Array = block.get("lots", [])
	if lots.is_empty():
		return 0
	var heights: Array = block.get("heights", [])
	var colours: Array = block.get("colours", [])
	var kinds: Array = block.get("kinds", [])
	var weights := RoofProps.weights_for(spec)
	var district := String(spec.get("id", ""))
	var added := 0
	for i in lots.size():
		var lot: Rect2 = lots[i]
		var height := float(heights[i]) if i < heights.size() else 8.0
		var colour: Color = colours[i] if i < colours.size() else Color(0.79, 0.71, 0.60)
		var archetype := String(kinds[i]) if i < kinds.size() else "painted_concrete"
		var footprint := float(BuildingArchetypes.get_archetype(archetype).get("footprint", 0.92))
		# The building stands inside its lot by its own footprint, which is the same rectangle the
		# facade dresses its sides on. A wall treatment placed on the lot line would hang in the air
		# beyond the corner of the building.
		var inset := (1.0 - footprint) * 0.5
		var wall := Rect2(lot.position + Vector2(lot.size.x * inset, lot.size.y * inset),
			lot.size * footprint)
		if wall.size.x < 2.0 or wall.size.y < 2.0:
			continue
		var wall_kind := WallKinds.kind_for(archetype)
		var roof_kind := RoofKinds.kind_for(archetype)
		# The sides a player reads: the same rule the facade uses to decide which side carries a
		# shopfront. A courtyard wall is not a wall the street sees, and dressing it would spend the
		# chunk's instances on something nobody can look at.
		var sides := Facade.street_sides(lot, lots)
		var seed_value := _seed_of(lot, district)
		for side_value in sides:
			added += WallKinds.dress(host, wall, int(side_value), height, colour, wall_kind)
		added += RoofKinds.dress(host, wall, height, colour, roof_kind, seed_value)
		var counts := {}
		added += RoofProps.place_building(host, wall, sides, height, weights, seed_value, counts)
		wall_kinds_applied[wall_kind] = int(wall_kinds_applied.get(wall_kind, 0)) + 1
		roof_kinds_applied[roof_kind] = int(roof_kinds_applied.get(roof_kind, 0)) + 1
		if record:
			records.append({
				"district": district,
				"lot": "%0.1f,%0.1f" % [lot.get_center().x, lot.get_center().y],
				"archetype": archetype,
				"wall": wall_kind,
				"roof": roof_kind,
				"height": height,
				"roof_rect": wall,
				"props": counts,
			})
	pieces_added += added
	return added


## The building's stable number: its own rectangle to the centimetre and the district it stands in.
## Two districts can hold a lot at the same coordinates, and their roofs are not the same roofs.
static func _seed_of(lot: Rect2, district: String) -> int:
	var h := 2166136261
	for value in [lot.position.x, lot.position.y, lot.size.x, lot.size.y]:
		h = ((h ^ int(round(float(value) * 100.0))) * 16777619) & 0x7fffffff
	return ((h ^ district.hash()) * 16777619) & 0x7fffffff


## The wall kinds a district's archetype mix asks for, as a set: every archetype it weights above
## zero, mapped through the same table the pass uses. The suite holds the built world against this,
## so a district whose buildings stopped wearing their own walls fails a check and not a review.
static func expected_wall_kinds(spec: Dictionary) -> Array:
	var out: Array = []
	for archetype in _weighted_archetypes(spec):
		var kind := WallKinds.kind_for(String(archetype))
		if not out.has(kind):
			out.append(kind)
	out.sort()
	return out


static func expected_roof_kinds(spec: Dictionary) -> Array:
	var out: Array = []
	for archetype in _weighted_archetypes(spec):
		var kind := RoofKinds.kind_for(String(archetype))
		if not out.has(kind):
			out.append(kind)
	out.sort()
	return out


## The archetypes a district can actually build: the four residential kinds it weights, plus the
## landmarks it lists. A landmark is placed by name rather than drawn from the weights, so it is
## part of the mix a player sees even when no weight names it.
static func _weighted_archetypes(spec: Dictionary) -> Array:
	var out: Array = []
	var weights: Dictionary = spec.get("archetypes", {})
	for archetype in BuildingArchetypes.RESIDENTIAL:
		if int(weights.get(archetype, 1)) > 0:
			out.append(archetype)
	for landmark in spec.get("landmarks", []):
		if not out.has(String(landmark)):
			out.append(String(landmark))
	return out
