extends SceneTree
## The phase 1 job loop, at the size the box asks for: twenty generated jobs, each taken,
## carried and paid in a headless run, with the money checked against the payout arithmetic.
##   godot --headless --path . --script res://tests/job_twenty_test.gd

const SEED := 1234567
const JOBS := 20

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== job twenty test")
	var spec := DistrictSpec.load_file("res://data/districts/ain_shams.json")
	var city := CityGenerator.generate(spec, SEED)
	var vehicle := VehicleSpec.load_one("tuk_tuk")
	var jobs := JobSystem.new()
	root.add_child(jobs)
	jobs.setup(city, SEED)
	jobs.set_vehicle(vehicle)

	var state := GameState.new()
	var started := state.money
	var paid := 0
	var expected_total := 0.0
	for i in JOBS:
		var job := jobs.offer()
		if job == null:
			check(false, "job %d was offered" % (i + 1))
			break
		if not jobs.accept():
			check(false, "job %d was accepted" % (i + 1))
			break
		if not jobs.load_cargo(jobs.pickup_position()):
			check(false, "job %d was loaded at the pickup" % (i + 1))
			break
		jobs.tick(job.distance_m / JobSystem.CLEAN_PACE_MPS)
		var quote := jobs.deliver(jobs.drop_position(), vehicle)
		if quote.is_empty():
			check(false, "job %d was delivered at the drop" % (i + 1))
			break
		# The money the player keeps is the quote's net, and the quote's own arithmetic has to
		# add up: gross less the fuel and the damage, plus the time bonus.
		var expected_net := float(quote["gross"]) + float(quote["bonus"]) - float(quote["fuel"]) - float(quote.get("damage", 0.0))
		if absf(float(quote["net"]) - expected_net) > 0.01:
			check(false, "job %d pays what its own parts add up to (%.2f against %.2f)" % [i + 1, float(quote["net"]), expected_net])
			break
		state.add_delivery(quote)
		paid += 1
		expected_total += float(quote["net"])
		# The next offer comes from the same machine the game uses, and a finished job leaves the
		# player free to take one.
		if jobs.state != JobSystem.State.NONE:
			check(false, "job %d left the job system free" % (i + 1))
			break

	check(paid == JOBS, "twenty generated jobs each ran end to end (%d did)" % paid)
	check(absf(state.money - (started + expected_total)) < 0.01,
		"and the money is the sum of what they paid (%.0f EGP over %d deliveries)" % [state.money - started, paid])
	check(state.deliveries == paid, "every one of them was counted (%d)" % state.deliveries)

	print("== job twenty test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
