extends SceneTree
## Builds the hero vehicles from primitives at the proportions in `data/vehicle_specs.json`. 6.3.
##
##   godot --headless --path . --script res://scripts/dev/build_vehicles.gd
##
## The rig every hero vehicle shares, which the second one has to follow too:
##
##   TukTuk (root, pivot on the ground between the wheels)
##     Body          everything that leans: chassis, cab, canopy, glass, lights, seat
##     Wheel_F       one node per wheel, origin at the wheel's centre, tyre on the ground
##     Wheel_RL
##     Wheel_RR
##
## The wheels are children of the root, not of Body, because Body is what rolls and pitches with
## the suspension: a wheel parented to it would lift off the road every time the vehicle leaned.
## The vehicle code moves each wheel down by the suspension travel and the body with it, so the
## tyre stays on the ground while the body settles. Wheel radius is the rest height: a wheel's
## origin sits at y = radius, and the travel is applied downwards from there.

const OUT := "res://assets/models/vehicles/hero"
const WHEEL_RADIUS := 0.24
## Four colours, because the conventions allow four materials a model and a fifth would be spent on a
## shade nobody sees at the distance a tuk-tuk is looked at.
const TRIM := Color(0.13, 0.14, 0.15)
const GLASS := Color(0.62, 0.70, 0.74)
const METAL := Color(0.72, 0.73, 0.75)

var _materials := {}


func _initialize() -> void:
	_save("tuk_tuk", _tuk_tuk())
	quit(0)


## 2.70 long, 1.40 wide, 1.75 tall, front at -Z, one front wheel and two at the back.
func _tuk_tuk() -> Node3D:
	var body_colour := Color("#3f7d4f")
	var root := Node3D.new()
	root.name = "TukTuk"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	# chassis and floor
	_box(body, Vector3(1.30, 0.10, 2.45), Vector3(0, 0.42, 0), TRIM, "chassis")
	# cab: the front cabin the driver sits in
	_box(body, Vector3(1.28, 0.85, 0.95), Vector3(0, 0.90, -0.72), body_colour, "cab")
	_box(body, Vector3(1.20, 0.40, 0.06), Vector3(0, 1.22, -1.18), GLASS, "windscreen")
	_box(body, Vector3(0.06, 0.42, 0.70), Vector3(0.64, 1.20, -0.72), GLASS, "side_glass_r")
	_box(body, Vector3(0.06, 0.42, 0.70), Vector3(-0.64, 1.20, -0.72), GLASS, "side_glass_l")
	# the passenger box behind the driver, with the canopy over both
	_box(body, Vector3(1.34, 0.95, 1.30), Vector3(0, 0.95, 0.52), body_colour, "cabin")
	_box(body, Vector3(1.36, 0.06, 2.30), Vector3(0, 1.72, -0.10), TRIM, "canopy")
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.05, 0.55, 2.30), Vector3(0.66 * side, 1.42, -0.10), TRIM,
			"canopy_side_%s" % ("r" if side > 0 else "l"))
	_box(body, Vector3(1.30, 0.55, 0.05), Vector3(0, 1.42, 1.16), TRIM, "canopy_back")
	# seat, lamp, mirrors, bumper
	_box(body, Vector3(1.10, 0.18, 0.50), Vector3(0, 0.60, -0.45), TRIM, "seat")
	_box(body, Vector3(1.10, 0.42, 0.14), Vector3(0, 0.80, -0.20), TRIM, "seat_back")
	_cylinder(body, 0.11, 0.10, Vector3(0, 0.95, -1.24), 12, METAL, "headlight", Vector3(90, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.05, 0.16, 0.10), Vector3(0.60 * side, 1.42, -0.95), METAL,
			"mirror_%s" % ("r" if side > 0 else "l"))
	_box(body, Vector3(1.30, 0.12, 0.10), Vector3(0, 0.52, -1.30), TRIM, "bumper_front")
	_box(body, Vector3(1.30, 0.12, 0.10), Vector3(0, 0.52, 1.28), TRIM, "bumper_back")

	# the wheels: children of the root, origin at the centre, tyre touching the ground
	_wheel(root, "Wheel_F", Vector3(0, WHEEL_RADIUS, -1.05))
	_wheel(root, "Wheel_RL", Vector3(-0.62, WHEEL_RADIUS, 0.95))
	_wheel(root, "Wheel_RR", Vector3(0.62, WHEEL_RADIUS, 0.95))
	return root


func _wheel(root: Node3D, name: String, at: Vector3) -> void:
	var wheel := Node3D.new()
	wheel.name = name
	wheel.position = at
	root.add_child(wheel)
	_cylinder(wheel, WHEEL_RADIUS, 0.13, Vector3.ZERO, 20, TRIM, "tyre", Vector3(0, 0, 90))
	_cylinder(wheel, WHEEL_RADIUS * 0.55, 0.14, Vector3.ZERO, 12, METAL, "hub", Vector3(0, 0, 90))


func _box(parent: Node3D, size: Vector3, at: Vector3, colour: Color, name: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(colour)
	_add(parent, mesh, at, name)


func _cylinder(parent: Node3D, radius: float, height: float, at: Vector3, segments: int,
		colour: Color, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = _mat(colour)
	_add(parent, mesh, at, name, rotate_degrees)


func _add(parent: Node3D, mesh: Mesh, at: Vector3, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.position = at
	instance.rotation_degrees = rotate_degrees
	parent.add_child(instance)


## One material per colour, shared, so the model spends its four allowed materials on four colours.
func _mat(colour: Color) -> StandardMaterial3D:
	if _materials.has(colour):
		return _materials[colour]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.55
	_materials[colour] = mat
	return mat


func _save(name: String, root: Node3D) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	var path := "%s/%s.glb" % [OUT, name]
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("[build] %s -> %s (%s)" % [name, path, "ok" if err == OK else "error %d" % err])
	root.free()
