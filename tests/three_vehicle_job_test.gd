extends SceneTree
## The phase 2 gate: one job driven end to end in all three vehicles. The same district, the same
## seed, the same state machine: offer, accept, load, deliver, pay.
##   godot --headless --path . --script res://tests/three_vehicle_job_test.gd

const SEED := 1234567

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== three vehicle job test")
	var spec := DistrictSpec.load_file("res://data/districts/ain_shams.json")
	var city := CityGenerator.generate(spec, SEED)

	for id in ["motorcycle", "tuk_tuk", "microbus"]:
		var vehicle_spec := VehicleSpec.load_one(id)
		var jobs := JobSystem.new()
		root.add_child(jobs)
		jobs.setup(city, SEED)
		jobs.set_vehicle(vehicle_spec)

		var job := jobs.offer()
		check(job != null, "%s: a job is offered" % id)
		if job == null:
			continue
		check(jobs.accept(), "%s: it can be accepted" % id)
		# The drive is simulated by the clock: the job is timed, not driven, so the pace is the
		# one the time limits were built for.
		jobs.tick(job.distance_m / JobSystem.CLEAN_PACE_MPS)
		check(jobs.load_cargo(jobs.pickup_position()), "%s: the cargo goes in at the pickup" % id)
		check(jobs.loaded_cargo != null, "%s: the load is in hand" % id)
		if jobs.loaded_cargo != null:
			var payload := float(vehicle_spec.get("payload_kg", 1.0))
			check(jobs.loaded_cargo.weight_kg > 0.0 and jobs.loaded_cargo.weight_kg / payload <= 1.0,
				"%s: the load fits the vehicle's payload (%s, %.0f kg)" % [
					id, jobs.loaded_cargo.id, jobs.loaded_cargo.weight_kg])

		var quote := jobs.deliver(jobs.drop_position(), vehicle_spec)
		check(not quote.is_empty(), "%s: it is delivered at the drop" % id)
		if not quote.is_empty():
			check(float(quote["net"]) > 0.0, "%s: and it pays (%.0f EGP)" % [id, float(quote["net"])])
			check(float(quote["condition"]) > 0.0, "%s: the cargo arrived whole (%.2f)" % [id, float(quote["condition"])])
		check(jobs.state == JobSystem.State.NONE, "%s: the job is finished and the player is free" % id)
		check(jobs.offer() != null, "%s: the next job is offered" % id)
		jobs.queue_free()

	print("== three vehicle job test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
