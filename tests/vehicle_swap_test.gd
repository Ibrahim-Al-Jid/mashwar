extends SceneTree
## A vehicle is not repaired by parking it. This boots the real game, dents the tuk-tuk, takes
## the motorcycle out and comes back, and checks the tuk-tuk is exactly as it was left.
##   godot --headless --path . --script res://tests/vehicle_swap_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== vehicle swap test")
	SaveSystem.clear()
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 8:
		await process_frame

	var tuk: Vehicle = game.vehicle
	check(tuk != null and String(tuk.spec.get("id", "")) == "tuk_tuk", "the game starts on the tuk-tuk")
	if tuk == null:
		_finish()
		return

	# An offer is on screen at boot and it is not a job in hand: the garage has to be able to
	# change the vehicle anyway.
	check(game.jobs.state == JobSystem.State.OFFERED, "a job is on offer when the garage is opened")

	# Dent the tuk-tuk and drain its tank while it is the vehicle in hand, then park it.
	tuk.body_health = 0.62
	tuk.fuel_l = 3.5
	game._on_vehicle_chosen("motorcycle")
	await process_frame
	var bike: Vehicle = game.vehicle
	check(bike != null and String(bike.spec.get("id", "")) == "motorcycle", "the player can change vehicles with an offer on screen")
	check(game.jobs.state != JobSystem.State.ACCEPTED and game.jobs.state != JobSystem.State.LOADED,
		"and no job is left in hand")

	# The motorcycle is the one in hand now, and it has its own body and tank.
	bike.body_health = 0.95
	bike.fuel_l = 7.0

	game._on_vehicle_chosen("tuk_tuk")
	await process_frame
	var back: Vehicle = game.vehicle
	check(String(back.spec.get("id", "")) == "tuk_tuk", "the tuk-tuk comes back out of the yard")
	check(absf(back.body_health - 0.62) < 0.001, "with the dent it was parked with (%.2f)" % back.body_health)
	check(absf(back.fuel_l - 3.5) < 0.001, "and the fuel it was parked with (%.2f litres)" % back.fuel_l)

	game._on_vehicle_chosen("motorcycle")
	await process_frame
	var bike_again: Vehicle = game.vehicle
	check(absf(bike_again.body_health - 0.95) < 0.001, "and the motorcycle keeps its own body (%.2f)" % bike_again.body_health)
	check(absf(bike_again.fuel_l - 7.0) < 0.001, "and its own tank (%.2f litres)" % bike_again.fuel_l)

	# The yard is in the save, so the same thing holds after the app is closed and reopened.
	var saved := SaveSystem.load_game()
	var fleet: Dictionary = saved.get("state", {}).get("fleet", {})
	check(fleet.has("tuk_tuk") and fleet.has("motorcycle"), "both vehicles are written down in the save")
	if fleet.has("tuk_tuk"):
		check(absf(float(fleet["tuk_tuk"].get("body_health", 1.0)) - 0.62) < 0.01,
			"the saved tuk-tuk is still the damaged one (%.2f)" % float(fleet["tuk_tuk"].get("body_health", 1.0)))

	var reopened := GameState.new()
	reopened.from_dict(saved.get("state", {}))
	var fresh := VehicleSpec.make("tuk_tuk")
	reopened.restore_vehicle(fresh)
	check(absf(fresh.body_health - 0.62) < 0.01 and absf(fresh.fuel_l - 3.5) < 0.01,
		"a reopened save hands the same tank and body back (%.2f, %.2f litres)" % [fresh.body_health, fresh.fuel_l])

	SaveSystem.clear()
	_finish()


func _finish() -> void:
	print("== vehicle swap test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
