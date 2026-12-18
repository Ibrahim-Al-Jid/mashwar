extends SceneTree
## The garage and the station are buildings, not coloured markers.
##
## Phase 1 marked them with a green block and a red slab so a moving vehicle could find them. 6.2's
## done-when is that no block-out box is visible in the detail ring, and these two were the last
## ones standing. This reads the geometry Landmarks returns and asserts what makes each a building:
## walls, a roof, a door and a sign for the garage; a thin roof on columns and a fascia in the
## line's colour for the station.
##
##   godot --headless --path . --script res://tests/landmark_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _of(boxes: Array, colour: Color) -> Array:
	var out: Array = []
	for box in boxes:
		if (box["colour"] as Color).is_equal_approx(colour):
			out.append(box)
	return out


func _initialize() -> void:
	print("== landmark test")
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var garage_rect: Rect2 = city["garage"]["rect"]
	var station_rect: Rect2 = city["station"]["rect"]
	var garage := Landmarks.garage(garage_rect)
	var canopy := Landmarks.station_canopy(station_rect, Color(0.72, 0.18, 0.16))
	check(not garage.is_empty(), "the garage is built from %d boxes" % garage.size())
	check(not canopy.is_empty(), "the station canopy is built from %d boxes" % canopy.size())

	# The garage: a building with a door and a sign.
	var walls := _of(garage, Landmarks.WALL)
	check(walls.size() >= 3, "the garage has walls (%d)" % walls.size())
	var roofs := _of(garage, Landmarks.ROOF)
	check(roofs.size() >= 1, "and a roof (%d)" % roofs.size())
	var shutters := _of(garage, Landmarks.SHUTTER)
	check(shutters.size() == 1, "and a roller door (%d)" % shutters.size())
	var stripe := _of(garage, Landmarks.GARAGE_STRIPE)
	check(stripe.size() == 1, "the green is a stripe on the sign, not the whole building (%d)" % stripe.size())
	if stripe.size() == 1:
		var band: Dictionary = stripe[0]
		check(float((band["size"] as Vector3).y) <= 0.3,
			"the stripe is a band, %.2f m tall" % float((band["size"] as Vector3).y))
		var band_volume := (band["size"] as Vector3).x * (band["size"] as Vector3).y * (band["size"] as Vector3).z
		var building_volume := garage_rect.size.x * garage_rect.size.y * 5.0
		check(band_volume < building_volume * 0.2,
			"and it is a small part of the building (%.1f of %.1f m3)" % [band_volume, building_volume])
	var colliders := 0
	for box in garage:
		if bool(box["collide"]):
			colliders += 1
	check(colliders >= 4, "the garage is solid where a vehicle can hit it (%d colliders)" % colliders)

	# The station: a thin roof carried by columns, with the line's colour on the fascia.
	var roof: Dictionary = canopy[0]
	check(float((roof["size"] as Vector3).y) <= 0.35,
		"the canopy roof is a slab, %.2f m thick, not a hanging block" % float((roof["size"] as Vector3).y))
	check(float((roof["pos"] as Vector3).y) >= 6.0,
		"and it stands at %.1f m over the plaza" % float((roof["pos"] as Vector3).y))
	var columns := _of(canopy, Landmarks.COLUMN)
	check(columns.size() == 4, "four columns carry it (%d)" % columns.size())
	var grounded := true
	for column in columns:
		var pos: Vector3 = column["pos"]
		var size: Vector3 = column["size"]
		if absf(pos.y - size.y * 0.5) > 0.01:
			grounded = false
	check(grounded, "every column stands on the ground rather than floating")
	var line_red := _of(canopy, Color(0.72, 0.18, 0.16))
	check(line_red.size() >= 1, "the line's colour is on the fascia (%d bands)" % line_red.size())
	for band in line_red:
		check(float((band["size"] as Vector3).y) <= 0.5,
			"and the fascia is a band, %.2f m tall" % float((band["size"] as Vector3).y))

	# Neither landmark is one big box in its marker colour any more: that is the placeholder this
	# box exists to remove.
	var biggest := 0.0
	for box in garage + canopy:
		var size: Vector3 = box["size"]
		biggest = maxf(biggest, size.x * size.y * size.z)
	check(biggest < garage_rect.size.x * garage_rect.size.y * 5.0 * 0.5,
		"no single box is the whole building (%.1f m3 largest)" % biggest)

	print("== landmark test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
