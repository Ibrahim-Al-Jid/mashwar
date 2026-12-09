extends SceneTree
## The address has a door on the street, and the door is where a day ends. This boots the real
## scene, because the door is drawn by the world and the rest call is in main.gd, and it checks
## the property that matters about the day: it is folded once, so two rests add up to the change
## in the wallet rather than counting a day twice.
##   godot --headless --path . --script res://tests/home_door_test.gd

var _failures := 0
var _main: Node = null
var _saved := ""
var _had_save := false
var _done := false


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	print("== home door test")
	# A fresh game: the address this test rests at has to be the one the game gives, not one a
	# previous run of something else left in the save.
	_had_save = FileAccess.file_exists(SaveSystem.SAVE_PATH)
	if _had_save:
		_saved = FileAccess.get_file_as_string(SaveSystem.SAVE_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.SAVE_PATH))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	if _done or _main == null or not _main.is_node_ready():
		return false
	_done = true
	_checks()
	if _had_save:
		SaveSystem.save_game(JSON.parse_string(_saved))
	elif FileAccess.file_exists(SaveSystem.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.SAVE_PATH))
	if _failures == 0:
		print("== home door test: 0 failures")
	else:
		print("== home door test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
	return true


func _checks() -> void:
	var city: Dictionary = _main.city
	var view: CityView = _main.view
	var graph: CityGraph = city["graph"]
	var homes: Array = city["homes"]
	check(view.home_doors.size() == homes.size(), "every home the graph placed has a door (%d of %d)" % [view.home_doors.size(), homes.size()])
	var outside := 0
	var size: Vector2 = city["size"]
	for node in homes:
		var door: Vector2 = view.home_doors.get(int(node), Vector2.INF)
		if door == Vector2.INF or door.x < 0.0 or door.y < 0.0 or door.x > size.x or door.y > size.y:
			outside += 1
	check(outside == 0, "and every door stands inside the district (%d outside)" % outside)

	var home: Home = _main.home
	check(home != null and home.has_address(), "the player has an address")
	if home == null or not home.has_address():
		return
	var door_pos := home.door_position()
	var nearest := INF
	for node in homes:
		nearest = minf(nearest, door_pos.distance_to(graph.node_pos(int(node))))
	check(nearest < 2.0, "the address's door is on one of the homes the district placed (%.1f m)" % nearest)
	var pos := door_pos
	check(_main._in_home_range(pos), "standing at the door is at the address")
	check(not _main._in_home_range(pos + Vector2(120.0, 120.0)), "and 170 m away is not")

	# The clock stands at the hour the day started: there is no day behind him to end yet.
	var shift: Shift = _main.shift
	var lifetime: Lifetime = _main.lifetime
	var state: GameState = _main.state
	state.money = 1000.0
	var rent := home.rent_for_the_day()
	var before := lifetime.to_dict()
	_main._rest()
	check(absf(state.money - 1000.0) < 0.01, "a rest at the hour the day started takes nothing (%.0f)" % state.money)
	check(lifetime.to_dict() == before, "and folds no day")

	# Four hours played and the same door: the day ends, the rent comes off once, the day is
	# folded once, and the clock stands at the hour a day starts.
	_main.life.clock.advance_minutes(240.0)
	_main._rest()
	check(absf(state.money - (1000.0 - rent)) < 0.01, "the night's rest takes the day's rent once (%.0f of %.0f left)" % [rent, state.money])
	var folded := lifetime.to_dict()
	check(folded != before, "and folds the day into the lifetime")
	check(shift.day == _main.life.clock.day, "and the shift starts on the day the clock shows (%d)" % shift.day)
	check(_main.life.clock.minute_of_day() == int(Shift.WAKE_MINUTES), "at the hour a day starts (%s)" % _main.life.clock.clock_text())
	var screens: Array = []
	for child in _main.get_children():
		if child is DaySummary:
			screens.append(child)
	check(screens.size() == 1, "and the day it ended is on screen (%d summary screens)" % screens.size())
	check(screens.size() == 1 and (screens[0] as DaySummary).lines().size() > 0, "with the day's rows filled in")

	# The same door again, at the instant the new day starts: no second rent, no second fold.
	_main._rest()
	check(absf(state.money - (1000.0 - rent)) < 0.01, "a second rest at that hour takes nothing (%.0f)" % state.money)
	check(lifetime.to_dict() == folded, "and folds nothing a second time")
	var screens_after := 0
	for child in _main.get_children():
		if child is DaySummary:
			screens_after += 1
	check(screens_after == 1, "and a refused rest opens no second summary (%d)" % screens_after)

	# A second day played out and rested again adds exactly its own rent, so two rests add up to
	# the change in the wallet rather than counting a day twice.
	_main.life.clock.advance_minutes(240.0)
	_main._rest()
	check(absf(state.money - (1000.0 - rent * 2.0)) < 0.01, "a second day's rest takes its own rent (%.0f left)" % state.money)
	check(lifetime.to_dict() != folded, "and folds that day as well")
