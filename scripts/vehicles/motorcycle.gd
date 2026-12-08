class_name Motorcycle
extends Vehicle
## Fast, narrow, and it leans. The lean is the whole point: it is what tells the player
## they are on two wheels and not a small car.


func _apply_feel(delta: float) -> void:
	var ratio: float = clampf(absf(speed) / maxf(_top_speed, 0.1), 0.0, 1.0)
	var target: float = -steer * float(spec.get("lean", 0.42)) * ratio * signf(speed if absf(speed) > 0.1 else 1.0)
	_body_root.rotation.z = lerpf(_body_root.rotation.z, target, 1.0 - exp(-6.0 * delta))
