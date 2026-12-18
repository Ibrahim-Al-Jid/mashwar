extends SceneTree
## The on-screen pad is a game's controls, not five rectangles: one size, one gap, one margin, a
## pressed state that shows under the thumb, and a layout that holds on the screens the game ships
## to. Every button is measured in the real scene at three screen sizes.
##
##   godot --headless --path . --script res://tests/touch_pad_test.gd

const SCREENS := [Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(960, 540)]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	Locale.shared().set_language("en")
	print("== touch pad test")
	# The pad is shown on a touchscreen or when asked for: a headless run has neither, so it asks.
	OS.set_environment("MASHWAR_FORCE_TOUCH", "1")
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in 6:
		await process_frame
	var touch: TouchControls = game.get("touch")
	check(touch != null, "the scene builds the pad")
	if touch == null:
		print("== touch pad test: %d failures" % _failures)
		quit(1)
		return
	var root_control := touch.get_node_or_null("Root")
	check(root_control != null, "the pad builds its buttons")
	if root_control == null:
		print("== touch pad test: %d failures" % _failures)
		quit(1)
		return
	var buttons: Array = []
	for child in root_control.get_children():
		buttons.append(child as Button)
	check(buttons.size() == 5, "the pad has five buttons (%d)" % buttons.size())

	var first_size: Vector2 = (buttons[0] as Button).size
	var same := true
	for button in buttons:
		if not (button as Button).size.is_equal_approx(first_size):
			same = false
	check(same, "every button is the same size (%s)" % str(first_size))

	var overlapping := []
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			var a := (buttons[i] as Button).get_global_rect()
			var b := (buttons[j] as Button).get_global_rect()
			if a.intersects(b):
				overlapping.append("%s/%s" % [(buttons[i] as Button).name, (buttons[j] as Button).name])
	check(overlapping.is_empty(), "no two buttons overlap (%s)" % str(overlapping))

	for screen in SCREENS:
		touch.place_for(Vector2(screen))
		await process_frame
		var inside := true
		var even := true
		for button in buttons:
			var rect := (button as Button).get_global_rect()
			if rect.position.x < 0.0 or rect.end.x > float(screen.x) + 0.5 \
					or rect.position.y < 0.0 or rect.end.y > float(screen.y) + 0.5:
				inside = false
		# The five buttons sit on one line, so their tops are the same y.
		var tops := []
		for button in buttons:
			tops.append((button as Button).get_global_rect().position.y)
		for top in tops:
			if absf(float(top) - float(tops[0])) > 0.5:
				even = false
		check(inside, "every button is inside a %dx%d screen" % [screen.x, screen.y])
		check(even, "the buttons sit on one line at %dx%d" % [screen.x, screen.y])

	# The press is visible: the button shrinks under the finger and comes back.
	touch.place_for(Vector2(1280, 720))
	await process_frame
	var accelerate: Button = root_control.get_node("Accelerate")
	touch._press_feel(accelerate, true)
	for i in 8:
		await process_frame
	check(accelerate.scale.x < 0.97, "the button shrinks while it is held (%.2f)" % accelerate.scale.x)
	touch._press_feel(accelerate, false)
	for i in 12:
		await process_frame
	check(is_equal_approx(accelerate.scale.x, 1.0), "and comes back to full size (%.2f)" % accelerate.scale.x)

	print("== touch pad test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
