extends SceneTree
func _initialize() -> void:
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var buckets := {}
	var under := 0
	var narrowest := 99.0
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		var kinds: Array = block.get("kinds", [])
		var fp: Array = []
		for i in lots.size():
			var k := String(kinds[i]) if i < kinds.size() else "painted_concrete"
			fp.append(float(BuildingArchetypes.get_archetype(k).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, fp)
		for i in lots.size():
			for side in 4:
				var e: Dictionary = analysis["sides"][i][side]
				if bool(e["street"]) or not bool(e.get("opens", false)):
					continue
				var gap := float(e["gap"])
				if gap >= 2.0:
					continue
				var b := int(floor(gap * 10.0))
				buckets[b] = int(buckets.get(b, 0)) + 1
				if gap < 1.2:
					under += 1
					narrowest = minf(narrowest, gap)
	var keys: Array = buckets.keys()
	keys.sort()
	for b in keys:
		print("seams %0.1f to %0.1f m: %d" % [float(b) / 10.0, float(b) / 10.0 + 0.1, int(buckets[b])])
	print("under 1.2 m: %d, narrowest %.2f m" % [under, narrowest])
	quit(0)
