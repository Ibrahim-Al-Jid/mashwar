extends SceneTree
## The district's dressing list, placed and measured on every street of three districts. 3.8.
##
## The point of this test is the wiring, not the models: until this box nothing read a district's
## props list, so a district could ask for a crate and get a bare pavement. It walks the real street
## graph, places the dressing through the same call the world uses, and fails on:
##
##   - a piece whose kind has no model, which would draw as a block-out box and be the same bug again
##   - a piece whose kind the district never asked for
##   - a piece standing in the carriageway, a bay or a bicycle lane
##   - a piece on a crossing, where the zebra is painted at each end of the street
##   - a piece standing inside a lamp post or a bin
##   - a district that asks for pavement dressing and gets none of it
##
##   godot --headless --path . --script res://tests/dressing_placement_test.gd

const Library := preload("res://scripts/import/prop_library.gd")
const Dressing := preload("res://scripts/world/street_dressing.gd")

const DISTRICTS := ["downtown", "ain_shams", "helwan"]
## A piece may sit this close to a lamp post before the two are standing in each other.
const MIN_CLEARANCE_M := 1.0

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== dressing placement test")

	# A district that asks only for wall and roof dressing gets no pavement pieces: the list is read,
	# and what it names is answered for rather than answered with whatever is nearest to hand.
	var wall_only := Dressing.kinds_for(["awning", "ac", "water_tank", "satellite", "balcony"])
	check(wall_only.is_empty(), "wall and roof kinds are not placed on the pavement (%s)" % str(wall_only))
	# Streetlight is the lamp under another name. The lamp is street furniture and is placed by the
	# furniture rule, so the mapping sends it there and this file does not place a second one.
	check(String(Dressing.ALIASES.get("streetlight", "")) == "lamp",
		"streetlight is mapped to the lamp rather than modelled again (%s)" % str(Dressing.ALIASES))
	var alias := Dressing.kinds_for(["streetlight", "crate"])
	check(not alias.has("lamp") and alias.has("crate"),
		"the mapped lamp is left to the furniture rule, and the crate is placed (%s)" % str(alias))

	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var props: Array = spec.get("props", [])
		var placeable := Dressing.kinds_for(props)
		var graph: CityGraph = city["graph"]
		var counts := {}
		var placed := 0
		var run_m := 0.0
		var no_model := 0
		var unasked := 0
		var in_carriageway := 0
		var on_crossing := 0
		var inside_furniture := 0
		var streets_with_dressing := 0
		var streets_able := 0
		for edge in graph.edges:
			var a: Vector2 = graph.node_pos(int(edge["a"]))
			var b: Vector2 = graph.node_pos(int(edge["b"]))
			var width := float(edge["width"])
			var parts := StreetSection.of(width)
			var sidewalk := float(parts["sidewalk"])
			var run := a.distance_to(b)
			var kerb := StreetSection.sidewalk_offset(width)
			var direction := (b - a) / run
			var across := Vector2(direction.y, -direction.x)
			var middle := (a + b) * 0.5
			var out: Array = []
			Furniture.pieces_for_edge(a, b, width, out, props)
			var furniture: Array = []
			var dressing: Array = []
			for piece in out:
				if bool(piece.get("dressing", false)):
					dressing.append(piece)
				elif piece.has("prop") and not bool(piece.get("prop_part", false)):
					furniture.append(piece)
			if sidewalk >= Dressing.MIN_SIDEWALK_M and run >= Dressing.END_CLEAR_M * 2.0 \
					+ Dressing.SPACING_M and not placeable.is_empty():
				streets_able += 1
			if not dressing.is_empty():
				streets_with_dressing += 1
				run_m += run
			for piece in dressing:
				placed += 1
				var kind := String(piece["prop"])
				counts[kind] = int(counts.get(kind, 0)) + 1
				if not Library.has_model(kind):
					no_model += 1
				if not placeable.has(kind):
					unasked += 1
				var point: Vector2 = Vector2(piece["pos"].x, piece["pos"].z)
				var lateral := absf((point - middle).dot(across))
				if lateral < kerb + 0.2 or lateral > kerb + sidewalk:
					in_carriageway += 1
				var from_end := minf(point.distance_to(a), point.distance_to(b))
				if from_end < Dressing.END_CLEAR_M - Dressing.JITTER_M - 0.01:
					on_crossing += 1
				var side := 1.0 if (point - middle).dot(across) > 0.0 else -1.0
				for other in furniture:
					var other_point: Vector2 = Vector2(other["pos"].x, other["pos"].z)
					var other_side := 1.0 if (other_point - middle).dot(across) > 0.0 else -1.0
					if not is_equal_approx(side, other_side):
						continue
					if point.distance_to(other_point) < MIN_CLEARANCE_M:
						inside_furniture += 1
						break
		check(no_model == 0, "%s: every placed kind has a model (%d without)" % [id, no_model])
		check(unasked == 0, "%s: every placed kind is one the district asked for (%d were not)" % [id, unasked])
		check(in_carriageway == 0, "%s: nothing stands in the carriageway (%d did)" % [id, in_carriageway])
		check(on_crossing == 0, "%s: nothing stands on a crossing (%d did)" % [id, on_crossing])
		check(inside_furniture == 0, "%s: nothing stands inside a lamp post or a bin (%d did)" % [id, inside_furniture])
		if not placeable.is_empty():
			check(placed > 0, "%s: the district's dressing is on its streets (%d pieces over %d streets)" % [
				id, placed, streets_with_dressing])
			check(streets_with_dressing > streets_able / 2, "%s: most streets with room carry dressing (%d of %d)" % [
				id, streets_with_dressing, streets_able])
		var per_100 := 0.0 if run_m < 1.0 else 100.0 * float(placed) / run_m
		print("      %s: asks for %s, places %s, %.1f pieces per 100 m" % [
			id, str(placeable), str(counts), per_100])

	# The loop closed in the built world. For every chunk the world actually built, the pieces it
	# draws as models must equal the pieces the graph says stand on that chunk's own streets,
	# counted per kind. "More than zero" was the earlier check and it was worthless: it passed while
	# a chunk holding two streets reported one street's worth, because both batches were named
	# Prop_<kind>_<surface> and Godot renamed the second one out of sight.
	#
	# The readback is a count of MultiMesh instances, not of transforms: under the headless renderer
	# get_instance_transform returns zero, so nothing here can assert where a piece stands, only that
	# the piece the graph placed is in the batch. Positions are asserted above, from the piece list.
	var built_expected := 0
	var built_drawn := 0
	var built_mismatched := 0
	var duplicated := 0
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var streamer: ChunkManager = view.streamer
		streamer.build_all_full()
		var props: Array = spec.get("props", [])
		var kinds := Dressing.kinds_for(props)
		var district_expected := 0
		var district_drawn := 0
		for value in streamer.chunks.values():
			var chunk := value as Chunk
			if chunk == null or chunk.roads.is_empty():
				continue
			var expected := {}
			for edge in chunk.roads:
				var a: Vector2 = city["graph"].node_pos(int(edge["a"]))
				var b: Vector2 = city["graph"].node_pos(int(edge["b"]))
				var out: Array = []
				Furniture.pieces_for_edge(a, b, float(edge["width"]), out, props)
				for piece in out:
					if bool(piece.get("dressing", false)):
						var kind := String(piece["prop"])
						expected[kind] = int(expected.get(kind, 0)) + 1
			# Every surface of a kind carries the same instances, so the count is the largest of
			# them rather than their sum.
			var drawn := {}
			for child in chunk.get_children():
				if String(child.name).begins_with("@"):
					duplicated += 1
				var multi := child as MultiMeshInstance3D
				if multi == null or multi.multimesh == null:
					continue
				var node_name := String(child.name)
				for kind in kinds:
					if node_name.begins_with("Prop_%s_" % kind):
						drawn[kind] = maxi(int(drawn.get(kind, 0)), multi.multimesh.instance_count)
						break
			for kind in expected:
				district_expected += int(expected[kind])
				district_drawn += int(drawn.get(kind, 0))
				if int(drawn.get(kind, 0)) != int(expected[kind]):
					built_mismatched += 1
					print("      %s chunk %s: %s expected %d, drawn %d" % [
						id, str(chunk.cell), kind, int(expected[kind]), int(drawn.get(kind, 0))])
		check(district_expected > 0, "%s: the built world has dressing to check (%d pieces)" % [id, district_expected])
		check(Dressing.placed_total > 0, "%s: the build placed dressing pieces (%d)" % [id, Dressing.placed_total])
		check(district_drawn == district_expected,
			"%s: the built world draws every piece the graph placed (%d of %d)" % [
				id, district_drawn, district_expected])
		built_expected += district_expected
		built_drawn += district_drawn
		view.queue_free()
		Dressing.placed_total = 0
	check(built_mismatched == 0, "no chunk draws a different count than its own streets carry (%d did)" % built_mismatched)
	check(duplicated == 0, "no chunk holds two batches of one kind, which would hide one behind a renamed node (%d did)" % duplicated)
	check(built_drawn == built_expected and built_expected > 0,
		"the built world across three districts draws the graph's dressing exactly (%d of %d)" % [
			built_drawn, built_expected])

	print("dressing_placement_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
