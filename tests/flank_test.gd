extends SceneTree
## A corner lot faces two streets, and a wall shows through the gap between two buildings, which is
## wider than the gap between their lots because each building stands inside its own lot. This walks
## the built world in two districts and fails on: a side that faces out of its block and is not
## counted as a street side, a wall the rule names that was not dressed, a flank dressed for the
## wrong gap, a flank that carries a shop sign, and a district whose flanks are all blank.
##   godot --headless --path . --script res://tests/flank_test.gd

const DISTRICTS := ["downtown", "ain_shams"]
## The least a flank always carries: its plinth, its door, its parapet and the roof's furniture.
const MIN_PIECES := 4
const MIN_FLANKS := 300

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _key(lot: Rect2, side: int) -> String:
	return "%0.1f,%0.1f|%d" % [lot.get_center().x, lot.get_center().y, side]


func _initialize() -> void:
	print("== flank test")
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var lots_total := 0
		var corners := 0
		var open_bare: Array = []
		var expected := {}
		var missed: Array = []
		var setbacks: Array = []
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			var kinds: Array = block.get("kinds", [])
			var footprints: Array = []
			for index in lots.size():
				var kind_here := String(kinds[index]) if index < kinds.size() else "painted_concrete"
				footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
			var setback := Facade.setback_of(lots, footprints)
			var wide_gap := Facade.wide_gap_of(lots, footprints)
			setbacks.append(setback)
			for index in lots.size():
				var lot: Rect2 = lots[index]
				var footprint := float(footprints[index])
				lots_total += 1
				var street := Facade.street_sides(lot, lots)
				var open := 0
				var named := {}
				for entry in Facade.flank_sides(lot, lots, setback, footprint, footprints, wide_gap):
					var side := int((entry as Dictionary)["side"])
					named[side] = true
					# A party wall is named by the rule and dressed by nothing: it is the seam where
					# two buildings meet, and a base line or an elevation on it would be a lie.
					# return_test.gd asserts that state; this test does not ask for dressing there.
					if bool((entry as Dictionary).get("plain", false)):
						continue
					expected[_key(lot, side)] = bool((entry as Dictionary)["rich"])
				for side in 4:
					var gap := Facade.building_gap(lot, lots, side, footprint, footprints)
					if gap >= INF:
						open += 1
						if not street.has(side):
							open_bare.append(_key(lot, side))
						continue
					# A wall a player can see through the gap between the buildings must be dressed.
					if gap >= maxf(Facade.FLANK_MIN, setback * 0.5) and not named.has(side):
						missed.append("%s buildings %.2f m apart" % [_key(lot, side), gap])
				if open >= 2:
					corners += 1
		check(lots_total > 0, "%s: the district has lots (%d)" % [id, lots_total])
		setbacks.sort()
		var median: float = setbacks[setbacks.size() / 2]
		check(median > 0.0, "%s: the setback comes from the block's own lots (median %.2f m)" % [
			id, median])
		check(open_bare.is_empty(), "%s: every side that faces out of its block is a street side (%s)" % [
			id, str(open_bare.slice(0, 3))])
		check(corners > 0, "%s: corner lots exist and carry two street sides (%d)" % [id, corners])
		check(expected.size() >= MIN_FLANKS, "%s: the rule names the flanks (%d)" % [id, expected.size()])
		check(missed.is_empty(), "%s: no wall with a visible gap is left bare (%s)" % [
			id, str(missed.slice(0, 3))])

		Facade.facades.clear()
		Facade.boards.clear()
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		view.streamer.build_all_full()
		# The station frontage pass takes lots out before the chunks are built, and a removed
		# neighbour changes the gap the ones beside it face. The rule is therefore read off the
		# blocks the world actually built, not the list it was handed before the pass.
		expected.clear()
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			var kinds: Array = block.get("kinds", [])
			var footprints: Array = []
			for index in lots.size():
				var kind_here := String(kinds[index]) if index < kinds.size() else "painted_concrete"
				footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
			var setback := Facade.setback_of(lots, footprints)
			var wide_gap := Facade.wide_gap_of(lots, footprints)
			for index in lots.size():
				var lot: Rect2 = lots[index]
				for entry in Facade.flank_sides(lot, lots, setback, float(footprints[index]), footprints, wide_gap):
					if bool((entry as Dictionary).get("plain", false)):
						continue
					expected[_key(lot, int((entry as Dictionary)["side"]))] = bool((entry as Dictionary)["rich"])
		var dressed := {}
		var thin: Array = []
		var wrong: Array = []
		var flanks := 0
		var narrow := 0
		var streets := 0
		for value in Facade.facades:
			var f: Dictionary = value
			var key := "%s|%d" % [String(f["lot"]), int(f["side"])]
			var kind := String(f["kind"])
			if kind.begins_with("flank"):
				flanks += 1
				dressed[key] = true
				if kind == "flank_narrow":
					narrow += 1
				# A narrow flank is the fewest pieces that still read as a wall: openings, a parapet
				# and the roof. Anything with a face to fill carries the full elevation. A one-storey
				# side wall has no upper floor to open a window onto, so there the wall is a parapet
				# and a roof and asking it for an opening would be asking for a window in the sky.
				var tall: bool = float(f["height"]) > Facade.SHOPFRONT_H + 1.9
				var least_pieces := MIN_PIECES if kind == "flank_wide" else (3 if tall else 2)
				if int(f["pieces"]) < least_pieces:
					thin.append("%s has %d pieces" % [key, int(f["pieces"])])
				if tall and int(f.get("windows", 0)) < 1:
					thin.append("%s has no openings" % key)
				# One stone ledge per row of windows, not one per window: the sill is a line across
				# the elevation and a box for each window paid for it again and again.
				if int(f.get("sills", 0)) != int(f.get("rows", 0)):
					thin.append("%s has %d ledges for %d rows" % [key, int(f.get("sills", 0)), int(f.get("rows", 0))])
				if expected.has(key):
					var want := "flank_wide" if bool(expected[key]) else "flank_narrow"
					if kind != want:
						wrong.append("%s is %s for a gap that wants %s" % [key, kind, want])
			else:
				streets += 1
		var missing: Array = []
		for key in expected:
			if not dressed.has(key):
				missing.append(key)
		check(flanks > 0, "%s: flanks are dressed (%d of %d sides)" % [id, flanks, Facade.facades.size()])
		check(streets > 0, "%s: street sides are still dressed as streets (%d)" % [id, streets])
		check(missing.is_empty(), "%s: every flank the rule names was dressed (%d missing)" % [
			id, missing.size()])
		check(thin.is_empty(), "%s: every flank carries its elevation (%s)" % [id, str(thin.slice(0, 3))])
		check(wrong.is_empty(), "%s: every flank is dressed for the gap it faces (%s)" % [id, str(wrong.slice(0, 3))])
		check(narrow > 0 and flanks - narrow > 0, "%s: both treatments are in use (%d narrow, %d wide)" % [
			id, narrow, flanks - narrow])
		check(Facade.boards.size() <= streets,
			"%s: no flank carries a shop sign (%d signs on %d street sides)" % [
				id, Facade.boards.size(), streets])
		view.queue_free()
	print("== flank test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
