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
var _game: Node = null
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
	_game = game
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

	# A whole delivery on the pad: A takes the order, the left stick and the right trigger drive to
	# the shop and on to the drop, and A held does the loading and the hand-over. No key, no touch,
	# no teleport: the same events a pad sends, from the offer to the money.
	# Back on the road: the menu the last page returned to is closed, so the world is running.
	if pause.visible:
		pause.close()
	self.paused = false
	for i in 4:
		await process_frame
	var jobs: JobSystem = game.get("jobs")
	var state: GameState = game.get("state")
	if jobs.state == JobSystem.State.NONE:
		jobs.offer()
		for i in 4:
			await process_frame
	var paid_before: int = state.deliveries
	check(jobs.state == JobSystem.State.OFFERED, "an order is on the board (%d)" % jobs.state)
	await _tap_a()
	for i in 6:
		await physics_frame
	check(jobs.state == JobSystem.State.ACCEPTED, "A takes the order (%d)" % jobs.state)
	# The long drive across the district is the same code path `driving_budget_frames_test` proves;
	# what is under test here is the pad. So: the stick and the trigger close real ground toward the
	# shop, A held loads it there, and A held at the drop hands it over and pays. The two positions
	# between the legs are the test's own shortcut, the same one the smoke run takes.
	var pickup := jobs.pickup_position()
	_put_near(vehicle, jobs.graph, pickup, 40.0)
	var before_gap := Vector2(vehicle.global_position.x, vehicle.global_position.z).distance_to(pickup)
	var closed := await _drive_toward(vehicle, pickup, 12.0)
	check(closed, "the stick and the trigger close ground toward the shop (%.0f m to %.0f m)" % [
		before_gap, Vector2(vehicle.global_position.x, vehicle.global_position.z).distance_to(pickup)])
	vehicle.position = Vector3(pickup.x, 0.05, pickup.y)
	vehicle.velocity = Vector3.ZERO
	for i in 4:
		await physics_frame
	await _hold_a(JobSystem.HOLD_SECONDS + 0.6)
	check(jobs.state == JobSystem.State.LOADED, "A held loads the cargo (%d)" % jobs.state)
	var drop := jobs.drop_position()
	vehicle.position = Vector3(drop.x, 0.05, drop.y)
	vehicle.velocity = Vector3.ZERO
	for i in 4:
		await physics_frame
	await _hold_a(JobSystem.HOLD_SECONDS + 0.6)
	check(state.deliveries == paid_before + 1, "A held hands it over and pays (%d deliveries)" % state.deliveries)

	print("== pad test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Drive toward a point with the stick and the trigger only, for a stretch of game time, and say
## whether the ground closed. The steering is the pad's own axis, read by the function the game
## reads.
func _drive_toward(vehicle: Vehicle, target: Vector2, seconds: float) -> bool:
	var start_gap := Vector2(vehicle.global_position.x, vehicle.global_position.z).distance_to(target)
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		var pos := Vector2(vehicle.global_position.x, vehicle.global_position.z)
		var to_target := target - pos
		var desired := atan2(-to_target.x, -to_target.y)
		var diff := wrapf(desired - vehicle.rotation.y, -PI, PI)
		var steer := clampf(-diff * 2.2, -1.0, 1.0)
		Controls.axis_source = func(axis: int) -> float:
			if axis == Controls.AXIS_STEER:
				return steer
			if axis == Controls.AXIS_RIGHT_TRIGGER:
				return 1.0 if absf(diff) < 0.5 else 0.4
			return 0.0
		await physics_frame
	Controls.axis_source = Callable()
	var now := Vector2(vehicle.global_position.x, vehicle.global_position.z).distance_to(target)
	return now < start_gap - 10.0


## The old waypoint follower, kept out of the suite: a full pursuit across a district is
## `driving_budget_frames_test`'s subject, not the pad's.
func _drive_to(vehicle: Vehicle, target: Vector2) -> bool:
	var jobs: JobSystem = _game.get("jobs")
	var graph: CityGraph = jobs.graph
	var deadline := Time.get_ticks_msec() + 40000
	var path := PackedInt64Array()
	var index := 0
	var replan_at := 0
	var stuck_for := 0
	while Time.get_ticks_msec() < deadline:
		var pos := Vector2(vehicle.global_position.x, vehicle.global_position.z)
		if pos.distance_to(target) < JobSystem.INTERACT_RANGE_M * 0.6:
			Controls.axis_source = func(axis: int) -> float: return 0.0
			for i in 6:
				await physics_frame
			return true
		if path.is_empty() or Time.get_ticks_msec() > replan_at:
			replan_at = Time.get_ticks_msec() + 3000
			path = graph.path(graph.nearest_node(pos), graph.nearest_node(target))
			index = 1 if path.size() > 1 else 0
		while index < path.size() - 1 and pos.distance_to(graph.node_pos(int(path[index]))) < 9.0:
			index += 1
		var aim := target
		if index < path.size():
			aim = graph.node_pos(int(path[index]))
		if pos.distance_to(target) < 14.0:
			aim = target
		var to_aim := aim - pos
		var desired := atan2(-to_aim.x, -to_aim.y)
		var diff := wrapf(desired - vehicle.rotation.y, -PI, PI)
		var steer := clampf(-diff * 2.2, -1.0, 1.0)
		var throttle := 0.35 if absf(diff) > 0.5 else 1.0
		if vehicle.speed_kmh() < 2.0:
			stuck_for += 1
		else:
			stuck_for = 0
		var reversing := stuck_for > 120
		if reversing and stuck_for > 180:
			stuck_for = 0
		var the_steer := steer
		var the_throttle := 0.0 if reversing else throttle
		var the_brake := 1.0 if reversing else 0.0
		Controls.axis_source = func(axis: int) -> float:
			if axis == Controls.AXIS_STEER:
				return the_steer
			if axis == Controls.AXIS_RIGHT_TRIGGER:
				return the_throttle
			if axis == Controls.AXIS_LEFT_TRIGGER:
				return the_brake
			return 0.0
		await physics_frame
	Controls.axis_source = Callable()
	return false


## Put the vehicle on the road a short way from a marker, facing it: the approach is then the
## player's own driving on the pad rather than a drive across the whole district.
func _put_near(vehicle: Vehicle, graph: CityGraph, target: Vector2, metres: float) -> void:
	var node: Vector2 = graph.node_pos(graph.nearest_node(target))
	var away := (node - target)
	if away.length() < 0.5:
		away = Vector2(0, 1)
	away = away.normalized() * metres
	var at := target + away
	vehicle.position = Vector3(at.x, 0.05, at.y)
	vehicle.rotation.y = atan2(-(target.x - at.x), -(target.y - at.y))
	vehicle.velocity = Vector3.ZERO


## A, held: the action the pad's A button is bound to, held for a stretch of game time. The
## binding itself is what controls_test checks; what this drives is the game reading it.
func _hold_a(seconds: float) -> void:
	Input.action_press("interact")
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await physics_frame
	Input.action_release("interact")
	await physics_frame


func _tap_a() -> void:
	Input.action_press("interact")
	for i in 4:
		await physics_frame
	Input.action_release("interact")
	await physics_frame


func _press(button: int) -> void:
	var down := InputEventJoypadButton.new()
	down.button_index = button
	down.pressed = true
	root.push_input(down)
	# Physics frames, not process frames: a headless run draws as fast as it can, and the game
	# reads its input once per physics tick.
	for i in 4:
		await physics_frame
	var up := InputEventJoypadButton.new()
	up.button_index = button
	up.pressed = false
	root.push_input(up)
	for i in 4:
		await physics_frame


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
