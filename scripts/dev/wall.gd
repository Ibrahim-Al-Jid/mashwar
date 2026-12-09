extends SceneTree
## Why a wall that fronts a street can still be bare: the flank rule measures the gap between lots,
## but the wall a player sees is the gap between buildings, and a building is inset from its lot by
## its own footprint. Two lots can touch and their buildings still stand two metres apart.
##
## Measured at 555000111: downtown dresses 533 flanks and leaves 788 sides bare whose buildings
## stand 1.2 m to 5.71 m apart, and not one bare side has its buildings close together. Ain Shams
## the same, 537 dressed, 744 bare, up to 6.95 m apart. The lots in those examples are 0.02 m
## apart: the gap is entirely the two buildings' own setbacks, which the rule never measured.
##   godot --headless --path . --script res://scripts/dev/wall.gd

func _initialize() -> void:
	for id in ["downtown", "ain_shams"]:
		var city := CityGenerator.generate(DistrictSpec.load_id(id), 555000111)
		var lot_gap_only := 0
		var building_gap_only := 0
		var both := 0
		var widest := 0.0
		var examples: Array = []
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			var kinds: Array = block.get("kinds", [])
			var setback := Facade.setback_of(lots)
			var threshold := maxf(Facade.FLANK_MIN, setback * 0.5)
			for i in lots.size():
				var lot: Rect2 = lots[i]
				var fp := float(BuildingArchetypes.get_archetype(String(kinds[i])).get("footprint", 0.92))
				for side in 4:
					if Facade._is_street_side(lot, lots, side):
						continue
					var lot_gap := Facade.neighbour_gap(lot, lots, side)
					# the same side measured between the buildings rather than the lots
					var inset_here := (lot.size.x if side <= 1 else lot.size.y) * (1.0 - fp) * 0.5
					var building_gap := lot_gap + inset_here
					for j in lots.size():
						if j == i:
							continue
						var other: Rect2 = lots[j]
						var beyond := false
						match side:
							0: beyond = other.end.x <= lot.position.x + 0.05
							1: beyond = other.position.x >= lot.end.x - 0.05
							2: beyond = other.end.y <= lot.position.y + 0.05
							_: beyond = other.position.y >= lot.end.y - 0.05
						if beyond:
							var fp_other := float(BuildingArchetypes.get_archetype(
								String(kinds[j])).get("footprint", 0.92))
							building_gap = lot_gap + inset_here \
								+ (other.size.x if side <= 1 else other.size.y) * (1.0 - fp_other) * 0.5
							break
					var dressed := Facade.flank_sides(lot, lots, setback).has(side)
					if dressed:
						both += 1
						continue
					if building_gap >= threshold:
						building_gap_only += 1
						widest = maxf(widest, building_gap)
						if examples.size() < 3:
							examples.append("lot at %.0f,%.0f side %d: lots %.2f m apart, buildings %.2f m apart" % [
								lot.get_center().x, lot.get_center().y, side, lot_gap, building_gap])
					else:
						lot_gap_only += 1
		print("%s: %d sides dressed as flanks, %d bare but with the buildings %.2f m apart at the widest, %d bare and the buildings close" % [
			id, both, building_gap_only, widest, lot_gap_only])
		for line in examples:
			print("   " + String(line))
	quit(0)
