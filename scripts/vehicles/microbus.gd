class_name Microbus
extends Vehicle
## Heavy: it barely rolls, and it pitches forward under braking because there is a lot of
## van above the wheels.


func _apply_feel(delta: float) -> void:
	var pitch: float = 0.055 if braking and absf(speed) > 1.0 else 0.0
	_body_root.rotation.x = lerpf(_body_root.rotation.x, pitch, 1.0 - exp(-3.0 * delta))
	_body_root.rotation.z = lerpf(_body_root.rotation.z, -steer * float(spec.get("roll", 0.07)), 1.0 - exp(-3.0 * delta))
