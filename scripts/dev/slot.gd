extends SceneTree
## Measures the narrow slots between a four-storey and a seven-storey building in the built world:
## the gap in metres between the two wall planes at ground level, and both elevations.
##   godot --headless --path . --script res://scripts/dev/slot.gd


func _initialize() -> void:
	for id in ["downtown", "nasr_city", "ain_shams"]:
		var city := CityGenerator.generate(DistrictSpec.load_id(id), 555000111)
		var found := 0
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			var heights: Array = block.get("heights", [])
			var analysis := Facade.block_analysis(lots)
			for i in lots.size():
				for side in 4:
					var e: Dictionary = analysis["sides"][i][side]
					if bool(e["street"]):
						continue
					var gap := float(e["gap"])
					if gap < Facade.FLANK_MIN or gap >= 3.0:
						continue
					var beyond := Facade._nearest_beyond(lots[i], lots, side)
					if beyond < 0 or beyond >= heights.size():
						continue
					var a := float(heights[i])
					var b := float(heights[beyond])
					var four := 4.0 * 3.6
					var seven := 7.0 * 3.6
					var pair := (absf(a - four) < 1.0 and absf(b - seven) < 1.0) \
						or (absf(a - seven) < 1.0 and absf(b - four) < 1.0)
					if not pair or found >= 6:
						continue
					found += 1
					var lot: Rect2 = lots[i]
					var other: Rect2 = lots[beyond]
					var wall_a := lot.position.x + (lot.size.x if side == 1 else 0.0)
					if side == 0:
						wall_a = lot.position.x
					elif side == 3:
						wall_a = lot.position.y
					elif side == 2:
						wall_a = lot.position.y + lot.size.y
					var wall_b := other.position.x if side == 0 else other.position.x + other.size.x
					if side == 3:
						wall_b = other.position.y + other.size.y
					elif side == 2:
						wall_b = other.position.y
					print("%s: %.1f m building faces %.1f m building across a %.2f m slot; wall planes at %.2f and %.2f along the %s axis, measured at ground level (y = 0)" % [
						id, a, b, gap, wall_a, wall_b, "x" if side < 2 else "z"])
		quit(0)
