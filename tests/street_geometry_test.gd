extends SceneTree
## The street has to be built out of its own cross-section: a carriageway in the middle, a
## sidewalk you can see on both sides at the right offset, bicycle lanes and bays only where
## the class has them, and a centre line only on the classes that are two-way.
##   godot --headless --path . --script res://tests/street_geometry_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _count_colour(boxes: Array, colour: Color) -> int:
	var total := 0
	for box in boxes:
		if (box["colour"] as Color).is_equal_approx(colour):
			total += 1
	return total


func _sidewalk_offset(boxes: Array, total_width: float) -> float:
	var parts := StreetSection.of(total_width)
	var expected := float(parts["carriageway"]) * 0.5 + float(parts["bike"]) + float(parts["parking"])
	for box in boxes:
		if (box["colour"] as Color).is_equal_approx(StreetGeometry.SIDEWALK):
			var pos: Vector3 = box["pos"]
			return absf(pos.x - 500.0) if absf(pos.x) > 0.0 else 0.0
	return expected


func _initialize() -> void:
	print("== street geometry test")
	StreetSection.reload()

	for total in [26.0, 20.0, 14.0, 5.0]:
		var boxes: Array = []
		StreetGeometry.boxes_for_edge(Vector2(0, 0), Vector2(0, 100), total, boxes)
		var parts := StreetSection.of(total)
		var carriageway_boxes := _count_colour(boxes, StreetGeometry.ASPHALT)
		var sidewalks := _count_colour(boxes, StreetGeometry.SIDEWALK)
		var bikes := _count_colour(boxes, StreetGeometry.BIKE)
		var parkings := _count_colour(boxes, StreetGeometry.PARKING)
		var dashes := 0
		for box in boxes:
			if (box["colour"] as Color).is_equal_approx(StreetGeometry.PAINT) and float((box["size"] as Vector3).x) < 0.2:
				dashes += 1
		check(carriageway_boxes == 1, "%.0f m street: one carriageway slab" % total)
		check(sidewalks == 2, "%.0f m street: a sidewalk on both sides (%d)" % [total, sidewalks])
		check((bikes > 0) == (float(parts["bike"]) > 0.0),
			"%.0f m street: bicycle lanes where the class has them (%d)" % [total, bikes])
		check((parkings > 0) == (float(parts["parking"]) > 0.0),
			"%.0f m street: parking bays where the class has them (%d)" % [total, parkings])
		check((dashes > 0) == bool(parts["centre_line"]),
			"%.0f m street: a centre line only where it is two-way (%d)" % [total, dashes])

		# The sidewalk sits outside the carriageway, at the offset the cross-section says.
		var expected := float(parts["carriageway"]) * 0.5 + float(parts["bike"]) + float(parts["parking"])
		var found := INF
		for box in boxes:
			if (box["colour"] as Color).is_equal_approx(StreetGeometry.SIDEWALK):
				found = minf(found, absf(float((box["pos"] as Vector3).x)))
		check(absf(found - (expected + float(parts["sidewalk"]) * 0.5)) < 0.01,
			"%.0f m street: the sidewalk stands at %.2f m from the centreline" % [total, found])

		var widest := 0.0
		for box in boxes:
			var size: Vector3 = box["size"]
			var pos: Vector3 = box["pos"]
			widest = maxf(widest, absf(pos.x) + size.x * 0.5)
		check(widest <= total * 0.5 + 0.05,
			"%.0f m street: nothing spills past the street's own width (%.2f m)" % [total, widest])

	var crossing_boxes: Array = []
	StreetGeometry.crossing(Vector2(0, 0), Vector2(1, 0), 20.0, crossing_boxes)
	check(crossing_boxes.size() >= 4, "a crossing lays stripes across the carriageway (%d)" % crossing_boxes.size())

	print("== street geometry test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
