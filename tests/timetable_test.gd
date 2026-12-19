extends SceneTree
## The metro timetable against docs/METRO.md: headways by band, first and last trains, and the
## 01:00 to 05:00 shutdown as a state.
##   godot --headless --path . --script res://tests/timetable_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== timetable test")
	var timetable := Timetable.new()
	check(timetable.load_file(), "the timetable data loads")
	check(timetable.line_ids().size() == 3, "three lines run (%d)" % timetable.line_ids().size())

	# First and last trains, from the operator's own published table: every figure below is the
	# one `data/time/metro_service.json` cites a source for, and it is written here as a number
	# so that a change in the data that nothing sourced has to fail this test.
	check(is_equal_approx(timetable.first_minutes("line1"), 315.0), "Line 1's first train is at 05:15")
	check(is_equal_approx(timetable.last_minutes("line1"), 60.0), "Line 1's last train leaves at 01:00")
	check(is_equal_approx(timetable.first_minutes("line2"), 315.0), "Line 2's first train is at 05:15")
	check(is_equal_approx(timetable.first_minutes("line3"), 315.0), "Line 3's first train is at 05:15")
	check(is_equal_approx(timetable.first_minutes("line3", true), 320.0), "Line 3's west leg starts at 05:20")
	check(is_equal_approx(timetable.last_minutes("line3"), 1413.0), "Line 3's last train leaves at 23:33")
	check(is_equal_approx(timetable.last_minutes("line3", true), 1409.0), "Line 3's west leg last train is 23:29")

	# Headways by band, as the operator publishes them: peak 3.5 on Line 1, 2.45 on Line 2, 9 on
	# each Line 3 branch; off-peak 4, 3 and 13. The trunk's 4.5 and 6.5 are not a line headway at
	# all: they are what the two branches make between them where they meet at Kit-Kat, and
	# `tests/train_test.gd` is where that interleave is measured.
	check(is_equal_approx(timetable.headway_minutes("line1", 480.0), 3.5), "Line 1 runs every 3.5 minutes at the peak")
	check(is_equal_approx(timetable.headway_minutes("line1", 720.0), 4.0), "Line 1 runs every 4 minutes off peak")
	check(is_equal_approx(timetable.headway_minutes("line2", 480.0), 2.45), "Line 2 runs every 2.45 minutes at the peak")
	check(is_equal_approx(timetable.headway_minutes("line2", 720.0), 3.0), "Line 2 runs every 3 minutes off peak")
	check(is_equal_approx(timetable.headway_minutes("line3", 480.0), 9.0), "each Line 3 branch runs every 9 minutes at the peak")
	check(is_equal_approx(timetable.headway_minutes("line3", 720.0), 13.0), "and every 13 minutes off peak")
	check(is_equal_approx(timetable.headway_minutes("line3", 480.0, true), 9.0), "the west legs run every 9 minutes at the peak")
	check(is_equal_approx(timetable.headway_minutes("line3", 720.0, true), 13.0), "the west legs run every 13 minutes off peak")
	check(is_equal_approx(2.0 * timetable.headway_minutes("line3", 480.0, true),
		2.0 * timetable.headway_minutes("line3", 480.0)),
		"the two branches carry the same headway, so the trunk gets twice the frequency")
	check(timetable.is_peak(480.0) and timetable.is_peak(1080.0), "both rush hours are peak")
	check(not timetable.is_peak(720.0), "noon is off peak")

	# The shutdown: no service at all between the last train and the first, 01:00 to 05:15.
	for minute in [61.0, 120.0, 240.0, 314.0]:
		check(not timetable.is_system_running(minute), "the system is shut at %02d:%02d" % [int(minute) / 60, int(minute) % 60])
	check(timetable.is_system_running(315.0), "the system is running again at 05:15")
	check(timetable.is_running("line1", 30.0), "Line 1 is still running at 00:30, before its 01:00 last train")
	check(not timetable.is_running("line1", 90.0), "Line 1 is shut at 01:30")
	check(not timetable.is_running("line3", 20.0), "Line 3 is shut at 00:20")
	check(timetable.is_running("line3", 1400.0), "Line 3 is running at 23:20")

	# A full game day of departures, checked against the same table the game runs on.
	var line1 := timetable.departures("line1")
	check(line1.size() > 230, "Line 1 runs about 250 trains a day (%d)" % line1.size())
	check(absf(line1[0] - 315.0) < 0.01, "the first departure of the day is 05:15")
	var spacing := 0
	var inside_shutdown := 0
	for i in range(1, line1.size()):
		var gap := line1[i] - line1[i - 1]
		if gap < -1.0:
			gap += 1440.0
		var at := line1[i - 1]
		if at > 420.0 and at < 540.0:
			spacing = maxi(spacing, int(round(absf(gap - 3.5) * 100.0)))
		if at > 60.5 and at < 314.5:
			inside_shutdown += 1
	check(spacing <= 1, "inside the morning rush every train is 3.5 minutes after the last")
	check(inside_shutdown == 0, "no train leaves between 01:00 and 05:15 (%d)" % inside_shutdown)
	var last := line1[line1.size() - 1]
	check(last <= 60.5 or last >= 1439.0, "the last train of the day is at or before 01:00 (%.0f)" % last)

	# Each Line 3 branch keeps its own list of departures at the branch headway, and the trunk's
	# doubled frequency is what the two of them make where they meet at Kit-Kat, not a third list
	# in this file. So the two lists are the same length here, and `tests/train_test.gd` is where
	# the 4.5 minute interleave between them is measured.
	var line3_west := timetable.departures("line3", true)
	var line3_trunk := timetable.departures("line3")
	check(line3_trunk.size() == line3_west.size(),
		"the two branches each run their own list at the branch headway (%d against %d)" % [line3_trunk.size(), line3_west.size()])

	# The next train, which a station crowd and a HUD both need.
	var wait := timetable.next_departure_in("line1", 480.0)
	check(wait >= 0.0 and wait <= 3.5, "the next Line 1 train is at most a headway away (%.1f min)" % wait)
	check(timetable.next_departure_in("line1", 180.0) < 0.0, "there is no next train at 03:00")
	check(timetable.cars("line1") == 9 and timetable.cars("line2") == 8 and timetable.cars("line3") == 8,
		"the formations are the published ones (9, 8, 8)")

	print("== timetable test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
