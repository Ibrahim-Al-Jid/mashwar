extends SceneTree
## The app being killed mid-job is the thing the save exists for. A child process boots the real
## game, takes a job, loads it, crashes the vehicle and then kills itself with no warning; this
## test reads what the save kept and boots the game again to see what comes back.
##   godot --headless --path . --script res://tests/save_kill_test.gd

const EXPECTED_PATH := "user://kill_expected.json"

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
	print("== save kill test")
	SaveSystem.clear()
	if FileAccess.file_exists(EXPECTED_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(EXPECTED_PATH))

	# A real kill, in another process: SIGKILL runs no notification handler, so anything that
	# survives it was written down before it happened.
	var output := []
	var args := [
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/kill_child.gd",
	]
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	print("[kill] the child process ended with %d" % code)
	check(code != 0, "the child died rather than quitting cleanly (exit %d)" % code)

	if not FileAccess.file_exists(EXPECTED_PATH):
		check(false, "the child wrote down what it was holding before it died")
		print("== save kill test: %d failures" % _failures)
		quit(1)
		return
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED_PATH))
	check(int(expected.get("job_state", 0)) == int(JobSystem.State.LOADED),
		"the child died with a loaded job in hand")

	# What the save itself holds. This is the half the phase 1 box is about: the money and the
	# job are exactly what they were, and so are the load, the tank and the body.
	var saved := SaveSystem.load_game()
	check(not saved.is_empty(), "a save survived the kill")
	check(int(saved.get("job_state", -1)) == int(JobSystem.State.LOADED),
		"the save holds the job as loaded (%d)" % int(saved.get("job_state", -1)))
	var saved_cargo: Dictionary = saved.get("loaded_cargo", {})
	check(not saved_cargo.is_empty(), "the save holds the cargo in the back")
	check(String(saved_cargo.get("id", "")) == String(expected.get("cargo_id", "?")),
		"the same cargo (%s)" % String(saved_cargo.get("id", "")))
	check(absf(float(saved_cargo.get("condition", 1.0)) - float(expected.get("cargo_condition", 0.0))) < 0.001,
		"with the condition the crash left it at (%.2f)" % float(saved_cargo.get("condition", 1.0)))
	var saved_vehicle: Dictionary = saved.get("vehicle", {})
	check(absf(float(saved_vehicle.get("fuel_l", -1.0)) - float(expected.get("fuel_l", -2.0))) < 0.001,
		"the tank as it was (%.2f litres)" % float(saved_vehicle.get("fuel_l", -1.0)))
	check(absf(float(saved_vehicle.get("body_health", -1.0)) - float(expected.get("body_health", -2.0))) < 0.001,
		"the body as it was (%.2f)" % float(saved_vehicle.get("body_health", -1.0)))
	check(absf(float(saved.get("state", {}).get("money", -1.0)) - float(expected.get("money", -2.0))) < 0.001,
		"the money as it was (%.0f EGP)" % float(saved.get("state", {}).get("money", -1.0)))

	# And now the game boots on that save, the way the player's phone would.
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 8:
		await process_frame
	var jobs: JobSystem = game.jobs
	var vehicle: Vehicle = game.vehicle
	check(jobs != null and vehicle != null, "the game boots on the save it was killed on")
	if jobs != null and vehicle != null:
		check(int(jobs.state) == int(JobSystem.State.LOADED), "the job comes back loaded (%s)" % jobs.state_name())
		check(jobs.loaded_cargo != null, "the cargo is in the back")
		if jobs.loaded_cargo != null:
			check(jobs.loaded_cargo.id == String(expected.get("cargo_id", "?")),
				"the same cargo is in the back (%s)" % jobs.loaded_cargo.id)
			check(absf(jobs.loaded_cargo.condition - float(expected.get("cargo_condition", 0.0))) < 0.001,
				"and it is still as damaged as the crash left it (%.2f)" % jobs.loaded_cargo.condition)
		check(absf(vehicle.fuel_l - float(expected.get("fuel_l", -2.0))) < 0.001,
			"the tank comes back as it was (%.2f litres)" % vehicle.fuel_l)
		check(absf(vehicle.body_health - float(expected.get("body_health", -2.0))) < 0.001,
			"the body comes back as it was (%.2f)" % vehicle.body_health)
		check(absf(float(game.state.money) - float(expected.get("money", -2.0))) < 0.001,
			"the money comes back as it was (%.0f EGP)" % float(game.state.money))
		if jobs.current != null:
			check(jobs.current.id == int(expected.get("job_id", -1)), "and it is the same job")
		check(vehicle.load_node() != null, "the load is drawn on the vehicle it came back on")
		# A damaged load that pays full price would make a crash profitable, so the quote has to
		# be the damaged one.
		var quote := Balance.quote(jobs.current.base_fee, jobs.current.distance_m,
			vehicle.spec, jobs.clock - jobs.current.accepted_at, jobs.current.time_limit_s,
			jobs.loaded_cargo.condition if jobs.loaded_cargo != null else 1.0)
		var clean := Balance.quote(jobs.current.base_fee, jobs.current.distance_m,
			vehicle.spec, jobs.clock - jobs.current.accepted_at, jobs.current.time_limit_s, 1.0)
		check(float(quote["net"]) < float(clean["net"]),
			"the damaged load pays less than an undamaged one (%.0f against %.0f EGP)" % [float(quote["net"]), float(clean["net"])])

	SaveSystem.clear()
	if FileAccess.file_exists(EXPECTED_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(EXPECTED_PATH))
	print("== save kill test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
