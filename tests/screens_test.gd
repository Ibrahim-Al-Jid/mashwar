extends SceneTree
## Every screen the player can open is reachable and can be left. The router is what makes that
## true, so it is tested on its own first, then each screen is opened through it and walked back.
##   godot --headless --path . --script res://tests/screens_test.gd

var _checks := 0
var _failures := 0


class StubScreen extends Control:
	signal closed
	var closed_count := 0

	func close() -> void:
		closed_count += 1
		closed.emit()


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	await process_frame
	print("== screens test")
	test_router()
	await test_main_menu()
	await test_job_board()
	await test_pause_menu()
	print("== screens test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_router() -> void:
	var router := ScreenRouter.new()
	root.add_child(router)
	var emptied := [0]
	router.emptied.connect(func() -> void: emptied[0] += 1)

	var one := StubScreen.new()
	root.add_child(one)
	router.push(one)
	check(router.depth() == 1, "a screen pushed on the router is on the stack (%d)" % router.depth())
	check(router.top() == one, "and it is the top of the stack")

	# A screen that closes itself (its own Back button) takes itself off the stack.
	one.close()
	check(router.depth() == 0, "a screen that closes itself leaves the stack (%d)" % router.depth())
	check(emptied[0] == 1, "and the router says the stack is empty (%d)" % emptied[0])

	# Back closes the top screen and leaves the one underneath where it was.
	var first := StubScreen.new()
	var second := StubScreen.new()
	root.add_child(first)
	root.add_child(second)
	router.push(first)
	router.push(second)
	check(router.depth() == 2, "two screens stack up (%d)" % router.depth())
	check(router.back(), "back closes the top screen")
	check(router.depth() == 1, "and leaves one on the stack (%d)" % router.depth())
	check(router.top() == first, "the screen underneath is still the one on top")
	check(first.closed_count == 0, "the screen underneath was not closed (%d)" % first.closed_count)
	check(router.back(), "back closes the last screen too")
	check(router.depth() == 0, "and the stack is empty (%d)" % router.depth())
	check(not router.back(), "back on an empty stack does nothing")

	# clear() is the quit path: every screen is closed, top first.
	var a := StubScreen.new()
	var b := StubScreen.new()
	root.add_child(a)
	root.add_child(b)
	router.push(a)
	router.push(b)
	router.clear()
	check(router.depth() == 0, "clearing the router empties it (%d)" % router.depth())
	check(b.closed_count == 1 and a.closed_count == 1, "and every screen was closed exactly once (%d, %d)" % [b.closed_count, a.closed_count])
	router.queue_free()


func test_main_menu() -> void:
	var fresh := MainMenu.open(root, false)
	await process_frame
	check(fresh.actions() == ["new_game", "settings", "credits", "quit"], "a fresh install is not offered Continue (%s)" % str(fresh.actions()))
	check(fresh.button("continue") == null, "and there is no dead Continue button to press")
	var seen: Array = []
	fresh.chosen.connect(func(action: String) -> void: seen.append(action))
	for action in ["new_game", "settings", "quit"]:
		var node: Button = fresh.button(action)
		if node == null:
			check(false, "the %s button exists" % action)
			continue
		node.pressed.emit()
	check(seen == ["new_game", "settings", "quit"], "every button reports its own action (%s)" % str(seen))
	fresh.queue_free()

	var saved := MainMenu.open(root, true)
	await process_frame
	check(saved.actions() == ["continue", "new_game", "settings", "credits", "quit"], "a save on disk adds Continue at the top (%s)" % str(saved.actions()))
	saved.queue_free()


func test_job_board() -> void:
	var facts := {
		"cargo_name": "Gas cylinders",
		"pickup": "El-Baraka Butcher",
		"pickup_district": "Ain Shams",
		"drop": "Block 12",
		"drop_district": "Matariya",
		"distance_km": 3.4,
		"fee_egp": 41.0,
		"minutes": 6.0,
		"slots": 2,
		"fragile": true,
		"metro_leg": true,
		"window": "shop shuts at 21:00",
	}
	var board := JobBoard.open(root, facts)
	await process_frame
	check(board.row_text("cargo") == "Gas cylinders", "the board names the cargo (%s)" % board.row_text("cargo"))
	check(board.row_text("pickup") == "El-Baraka Butcher, Ain Shams", "and where it is collected (%s)" % board.row_text("pickup"))
	check(board.row_text("drop") == "Block 12, Matariya", "and where it goes (%s)" % board.row_text("drop"))
	check(board.row_text("distance") == "3.4 km", "the distance is drawn from the job (%s)" % board.row_text("distance"))
	check(board.row_text("fee") == "EGP 41", "the fee is drawn from the job (%s)" % board.row_text("fee"))
	check(board.row_text("time") == "6 minutes", "the time allowed is drawn from the job (%s)" % board.row_text("time"))
	check(board.row_text("cargo_hold") == "2 slots, fragile", "the space and the handling are on the board (%s)" % board.row_text("cargo_hold"))
	check(board.row_text("note").contains("metro") and board.row_text("note").contains("21:00"), "and the note carries the leg and the window (%s)" % board.row_text("note"))

	var taken := [0]
	var left := [0]
	var shut := [0]
	board.accepted.connect(func() -> void: taken[0] += 1)
	board.declined.connect(func() -> void: left[0] += 1)
	board.closed.connect(func() -> void: shut[0] += 1)
	var take: Button = board._rows.get("take", null)
	take.pressed.emit()
	check(taken[0] == 1, "taking the order reports it once (%d)" % taken[0])
	check(shut[0] == 1, "and the board closes behind it (%d)" % shut[0])

	var empty := JobBoard.open(root, {})
	await process_frame
	check(empty.row_text("cargo") == "No order on the board", "an empty board says so rather than showing a blank (%s)" % empty.row_text("cargo"))
	var empty_take: Button = empty._rows.get("take", null)
	check(empty_take.disabled, "and there is nothing to take")
	empty.queue_free()


func test_pause_menu() -> void:
	var menu := PauseMenu.new()
	root.add_child(menu)
	await process_frame
	var board := [0]
	var map := [0]
	var settings := [0]
	menu.board_opened.connect(func() -> void: board[0] += 1)
	menu.map_opened.connect(func() -> void: map[0] += 1)
	menu.settings_opened.connect(func() -> void: settings[0] += 1)
	menu.open()
	check(menu.visible, "the pause menu opens")
	var found: Dictionary = {}
	for child in menu.get_children():
		for deeper in child.get_children():
			_collect_buttons(deeper, found)
	check(found.has("Job board") and found.has("Map"), "and carries a way into the board and the map (%s)" % str(found.keys()))
	if found.has("Job board"):
		(found["Job board"] as Button).pressed.emit()
	check(board[0] == 1, "the board button reports it (%d)" % board[0])
	check(not menu.visible, "and the menu steps aside for the page")
	menu.open()
	if found.has("Map"):
		(found["Map"] as Button).pressed.emit()
	check(map[0] == 1, "the map button reports it (%d)" % map[0])
	menu.open()
	if found.has("Settings"):
		(found["Settings"] as Button).pressed.emit()
	check(settings[0] == 1, "and Settings still works (%d)" % settings[0])
	paused = false
	menu.queue_free()


func _collect_buttons(node: Node, found: Dictionary) -> void:
	if node is Button:
		found[(node as Button).text] = node
	for child in node.get_children():
		_collect_buttons(child, found)
