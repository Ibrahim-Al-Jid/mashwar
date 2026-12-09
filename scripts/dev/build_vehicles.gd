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


## 2.70 long, 1.36 wide, 1.73 tall, front at -Z, from the proportions in the Cairo reference
## photograph recorded in CREDITS.md: a rounded nose carrying a single steered wheel, a raked
## windscreen filling the front, a thin roof running the whole length, open sides with a low sill,
## and a closed, squared back over the rear wheels.
func _tuk_tuk() -> Node3D:
	var body_colour := Color("#3f7d4f")
	var root := Node3D.new()
	root.name = "TukTuk"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	# floor and the low sill the open sides sit on
	_box(body, Vector3(1.24, 0.08, 2.30), Vector3(0, 0.42, 0.0), TRIM, "floor")
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.06, 0.30, 2.10), Vector3(0.61 * side, 0.57, 0.05), body_colour,
			"sill_%s" % ("r" if side > 0.0 else "l"))
	# the nose: a lower dark cowl, the painted panel above it, and a chamfer that rounds it off
	_box(body, Vector3(1.20, 0.44, 0.42), Vector3(0, 0.62, -1.08), TRIM, "cowl")
	_box(body, Vector3(1.16, 0.36, 0.34), Vector3(0, 1.00, -1.06), body_colour, "nose_panel")
	_box(body, Vector3(1.06, 0.26, 0.16), Vector3(0, 0.74, -1.28), TRIM, "nose_cap")
	_box(body, Vector3(1.10, 0.10, 0.30), Vector3(0, 1.19, -1.02), TRIM, "cowl_top")
	# the windscreen, raked back, between two A-pillars
	_box(body, Vector3(1.08, 0.60, 0.04), Vector3(0, 1.30, -1.02), GLASS, "windscreen", Vector3(12, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.05, 0.66, 0.05), Vector3(0.55 * side, 1.29, -1.02), TRIM,
			"a_pillar_%s" % ("r" if side > 0.0 else "l"))
	# roof, carried the whole length, on the A-pillars and two thin rear posts
	_box(body, Vector3(1.30, 0.05, 2.44), Vector3(0, 1.70, -0.06), body_colour, "roof")
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.06, 0.64, 0.06), Vector3(0.60 * side, 1.36, 1.10), TRIM,
			"rear_post_%s" % ("r" if side > 0.0 else "l"))
	# the closed back over the rear wheels
	_box(body, Vector3(1.26, 0.80, 0.06), Vector3(0, 1.08, 1.26), body_colour, "back_panel")
	_box(body, Vector3(1.24, 0.26, 0.10), Vector3(0, 0.58, 1.28), TRIM, "back_lower")
	# dash, driver's seat, and the bench behind it
	_box(body, Vector3(1.08, 0.12, 0.26), Vector3(0, 0.92, -0.88), TRIM, "dash")
	_box(body, Vector3(0.56, 0.10, 0.44), Vector3(0, 0.62, -0.56), TRIM, "driver_seat")
	_box(body, Vector3(0.56, 0.42, 0.10), Vector3(0, 0.85, -0.34), TRIM, "driver_back")
	_box(body, Vector3(1.10, 0.12, 0.55), Vector3(0, 0.60, 0.70), TRIM, "bench")
	_box(body, Vector3(1.10, 0.40, 0.10), Vector3(0, 0.82, 0.99), TRIM, "bench_back")
	# lamp and mirrors
	_cylinder(body, 0.09, 0.10, Vector3(0, 0.72, -1.30), 12, METAL, "headlight", Vector3(90, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.04, 0.14, 0.09), Vector3(0.62 * side, 1.28, -1.04), METAL,
			"mirror_%s" % ("r" if side > 0.0 else "l"))

	# wheels: children of the root, origin at the centre, tyre on the ground, set inside the body
	_wheel(root, "Wheel_F", Vector3(0.0, 0.26, -1.06), 0.26, 0.10)
	_wheel(root, "Wheel_RL", Vector3(-0.52, 0.28, 0.88), 0.28, 0.14)
	_wheel(root, "Wheel_RR", Vector3(0.52, 0.28, 0.88), 0.28, 0.14)
	return root


func _wheel(root: Node3D, name: String, at: Vector3, radius: float, width: float) -> void:
	var wheel := Node3D.new()
	wheel.name = name
	wheel.position = at
	root.add_child(wheel)
	_cylinder(wheel, radius, width, Vector3.ZERO, 20, TRIM, "tyre", Vector3(0, 0, 90))
	_cylinder(wheel, radius * 0.55, width + 0.01, Vector3.ZERO, 12, METAL, "hub", Vector3(0, 0, 90))


func _box(parent: Node3D, size: Vector3, at: Vector3, colour: Color, name: String,
		rotate_degrees := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(colour)
	_add(parent, mesh, at, name, rotate_degrees)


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
