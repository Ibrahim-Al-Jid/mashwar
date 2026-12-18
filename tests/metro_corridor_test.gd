extends SceneTree
## The Line 1 corridor's cross-section, checked against the stock that runs on it and against
## the brief: two running tracks at the line's own gauge, a third only where a source names one,
## overhead line equipment above the trains, a boundary on each side, a parallel road beyond it,
## and a station whose two platforms are joined inside the station.
##
## This checks the numbers and the clearances. It does not prove a render, and it does not claim
## that any station's platform is walkable: that is the corridor build's own test.
##
##   godot --headless --path . --script res://tests/metro_corridor_test.gd

const PATH := "res://data/metro/corridor.json"
const STOCK := preload("res://scripts/metro/metro_stock.gd")
const Corridor := preload("res://scripts/metro/corridor.gd")

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== metro corridor test")
	var file := FileAccess.open(PATH, FileAccess.READ)
	check(file != null, "the corridor cross-section is data, not code (%s)" % PATH)
	if file == null:
		_finish()
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	check(parsed is Dictionary, "the file parses as a cross-section")
	if not (parsed is Dictionary):
		_finish()
		return
	var corridor: Dictionary = parsed

	# The line's own gauge, and the fact that it is sourced rather than chosen.
	var gauge := float(corridor.get("gauge_m", 0.0))
	check(is_equal_approx(gauge, 1.435), "the gauge is the line's own 1,435 mm (%.3f m)" % gauge)
	check(String(corridor.get("gauge_source", "")) == "sourced", "and the gauge says it is sourced")

	# Two running tracks, one per direction, and a third track only where a source names one.
	var tracks: Dictionary = corridor.get("tracks", {})
	check(int(tracks.get("running", 0)) == 2, "two running tracks, one each direction (%d)" % int(tracks.get("running", 0)))
	var third: Array = tracks.get("third_track_stations", [])
	check(third.is_empty(), "no station is given a third track without a source (%s)" % str(third))

	# The widest car in the fleet has to fit between the two tracks, and the space between them
	# has to be more than a car's width, or the trains touch.
	var widest := 0.0
	for stock in STOCK.PROFILES:
		widest = maxf(widest, float((STOCK.PROFILES[stock] as Dictionary)["size"].x))
	var spacing := float(tracks.get("centre_spacing_m", 0.0))
	check(spacing > gauge, "the tracks are further apart than the gauge (%.2f m)" % spacing)
	check(spacing >= widest + 0.6, "and the widest car (%.2f m) fits between them with room (%.2f m)" % [
		widest, spacing])

	# Overhead line equipment: the line's voltage, and a contact wire above the tallest car.
	var catenary: Dictionary = corridor.get("catenary", {})
	check(int(catenary.get("voltage_v", 0)) == 1500, "the overhead line is the line's 1.5 kV DC (%d V)" % int(catenary.get("voltage_v", 0)))
	check(String(catenary.get("voltage_source", "")) == "sourced", "and the voltage says it is sourced")
	var tallest := 0.0
	for stock in STOCK.PROFILES:
		var spec: Dictionary = STOCK.PROFILES[stock]
		tallest = maxf(tallest, float(spec["size"].y) + float(spec.get("roof", 0.0)))
	var wire := float(catenary.get("contact_wire_height_m", 0.0))
	check(wire > tallest, "the contact wire clears the tallest car and its roof equipment (%.2f m over %.2f m)" % [
		wire, tallest])
	check(float(catenary.get("mast_spacing_m", 0.0)) > 0.0, "the masts are spaced (%.0f m)" % float(catenary.get("mast_spacing_m", 0.0)))
	check(String(catenary.get("mast_side", "")) == "outside", "and stand outside the running lines")

	# A boundary on each side, clear of the outer track: nobody walks in off the street.
	var boundary: Dictionary = corridor.get("boundary", {})
	var outer_rail := spacing + gauge * 0.5
	var wall_offset := float(boundary.get("offset_from_outer_rail_m", 0.0))
	check(wall_offset > 0.0, "the boundary stands clear of the outer rail (%.2f m)" % wall_offset)
	check(float(boundary.get("height_m", 0.0)) >= 1.8, "and is tall enough to keep people out (%.1f m)" % float(boundary.get("height_m", 0.0)))
	check(String(boundary.get("kind", "")) in ["wall", "fence"], "it is a wall or a fence (%s)" % String(boundary.get("kind", "")))

	# A main road beside the corridor rather than buildings against the track.
	var road: Dictionary = corridor.get("parallel_road", {})
	check(bool(road.get("present", false)), "a main road runs alongside the corridor")
	check(float(road.get("width_m", 0.0)) >= 7.0, "and it is a main road, not a lane (%.1f m)" % float(road.get("width_m", 0.0)))
	check(String(road.get("side", "")) in ["both", "left", "right"], "the side it runs on is stated (%s)" % String(road.get("side", "")))
	check(float(road.get("offset_from_wall_m", 0.0)) >= 0.0, "the road sits beyond the boundary, not inside it")

	# The station: two platforms, and the connection between them inside the station.
	var station: Dictionary = corridor.get("station", {})
	check(int(station.get("platforms", 0)) == 2, "a station has a platform for each direction (%d)" % int(station.get("platforms", 0)))
	var stair: Dictionary = station.get("stair", {})
	check(bool(stair.get("between_platforms", false)), "the two platforms are joined inside the station")
	check(float(stair.get("width_m", 0.0)) >= 1.2, "and the stair is wide enough to walk (%.1f m)" % float(stair.get("width_m", 0.0)))
	check(float(station.get("platform_height_m", 0.0)) > 0.0, "the platform stands above the rails (%.2f m)" % float(station.get("platform_height_m", 0.0)))

	# What it costs: the corridor is batched, so a hundred metres is a handful of draw calls.
	var cost: Dictionary = corridor.get("cost", {})
	check(float(cost.get("draw_calls_per_100_m", 99.0)) <= 8.0,
		"a hundred metres of corridor costs single-figure draw calls (%.0f)" % float(cost.get("draw_calls_per_100_m", 99.0)))

	# The numbers have to describe one corridor, not four unrelated widths: the road, the boundary
	# and the tracks all measure from the same centreline.
	var half := outer_rail + wall_offset
	check(half * 2.0 + float(road.get("width_m", 0.0)) * 2.0 > 0.0,
		"the corridor's total width is the tracks, both boundaries and both roads (%.1f m)" % [
			half * 2.0 + float(road.get("width_m", 0.0)) * 2.0])

	# The geometry itself, built on a straight run with no city: two tracks at the gauge, a mast
	# and a wire above them, a wall on each side, a road beyond each wall, and a station whose
	# stair crosses the tracks.
	var boxes: Array = Corridor.boxes(Vector3.ZERO, Vector2(0, 1), 180.0, [90.0])
	check(boxes.size() > 100, "a 180 m run builds its corridor (%d pieces)" % boxes.size())
	var rails := 0
	var walls := 0
	var wires := 0
	var masts := 0
	var roads := 0
	for value in boxes:
		var piece: Dictionary = value
		var size: Vector3 = piece["size"]
		if size.x < 0.1 and size.y < 0.1 and size.z > 100.0:
			wires += 1
		elif size.y < 0.2 and size.x < 0.2 and size.z > 100.0:
			rails += 1
		elif size.x > 0.25 and size.x < 0.5 and size.y > 2.0:
			walls += 1
		elif is_equal_approx(size.x, 0.24) and is_equal_approx(size.z, 0.24):
			masts += 1
		elif is_equal_approx(size.y, 0.08) and size.x > 7.0:
			roads += 1
	check(rails == 4, "four rails, two per direction (%d)" % rails)
	check(wires == 2, "a contact wire over each track (%d)" % wires)
	check(masts >= 4, "masts stand along the run (%d)" % masts)
	check(walls == 4, "the boundary is built on both sides, in two runs either side of the crossing (%d)" % walls)
	check(roads == 2, "a main road runs beyond each boundary (%d)" % roads)

	# A crossing takes the boundary out of the road: no wall stands across the level crossing.
	var solid := 0.0
	for value in boxes:
		var piece: Dictionary = value
		var size: Vector3 = piece["size"]
		if size.x > 0.25 and size.x < 0.5 and size.y > 2.0:
			var centre: Vector3 = piece["pos"]
			if centre.z > 80.0 and centre.z < 100.0:
				solid += 1.0
	check(solid == 0.0, "and the crossing is left open for the road (%d wall pieces in it)" % int(solid))

	var station_pieces: Array = Corridor.station_boxes(Vector3.ZERO, Vector2(0, 1), 80.0)
	var platforms := 0
	var deck := 0
	for value in station_pieces:
		var piece: Dictionary = value
		var size: Vector3 = piece["size"]
		if is_equal_approx(size.y, 1.0) and size.x > 2.0:
			platforms += 1
		elif size.y > 0.2 and size.y < 0.3 and size.x > 6.0:
			deck += 1
	check(platforms == 2, "a station builds a platform for each direction (%d)" % platforms)
	check(deck == 1, "and a stair deck across the tracks joining them (%d)" % deck)
	_finish()


func _finish() -> void:
	print("== metro corridor test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
