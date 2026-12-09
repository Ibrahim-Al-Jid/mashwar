extends SceneTree
## The street name plates: one per junction, on the corner of the street it names, sized off that
## street's class, with the seed's own name on it and the pool's cap asserted from the render path.
## 3.8.
##
##   godot --headless --path . --script res://tests/plate_test.gd
##
## The plate reads the edge's road name, not the junction's place name: a driver needs the name of
## the street he is on. The junction keeps its own name for the map and the square signage, and the
## street_name_test holds that half.

const DISTRICTS := ["downtown", "ain_shams", "helwan"]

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
	print("== plate test")
	Chunk.record_all = true
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var graph: CityGraph = city["graph"]
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		view.streamer.build_all_full()

		# Every plate the world was asked to draw, with the board it stands on.
		var plates: Array = []
		for value in view.streamer.chunks.values():
			var chunk := value as Chunk
			if chunk == null:
				continue
			for plate_value in chunk.plates():
				plates.append(plate_value)
		# Junctions with at least three arms are the ones a plate can stand on.
		var junctions := 0
		for node in graph.nodes:
			if int(node["kind"]) == CityGraph.NodeKind.JUNCTION and graph.neighbours(int(node["id"])).size() >= 3:
				junctions += 1
		check(plates.size() == junctions,
			"%s: one plate per junction (%d plates for %d junctions)" % [id, plates.size(), junctions])
		check(plates.size() == int(view.road_counts.get("plates", 0)),
			"%s: the road count agrees with the plates drawn (%d)" % [id, int(view.road_counts.get("plates", 0))])

		# The name on each plate is a street's name from this district, and the board matches the
		# class of the street it names: a main road gets a bigger plate than an alley.
		var road_names := {}
		for edge in graph.edges:
			if int(edge["kind"]) == CityGraph.EdgeKind.ROAD:
				var key := String(edge.get("road_ar", ""))
				if not road_names.has(key):
					road_names[key] = []
				(road_names[key] as Array).append(StreetNames.road_class(float(edge["width"])))
		var unknown := 0
		var wrong_size := 0
		var widths := {}
		var blank := 0
		for value in plates:
			var plate: Dictionary = value
			var text := String(plate["text"])
			if text.is_empty():
				blank += 1
				continue
			if not road_names.has(text):
				unknown += 1
				continue
			# A stem can name more than one street, so the plate is right if its size matches any
			# class a street of that name has in this district.
			var classes: Array = road_names[text]
			var fits := false
			for class_name_value in classes:
				var want: Dictionary = view.PLATE_SIZES[String(class_name_value)]
				if is_equal_approx(float(plate["width"]), float(want["width"])) \
						and is_equal_approx(float(plate["board_h"]), float(want["board_h"])):
					fits = true
					widths[String(class_name_value)] = int(widths.get(String(class_name_value), 0)) + 1
					break
			if not fits:
				wrong_size += 1
		check(blank == 0, "%s: no plate stands blank (%d)" % [id, blank])
		check(unknown == 0, "%s: every plate carries a street name of this district (%d not)" % [id, unknown])
		check(wrong_size == 0, "%s: every plate is sized off its street's class (%d wrong)" % [id, wrong_size])
		print("      %s: %d plates, by class %s" % [id, plates.size(), str(widths)])
		check(widths.size() >= 2, "%s: plates are not all one size (%d classes)" % [id, widths.size()])

		# The visible count comes from the pool the render path fills, not from the plate list: put
		# the player at a junction and read back how many labels the pool is showing.
		var busiest := Vector3.ZERO
		var best := -1
		for value in plates:
			var plate: Dictionary = value
			var anchor: Transform3D = plate["anchor"]
			var near := 0
			for other_value in plates:
				var other: Transform3D = (other_value as Dictionary)["anchor"]
				if anchor.origin.distance_to(other.origin) <= view.PLATE_RANGE:
					near += 1
			if near > best:
				best = near
				busiest = anchor.origin
		view.plates.update_from(busiest, view.streamer.chunks)
		var expected := mini(best, view.PLATE_POOL)
		check(view.plates.visible_count == expected,
			"%s: the pool shows %d plates where %d are in range, cap %d" % [id, view.plates.visible_count, best, view.PLATE_POOL])
		var shown := view.plates.texts()
		var wrong_text := 0
		for text_value in shown:
			if not road_names.has(String(text_value)):
				wrong_text += 1
		check(wrong_text == 0, "%s: every plate the pool shows is a street name (%d not)" % [id, wrong_text])
		# And the shop pool is not eating the plates' labels or the other way round.
		view.signs.update_from(busiest, view.streamer.chunks)
		var shop_texts := view.signs.texts()
		var overlap := 0
		for text_value in shop_texts:
			if road_names.has(String(text_value)):
				overlap += 1
		check(overlap == 0, "%s: no street name leaks into the shop boards (%d)" % [id, overlap])
		view.queue_free()
	print("plate_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
