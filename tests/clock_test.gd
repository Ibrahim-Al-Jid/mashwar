extends SceneTree
## The day: one real hour long, both modes, and a clock that comes back the way it was saved.
##   godot --headless --path . --script res://tests/clock_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== clock test")

	# One game day is one real hour, at 60 frames a second for that hour.
	var clock := GameClock.new()
	clock.set_minutes(0.0)
	var frames := 0
	while clock.day == 0 and frames < 400000:
		clock.advance(1.0 / 60.0)
		frames += 1
	check(frames >= 215990 and frames <= 216010,
		"a game day takes 3600 real seconds at 60 fps (%d frames)" % frames)

	# A game hour is two and a half real minutes.
	var hour_clock := GameClock.new()
	hour_clock.set_minutes(420.0)
	var steps := 0
	while hour_clock.minutes < 480.0 and steps < 100000:
		hour_clock.advance(1.0 / 60.0)
		steps += 1
	check(steps >= 8999 and steps <= 9001, "a game hour is 150 real seconds (%d frames at 60 fps)" % steps)

	var text := GameClock.new()
	text.set_minutes(420.0)
	check(text.clock_text() == "07:00", "420 minutes reads as 07:00 (%s)" % text.clock_text())
	check(text.hour() == 7 and text.minute() == 0, "hour and minute come out of the minutes")
	text.set_minutes(795.0)
	check(text.clock_text() == "13:15", "795 minutes reads as 13:15 (%s)" % text.clock_text())
	check(text.half_hour_index() == 26, "795 minutes is half hour 26 (%d)" % text.half_hour_index())

	# An hour signal fires once per game hour, so a whole day is 24 of them.
	var counted := GameClock.new()
	counted.set_minutes(0.0)
	var hours_seen := [0]
	counted.hour_changed.connect(func(_hour): hours_seen[0] += 1)
	for i in 21600:
		counted.advance(1.0 / 6.0)
	check(hours_seen[0] == 24, "the hour signal fires 24 times in a day (%d)" % hours_seen[0])

	# The device mode reads the phone's clock instead of integrating its own.
	var device := GameClock.new()
	device.device_minutes_override = 8.0 * 60.0 + 15.0
	device.set_mode(GameClock.Mode.DEVICE)
	check(device.clock_text() == "08:15", "device mode starts at the device's time (%s)" % device.clock_text())
	device.advance(300.0)
	check(device.clock_text() == "08:15", "device mode does not integrate its own minutes (%s)" % device.clock_text())
	device.device_minutes_override = 8.0 * 60.0 + 40.0
	device.advance(1.0 / 60.0)
	check(device.clock_text() == "08:40", "device mode follows the device when it changes (%s)" % device.clock_text())
	check(device.mode_name() == "device", "the mode has a name for the save (%s)" % device.mode_name())
	check(device.toggle_mode() == GameClock.Mode.GAME, "the mode can be switched back")

	# A paused clock does not move: this is what the app being in the background does.
	var paused := GameClock.new()
	paused.set_minutes(600.0)
	paused.paused = true
	paused.advance(600.0)
	check(is_equal_approx(paused.minutes, 600.0), "a paused clock does not advance")

	# Save and resume, in both modes.
	SaveSystem.clear()
	var game_mode := GameClock.new()
	game_mode.set_minutes(1090.0)
	game_mode.day = 3
	check(SaveSystem.save_game({"day_clock": game_mode.to_dict()}), "the clock is written into a save")
	var resumed := GameClock.new()
	resumed.from_dict(SaveSystem.load_game().get("day_clock", {}))
	check(resumed.clock_text() == "18:10", "the game clock resumes where it was (%s)" % resumed.clock_text())
	check(resumed.day == 3, "the day count resumes (%d)" % resumed.day)
	check(resumed.mode_name() == "game", "the game mode resumes (%s)" % resumed.mode_name())

	var device_saved := GameClock.new()
	device_saved.device_minutes_override = 22.0 * 60.0 + 5.0
	device_saved.set_mode(GameClock.Mode.DEVICE)
	check(SaveSystem.save_game({"day_clock": device_saved.to_dict()}), "a device mode clock is written into a save")
	var device_resumed := GameClock.new()
	device_resumed.device_minutes_override = 22.0 * 60.0 + 5.0
	device_resumed.from_dict(SaveSystem.load_game().get("day_clock", {}))
	check(device_resumed.mode_name() == "device", "the device mode is saved, not just the minutes")
	check(device_resumed.clock_text() == "22:05", "the device clock resumes at the device's time (%s)" % device_resumed.clock_text())

	# A save written before the clock existed must not move the clock backwards.
	var legacy := GameClock.new()
	legacy.set_minutes(480.0)
	legacy.from_dict({})
	check(is_equal_approx(legacy.minutes, 480.0), "a save with no clock leaves the clock alone")

	SaveSystem.clear()
	print("== clock test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
