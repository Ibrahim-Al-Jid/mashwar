extends SceneTree
## Half of the kill test: boots the real game, takes a job, loads it, crashes it, and then kills
## this process the way a phone kills an app: no notification, no last save.
##
## It writes what the game was holding at the moment it died to user://kill_expected.json, and
## tests/save_kill_test.gd reads the save and boots the game again to check that what came back
## is what was there. Run by that test, never on its own.
##   godot --headless --path . --script res://tests/kill_child.gd

const EXPECTED_PATH := "user://kill_expected.json"
const FUEL_LEFT := 4.25
const IMPACT := 9.0

var _game: Node3D
var _frames := 0


func _initialize() -> void:
	SaveSystem.clear()
	_game = load("res://scenes/main.tscn").instantiate()
	root.add_child(_game)


func _process(_delta: float) -> bool:
	_frames += 1
	if _game == null:
		return false
	var jobs: JobSystem = _game.jobs
	var vehicle: Vehicle = _game.vehicle
	if jobs == null or vehicle == null:
		return false
	if _frames > 4000:
		print("FAIL  the kill run never got a job in hand")
		quit(2)
		return true
	if jobs.state == JobSystem.State.NONE:
		jobs.offer()
		return false
	if jobs.state == JobSystem.State.OFFERED:
		if not jobs.accept():
			jobs.offer()
		return false
	if jobs.state == JobSystem.State.ACCEPTED:
		if jobs.load_cargo(jobs.pickup_position()):
			# The cargo is aboard and the game has saved it. Now hurt the load and the body
			# through the game's own collision handler, and burn some fuel.
			vehicle.fuel_l = FUEL_LEFT
			vehicle.emit_signal("collided", IMPACT)
			_kill_after_autosave = 0.0
		return false
	if jobs.state == JobSystem.State.LOADED and _kill_after_autosave >= 0.0:
		_kill_after_autosave += _delta
		# The autosave is five seconds: wait past it so the fuel and the damage are written the
		# way the running game writes them, then die without warning.
		if _kill_after_autosave > main_autosave_window():
			_write_expected(jobs, vehicle)
			print("[kill] dying with %s loaded, condition %.2f, body %.2f, fuel %.2f" % [
				jobs.loaded_cargo.name if jobs.loaded_cargo != null else "nothing",
				jobs.loaded_cargo.condition if jobs.loaded_cargo != null else -1.0,
				vehicle.body_health, vehicle.fuel_l])
			OS.kill(OS.get_process_id())
	return false


var _kill_after_autosave := -1.0


func main_autosave_window() -> float:
	return 6.5


func _write_expected(jobs: JobSystem, vehicle: Vehicle) -> void:
	var file := FileAccess.open(EXPECTED_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"job_state": int(jobs.state),
		"cargo_id": jobs.loaded_cargo.id if jobs.loaded_cargo != null else "",
		"cargo_condition": jobs.loaded_cargo.condition if jobs.loaded_cargo != null else -1.0,
		"fuel_l": vehicle.fuel_l,
		"body_health": vehicle.body_health,
		"money": float(_game.state.money),
		"job_id": jobs.current.id if jobs.current != null else -1,
	}))
	file.close()
