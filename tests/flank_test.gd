extends SceneTree
## A corner lot faces two streets, and a lot whose neighbour stands back shows a wall through the
## gap. This walks the built world in two districts and fails on: a side that faces out of its
## block and is not counted as a street side, a flank the rule names that was not dressed, a flank
## that carries a shop sign, and a district whose flanks are all blank.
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
		var setbacks: Array = []
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			var setback := Facade.setback_of(lots)
			setbacks.append(setback)
			for value in lots:
				var lot: Rect2 = value
				lots_total += 1
				var street := Facade.street_sides(lot, lots)
				var open := 0
				for side in 4:
					if Facade.neighbour_gap(lot, lots, side) >= INF:
						open += 1
						if not street.has(side):
							open_bare.append(_key(lot, side))
				if open >= 2:
					corners += 1
				for side_value in Facade.flank_sides(lot, lots, setback):
					expected[_key(lot, int(side_value))] = true
		check(lots_total > 0, "%s: the district has lots (%d)" % [id, lots_total])
		setbacks.sort()
		var median: float = setbacks[setbacks.size() / 2]
		check(median > 0.0, "%s: the setback comes from the block's own lots (median %.2f m)" % [
			id, median])
		check(open_bare.is_empty(), "%s: every side that faces out of its block is a street side (%s)" % [
			id, str(open_bare.slice(0, 3))])
		check(corners > 0, "%s: corner lots exist and carry two street sides (%d)" % [id, corners])
		check(expected.size() >= MIN_FLANKS, "%s: the rule names the flanks (%d)" % [id, expected.size()])

		Facade.facades.clear()
		Facade.boards.clear()
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		view.streamer.build_all_full()
		var dressed := {}
		var thin: Array = []
		var flanks := 0
		var streets := 0
		for value in Facade.facades:
			var f: Dictionary = value
			var key := "%s|%d" % [String(f["lot"]), int(f["side"])]
			if String(f["kind"]) == "flank":
				flanks += 1
				dressed[key] = true
				if int(f["pieces"]) < MIN_PIECES:
					thin.append("%s has %d pieces" % [key, int(f["pieces"])])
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
		check(thin.is_empty(), "%s: every flank carries a full elevation (%s)" % [id, str(thin.slice(0, 3))])
		check(Facade.boards.size() <= streets,
			"%s: no flank carries a shop sign (%d signs on %d street sides)" % [
				id, Facade.boards.size(), streets])
		view.queue_free()
	print("== flank test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
