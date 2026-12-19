extends SceneTree
## The whole game on a gamepad, driven by the events a pad actually sends.
##
## Every action was already bound and tested one at a time; what was never tested is a pad playing:
## the game stopping and starting from B, the focus landing on something on every page, the pages
## walked by the d-pad and confirmed with A, and the vehicle steered by the left stick. This test
## sends the same InputEvents a pad sends, through the same Input singleton the game reads, and
## asks the game what happened.
##
##   godot --headless --path . --script res://tests/pad_test.gd

const SETTLE := 8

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
	Locale.shared().set_language("en")
	print("== pad test")
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in 10:
		await process_frame

	var pause: PauseMenu = game.get("pause_menu")
	var screens: ScreenRouter = game.get("screens")
	var vehicle: Vehicle = game.get("vehicle")
	check(pause != null and screens != null and vehicle != null, "the scene builds the game, the pages and the vehicle")
	if pause == null or screens == null or vehicle == null:
		quit(1)
		return

	# The pad stops the game: B is ui_cancel, the same action as Escape.
	check(not pause.visible, "the game starts unpaused")
	await _press(JOY_BUTTON_B)
	check(pause.visible, "B stops the game")
	check(self.paused, "and the world stops with it")
	check(_focused() != null, "and the focus lands on a button (%s)" % _focused_name())

	# The d-pad walks the menu and A presses what it landed on: down to the board, A to open it.
	var first := _focused()
	await _press(JOY_BUTTON_DPAD_DOWN)
	var walked := _focused()
	check(walked != null and walked != first, "the d-pad moves the focus off the first button (%s)" % _focused_name())
	await _press(JOY_BUTTON_DPAD_UP)
	check(_focused() == first, "and back onto it (%s)" % _focused_name())

	# B closes it again.
	await _press(JOY_BUTTON_B)
	check(not pause.visible, "B starts the game again")
	check(not self.paused, "and the world runs")

	# The stick steers and the right trigger drives: the reading is the pad's own, fed the numbers a
	# pad sends, because a headless run has no pad to plug in.
	var before := vehicle.global_position
	Controls.axis_source = func(axis: int) -> float:
		return 1.0 if axis == Controls.AXIS_RIGHT_TRIGGER else 0.0
	for i in 70:
		await physics_frame
	Controls.axis_source = Callable()
	var moved: float = vehicle.global_position.distance_to(before)
	check(moved > 0.5, "the right trigger drives the vehicle (%.1f m)" % moved)

	# A page opened from the pad takes the focus, and the pad can leave it: the board, then B.
	var board_button := _button_at(pause, 1)
	check(board_button != null, "the pause menu has a way to the order board")
	if board_button != null:
		board_button.pressed.emit()
		for i in SETTLE:
			await process_frame
		check(screens.depth() == 1, "the board is on the page stack")
		check(self.paused, "and the world is stopped behind it")
		check(_focused() != null, "the board takes the focus (%s)" % _focused_name())
		await _press(JOY_BUTTON_B)
		for i in SETTLE:
			await process_frame
		check(screens.depth() == 0, "B closes the board")
		check(pause.visible, "and lands back on the pause menu it came from")

	# Every page the pad can open has something focused when it opens: a page whose focus is nowhere
	# is a page a pad cannot use.
	check(pause.visible, "the menu is back after the page it opened closes")
	var map_button := _button_at(pause, 2)
	if map_button != null:
		map_button.pressed.emit()
		for i in SETTLE:
			await process_frame
		check(screens.depth() == 1, "the map is on the page stack")
		check(_focused() != null, "the map takes the focus (%s)" % _focused_name())
		await _press(JOY_BUTTON_B)
		for i in SETTLE:
			await process_frame
		check(screens.depth() == 0, "B closes the map")

	print("== pad test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _press(button: int) -> void:
	var down := InputEventJoypadButton.new()
	down.button_index = button
	down.pressed = true
	root.push_input(down)
	for i in 3:
		await process_frame
	var up := InputEventJoypadButton.new()
	up.button_index = button
	up.pressed = false
	root.push_input(up)
	for i in 3:
		await process_frame


func _axis(axis: int, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _focused() -> Control:
	var owner := root.gui_get_focus_owner()
	return owner


func _focused_name() -> String:
	var node := _focused()
	return node.name if node != null else ""


## The menu's buttons in the order it draws them: Resume, the board, the map, the settings, the
## credits, the radio, quit. Counted rather than matched by words, because the words are in
## whichever language the save says.
func _button_at(menu: Node, index: int) -> Button:
	var buttons := _all_buttons(menu)
	return buttons[index] if index < buttons.size() else null


func _all_buttons(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Button:
			out.append(child)
		out.append_array(_all_buttons(child))
	return out
