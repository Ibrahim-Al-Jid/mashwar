extends SceneTree
## The metro strip: it picks the line the player is nearest to, puts him on it where he is, says
## which way he is going and which districts sit either side of him, and it gets out of the way
## when there is no line near.
##
##   godot --headless --path . --script res://tests/line_strip_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== line strip test")
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var metro := MetroAlignment.new()
	metro.build(city)
	var strip := LineStrip.new()
	root.add_child(strip)
	strip.size = Vector2(640, LineStrip.HEIGHT)
	strip.setup(metro)
	check(not strip.lines.is_empty(), "the strip reads the lines the city built (%d)" % strip.lines.size())

	var first: Dictionary = strip.lines[0]
	var stations: Array = first["stations"]
	var middle: Dictionary = stations[int(stations.size() / 2)]
	strip.set_player(middle["pos"], Vector2.RIGHT)
	check(strip.visible, "standing at %s shows the strip" % String(middle["name"]))
	check(strip.line_id == String(first["id"]), "on its own line (%s)" % strip.line_id)
	check(strip.station_name == String(middle["name"]),
		"and names the station he is standing at (%s)" % strip.station_name)
	check(absf(strip.along - float(middle["at_m"])) < 1.0,
		"his place on the line is that station's own distance (%.1f vs %.1f)" % [
			strip.along, float(middle["at_m"])])
	check(not strip.left_district.is_empty() and not strip.right_district.is_empty(),
		"the districts either side are named (%s / %s)" % [strip.left_district, strip.right_district])
	check(strip.summary().contains(String(middle["name"])), "the strip's own text reads (%s)" % strip.summary())

	# The tangent at his station is the segment he is standing on, so the test uses the first two
	# stations of the line: a line in one district can be two stations long.
	var first_station: Dictionary = stations[0]
	var second_station: Dictionary = stations[mini(1, stations.size() - 1)]
	var tangent: Vector2 = (second_station["pos"] as Vector2) - (first_station["pos"] as Vector2)
	middle = first_station
	var facing := tangent.normalized()
	strip.set_player(middle["pos"], facing)
	var forward_dir := strip.direction
	strip.set_player(middle["pos"], -facing)
	check(strip.direction == -forward_dir, "the arrow follows the way he faces (%d then %d)" % [
		forward_dir, strip.direction])

	strip.set_player(Vector2(-9000, -9000), Vector2.RIGHT)
	check(not strip.visible, "no line near means no strip")
	check(strip.summary() == "", "and nothing to read")

	print("== line strip test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
