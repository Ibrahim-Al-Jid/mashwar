extends SceneTree
## The crowd at a station: it follows the half hour curve out of data/time/density.json, it
## swells for the set the train service is bringing in and empties when that set leaves, it
## comes in through the gate line, waits on the platform and boards on the dwell. Two
## MultiMeshes, no bodies.
##   godot --headless --path . --script res://tests/station_crowd_test.gd

var _failures := 0
var crowd: StationCrowd
var density: DensityCurve
var service: TrainService
var tt: Timetable


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station crowd test")
	tt = Timetable.new()
	if not tt.load_file():
		check(false, "the timetable loads")
		quit(1)
		return
	density = DensityCurve.new()
	if not density.load_file():
		check(false, "the density curve loads")
		quit(1)
		return
	service = TrainService.new()
	if not service.setup(tt):
		check(false, "the train service loads")
		quit(1)
		return
	crowd = StationCrowd.new()
	var stations := [
		{"name": "Ain Shams", "line": "line1", "street": Vector2(0, 0), "gate": Vector2(4, 0), "platform": Vector2(10, 0)},
		{"name": "Sadat", "line": "line1", "street": Vector2(100, 0), "gate": Vector2(104, 0), "platform": Vector2(110, 0)},
		{"name": "Shubra Al Khaimah", "line": "line2", "street": Vector2(200, 0), "gate": Vector2(204, 0), "platform": Vector2(210, 0)},
		{"name": "Attaba", "line": "line3", "street": Vector2(300, 0), "gate": Vector2(304, 0), "platform": Vector2(310, 0)},
		{"name": "Ain Helwan", "line": "line1", "street": Vector2(400, 0), "gate": Vector2(404, 0), "platform": Vector2(410, 0)},
	]
	check(crowd.setup(stations, density, service, tt), "the crowd takes the stations, the curve and the service")

	_check_curve()
	_check_swell()
	_check_life()
	_check_view()
	_check_city()
	print("== station crowd test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


## The hour's crowd: the same curve the street reads, scaled to the station's cap.
func _check_curve() -> void:
	var line := "line1"
	var peak := crowd.base_count(8.0 * 60.0, line)
	var midday := crowd.base_count(12.5 * 60.0, line)
	var quiet := crowd.base_count(15.0 * 60.0, line)
	var night := crowd.base_count(3.0 * 60.0, line)
	check(peak == StationCrowd.CAP, "the rush hour fills the station to its cap of %d (%d)" % [StationCrowd.CAP, peak])
	check(midday < peak and midday > 0, "midday is lighter than the rush (%d against %d)" % [midday, peak])
	check(quiet < midday, "and the dead afternoon is lighter still (%d)" % quiet)
	check(night == 0, "at three in the morning the line is shut and the station is empty (%d)" % night)
	var worst := 0
	for minute in range(0, 1440, 15):
		worst = maxi(worst, crowd.base_count(float(minute), line))
	check(worst <= StationCrowd.CAP, "no station holds more than %d people at any hour of the day (worst %d)" % [StationCrowd.CAP, worst])


## The swell: the crowd grows as the set gets closer and is back to the hour's crowd between
## trains, so the peak is the timetable's and not a curve of the crowd's own.
func _check_swell() -> void:
	var station: Dictionary = crowd.stations[0]
	var at := 10.0 * 60.0
	var base: int = crowd.base_count(at, "line1")
	var far: int = crowd.target_count(station, at, 3.0)
	var near: int = crowd.target_count(station, at, 0.5)
	var here: int = crowd.target_count(station, at, 0.0)
	check(far == base, "between trains the station holds just the hour's crowd (%d)" % far)
	check(near > far, "a set a minute away brings people in (%d against %d)" % [near, far])
	check(here > near, "and the crowd is largest as it arrives (%d)" % here)
	check(here <= StationCrowd.CAP, "never past the cap (%d)" % here)
	check(crowd.target_count(station, at, -1.0) == base, "and a station with no train due is just its crowd (%d)" % base)


## The crowd and the train service running together, second by second, with the sets taking the
## crowd on as they dwell: the same three calls the game makes.
func _check_life() -> void:
	var station: Dictionary = crowd.stations[0]
	var station_name := String(station["name"])
	# Ten in the morning, when the station is below its cap, so the swell and the emptying are
	# both visible in the count instead of hidden by the ceiling.
	service.reset(10.0 * 60.0)
	crowd.reset_life()
	var at := 10.0 * 60.0
	var samples: Array = []
	var boarded := false
	var took_total := 0
	var first_board_platform := -1
	var first_before := 0
	var first_after := 0
	var first_took := 0
	var steps := 0
	while steps < 1200:
		crowd.step(1.0, at)
		service.step(1.0)
		at += 1.0 / 60.0
		steps += 1
		var due: float = crowd.minutes_until_arrival(station)
		if due >= 0.0 and due <= 0.1 and not boarded:
			var first := first_board_platform < 0
			if first:
				first_before = crowd.station_count(station_name)
			var took: int = crowd.board(station_name, StationCrowd.CAP, 300.0)
			took_total += took
			if first:
				first_took = took
				first_board_platform = crowd.platform_count(station_name)
				first_after = crowd.station_count(station_name)
			boarded = true
		elif due > 0.5:
			boarded = false
		samples.append({"at": at, "due": due, "count": crowd.station_count(station_name)})
	var peak := 0
	var peak_due := -1.0
	var peak_at := 0.0
	var any_due := false
	for sample in samples:
		var due: float = sample["due"]
		if due >= 0.0 and due <= 1.0:
			any_due = true
		if int(sample["count"]) > peak:
			peak = int(sample["count"])
			peak_due = due
			peak_at = float(sample["at"])
	check(any_due, "the train service brings a set to %s within the twenty minutes" % station_name)
	check(peak > 0, "the crowd builds at the station (%d people at the busiest minute)" % peak)
	check(peak_due >= 0.0 and peak_due <= 1.0, "and the busiest minute is the minute a set is due (%.2f minutes away at minute %.1f)" % [peak_due, peak_at])
	check(first_took > 0 and first_after == first_before - first_took, "the set takes everyone who was waiting when it dwells (%d of the %d at the station)" % [first_took, first_before])
	check(first_board_platform == 0, "and the platform it left behind is empty (%d)" % first_board_platform)
	check(took_total > first_took, "and the next set takes the crowd that came for it (%d people boarded over the twenty minutes)" % took_total)
	check(crowd.draw_calls() == 2, "the crowd model is two layers, bodies and heads (%d)" % crowd.draw_calls())
	check(crowd.bodies() == 0, "and no bodies: the player is the only thing in a station that collides")
	var on_platform := 0
	var through := 0
	for agent in crowd.agents:
		if int(agent["phase"]) == StationCrowd.Phase.ON_PLATFORM:
			on_platform += 1
			if bool(agent["through_gate"]):
				through += 1
	check(through == on_platform, "everyone waiting on a platform came through the gate line (%d of %d)" % [through, on_platform])


## The worst the game can put on screen at once: every station inside the camera's 900 m far
## plane, all of them at their rush hour peak. The densest station in the network is Attaba,
## with four neighbours inside 900 m, so five stations is the bound.
func _check_city() -> void:
	service.reset(8.0 * 60.0)
	crowd.reset_life()
	var at := 8.0 * 60.0
	var steps := 0
	while steps < 900:
		crowd.step(1.0, at)
		service.step(1.0)
		at += 1.0 / 60.0
		steps += 1
	var views: Array = []
	var start := Time.get_ticks_usec()
	for station in crowd.stations:
		var view := StationCrowdView.new()
		if not view.setup(crowd, String(station["name"])):
			check(false, "a view per station")
			return
		root.add_child(view)
		view.refresh()
		views.append(view)
	var first_frame_us := Time.get_ticks_usec() - start
	var draws := 0
	var triangles := 0
	var people := 0
	for view in views:
		draws += view.draw_calls()
		triangles += view.triangles()
		people += view.visible_people()
	var start_steady := Time.get_ticks_usec()
	for round_index in 10:
		for view in views:
			view.refresh()
	var steady_us := (Time.get_ticks_usec() - start_steady) / 10
	check(people == crowd.stations.size() * StationCrowd.CAP, "at the rush hour all %d stations are full: %d people" % [crowd.stations.size(), people])
	check(draws == StationCrowdView.SHIRTS * crowd.stations.size(),
		"and the whole city crowd is %d draw calls" % draws)
	check(triangles > 0 and triangles <= 252 * people,
		"at no more than the baked person's 252 triangles, %d triangles" % triangles)
	check(triangles <= 120000, "well inside the 120k a chunk may draw (%d)" % triangles)
	print("      %d stations, %d people, %d draw calls, %d triangles; first frame %.2f ms, a steady frame %.2f ms" % [crowd.stations.size(), people, draws, triangles, float(first_frame_us) / 1000.0, float(steady_us) / 1000.0])
	for view in views:
		view.queue_free()


## The pixels: one MultiMesh layer per shirt colour at one station, nothing that collides.
func _check_view() -> void:
	var view := StationCrowdView.new()
	check(view.setup(crowd, "Ain Shams"), "the view takes the crowd at one station")
	root.add_child(view)
	view.refresh()
	check(view.get_child_count() == StationCrowdView.SHIRTS,
		"the crowd is one node per shirt colour (%d children)" % view.get_child_count())
	check(view.visible_people() > 0, "and draws the %d people standing at that station" % view.visible_people())
	check(view.draw_calls() == StationCrowdView.SHIRTS, "one draw call per shirt colour, %d for the station (%d)" % [StationCrowdView.SHIRTS, view.draw_calls()])
	check(view.bodies() == 0, "nothing in the crowd collides with the player (%d bodies)" % view.bodies())
	check(view.triangles() <= 120000, "and the station's crowd is %d triangles, inside the 120k a chunk may draw" % view.triangles())
	view.queue_free()
