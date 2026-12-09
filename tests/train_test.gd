extends SceneTree
## The fleet and the trains that run it: the number of sets the published headway needs, and
## the property that no set ever passes the one ahead on its own track.
##
## The counts are recomputed here from the timetable rather than read back from the file the
## service reads, so a headway change that the fleet data has not followed fails the suite.
## Run with:
##   godot --headless --path . --script res://tests/train_test.gd

const PEAK_FROM := 7.0 * 60.0
const PEAK_TO := 8.0 * 60.0
const OFF_FROM := 12.0 * 60.0
const OFF_TO := 13.0 * 60.0
const STEP_S := 1.0
const LINES := ["line1", "line2", "line3"]

var tt: Timetable
var service: TrainService
var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== train test")
	tt = Timetable.new()
	if not tt.load_file():
		check(false, "the timetable loads")
		return
	service = TrainService.new()
	var nodes_before := root.get_child_count()
	if not service.setup(tt):
		check(false, "the fleet loads")
		return
	check(root.get_child_count() == nodes_before, "the service builds no scene nodes")

	_check_shapes()
	_check_sets()
	_check_branch_runs()
	_check_interleave()
	_check_hour("peak", PEAK_FROM, PEAK_TO, false)
	_check_hour("off-peak", OFF_FROM, OFF_TO, true)
	_check_platforms()
	_check_depot()

	print("== train test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


func _check_shapes() -> void:
	check(service.routes.size() == 4, "four routes: one each for Lines 1 and 2, two for Line 3")
	check(service.routes_for_line("line1").size() == 1, "Line 1 runs one route")
	check(service.routes_for_line("line3").size() == 2, "Line 3 runs two western branches")
	var line1: Dictionary = service.route_by_id("line1")
	var line2: Dictionary = service.route_by_id("line2")
	check(int(line1["stations"].size()) == 35, "Line 1 calls at 35 stations")
	check(int(line2["stations"].size()) == 20, "Line 2 calls at 20 stations (%d)" % int(line2["stations"].size()))
	var west_a: Dictionary = service.route_by_id("line3_west_a")
	var west_b: Dictionary = service.route_by_id("line3_west_b")
	check(int(west_a["stations"].size()) == 29, "the Rod El Farag route calls at 29 stations")
	check(int(west_b["stations"].size()) == 28, "the Cairo University route calls at 28 stations")
	check(absf(float(line1["length_m"]) - 8800.0) < 1.0, "Line 1 is 8,800 m of world, 44 km at one to five (%.0f m)" % float(line1["length_m"]))
	check(absf(float(line2["length_m"]) - 4320.0) < 1.0, "Line 2 is 4,320 m of world, 21.6 km at one to five (%.0f m)" % float(line2["length_m"]))
	for route in service.routes:
		var speed := float(route["speed"])
		check(speed > 1.5 and speed < 6.0, "%s runs at %.2f m a game second" % [route["id"], speed])
		check(float(route["running_s"]) > 0.0, "%s has running time left after its dwells" % route["id"])


func _check_sets() -> void:
	var fleet: Dictionary = service.fleet.get("lines", {})
	var spare_ratio := float(service.fleet.get("spare_ratio", 0.15))
	for line in LINES:
		var row: Dictionary = fleet.get(line, {})
		var turn_s := float(service.fleet.get("turnaround_s", 25))
		var computed := 0
		var peak_headway := 0.0
		for route in service.routes_for_line(line):
			var run_s := float(route["run_s"])
			var headway_s := float(route["peak_headway_s"])
			peak_headway = headway_s
			var cycle_s := 2.0 * run_s + 2.0 * turn_s
			computed += int(ceil(cycle_s / headway_s))
			check(int(route["sets"]) == int(ceil(cycle_s / headway_s)),
				"%s needs %d sets for a %.1f minute cycle at a %.1f minute headway" % [route["id"], int(ceil(cycle_s / headway_s)), cycle_s / 60.0, headway_s / 60.0])
			check(float(route["cycle_s"]) / headway_s <= float(route["sets"]), "%s has a set for every departure slot" % route["id"])
		var stated := int(row.get("sets_in_service", -1))
		check(stated == computed, "%s states %d sets in service and the headway needs %d" % [line, stated, computed])
		var spares := int(row.get("spares", -1))
		check(spares == int(ceil(float(computed) * spare_ratio)), "%s carries %d spares at %d percent" % [line, spares, int(spare_ratio * 100.0)])
		check(service.sets_for_line(line) == computed, "%s is running %d sets" % [line, computed])
		check(peak_headway > 0.0, "%s has a peak headway" % line)


func _check_branch_runs() -> void:
	var west_a: Dictionary = service.route_by_id("line3_west_a")
	var west_b: Dictionary = service.route_by_id("line3_west_b")
	var branch_a := float(west_a["length_m"]) - _trunk_length(west_a)
	var branch_b := float(west_b["length_m"]) - _trunk_length(west_b)
	check(branch_a > branch_b, "Rod El Farag is the longer western branch (%.0f m against %.0f m)" % [branch_a, branch_b])
	check(float(west_a["run_s"]) > float(west_b["run_s"]), "the longer branch carries the longer run (%.0f against %.0f minutes)" % [float(west_a["run_s"]) / 60.0, float(west_b["run_s"]) / 60.0])
	check(absf(float(west_a["run_s"]) / 60.0 - 60.0) < 0.01, "the Rod El Farag run is the published 60 minutes")
	check(absf(float(west_b["run_s"]) / 60.0 - 58.0) < 0.01, "the Cairo University run is the published 58 minutes")


func _trunk_length(route: Dictionary) -> float:
	# The trunk is the part both Line 3 routes share, measured from Kit-Kat to Adly Mansour.
	return float(route["length_m"]) - _length_to(route, "Kit-Kat")


func _length_to(route: Dictionary, station_name: String) -> float:
	for stop in route["stations"]:
		if String(stop["name"]) == station_name:
			return float(stop["m"])
	return 0.0


func _check_interleave() -> void:
	var times: Array = []
	for route in service.routes_for_line("line3"):
		var to_kitkat: float = service.minutes_to_station(route, "Kit-Kat")
		check(to_kitkat > 0.0, "%s reaches Kit-Kat in %.1f minutes" % [route["id"], to_kitkat])
		var branch: Array = []
		for t in service._departure_times(route):
			if float(t) >= 7.0 * 60.0 and float(t) < 8.0 * 60.0:
				branch.append(float(t) + to_kitkat)
		branch.sort()
		var branch_gap := 0.0
		for i in range(1, branch.size()):
			branch_gap = maxf(branch_gap, float(branch[i]) - float(branch[i - 1]))
		check(absf(branch_gap - 9.0) < 0.6, "%s leaves its terminus every %.1f minutes at peak" % [route["id"], branch_gap])
		times.append_array(branch)
	times.sort()
	var worst := 0.0
	for i in range(1, times.size()):
		var gap: float = float(times[i]) - float(times[i - 1])
		worst = maxf(worst, absf(gap - 4.5))
	check(times.size() >= 12, "both branches reach the trunk in the peak hour (%d sets)" % times.size())
	check(worst < 0.6, "the two branches interleave on the trunk at %.1f minutes" % 4.5)


func _check_hour(label: String, from_minutes: float, to_minutes: float, off_peak: bool) -> void:
	service.reset(from_minutes)
	var bad_bounds := 0
	var bad_side := 0
	var bad_flip := 0
	var previous_dir := {}
	var previous_d := {}
	var worst_gap := INF
	var steps := int((to_minutes - from_minutes) * 60.0 / STEP_S)
	for i in steps:
		service.step(STEP_S)
		for train in service.trains:
			var route: Dictionary = service.routes[int(train["route"])]
			var d := float(train["d"])
			if d < -0.001 or d > float(route["length_m"]) + 0.001:
				bad_bounds += 1
			var dir := int(train["dir"])
			var state := int(train["state"])
			var active: bool = state == TrainService.State.RUNNING or state == TrainService.State.DWELLING or state == TrainService.State.TURNING
			if active and service.track_offset(dir) != TrainService.TRACK_WIDTH_M * 0.5 * float(dir):
				bad_side += 1
			var id := String(train["id"])
			if previous_dir.has(id) and int(previous_dir[id]) != dir:
				var at_end := float(previous_d[id]) <= 0.001 or float(previous_d[id]) >= float(route["length_m"]) - 0.001
				if not at_end:
					bad_flip += 1
			previous_dir[id] = dir
			previous_d[id] = d
		worst_gap = minf(worst_gap, service.min_gap)
	var report := service.report()
	var expected := 0
	for route in service.routes:
		var shift: float = (float(route["run_s"]) + float(route["turn_s"])) / 60.0
		for t in service._departure_times(route):
			if float(t) > from_minutes and float(t) <= to_minutes:
				expected += 1
			if float(t) + shift > from_minutes and float(t) + shift <= to_minutes:
				expected += 1
	print("      %s: %d departures, %d skipped, closest pair %.0f m" % [label, int(report["departures"]), int(report["skipped"]), float(report["min_gap_m"])])
	check(int(report["overtakes"]) == 0, "%s: no set passes the one ahead over the hour" % label)
	check(float(report["min_gap_m"]) >= TrainService.MIN_GAP_M, "%s: the closest pair is %.0f m apart" % [label, float(report["min_gap_m"])])
	check(int(report["skipped"]) == 0, "%s: every departure slot had a set standing at the terminus" % label)
	check(int(report["departures"]) == expected, "%s: %d departures ran against %d slots" % [label, int(report["departures"]), expected])
	check(bad_bounds == 0, "%s: no set left its route" % label)
	check(bad_side == 0, "%s: every set ran on the track its direction belongs to" % label)
	check(bad_flip == 0, "%s: a set turned only at a terminus" % label)
	if off_peak:
		var peak_expected := 0
		for route in service.routes:
			for t in service._departure_times(route):
				if float(t) >= PEAK_FROM and float(t) < PEAK_TO:
					peak_expected += 2
		check(int(report["departures"]) < peak_expected, "%s: fewer sets run than at peak (%d against %d)" % [label, int(report["departures"]), peak_expected])


## The platforms: a set stops at them rather than running through. Measured over the two peak hours
## on every route, so every station of every line is reached at least once: each stop is at a
## platform, it holds for the published dwell, and the next stop is the next station along rather
## than one it skipped.
func _check_platforms() -> void:
	service.reset(PEAK_FROM)
	var dwells := 0
	var off_platform := 0
	var skipped := 0
	var short_holds := 0
	var was_dwelling := {}
	var was_turning := {}
	var previous_index := {}
	var previous_dir := {}
	var served := {}
	# A set already standing at a platform when the hour starts is not a stop that happened during
	# it, so the states are seeded before the first step rather than read as new stops.
	for train in service.trains:
		was_dwelling[String(train["id"])] = int(train["state"]) == TrainService.State.DWELLING
		was_turning[String(train["id"])] = int(train["state"]) == TrainService.State.TURNING
	var steps := int((PEAK_TO + 60.0 - PEAK_FROM) * 60.0 / STEP_S)
	for i in steps:
		service.step(STEP_S)
		for train in service.trains:
			var id := String(train["id"])
			var state := int(train["state"])
			var dir := int(train["dir"])
			var dwelling := state == TrainService.State.DWELLING
			if dwelling and not bool(was_dwelling.get(id, false)):
				dwells += 1
				var route: Dictionary = service.routes[int(train["route"])]
				var index := _platform_at(route, float(train["d"]))
				if index < 0:
					off_platform += 1
				else:
					served[String((route["stations"] as Array)[index]["name"])] = true
					# A set that turned has started the other way, so the stop before it belongs
					# to the trip that ended.
					if previous_index.has(id) and int(previous_dir.get(id, dir)) == dir:
						if index - int(previous_index[id]) != dir:
							skipped += 1
					previous_index[id] = index
					previous_dir[id] = dir
				if float(train["timer"]) < float(route["dwell_s"]) - STEP_S - 0.001:
					short_holds += 1
			# A terminus is not a platform a set dwells at: it is where the set turns, and the
			# turnaround is its stop there. Both count as serving the station.
			var turning := state == TrainService.State.TURNING
			if turning and not bool(was_turning.get(id, false)):
				var route: Dictionary = service.routes[int(train["route"])]
				var stops: Array = route["stations"]
				var index := 0 if int(train["dir"]) < 0 else stops.size() - 1
				served[String((stops[index] as Dictionary)["name"])] = true
			was_turning[id] = turning
			was_dwelling[id] = dwelling
	print("      %d platform stops, %d stations served" % [dwells, served.size()])
	check(dwells > 0, "sets stop at platforms (%d stops over the two peak hours)" % dwells)
	check(off_platform == 0, "every stop is at a platform (%d off a platform)" % off_platform)
	check(skipped == 0, "and the next stop is the next station along, never one skipped (%d skipped)" % skipped)
	check(short_holds == 0, "every stop holds for the published dwell (%d held short)" % short_holds)
	var roster := _roster_size()
	check(served.size() == roster, "and every one of the %d stations is served, at a platform or at a terminus (%d)" % [roster, served.size()])


## Which platform of the route the set is standing at, or -1 when it is between stations.
func _platform_at(route: Dictionary, d: float) -> int:
	var best := -1
	var best_gap := 0.6
	var stops: Array = route["stations"]
	for i in stops.size():
		var gap := absf(float((stops[i] as Dictionary)["m"]) - d)
		if gap < best_gap:
			best_gap = gap
			best = i
	return best


## How many stations the network has, from the published list rather than from the routes.
func _roster_size() -> int:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/metro/station_positions.json"))
	if typeof(parsed) != TYPE_DICTIONARY:
		return 0
	var names := {}
	for line_id in (parsed as Dictionary).get("lines", {}):
		for station in (parsed as Dictionary)["lines"][line_id].get("stations", []):
			names[String(station["name"])] = true
	return names.size()


func _check_depot() -> void:
	var total := service.trains.size()
	var spares := 0
	var fleet: Dictionary = service.fleet.get("lines", {})
	for line in LINES:
		spares += int(fleet.get(line, {}).get("spares", 0))
	service.reset(3.0 * 60.0)
	check(service.standing_sets() == total, "at 03:00 every one of the %d sets stands in the depot" % total)
	check(service.active_sets() == 0, "at 03:00 nothing is in service")
	service.simulate(PEAK_FROM, 9.5 * 60.0)
	var in_service := total - spares
	check(service.active_sets() >= in_service - 6, "by half past nine %d of the %d service sets are out, the rest of the fleet in the yard" % [service.active_sets(), in_service])
	service.reset(23.0 * 60.0 + 50.0)
	service.simulate(23.0 * 60.0 + 50.0, 23.0 * 60.0 + 59.0)
	check(service.standing_sets() < total, "after the last departure the sets are coming back to the depot")
