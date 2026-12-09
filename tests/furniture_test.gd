extends SceneTree
## The street furniture rule has to hold on every street of every district, not on the ones that
## were looked at: four pieces per 100 m, half of them lit, nothing standing in the carriageway,
## and every piece a whole object rather than a stick.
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
	for id in ["ain_shams", "matariya"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var graph: CityGraph = city["graph"]
		var streets := 0
		var pieces := 0
		var lit := 0
		var boxes := 0
		var short_streets := 0
		var in_road := 0
		var too_thin := 0
		var empty := 0
		for edge in graph.edges:
			var a: Vector2 = graph.node_pos(int(edge["a"]))
			var b: Vector2 = graph.node_pos(int(edge["b"]))
			var run := a.distance_to(b)
			var width := float(edge["width"])
			var parts := StreetSection.of(width)
			var sidewalk := float(parts["sidewalk"])
			var carriageway := float(parts["carriageway"])
			var out: Array = []
			var lit_here := Furniture.pieces_for_edge(a, b, width, out)
			var wanted := Furniture.pieces_for_run(run, sidewalk)
			if wanted == 0:
				too_thin += 1
				if out.size() != 0:
					empty += 1
				continue
			streets += 1
			pieces += wanted
			lit += lit_here
			boxes += out.size()
			if wanted < int(ceil(run / 25.0)):
				short_streets += 1
			# every piece's centre, away from the road
			var direction := (b - a) / run
			var across := Vector2(direction.y, -direction.x)
			var middle := (a + b) * 0.5
			for i in range(0, out.size(), 1):
				var entry: Dictionary = out[i]
				var pos: Vector3 = entry["pos"]
				var lateral := absf((Vector2(pos.x, pos.z) - middle).dot(across))
				if lateral < carriageway * 0.5:
					in_road += 1
		check(streets > 10, "%s: the district has streets to dress (%d)" % [id, streets])
		check(short_streets == 0, "%s: every street carries four pieces per 100 m (%d short)" % [id, short_streets])
		check(pieces >= streets, "%s: pieces placed (%d over %d streets)" % [id, pieces, streets])
		check(lit * 2 >= pieces, "%s: at least half the pieces carry a light (%d of %d)" % [id, lit, pieces])
		check(boxes >= pieces * 2, "%s: every piece is a whole object (%d boxes for %d pieces)" % [id, boxes, pieces])
		check(in_road == 0, "%s: nothing stands in the carriageway (%d in the road)" % [id, in_road])
		check(too_thin > 0 and empty == 0, "%s: a street too narrow for a lamp post gets nothing (%d such streets)" % [id, too_thin])

	print("== furniture test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
