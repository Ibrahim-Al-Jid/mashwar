extends SceneTree
## The camera must not end up inside a wall when the vehicle reverses into one.
##   godot --headless --path . --script res://tests/camera_test.gd

var _failures := 0
var _root: Node3D
var _vehicle: Node3D
var _camera: ChaseCamera


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== camera test")
	_root = Node3D.new()
	root.add_child(_root)

	# No wall yet: the camera should sit the full distance behind.
	_vehicle = Node3D.new()
	_vehicle.position = Vector3.ZERO
	_root.add_child(_vehicle)

	_camera = ChaseCamera.new()
	_root.add_child(_camera)
	_camera.follow(_vehicle)
	for i in 60:
		await physics_frame
	var open_position: Vector3 = _camera.global_position
	check(open_position.z > 6.0, "with nothing behind, the camera sits the full distance back (z %.1f)" % open_position.z)

	# Now a wall one metre behind the vehicle, tall and wide.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 6, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 3, 2.0)
	_root.add_child(wall)

	# The same camera with the wall between it and where it wants to be.
	for i in 90:
		await physics_frame
	check(_camera.global_position.z < 2.0, "the camera stops short of the wall (z %.2f, wall face at 1.5)" % _camera.global_position.z)
	check(_camera.global_position.y > 2.4, "with no room behind it climbs over instead of sitting in the wall (y %.1f)" % _camera.global_position.y)

	print("== camera test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
