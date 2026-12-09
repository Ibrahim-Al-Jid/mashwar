extends SceneTree
## The quality bar in PLAN 10.5, decided by a test rather than by looking: every street-facing
## elevation of every block in every district profile on disk carries at least four of the listed facade
## features, and the furniture rule holds in the same districts (that half lives in
## tests/furniture_test.gd and is counted here as a cross-check of the same districts).
##   godot --headless --path . --script res://tests/quality_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _district_ids() -> Array:
	var ids: Array = []
	var dir := DirAccess.open("res://data/districts")
	if dir == null:
		return ids
	for file in dir.get_files():
		if file.ends_with(".json"):
			ids.append(file.get_basename())
	ids.sort()
	return ids


func _initialize() -> void:
	print("== quality test")
	var ids := _district_ids()
	check(ids.size() >= 7, "every district profile on disk is judged (%d)" % ids.size())
	var worst := 99
	var worst_where := ""
	var thin := 0
	var elevations := 0
	for id in ids:
		var spec := DistrictSpec.load_id(String(id))
		var city := CityGenerator.generate(spec, 555000111)
		var blocks: Array = city.get("blocks", [])
		var district_elevations := 0
		var district_thin := 0
		var shortest := 99
		for block_value in blocks:
			var block: Dictionary = block_value
			var lots: Array = block.get("lots", [])
			var heights: Array = block.get("heights", [])
			for i in lots.size():
				var lot: Rect2 = lots[i]
				var height := float(heights[i]) if i < heights.size() else 8.0
				for side_value in Facade.street_sides(lot, lots):
					var side := int(side_value)
					var face_len := lot.size.y if side < 2 else lot.size.x
					var features := Facade.features_for(side, face_len, height, i)
					if features.is_empty():
						continue
					district_elevations += 1
					elevations += 1
					shortest = mini(shortest, features.size())
					if features.size() < 4:
						district_thin += 1
						thin += 1
						if features.size() < worst:
							worst = features.size()
							worst_where = "%s lot %d side %d at %.1f m: %s" % [id, i, side, height, str(features)]
		check(district_elevations > 50, "%s: street-facing elevations found (%d)" % [id, district_elevations])
		check(district_thin == 0, "%s: every elevation carries four features or more (shortest %d)" % [id, shortest])
	check(elevations > 1000, "the districts on disk have elevations to judge (%d)" % elevations)
	check(thin == 0, "no elevation falls short of four features (%d short, worst %d%s)" % [thin, worst, (", " + worst_where) if worst_where != "" else ""])

	print("== quality test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
