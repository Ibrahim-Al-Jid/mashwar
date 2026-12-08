extends SceneTree
## Blocks have to read like a city: at least four landmark kinds per district, no two lots
## that touch built as the same kind of building, lots inside their block and not on top of
## each other, and every lot a kind the archetype table knows.
##   godot --headless --path . --script res://tests/blocks_test.gd

const TOUCH_M := 0.35

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _touching(a: Rect2, b: Rect2) -> bool:
	var gap_x := maxf(a.position.x, b.position.x) - minf(a.end.x, b.end.x)
	var gap_y := maxf(a.position.y, b.position.y) - minf(a.end.y, b.end.y)
	var overlap_y := minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
	var overlap_x := minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	if overlap_y <= 0.0 and overlap_x <= 0.0:
		return false
	return (absf(gap_x) <= TOUCH_M and overlap_y > 0.5) or (absf(gap_y) <= TOUCH_M and overlap_x > 0.5)


func _initialize() -> void:
	print("== blocks test")
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 24681012)
		var landmarks := {}
		var unknown := 0
		var outside := 0
		var overlapping := 0
		var same_neighbours := 0
		var pairs := 0
		var lots_total := 0

		for block in city["blocks"]:
			var rect: Rect2 = block["rect"]
			var lots: Array = block.get("lots", [])
			var kinds: Array = block.get("kinds", [])
			var landmark := String(block.get("landmark", ""))
			if not landmark.is_empty():
				landmarks[landmark] = int(landmarks.get(landmark, 0)) + 1
			lots_total += lots.size()
			for i in lots.size():
				var lot: Rect2 = lots[i]
				var kind := String(kinds[i]) if i < kinds.size() else ""
				if not BuildingArchetypes.exists(kind):
					unknown += 1
				if not rect.grow(0.5).encloses(lot):
					outside += 1
				for j in range(i + 1, lots.size()):
					var other: Rect2 = lots[j]
					if other.intersects(lot):
						overlapping += 1
					elif _touching(lot, other):
						pairs += 1
						if String(kinds[j]) == kind:
							same_neighbours += 1

		check(landmarks.size() >= 4, "%s: at least four landmark kinds on the ground (%d: %s)" % [
			id, landmarks.size(), ", ".join(PackedStringArray(landmarks.keys()))])
		check(unknown == 0, "%s: every lot is a kind the table knows (%d were not)" % [id, unknown])
		check(outside == 0, "%s: every lot sits inside its block (%d did not)" % [id, outside])
		check(overlapping == 0, "%s: no two lots in a block overlap (%d overlaps)" % [id, overlapping])
		check(same_neighbours == 0, "%s: no two touching lots are the same kind (%d of %d pairs)" % [id, same_neighbours, pairs])
		check(lots_total > 200, "%s: the district is built up (%d lots)" % [id, lots_total])
		print("      %s: %d lots, landmarks %s" % [spec["name"], lots_total, str(landmarks.keys())])

	print("== blocks test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
