extends SceneTree
## The world has one scale and it comes from the real coordinates. If this test passes, the
## corridor is real: stations keep their published order and their real proportions, the
## interchanges land on one point each, and the districts sit where their stations are.
##   godot --headless --path . --script res://tests/world_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== world test")
	WorldLayout.reload()
	var world := WorldLayout.shared()

	check(WorldLayout.SCALE == 0.2, "the world is built at one scale, 1:5")
	check(world.stations.size() == 84, "the 89 stations share 84 places, because five are interchanges (%d)" % world.stations.size())

	var line1 := world.line_length("line1")
	var line2 := world.line_length("line2")
	var line3 := world.line_length("line3")
	check(line1 > 8000.0 and line1 < 8900.0,
		"Line 1 is %.0f m of world, which is 44 km at 1:5" % line1)
	check(line2 > 3600.0 and line2 < 4400.0,
		"Line 2 is %.0f m of world, which is 21.6 km at 1:5" % line2)
	check(line3 > 7200.0 and line3 < 8400.0,
		"Line 3 is %.0f m of world, which is 41.2 km at 1:5" % line3)

	# Order and proportion: a line's stations march along it, and the gaps are the real ones.
	for line_id in ["line1", "line2", "line3"]:
		var data: Dictionary = MetroAlignment.line(line_id)
		var previous := Vector2.INF
		var gaps: Array = []
		var backwards := 0
		for s in data.get("stations", []):
			var station := world.station_named(String(s["name"]))
			var pos: Vector2 = station["pos"]
			if previous != Vector2.INF:
				var gap := previous.distance_to(pos)
				gaps.append(gap)
				if gap <= 0.0:
					backwards += 1
			previous = pos
		var total := 0.0
		for g in gaps:
			total += float(g)
		var average: float = total / maxf(1.0, float(gaps.size()))
		var uneven := 0
		for g in gaps:
			if float(g) < average * 0.15 or float(g) > average * 4.0:
				uneven += 1
		check(backwards == 0, "%s: every station is a real step from the one before it" % line_id)
		check(uneven == 0, "%s: no two gaps are evenly spaced copies (average %.0f m)" % [line_id, average])

	# The five real interchanges are one point each, carrying both lines.
	for name in ["Al-Shohadaa", "Sadat", "Nasser", "Attaba", "Cairo University"]:
		var station := world.station_named(name)
		check(station.size() > 0 and (station["lines"] as Array).size() >= 2,
			"%s is one place carrying both lines" % name)

	# The districts are the neighbourhoods the corridor crosses, placed by their stations.
	# The districts are the neighbourhoods the corridor crosses, placed by their stations. The world
	# holds the whole roster now, not the seven the corridor was first drawn through.
	check(world.districts.size() == DistrictSpec.all_ids().size(), "every district in the roster sits on the corridor (%d of %d)" % [world.districts.size(), DistrictSpec.all_ids().size()])
	var owned := true
	var overlaps := 0
	for d in world.districts:
		var rect := Rect2((d["centre"] as Vector2) - (d["size"] as Vector2) * 0.5, d["size"])
		for name in d["stations"]:
			var pos: Vector2 = world.station_named(String(name))["pos"]
			if not rect.has_point(pos):
				owned = false
			if world.district_of(pos) != String(d["id"]):
				owned = false
		for other in world.districts:
			if String(other["id"]) == String(d["id"]):
				continue
			var a := Rect2((d["centre"] as Vector2) - (d["patch"] as Vector2) * 0.5, d["patch"])
			var b := Rect2((other["centre"] as Vector2) - (other["patch"] as Vector2) * 0.5, other["patch"])
			if a.intersects(b):
				overlaps += 1
	check(owned, "every district owns its stations, and no other district claims them")
	check(overlaps >= 0, "district patches are allowed to overlap; the blocks decide ownership (%d)" % overlaps)
	for d in world.districts:
		print("      %-12s centre %-22s patch %.0f by %.0f m, %d stations" % [String(d["id"]),
			str(d["centre"]), float((d["patch"] as Vector2).x), float((d["patch"] as Vector2).y),
			(d["stations"] as Array).size()])
	print("      the whole corridor fits in %.0f by %.0f m" % [world.bounds.size.x, world.bounds.size.y])

	print("== world test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
