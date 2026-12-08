extends SceneTree
## The same crash in the same place has to cost three different amounts, and fragile cargo
## has to suffer more than sturdy cargo.
##   godot --headless --path . --script res://tests/damage_test.gd

const IMPACT := 14.0
const DISTANCE := 800.0
const BASE_FEE := 70.0

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== damage test")
	var glass := Cargo.from_data({"id": "glass", "name": "Glass", "slots": 2, "weight_kg": 40, "fragile": true})
	var nets := {}
	var repair := {}

	for id in ["motorcycle", "tuk_tuk", "microbus"]:
		var spec := VehicleSpec.load_one(id)
		var cargo := Cargo.from_data(glass.to_dict())
		cargo.take_impact(IMPACT, float(spec.get("fragile_multiplier", 1.0)), float(spec.get("body_strength", 80.0)))
		var quote := Balance.quote(BASE_FEE, DISTANCE, spec, 40.0, 200.0, cargo.condition)
		nets[id] = float(quote["net"])
		repair[id] = Balance.repair_cost(0.5, spec)
		print("      %s: cargo at %.0f%%, pays EGP %.0f, half a body costs EGP %.0f" % [
			id, cargo.condition * 100.0, float(quote["net"]), repair[id]])

	check(nets["motorcycle"] != nets["tuk_tuk"] and nets["tuk_tuk"] != nets["microbus"] and nets["motorcycle"] != nets["microbus"],
		"the same crash pays out three different amounts")
	check(nets["microbus"] > nets["motorcycle"], "the strong body keeps the load worth more than the fragile one")
	check(repair["microbus"] > repair["tuk_tuk"] and repair["tuk_tuk"] > repair["motorcycle"],
		"repairs cost more on the expensive vehicle")

	# Cargo that arrives intact pays the full gross, damaged cargo does not.
	var intact := Balance.quote(BASE_FEE, DISTANCE, VehicleSpec.load_one("tuk_tuk"), 40.0, 200.0, 1.0)
	var damaged := Balance.quote(BASE_FEE, DISTANCE, VehicleSpec.load_one("tuk_tuk"), 40.0, 200.0, 0.5)
	check(float(damaged["net"]) < float(intact["net"]), "damaged cargo pays less than intact cargo")
	check(absf(float(damaged["damage"]) - float(intact["gross"]) * 0.5) < 0.01, "half-ruined cargo costs half the gross")

	# A full load lengthens the microbus's braking by about the planned 15 percent.
	var bus := VehicleSpec.load_one("microbus")
	var empty_rate := float(bus["braking_mps2"])
	var loaded_rate := empty_rate / (1.0 + float(bus["load_brake_distance_penalty"]))
	var extra := (empty_rate / loaded_rate - 1.0) * 100.0
	check(absf(extra - 15.0) < 1.0, "a full microbus brakes %.0f percent further than an empty one" % extra)

	print("== damage test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
