extends SceneTree
## How many lot sides face the street without being counted as street sides: the flank that shows
## through a neighbour's setback, which is the wall the player looks at around a corner.
##
## Measured at 555000111: downtown has 2276 lot sides, 955 face a street and 1321 are bare, and 533
## of the bare ones face a neighbour across a 1.22 m setback a player can see through. Ain Shams is
## the same shape, 2220 / 939 / 1281 / 537. Those flanks are what PLAN 10.5 has to dress.
##   godot --headless --path . --script res://scripts/dev/gaps.gd
func _initialize() -> void:
	for id in ["downtown", "ain_shams"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var street_sides := 0
		var bare_sides := 0
		var flank_sides := 0
		var flank_gaps: Array = []
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			for value in lots:
				var lot: Rect2 = value
				var sides := Facade.street_sides(lot, lots)
				street_sides += sides.size()
				bare_sides += 4 - sides.size()
				for side in 4:
					if sides.has(side):
						continue
					# how far the nearest neighbour stands off this side
					var gap := 1e9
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
					if gap > 0.6:
						flank_sides += 1
						flank_gaps.append(gap)
		var total := street_sides + bare_sides
		print("%s: %d lot sides, %d face a street, %d bare, of which %d face a neighbour across more than 0.6 m (%.0f%%)" % [
			id, total, street_sides, bare_sides, flank_sides, 100.0 * float(flank_sides) / maxf(float(bare_sides), 1.0)])
		if not flank_gaps.is_empty():
			flank_gaps.sort()
			print("   flank gaps: median %.2f m, max %.2f m" % [
				flank_gaps[flank_gaps.size() / 2], flank_gaps[-1]])
	quit(0)
