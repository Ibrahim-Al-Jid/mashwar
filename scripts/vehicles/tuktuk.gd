class_name Tuktuk
extends Vehicle
## Three wheels and a short wheelbase: it rolls in a turn and the load shifts in the back.


func _apply_feel(delta: float) -> void:
	var ratio: float = clampf(absf(speed) / maxf(_top_speed, 0.1), 0.0, 1.0)
	var roll: float = -steer * float(spec.get("roll", 0.18)) * ratio
	# The load in the back lags the turn, so it leans a moment after the body does.
	_body_root.rotation.z = lerpf(_body_root.rotation.z, roll, 1.0 - exp(-4.0 * delta))
	_body_root.rotation.x = lerpf(_body_root.rotation.x, clampf(-throttle * 0.03 + (0.05 if braking else 0.0), -0.06, 0.08), 1.0 - exp(-5.0 * delta))
