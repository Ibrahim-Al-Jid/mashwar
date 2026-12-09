extends SceneTree
## The hero models fit the box the vehicle collides with, and the model is what leans.
##
## The spec table decides how big a vehicle is: the box in `vehicle.gd` is built from length_m,
## width_m and height_m, and that box is what the world collides with, what the camera is placed
## from and what the job distances are measured against. The hero model is the same shape made
## visible, so it has to stand inside that box rather than redefine it. Mirrors and bumpers are
## allowed to poke out by a hand's width; the body is not.
##
##   godot --headless --path . --script res://tests/vehicle_model_bounds_test.gd

## What a mirror, a bumper or a handlebar may stick out past the box. Measured on the three
## models: the microbus mirrors and bumpers are the widest at 4.5 cm.
const OVERHANG_M := 0.06
## A tyre rests on the road, so the lowest point of the model is the ground plane, not below it.
const GROUND_TOLERANCE_M := 0.005

var _checks := 0
var _failures := 0
var _ran := false


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== vehicle model bounds test")


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	for id in ["tuk_tuk", "microbus", "motorcycle"]:
		_one(id)

	print("== vehicle model bounds test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _one(id: String) -> void:
	var spec := VehicleSpec.load_one(id)
	var vehicle := VehicleSpec.make(id)
	if vehicle == null:
		check(false, "%s has a vehicle class" % id)
		return
	root.add_child(vehicle)

	var width := float(spec["width_m"])
	var height := float(spec["height_m"])
	var length := float(spec["length_m"])

	# The collision box is the spec, to the millimetre, and the model did not change it.
	var box_shape: CollisionShape3D = null
	for child in vehicle.get_children():
		if child is CollisionShape3D:
			box_shape = child
	check(box_shape != null, "%s collides with a box" % id)
	if box_shape != null:
		var box := box_shape.shape as BoxShape3D
		check(box != null, "%s's collider is a box shape" % id)
		if box != null:
			check(box.size.is_equal_approx(Vector3(width, height, length)),
				"%s collides with the spec box %.2f x %.2f x %.2f, not the model's bounds: %s"
					% [id, width, height, length, box.size])
			check(is_equal_approx(box_shape.position.y, height * 0.5),
				"%s's collider sits half a height up, so its foot is the road: %.3f" % [id, box_shape.position.y])

	var model := vehicle.get_node_or_null("Model") as Node3D
	check(model != null, "%s draws its hero model" % id)
	if model == null:
		return

	var bounds := _bounds_of(model, vehicle)
	var size := bounds.size
	print("      %s model bounds: %.3f x %.3f x %.3f (w x h x l)" % [id, size.x, size.y, size.z])
	check(size.x <= width + OVERHANG_M,
		"%s fits the box across, mirrors included: %.3f <= %.3f" % [id, size.x, width + OVERHANG_M])
	check(size.z <= length + OVERHANG_M,
		"%s fits the box along: %.3f <= %.3f" % [id, size.z, length + OVERHANG_M])
	check(size.y <= height + OVERHANG_M,
		"%s fits the box in height: %.3f <= %.3f" % [id, size.y, height + OVERHANG_M])
	check(bounds.position.y >= -GROUND_TOLERANCE_M and bounds.position.y <= GROUND_TOLERANCE_M,
		"%s rests on the road rather than floating or sinking: %.4f" % [id, bounds.position.y])

	# The wheels are on the root, the body leans: that is the rig, and it is what keeps a tyre on
	# the road while the vehicle rolls through a corner.
	var lean := model.get_node_or_null("Body") as Node3D
	check(lean != null, "%s's rig has a Body to lean" % id)
	if lean != null:
		check(vehicle._body_root == lean, "%s's feel code leans the model's Body, not a placeholder" % id)

	var wheel: Node3D = null
	for child in model.get_children():
		if child is Node3D and String(child.name).begins_with("Wheel"):
			wheel = child
			break
	check(wheel != null, "%s's rig has a wheel on the root" % id)

	if lean != null and wheel != null:
		var wheel_before := wheel.global_rotation.z
		vehicle.speed = 6.0
		vehicle.steer = 1.0
		for i in 8:
			vehicle._apply_feel(0.05)
		check(absf(lean.rotation.z) > 0.001,
			"%s leans when it is steered: Body roll %.4f rad" % [id, lean.rotation.z])
		check(is_equal_approx(wheel.global_rotation.z, wheel_before),
			"%s keeps its wheel flat while the body leans: %.5f" % [id, wheel.global_rotation.z])

	vehicle.queue_free()


## The model's bounds in the vehicle's own frame: the wheels sit on the root, the body under Body,
## so this is every mesh the vehicle draws.
func _bounds_of(model: Node3D, vehicle: Node3D) -> AABB:
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mesh: MeshInstance3D = node
			var local: AABB = mesh.get_aabb()
			var to_vehicle: Transform3D = vehicle.global_transform.affine_inverse() * mesh.global_transform
			var box: AABB = to_vehicle * local
			lo = Vector3(minf(lo.x, box.position.x), minf(lo.y, box.position.y), minf(lo.z, box.position.z))
			hi = Vector3(maxf(hi.x, box.end.x), maxf(hi.y, box.end.y), maxf(hi.z, box.end.z))
		for child in node.get_children():
			stack.append(child)
	return AABB(lo, hi - lo)
