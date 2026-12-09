extends SceneTree
## The road surface: lane dashes, edge lines, a stop bar at every junction and the zebra a person
## actually walks on, counted per district. 3.8.
##
##   godot --headless --path . --script res://tests/road_surface_test.gd
##
## The point of the crossing half is alignment, not decoration: the pedestrian code crosses at
## junction nodes and nowhere else, so the paint has to be on that corner rather than mid-block.
## This walks the same graph the world walks and fails when the band is not where a person steps
## off the kerb, when a bar lies outside the carriageway, when a road wide enough for edge lines
## has none, and when a street that should be calmed has no bump.

const Geometry := preload("res://scripts/world/street_geometry.gd")

const DISTRICTS := ["downtown", "ain_shams", "helwan"]
const PAINT := Color(0.93, 0.93, 0.88)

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
	print("== road surface test")

	# One street, measured piece by piece: the paint a driver reads the road from.
	var a := Vector2(0.0, 0.0)
	var b := Vector2(0.0, 90.0)
	for width in [8.0, 14.0, 20.0]:
		var parts := StreetSection.of(width)
		var carriageway := float(parts["carriageway"])
		var out: Array = []
		Geometry.boxes_for_edge(a, b, width, out)
		var dashes := 0
		var edges := 0
		var kerbs := 0
		for piece in out:
			var colour: Color = piece["colour"]
			var size: Vector3 = piece["size"]
			if colour.is_equal_approx(PAINT):
				if is_equal_approx(size.x, Geometry.EDGE_LINE_M):
					edges += 1
				elif is_equal_approx(size.z, Geometry.DASH_LENGTH_M):
					dashes += 1
			if colour.is_equal_approx(Geometry.KERB):
				kerbs += 1
		if carriageway >= Geometry.EDGE_LINE_MIN_CARRIAGEWAY_M:
			check(edges == 2, "a %.0f m street paints an edge line on both sides (%d)" % [width, edges])
		else:
			check(edges == 0, "a %.0f m street is kerb to kerb, with no edge line (%d)" % [width, edges])
		if bool(parts["centre_line"]):
			var step := Geometry.DASH_LENGTH_M + Geometry.DASH_GAP_M
			var wanted := int(floor(90.0 / step))
			check(dashes == wanted, "a %.0f m street has %d lane dashes (%d)" % [width, wanted, dashes])
		check(kerbs == 2, "a %.0f m street has a kerb on both sides (%d)" % [width, kerbs])

	# A crossing: bars along the road, inside the carriageway, and a stop bar on each approach
	# outside the band.
	for width in [8.0, 14.0, 20.0]:
		var parts := StreetSection.of(width)
		var carriageway := float(parts["carriageway"])
		var bars: Array = []
		var stops: Array = []
		var out: Array = []
		Geometry.crossing(Vector2(0.0, 0.0), Vector2(0.0, 1.0), width, out)
		for piece in out:
			var size: Vector3 = piece["size"]
			if is_equal_approx(size.z, Geometry.CROSSING_BAND_M):
				bars.append(piece)
			elif is_equal_approx(size.z, Geometry.STOP_BAR_M):
				stops.append(piece)
		var wanted := int(maxf(4.0, floor(carriageway / 1.1)))
		check(bars.size() == wanted, "a %.0f m street gets %d zebra bars (%d)" % [width, wanted, bars.size()])
		check(stops.size() == 2, "a %.0f m crossing has a stop bar on each approach (%d)" % [width, stops.size()])
		var outside := 0
		var in_road := 0
		for piece in bars:
			var pos: Vector3 = piece["pos"]
			if absf(pos.x) <= carriageway * 0.5:
				in_road += 1
		for piece in stops:
			# Along the road is z here: the crossing was laid with the arm running up +z.
			var pos: Vector3 = piece["pos"]
			if absf(pos.z) > Geometry.CROSSING_BAND_M * 0.5 + 0.5:
				outside += 1
		check(in_road == bars.size(), "a %.0f m street's bars are inside the carriageway (%d of %d)" % [
			width, in_road, bars.size()])
		check(outside == 2, "a %.0f m street's stop bars sit outside the band (%d of 2)" % [width, outside])

	# The band on an arm is where the pavement of that arm meets the junction, which is where a
	# person crossing at that corner walks.
	var aligned := 0
	var checked_widths := 0
	for width in [8.0, 11.0, 14.0, 20.0]:
		var offset := StreetSection.sidewalk_offset(width)
		var distance := Geometry.crossing_distance(width)
		checked_widths += 1
		if absf(distance - offset) <= Geometry.CROSSING_BAND_M * 0.5:
			aligned += 1
	check(aligned == checked_widths,
		"the band sits on the pavement edge of every street class (%d of %d)" % [aligned, checked_widths])

	# A bump is a shape a wheel can take: low, long, and painted on both ramps.
	var bump_out: Array = []
	var bumps := Geometry.speed_bumps(a, Vector2(0.0, 90.0), 8.0, bump_out)
	check(bumps > 0, "a residential street is calmed (%d bumps in 90 m)" % bumps)
	var tallest := 0.0
	var paint := 0
	for piece in bump_out:
		tallest = maxf(tallest, (piece["size"] as Vector3).y)
		if (piece["colour"] as Color).is_equal_approx(PAINT):
			paint += 1
	check(tallest <= 0.10, "a bump is no taller than a tenth of a metre (%.2f m)" % tallest)
	check(paint == bumps * 2, "every bump is painted on both ramps (%d stripes for %d bumps)" % [paint, bumps])
	var wide: Array = []
	check(Geometry.speed_bumps(a, Vector2(0.0, 90.0), 20.0, wide) == 0,
		"a main road is not calmed, its junctions are (%d bumps)" % wide.size())

	# And the same numbers in the world that gets built, counted from the pieces the chunks were
	# asked to draw rather than from the functions above.
	Chunk.record_all = true
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		view.streamer.build_all_full()
		var paint_pieces := 0
		var edge_pieces := 0
		var flat := 0
		for value in Chunk.recorded:
			var piece: Dictionary = value
			if String(piece.get("layer", "")) != "box":
				continue
			var colour: Color = piece["colour"]
			var size: Vector3 = piece["size"]
			if colour.is_equal_approx(PAINT):
				paint_pieces += 1
				if is_equal_approx(size.x, Geometry.EDGE_LINE_M):
					edge_pieces += 1
			elif colour.is_equal_approx(Geometry.ASPHALT.lightened(0.10)):
				flat += 1
		check(paint_pieces > 0, "%s: the built roads carry paint (%d pieces)" % [id, paint_pieces])
		check(edge_pieces > 0, "%s: the built roads carry edge lines (%d)" % [id, edge_pieces])
		check(flat > 0, "%s: the built streets are calmed (%d bumps)" % [id, flat])
		check(int(view.road_counts["stop_bars"]) == 2 * int(view.road_counts["crossings"]),
			"%s: every crossing has two stop bars (%d for %d crossings)" % [
				id, int(view.road_counts["stop_bars"]), int(view.road_counts["crossings"])])
		print("      %s: %d paint pieces, %d edge lines, %d bumps, %d crossings, %d stop bars" % [
			id, paint_pieces, edge_pieces, int(view.road_counts["speed_bumps"]),
			int(view.road_counts["crossings"]), int(view.road_counts["stop_bars"])])
		Chunk.recorded.clear()
		view.queue_free()
	Chunk.record_all = false

	print("road_surface_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
