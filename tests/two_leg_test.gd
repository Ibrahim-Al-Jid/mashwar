extends SceneTree
## A two-leg offer rides MetroMap's route and never builds a second one: what the planner says
## about a station is what the map screen says about it, and a station MetroMap refuses is not a
## destination at all.
##   godot --headless --path . --script res://tests/two_leg_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== two-leg test")
	var timetable := Timetable.new()
	if not timetable.load_file():
		check(false, "the timetable loads")
		quit(1)
		return
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 555000111)
	var planner := TwoLeg.new()
	if not planner.setup(city, timetable):
		print("skip  the fare module is not in this tree")
		quit(0)
		return
	check(planner.available(), "the planner can plan on a real district")
	check(planner.get("_lines") == null, "the planner no longer keeps a line table of its own")
	check(planner.get("_station_lines") == null, "nor a station-to-line index")

	var home := planner.station_in()
	check(not home.is_empty(), "the district's own station is known (%s)" % home)

	var mapped := MetroMap.metro_leg(home, "Attaba", 720.0)
	var asked := planner.leg("Attaba", 720.0)
	check(asked == mapped, "the planner uses MetroMap's answer unchanged (%d stations, %d hops)" % [int(asked.get("stations", 0)), int(asked.get("hops", 0))])
	check(String(asked.get("reason", "")).is_empty(), "MetroMap routes Ain Shams to Attaba")
	check(asked == planner.leg("Attaba", 735.0), "and the answer is reused inside the same half hour")

	var refused := planner.leg("Nowhere Station", 720.0)
	check(not String(refused.get("reason", "")).is_empty(), "a station MetroMap refuses comes back as a refusal (%s)" % String(refused.get("reason", "")))
	check(int(refused.get("stations", 0)) == 0, "with no stations on it")

	var destinations := planner.destinations()
	check(destinations.size() > 1, "the district reaches more than one station (%d)" % destinations.size())
	var named_home := false
	var shortest := INF
	for candidate in destinations:
		if String(candidate["name"]) == home:
			named_home = true
		shortest = minf(shortest, float(candidate["world_m"]))
	check(not named_home, "the home station is not one of its own destinations")
	check(shortest > 0.0, "every destination has a distance (nearest %.0f m)" % shortest)

	# The offer side is the job sweep's job: it checks every two-leg order the generator makes
	# carries a ride of at least MIN_HOPS hops that replaces MIN_REPLACED_DRIVE_M of driving.

	print("== two-leg test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)
