extends SceneTree
## A gamepad has to reach every control the game plays with, and the settings a player changes have
## to survive the next boot. Both are checked here without a pad attached, by asking the InputMap
## what is bound and by pressing the actions the way a pad would.
##   godot --headless --path . --script res://tests/controls_test.gd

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
	print("== controls test")
	Controls.install()
	test_action_map()
	test_reading()
	test_sensitivity()
	test_settings_round_trip()
	test_controls_from_settings()
	print("== controls test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_action_map() -> void:
	for action in Controls.ACTIONS.keys():
		check(InputMap.has_action(action), "the action %s exists in the InputMap" % action)
		var keys := 0
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				keys += 1
		check(keys >= 1, "and a keyboard key is bound to %s (%d)" % [action, keys])
	# Every action has to be reachable on a pad, or the game cannot be played with one.
	check(Controls.pad_reachable().size() == Controls.keyboard_reachable().size(),
		"a pad reaches every action a keyboard does (%d of %d)" % [Controls.pad_reachable().size(), Controls.keyboard_reachable().size()])
	for action in Controls.PAD_BUTTONS.keys():
		var buttons := 0
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				buttons += 1
		check(buttons >= 1, "the pad button for %s is bound (%d)" % [action, buttons])


func test_reading() -> void:
	var idle := Controls.state()
	check(is_zero_approx(idle["throttle"]), "with nothing pressed the throttle is closed (%.2f)" % idle["throttle"])
	check(is_zero_approx(idle["steer"]), "and the wheel is straight (%.2f)" % idle["steer"])
	check(not idle["braking"], "and the brakes are off")
	check(not idle["interact"], "and the hand is empty")

	Input.action_press("drive_accelerate")
	var forward := Controls.state()
	Input.action_release("drive_accelerate")
	check(is_equal_approx(forward["throttle"], 1.0), "the accelerate action opens the throttle (%.2f)" % forward["throttle"])

	Input.action_press("drive_brake")
	var back := Controls.state()
	Input.action_release("drive_brake")
	check(back["braking"], "the brake action puts the brakes on")
	check(back["brake"] > 0.0, "and reads as a strength (%.2f)" % back["brake"])

	Input.action_press("steer_right")
	var right := Controls.state()
	Input.action_release("steer_right")
	check(right["steer"] > 0.5, "the right steer action turns the wheel right (%.2f)" % right["steer"])

	Input.action_press("interact")
	var hand := Controls.state()
	Input.action_release("interact")
	check(hand["interact"], "the interact action reaches the hand")

	Input.action_press("handbrake")
	var held := Controls.state()
	Input.action_release("handbrake")
	check(held["handbrake"], "the handbrake action reaches the brake")
	check(held["braking"], "and counts as braking")


func test_sensitivity() -> void:
	Input.action_press("steer_right")
	var full := Controls.state(1.0, false)
	var soft := Controls.state(0.4, false)
	var flipped := Controls.state(1.0, true)
	Input.action_release("steer_right")
	check(full["steer"] > soft["steer"], "a lower sensitivity turns the wheel less (%.2f against %.2f)" % [soft["steer"], full["steer"]])
	check(is_equal_approx(flipped["steer"], -full["steer"]), "invert turns the same input the other way (%.2f against %.2f)" % [flipped["steer"], full["steer"]])
	# Out of range values are held inside the range the screen offers rather than trusted.
	var over := Controls.state(9.0, false)
	check(absf(over["steer"]) <= 1.0, "a sensitivity past the top is clamped (%.2f)" % over["steer"])


func test_settings_round_trip() -> void:
	var path := "user://controls_test.cfg"
	var store := Settings.new()
	store.path = path
	store.set_quality(Settings.QUALITY_HIGH)
	store.set_input_mode("gamepad")
	store.set_steer_sensitivity(0.75)
	store.set_invert_steering(true)
	store.set_vibration(false)
	store.write(path)

	var back := Settings.new()
	back.read(path)
	check(back.quality == Settings.QUALITY_HIGH, "the quality tier survives a restart (%d)" % back.quality)
	check(back.quality_name() == "High", "and reads back as its name (%s)" % back.quality_name())
	check(back.input_mode == "gamepad", "the control mode survives a restart (%s)" % back.input_mode)
	check(is_equal_approx(back.steer_sensitivity, 0.75), "the steering sensitivity survives a restart (%.2f)" % back.steer_sensitivity)
	check(back.invert_steering, "the invert toggle survives a restart")
	check(not back.vibration, "and the vibration toggle survives a restart")

	# An unknown value is not a fifth tier or a fourth control mode: it lands on the default.
	back.set_quality(99)
	check(back.quality == Settings.QUALITY_AUTO, "an unknown quality tier falls back to auto (%d)" % back.quality)
	back.set_input_mode("nonsense")
	check(back.input_mode == "auto", "an unknown control mode falls back to auto (%s)" % back.input_mode)
	back.set_steer_sensitivity(9.0)
	check(is_equal_approx(back.steer_sensitivity, Controls.MAX_SENSITIVITY), "a sensitivity past the top is held at the top (%.2f)" % back.steer_sensitivity)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_controls_from_settings() -> void:
	var store := Settings.new()
	store.set_steer_sensitivity(0.5)
	store.set_invert_steering(true)
	Input.action_press("steer_right")
	var from_store := store.controls()
	var plain := Controls.state()
	Input.action_release("steer_right")
	check(from_store["steer"] < 0.0, "the store's invert turns a right press into a left turn (%.2f)" % from_store["steer"])
	check(plain["steer"] > 0.0, "and the same press without it goes right (%.2f)" % plain["steer"])
	check(Controls.wants_touch_pad("touch"), "the touch mode always draws the on-screen pad")
	check(not Controls.wants_touch_pad("gamepad"), "the gamepad mode never draws it")
	check(Controls.wants_touch_pad("auto") == Input.get_connected_joypads().is_empty(),
		"and auto draws it only when no pad is connected")
