extends SceneTree
## Fuel, body, the tow and the repair: running dry is possible, and recoverable.
##
##   godot --headless --path . --script res://tests/vehicle_condition_test.gd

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
	print("== vehicle condition test")
	var spec := VehicleSpec.load_one("tuk_tuk")
	var full := float(spec.get("repair_full_egp", 6000.0))
	var capacity := float(spec.get("fuel_capacity_l", 12.0))

	var vehicle := VehicleSpec.make("tuk_tuk")
	root.add_child(vehicle)
	vehicle.position = Vector3.ZERO
	var state := GameState.new()
	state.money = 150.0
	var clock := GameClock.new()

	check(VehicleCondition.trouble(vehicle) == VehicleCondition.Trouble.NONE, "a full tank and a straight body is no trouble")
	check(not VehicleCondition.is_stranded(vehicle), "and it is not stranded")
	check(not bool(VehicleCondition.repair_quote(vehicle)["needed"]), "and there is nothing to repair")

	vehicle.fuel_l = 0.0
	check(VehicleCondition.trouble(vehicle) == VehicleCondition.Trouble.DRY, "an empty tank is a dry vehicle")
	check(VehicleCondition.is_stranded(vehicle), "which cannot drive itself anywhere")
	check(VehicleCondition.destination_for(VehicleCondition.Trouble.DRY) == VehicleCondition.PETROL, "and is taken to a petrol station")

	vehicle.speed = 6.0
	var minutes_before := clock.minutes
	var towed := VehicleCondition.tow(vehicle, state, Vector2(100.0, 50.0), clock)
	check(bool(towed["towed"]), "a dry vehicle is towed")
	check(absf(float(towed["fee"]) - 30.0) < 0.01, "for the plan's %.0f EGP" % float(towed["fee"]))
	check(absf(state.money - 120.0) < 0.01, "which comes off the balance: %.0f left" % state.money)
	check(absf(vehicle.fuel_l - capacity) < 0.01, "and it arrives with a full tank (%.1f of %.1f L)" % [vehicle.fuel_l, capacity])
	var where := vehicle.global_position if vehicle.is_inside_tree() else vehicle.position
	check(where.distance_to(Vector3(100.0, 0.0, 50.0)) < 0.01, "at the station it was taken to")
	check(absf(float(towed["moved_m"]) - Vector2(100.0, 50.0).length()) < 0.01, "having moved %.0f m" % float(towed["moved_m"]))
	check(absf(vehicle.speed) < 0.01, "standing still, not rolling")
	check(absf(clock.minutes - minutes_before - 15.0) < 0.01, "and the clock is %.0f game minutes later" % (clock.minutes - minutes_before))
	check(not VehicleCondition.is_stranded(vehicle), "so it can drive away")

	state.money = 10.0
	vehicle.fuel_l = 0.0
	var broke := VehicleCondition.tow(vehicle, state, Vector2.ZERO, clock)
	check(bool(broke["towed"]), "a broke player is towed anyway")
	check(absf(state.money) < 0.01, "and the balance goes to zero, never below it (%.2f)" % state.money)
	check(bool(broke["short"]), "with short saying the fee was not covered")
	check(absf(vehicle.fuel_l - capacity) < 0.01, "and the tank is still filled")

	vehicle.body_health = 0.0
	state.money = 500.0
	check(VehicleCondition.trouble(vehicle) == VehicleCondition.Trouble.WRECKED, "a body at zero is a wreck")
	check(VehicleCondition.destination_for(VehicleCondition.Trouble.WRECKED) == VehicleCondition.GARAGE, "and it is taken to the garage")
	var wrecked_tow := VehicleCondition.tow(vehicle, state, Vector2.ZERO, clock)
	check(bool(wrecked_tow["towed"]) and not bool(wrecked_tow["refuelled"]), "the tow moves it and does not fill it")
	check(absf(vehicle.body_health) < 0.01, "and a tow is not a repair: the body is still at %.2f" % vehicle.body_health)

	vehicle.body_health = 0.2
	var quote := VehicleCondition.repair_quote(vehicle)
	var tuned := Payout.repair_cost(0.2, spec)
	var phase_one := Balance.repair_cost(0.2, spec)
	check(absf(float(quote["cost"]) - tuned) < 0.01, "a body at 20 percent is quoted %.0f EGP, the tuned curve" % float(quote["cost"]))
	check(absf(phase_one - float(quote["cost"])) < 0.01, "and the HUD's quote is the same number: %.0f EGP" % phase_one)
	check(float(quote["cost"]) > full * 0.8, "and climbs below forty percent: %.0f against the %.0f of a rebuild" % [float(quote["cost"]), full])

	state.money = float(quote["cost"]) + 50.0
	var repaired := VehicleCondition.repair(vehicle, state)
	check(bool(repaired["repaired"]) and not bool(repaired["short"]), "a repair paid in full is not short")
	check(absf(vehicle.body_health - 1.0) < 0.001, "and the body is straight again (%.2f)" % vehicle.body_health)
	check(absf(state.money - 50.0) < 0.01, "leaving %.0f EGP" % state.money)
	var again := VehicleCondition.repair(vehicle, state)
	check(not bool(again["repaired"]) and absf(state.money - 50.0) < 0.01, "a straight body is not billed again")

	vehicle.body_health = 0.0
	var big := VehicleCondition.repair_quote(vehicle)
	state.money = float(big["cost"]) * 0.5
	var half := VehicleCondition.repair(vehicle, state)
	check(bool(half["short"]), "a repair that cannot be paid for is short")
	check(absf(vehicle.body_health - 0.5) < 0.05, "and the body comes back half way (%.2f)" % vehicle.body_health)
	check(absf(state.money) < 0.01, "with the balance spent to zero, never below it (%.2f)" % state.money)

	vehicle.body_health = 1.0
	var lost := VehicleCondition.wear(vehicle, 10.0)
	check(absf(lost - 0.3) < 0.01, "ten clean hours cost %.2f of the body" % lost)
	check(absf(vehicle.body_health - 0.7) < 0.01, "leaving %.2f" % vehicle.body_health)
	check(absf(float(VehicleCondition.repair_quote(vehicle)["cost"]) - Payout.wear_repair_cost(10.0, spec)) < 1.0, "and the bill for it is the wear's own %.0f EGP" % Payout.wear_repair_cost(10.0, spec))

	print("== vehicle condition test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
