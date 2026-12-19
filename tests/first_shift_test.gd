extends SceneTree
## A fresh install completes the guided first delivery.
##
## This is the gate's first clause, measured rather than watched: the real scene is built with no
## save on disk, the guide has to be on the road, it has to walk all six of its states in order,
## each one saying what the next move is, and the delivery has to be paid and saved at the end.
## The world is driven the way the game drives it - the vehicle is put at the pickup and at the
## drop because driving is phase 1's subject and not this one, and the load and the hand-over go
## through the same hold the player holds.
##
## The save directory is emptied first, because "a fresh install" is exactly the thing a leftover
## save hides.
##
##   godot --headless --path . --script res://tests/first_shift_test.gd

const HOLD_SLACK_S := 0.4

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
	print("== first shift test")
	# A fresh install: no save, no settings, no accessibility file.
	SaveSystem.clear()
	var settings_path := "user://mashwar_settings.cfg"
	if FileAccess.file_exists(settings_path):
		DirAccess.remove_absolute(settings_path)
	check(not SaveSystem.has_save(), "the run starts with no save on disk")

	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in 10:
		await process_frame

	var onboarding: Onboarding = game.get("onboarding")
	var hud: Hud = game.get("hud")
	var jobs: JobSystem = game.get("jobs")
	var vehicle: Vehicle = game.get("vehicle")
	var state: GameState = game.get("state")
	check(onboarding != null and hud != null and jobs != null and vehicle != null,
		"the scene builds the guide, the overlay and the job")
	if onboarding == null or hud == null or jobs == null or vehicle == null:
		quit(1)
		return

	# 1. The guide is on the road before anything is taken, and it says what to do first.
	check(onboarding.active, "a fresh install starts the guide")
	check(onboarding.step() == "take", "on the first step (%s)" % onboarding.step())
	check(hud.guide_visible(), "and the card is on the screen")
	check(hud.guide_text() == Locale.shared().t("guide.take"), "saying what to do first (%s)" % hud.guide_text())
	check(hud.guide_distance_text() != "", "with how far the shop is (%s)" % hud.guide_distance_text())

	# 2. Take the order: the card moves to the pickup and keeps a distance on it.
	jobs.accept()
	await _settle(2)
	check(onboarding.step() == "to_pickup", "taking the order moves the guide on (%s)" % onboarding.step())
	check(hud.guide_text() == Locale.shared().t("guide.to_pickup"), "to the pickup line")
	var walking: String = hud.guide_distance_text()
	check(walking != "", "and the distance is on it (%s)" % walking)

	# 3. At the shop: the card says to load, and the hold loads it.
	_put_at(vehicle, jobs.pickup_position())
	await _settle(3)
	check(onboarding.step() == "load", "standing at the shop moves it to the load (%s)" % onboarding.step())
	await _hold_until(jobs, JobSystem.State.LOADED)
	check(jobs.state == JobSystem.State.LOADED, "the hold loads the cargo (%d)" % jobs.state)

	# 4. Loaded: the card says to take it to the drop.
	await _settle(2)
	check(onboarding.step() == "to_drop", "loading moves it to the drop (%s)" % onboarding.step())
	check(hud.guide_text() == Locale.shared().t("guide.to_drop"), "to the drop line")

	# 5. At the drop: the card says to hand it over, and the hold hands it over.
	_put_at(vehicle, jobs.drop_position())
	await _settle(3)
	check(onboarding.step() == "hand_over", "standing at the drop moves it to the hand-over (%s)" % onboarding.step())
	var before := state.deliveries
	await _hold_until(jobs, JobSystem.State.LOADED, func() -> bool: return state.deliveries > before)
	check(state.deliveries == before + 1, "the hold hands it over and pays (%d deliveries)" % state.deliveries)

	# 6. Done: the closing line is on the screen, then the card goes away on its own.
	await _settle(2)
	check(onboarding.step() == "done", "the guide ends on the done step (%s)" % onboarding.step())
	check(hud.guide_visible(), "and its closing line is still on the screen")
	check(hud.guide_text() == Locale.shared().t("guide.done"), "which is the line that explains the delivery")
	check(onboarding.seen_steps() == Onboarding.STEPS, "every step was walked, in order (%s)" % str(onboarding.seen_steps()))
	await _wait(Onboarding.DONE_SECONDS + 0.5)
	check(not hud.guide_visible(), "and the card clears itself")
	check(SaveSystem.has_save(), "the delivery is in the save")

	# A second shift is not a first one: the guide does not run again.
	check(not onboarding.active, "the guide is not running after the first delivery")

	print("== first shift test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _settle(frames: int) -> void:
	for i in frames:
		await process_frame


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


## Put the vehicle on a marker, the way the capture and the smoke run do: what is under test here
## is the guide and the delivery, and the driving is phase 1's subject.
func _put_at(vehicle: Vehicle, point: Vector2) -> void:
	vehicle.position = Vector3(point.x, 0.05, point.y)
	vehicle.velocity = Vector3.ZERO


## Hold the interact action until the job reaches `wanted`, the way a finger holds the button.
## Waiting on the state rather than on a wall clock keeps the test honest on a loaded machine,
## where a second of real time is not a second of game time.
func _hold_until(jobs: JobSystem, wanted: int, also: Callable = Callable()) -> void:
	Input.action_press("interact")
	var deadline := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < deadline:
		var done: bool = bool(also.call()) if also.is_valid() else jobs.state == wanted
		if done:
			break
		await physics_frame
	Input.action_release("interact")
	await physics_frame


## Hold the interact action for `seconds` of game time, the way a finger holds the button.
func _hold_interact(seconds: float) -> void:
	Input.action_press("interact")
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
	Input.action_release("interact")
	await process_frame
