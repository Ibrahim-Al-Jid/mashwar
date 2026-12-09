extends SceneTree
## The street furniture rule, checked on the world the game builds rather than on the district
## files: four pieces per 100 m, half of them lit, nothing standing in the carriageway or in a
## sidewalk too thin for a lamp post, and every piece a whole object rather than a stick.
##
## It walks the built world's own street graph, and it fails if that world does not hold every
## district the game ships. A test that generates each district for itself passes while a district
## is missing from the world, which is exactly how twenty-four districts sat unbuilt behind a green
## suite.
##   godot --headless --path . --script res://tests/furniture_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== furniture test")
	WorldLayout.reload()
	var world := WorldBuilder.new()
	world.build(555000111)
	var graph: CityGraph = world.graph
	var ids: Array = DistrictSpec.all_ids()
	check(world.district_junctions.size() == ids.size(),
		"the built world holds every district the game ships (%d of %d)" % [world.district_junctions.size(), ids.size()])

	var streets := 0
	var pieces := 0
	var lit := 0
	var boxes := 0
	var thin := 0
	var thin_with_pieces := 0
	var in_road := 0
	var short_streets := 0
	var whole := 0
	var by_district := {}
	for edge in graph.edges:
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var run := a.distance_to(b)
		var width := float(edge["width"])
		var parts := StreetSection.of(width)
		var sidewalk := float(parts["sidewalk"])
		var carriageway := float(parts["carriageway"])
		var district := String(world.world.district_of(a))
		if not by_district.has(district):
			by_district[district] = {"streets": 0, "short": 0, "in_road": 0}
		var tally: Dictionary = by_district[district]
		var out: Array = []
		var lit_here := Furniture.pieces_for_edge(a, b, width, out)
		var wanted := Furniture.pieces_for_run(run, sidewalk)
		if wanted == 0:
			thin += 1
			if out.size() != 0:
				thin_with_pieces += 1
			continue
		streets += 1
		tally["streets"] = int(tally["streets"]) + 1
		pieces += wanted
		lit += lit_here
		boxes += out.size()
		if wanted < int(ceil(run / 25.0)):
			short_streets += 1
			tally["short"] = int(tally["short"]) + 1
		if out.size() >= wanted * 2:
			whole += 1
		var direction := (b - a) / run
		var across := Vector2(direction.y, -direction.x)
		var middle := (a + b) * 0.5
		for entry_value in out:
			var entry: Dictionary = entry_value
			var pos: Vector3 = entry["pos"]
			var lateral := absf((Vector2(pos.x, pos.z) - middle).dot(across))
			if lateral < carriageway * 0.5:
				in_road += 1
				tally["in_road"] = int(tally["in_road"]) + 1

	var short_named: Array = []
	var road_named: Array = []
	for id in by_district:
		var tally: Dictionary = by_district[id]
		if int(tally["short"]) > 0:
			short_named.append("%s %d" % [String(id), int(tally["short"])])
		if int(tally["in_road"]) > 0:
			road_named.append("%s %d" % [String(id), int(tally["in_road"])])
	check(streets > 100, "the built world has streets to dress (%d)" % streets)
	check(short_streets == 0, "every street carries four pieces per 100 m (%s)" % str(short_named.slice(0, 4)))
	check(in_road == 0, "nothing stands in the carriageway (%s)" % str(road_named.slice(0, 4)))
	check(lit * 2 >= pieces, "at least half the pieces carry a light (%d of %d)" % [lit, pieces])
	check(whole == streets, "every street's pieces are whole objects (%d of %d streets)" % [whole, streets])
	check(thin_with_pieces == 0, "a street too narrow for a lamp post gets nothing (%d such streets)" % thin)
	check(by_district.size() >= ids.size(), "the streets are dressed in every district (%d of %d)" % [by_district.size(), ids.size()])
	print("      %d streets, %d pieces, %d lit, %d too narrow for furniture" % [streets, pieces, lit, thin])
	check(Chunk.negative_sides.is_empty(),
		"no piece of the built world has a negative side (%s)" % str(Chunk.negative_sides.slice(0, 3)))
	print("== furniture test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
