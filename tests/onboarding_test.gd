extends SceneTree
## The guided first shift, walked end to end on a real job: offered, accepted, driven to, loaded,
## driven on, handed over. The guide watches the job rather than driving it, so the test drives the
## job and asks the guide what it said at each point.
##   godot --headless --path . --script res://tests/onboarding_test.gd

const SEED := 1234567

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
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	await process_frame
	print("== onboarding test")
	await test_first_shift()
	await test_not_the_first_shift()
	print("== onboarding test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_first_shift() -> void:
	var spec := DistrictSpec.load_file("res://data/districts/ain_shams.json")
	var city := CityGenerator.generate(spec, SEED)
	var vehicle_spec := VehicleSpec.load_one("tuk_tuk")
	var jobs := JobSystem.new()
	jobs.setup(city, SEED)
	jobs.set_vehicle(vehicle_spec)
	var job := jobs.offer()
	check(job != null, "a job is on offer at the start of the first shift")

	var vehicle := Node3D.new()
	vehicle.position = Vector3(jobs.pickup_position().x, 0.0, jobs.pickup_position().y)
	root.add_child(vehicle)
	var guide := Onboarding.attach(root, jobs, null, vehicle, true)
	await process_frame
	check(guide.active, "the guide runs on a first shift")
	check(guide.step() == "take", "it starts by telling the player to take the order (%s)" % guide.step())
	check(guide.prompt().contains("press E"), "and the line names the key (%s)" % guide.prompt())

	var finished := [0]
	guide.finished.connect(func() -> void: finished[0] += 1)

	check(jobs.accept(), "the order is taken")
	check(guide.step() == "to_pickup", "and the guide moves to the pickup (%s)" % guide.step())

	# Standing at the shop: the guide reads the place, not the job state, for this one.
	await process_frame
	check(guide.step() == "load", "standing at the shop it asks for the cargo (%s)" % guide.step())
	check(jobs.load_cargo(jobs.pickup_position()), "the cargo is loaded")
	check(guide.step() == "to_drop", "and the guide moves to the drop (%s)" % guide.step())

	vehicle.position = Vector3(jobs.drop_position().x, 0.0, jobs.drop_position().y)
	await process_frame
	check(guide.step() == "hand_over", "at the drop it asks for the hand over (%s)" % guide.step())
	var quote := jobs.deliver(jobs.drop_position(), vehicle_spec)
	check(not quote.is_empty(), "the delivery completes")
	check(guide.step() == "done", "and the guide ends on the delivery itself (%s)" % guide.step())
	check(finished[0] == 1, "it says it has finished once (%d)" % finished[0])
	check(guide.seen_steps() == Onboarding.STEPS, "every step was walked in order (%s)" % str(guide.seen_steps()))
	check(not guide.active, "and it switches itself off afterwards")
	guide.queue_free()
	vehicle.queue_free()


func test_not_the_first_shift() -> void:
	var spec := DistrictSpec.load_file("res://data/districts/ain_shams.json")
	var city := CityGenerator.generate(spec, SEED)
	var jobs := JobSystem.new()
	jobs.setup(city, SEED)
	jobs.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	jobs.offer()
	var vehicle := Node3D.new()
	root.add_child(vehicle)
	var guide := Onboarding.attach(root, jobs, null, vehicle, false)
	await process_frame
	check(not guide.active, "a player who has delivered before is not walked through it again")
	check(guide.seen_steps().is_empty(), "and no step is shown (%s)" % str(guide.seen_steps()))
	jobs.accept()
	check(guide.seen_steps().is_empty(), "accepting a job does not start it (%s)" % str(guide.seen_steps()))
	guide.queue_free()
	vehicle.queue_free()
