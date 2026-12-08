class_name ChaseCamera
extends Camera3D
## Follows a vehicle from behind and above, smoothed so a kerb does not shake the view.

const DISTANCE := 7.2
const HEIGHT := 3.4
const LOOK_HEIGHT := 1.2

var target: Node3D
var _look_at_point := Vector3.ZERO


func follow(node: Node3D) -> void:
	target = node
	if target != null:
		_look_at_point = target.global_position + Vector3(0, LOOK_HEIGHT, 0)
		global_position = _desired_position()
		look_at(_look_at_point, Vector3.UP)


func _desired_position() -> Vector3:
	var back: Vector3 = target.global_transform.basis.z * DISTANCE
	return target.global_position + back + Vector3(0, HEIGHT, 0)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	global_position = global_position.lerp(_desired_position(), 1.0 - exp(-9.0 * delta))
	var look_target: Vector3 = target.global_position + Vector3(0, LOOK_HEIGHT, 0) - target.global_transform.basis.z * 4.0
	_look_at_point = _look_at_point.lerp(look_target, 1.0 - exp(-7.0 * delta))
	look_at(_look_at_point, Vector3.UP)
