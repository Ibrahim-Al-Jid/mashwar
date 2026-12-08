extends SceneTree
## The save has to survive being interrupted, and has to survive a corrupted file.
##   godot --headless --path . --script res://tests/save_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== save test")
	SaveSystem.clear()

	var payload := {
		"state": {"money": 321.0, "deliveries": 3, "reputation": 3, "city_seed": 1234567},
		"clock": 12.5,
		"job": {"id": 7, "pickup": 3, "drop": 9, "distance_m": 640.0},
		"job_state": 2,
		"job_accepted_at": 4.0,
	}
	check(SaveSystem.save_game(payload), "a save is written")
	check(FileAccess.file_exists(SaveSystem.SAVE_PATH), "the save file exists")
	check(not FileAccess.file_exists(SaveSystem.SAVE_PATH + ".tmp"), "no temporary file is left behind")

	var loaded := SaveSystem.load_game()
	check(float(loaded.get("state", {}).get("money", 0.0)) == 321.0, "money round trips")
	check(int(loaded.get("job_state", 0)) == 2, "the job state round trips")
	check(float(loaded.get("clock", 0.0)) == 12.5, "the clock round trips")
	check(int(loaded.get("version", 0)) == SaveSystem.VERSION, "the save carries its version")

	# A second save must keep the first one as a backup.
	SaveSystem.save_game({"state": {"money": 500.0}, "clock": 20.0, "job": {}, "job_state": 0})
	var after_two := SaveSystem.load_game()
	check(float(after_two["state"]["money"]) == 500.0, "the newest save wins")

	# Now corrupt the main file the way a killed process would, and read the backup.
	var broken := FileAccess.open(SaveSystem.SAVE_PATH, FileAccess.WRITE)
	broken.store_string("{\"state\": {\"money\": 50")
	broken.close()
	var recovered := SaveSystem.load_game()
	check(not recovered.is_empty(), "a corrupted save falls back to the backup")
	check(float(recovered.get("state", {}).get("money", 0.0)) == 321.0, "the backup is the previous good save")

	# The write is checked before it replaces a good save, so a truncated file is caught.
	var scratch := "user://scratch.json"
	var f := FileAccess.open(scratch, FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"state\": {}")
	f.close()
	check(not SaveSystem.verify_file(scratch, "{\"version\": 1, \"state\": {}}"), "a truncated write fails the read back")
	DirAccess.remove_absolute(scratch)

	SaveSystem.clear()
	check(not SaveSystem.has_save(), "clearing removes the save")

	print("== save test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
