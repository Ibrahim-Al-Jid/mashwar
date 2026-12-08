extends SceneTree
## What the clock costs. A game day is one real hour, so the systems that follow the hour have to
## be cheap enough that the drain target of 12 percent an hour is spent on drawing, not on
## bookkeeping. This measures the bookkeeping: a full day of frames, and how often the light
## actually recomputes.
##   godot --headless --path . --script res://tests/battery_test.gd

const FRAMES_PER_DAY := 216000
const BUDGET_MS := 4000

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== battery test")
	var clock := GameClock.new()
	clock.set_minutes(0.0)
	var sky := SkyLight.new()
	root.add_child(sky)
	sky.setup(JSON.parse_string(FileAccess.get_file_as_string("res://data/time/sky.json")), clock)
	var density := DensityCurve.new()
	density.load_file()
	var timetable := Timetable.new()
	timetable.load_file()

	var started := Time.get_ticks_msec()
	var half_hours := 0
	var last_half := -1
	var car_total := 0
	for frame in FRAMES_PER_DAY:
		clock.advance(1.0 / 60.0)
		sky.tick(clock)
		# Everything else keys off the half hour, so it is asked 48 times a day, not 216000.
		if clock.half_hour_index() != last_half:
			last_half = clock.half_hour_index()
			half_hours += 1
			car_total += int(density.counts(clock.minutes)["cars"])
			timetable.is_system_running(clock.minutes)
	var elapsed := Time.get_ticks_msec() - started
	print("      a game day of %d frames: clock, sky and the half-hour work in %d ms" % [FRAMES_PER_DAY, elapsed])
	check(elapsed < BUDGET_MS, "a game day of bookkeeping stays under %d ms (%d ms)" % [BUDGET_MS, elapsed])
	check(clock.day <= 1 and clock.minutes > 1435.0, "a game day of frames ends at the end of the day (%s, day %d)" % [clock.clock_text(), clock.day])
	check(sky.updates <= 160, "the light recomputes at most 160 times a day (%d)" % sky.updates)
	check(half_hours >= 47, "the half-hour work happened 48 times (%d)" % half_hours)
	check(car_total > 0, "the curve was read across the day")

	# The street life steps at 5 Hz, not 60: that is the other half of the saving.
	check(is_equal_approx(StreetLife.STEP_SECONDS, 0.2), "traffic steps five times a second (%.2f s)" % StreetLife.STEP_SECONDS)
	check(StreetLife.MAX_STEPS_PER_TICK <= 8, "a slow frame cannot make traffic catch up for ever (%d)" % StreetLife.MAX_STEPS_PER_TICK)

	# A paused clock does no work at all, which is what a backgrounded app must cost.
	var paused := GameClock.new()
	paused.paused = true
	var quiet_start := Time.get_ticks_msec()
	for i in 60000:
		paused.advance(1.0 / 60.0)
	var quiet_ms := Time.get_ticks_msec() - quiet_start
	check(paused.ticks == 0, "a paused clock does not even count its frames (%d)" % paused.ticks)
	print("      60 seconds of a paused clock: %d ms" % quiet_ms)

	sky.free()
	print("== battery test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
