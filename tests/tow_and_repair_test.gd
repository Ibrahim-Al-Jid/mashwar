extends SceneTree
## The two call sites the condition rules need from the world: a bent body paid for at the
## workshop, and a vehicle that cannot be driven taken to the place that fixes it. Both live in
## main.gd, so this boots the real scene and drives them the way a player's hold and the frame
## step do.
##   godot --headless --path . --script res://tests/tow_and_repair_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


var _main: Node = null
var _saved := ""
var _had_save := false
var _done := false


func _initialize() -> void:
	print("== tow and repair test")
	# The scene writes the same save a player has, so it is put back exactly as it was.
	_had_save = FileAccess.file_exists(SaveSystem.SAVE_PATH)
	if _had_save:
		_saved = FileAccess.get_file_as_string(SaveSystem.SAVE_PATH)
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
		print("== tow and repair test: 0 failures")
	else:
		print("== tow and repair test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
	return true


func _checks() -> void:
	var city: Dictionary = _main.city
	check(city.has("garage") and city.has("petrol"), "the city has a workshop and a petrol station")
	if not (city.has("garage") and city.has("petrol")):
		return
	var vehicle: Vehicle = _main.vehicle
	var state: GameState = _main.state
	var graph: CityGraph = _main.jobs.graph
	var garage := graph.node_pos(int(city["garage"]["node"]))
	var petrol := graph.node_pos(int(city["petrol"]["node"]))

	# A bent body at the workshop, key held.
	vehicle.position = Vector3(garage.x, 0.05, garage.y)
	vehicle.body_health = 0.5
	state.money = 5000.0
	_main._autodrive = true
	_main._interact_was_down = true
	_main._hold = 0.0
	_main._interact(JobSystem.HOLD_SECONDS + 0.1)
	check(absf(vehicle.body_health - 1.0) < 0.001, "holding at the workshop puts the body right (%.2f)" % vehicle.body_health)
	check(state.money < 5000.0, "and the bill comes off the wallet (%.0f left)" % state.money)

	# A dry tank out on the street: the frame step takes it to a pump and charges the fee.
	vehicle.position = Vector3(petrol.x + 400.0, 0.05, petrol.y + 400.0)
	vehicle.fuel_l = 0.0
	state.money = 5000.0
	var stopped := Vector2(vehicle.position.x, vehicle.position.z)
	_main._towed_if_stranded()
	var now := Vector2(vehicle.position.x, vehicle.position.z)
	check(now.distance_to(petrol) < 12.0, "a dry tank is towed to the petrol station (%.0f m from it)" % now.distance_to(petrol))
	check(vehicle.fuel_l > 0.0, "and filled there")
	check(now.distance_to(stopped) > 100.0, "from where it stopped (%.0f m)" % now.distance_to(stopped))
	check(state.money < 5000.0, "and the tow fee came off the wallet (%.0f left)" % state.money)

	# A wreck goes to the workshop instead, and being moved does not repair it.
	vehicle.position = Vector3(petrol.x + 400.0, 0.05, petrol.y + 400.0)
	vehicle.body_health = 0.0
	state.money = 5000.0
	_main._towed_if_stranded()
	var wrecked_at := Vector2(vehicle.position.x, vehicle.position.z)
	check(wrecked_at.distance_to(garage) < 12.0, "a wreck is towed to the workshop (%.0f m from it)" % wrecked_at.distance_to(garage))
	check(vehicle.body_health < 0.001, "and the tow does not repair it (%.2f)" % vehicle.body_health)

	# Already at the place that fixes it: no tow, no fee.
	vehicle.position = Vector3(garage.x, 0.05, garage.y)
	state.money = 5000.0
	_main._towed_if_stranded()
	check(absf(state.money - 5000.0) < 0.01, "a wreck already at the workshop is not towed (%.0f left)" % state.money)

	if _failures == 0:
		print("== tow and repair test: 0 failures")
	else:
		print("== tow and repair test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
