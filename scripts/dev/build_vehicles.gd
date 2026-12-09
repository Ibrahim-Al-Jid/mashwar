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


## The side outline, traced from the Cairo reference photograph: nose up off the floor, raked
## windscreen, roof, rear drop, and a bottom edge with an arch cut over each wheel. Points are (z, y)
## in metres, front at -Z, counter-clockwise. The side panels are cut from this outline.
const TUK_TUK_PROFILE := [
	Vector2(-1.36, 0.30), Vector2(-1.22, 0.42), Vector2(-1.18, 0.56), Vector2(-1.08, 0.70),
	Vector2(-0.94, 0.74), Vector2(-0.82, 0.64), Vector2(-0.78, 0.44), Vector2(0.10, 0.36),
	Vector2(0.56, 0.42), Vector2(0.60, 0.60), Vector2(0.72, 0.72), Vector2(0.88, 0.76),
	Vector2(1.02, 0.70), Vector2(1.10, 0.54), Vector2(1.18, 0.42), Vector2(1.30, 0.50),
	Vector2(1.32, 0.95), Vector2(1.26, 1.34), Vector2(1.14, 1.58), Vector2(0.92, 1.70),
	Vector2(-0.62, 1.70), Vector2(-0.84, 1.64), Vector2(-1.00, 1.42), Vector2(-1.16, 1.08),
	Vector2(-1.30, 0.84), Vector2(-1.36, 0.52),
]

## The lower body, solid across the width: the bottom contour with an arch cut over each wheel,
## closed along the top at 0.86 m. Everything above that line is open, glass or roof, which is what
## the passenger side of a tok-tok is.
const TUK_TUK_LOWER := [
	Vector2(-1.36, 0.86), Vector2(-1.36, 0.30), Vector2(-1.22, 0.42), Vector2(-1.18, 0.56),
	Vector2(-1.08, 0.70), Vector2(-0.94, 0.74), Vector2(-0.82, 0.64), Vector2(-0.78, 0.44),
	Vector2(0.10, 0.36), Vector2(0.56, 0.42), Vector2(0.60, 0.60), Vector2(0.72, 0.72),
	Vector2(0.88, 0.76), Vector2(1.02, 0.70), Vector2(1.10, 0.54), Vector2(1.18, 0.42),
	Vector2(1.30, 0.50), Vector2(1.38, 0.52), Vector2(1.38, 0.86),
]

## The back: solid across the width, closing the passenger box behind the bench.
const TUK_TUK_BACK := [
	Vector2(0.96, 0.86), Vector2(1.38, 0.86), Vector2(1.36, 1.18), Vector2(1.30, 1.44),
	Vector2(1.16, 1.60), Vector2(0.96, 1.68),
]

## 2.68 long, 1.30 wide, 1.70 tall, front at -Z. Three parts, which is what makes it read as a
## tok-tok and not a van: a solid front block up to the windscreen, a solid back, and between them
## only two thin side panels cut to the outline, so the passenger side is open over a low sill the
## way the photograph shows. The roof spans the gap, the floor sits under it.
func _tuk_tuk() -> Node3D:
	var body_colour := Color("#3f7d4f")
	var root := Node3D.new()
	root.name = "TukTuk"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	_extrude(body, PackedVector2Array(TUK_TUK_LOWER), 1.30, body_colour, "lower_body")
	_extrude(body, PackedVector2Array(TUK_TUK_BACK), 1.30, body_colour, "back")
	_box(body, Vector3(1.30, 0.06, 2.02), Vector3(0, 1.68, 0.09), body_colour, "roof")
	_box(body, Vector3(1.22, 0.10, 2.00), Vector3(0, 0.38, 0.10), TRIM, "floor")
	_box(body, Vector3(1.16, 0.10, 0.26), Vector3(0, 0.90, -0.86), TRIM, "cowl_top")
	# The screen sits inside its frame: two pillars, a header bar that meets the roof, and the glass
	# between them, raked back so its top edge is behind its bottom one.
	_box(body, Vector3(1.02, 0.76, 0.035), Vector3(0, 1.24, -0.90), GLASS, "windscreen", Vector3(20, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.06, 0.80, 0.06), Vector3(0.545 * side, 1.25, -0.87), TRIM,
			"a_pillar_%s" % ("r" if side > 0.0 else "l"))
	_box(body, Vector3(1.16, 0.07, 0.07), Vector3(0, 1.645, -0.90), TRIM, "screen_header")
	# The nose, rounded in plan over three segments, with the lamp proud of the surface.
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.30, 0.50, 0.07), Vector3(0.50 * side, 0.62, -1.18), body_colour,
			"nose_bevel_%s" % ("r" if side > 0.0 else "l"), Vector3(0, 34.0 * side, 0))
	_box(body, Vector3(0.82, 0.48, 0.07), Vector3(0, 0.62, -1.32), body_colour, "nose_face")
	# the posts carrying the back of the roof, and the rail along the open side
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.06, 0.80, 0.06), Vector3(0.60 * side, 1.28, 0.94), TRIM,
			"post_%s" % ("r" if side > 0.0 else "l"))
		_box(body, Vector3(0.05, 0.10, 1.80), Vector3(0.64 * side, 0.90, 0.06), TRIM,
			"rail_%s" % ("r" if side > 0.0 else "l"))
	_box(body, Vector3(1.04, 0.12, 0.50), Vector3(0, 0.56, 0.62), TRIM, "bench")
	_box(body, Vector3(1.04, 0.36, 0.10), Vector3(0, 0.76, 0.90), TRIM, "bench_back")
	_box(body, Vector3(0.54, 0.10, 0.40), Vector3(0, 0.58, -0.52), TRIM, "driver_seat")
	_box(body, Vector3(0.54, 0.38, 0.10), Vector3(0, 0.78, -0.32), TRIM, "driver_back")
	_box(body, Vector3(1.00, 0.12, 0.22), Vector3(0, 0.86, -0.84), TRIM, "dash")
	_cylinder(body, 0.10, 0.05, Vector3(0, 0.62, -1.375), 16, METAL, "headlight", Vector3(90, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.04, 0.12, 0.08), Vector3(0.66 * side, 1.22, -0.94), METAL,
			"mirror_%s" % ("r" if side > 0.0 else "l"))

	_wheel(root, "Wheel_F", Vector3(0.0, 0.30, -1.00), 0.30, 0.10)
	_wheel(root, "Wheel_RL", Vector3(-0.50, 0.30, 0.88), 0.30, 0.16)
	_wheel(root, "Wheel_RR", Vector3(0.50, 0.30, 0.88), 0.30, 0.16)
	return root


## Extrudes a (z, y) profile across the width, centred on `centre_x`. The caps are the triangulated
## polygon at each side and the rim is one quad per edge, so a curved silhouette costs only the
## points it is drawn with.
func _extrude(parent: Node3D, profile: PackedVector2Array, width: float, colour: Color, name: String,
		centre_x := 0.0) -> void:
	var half := width * 0.5
	var triangles := Geometry2D.triangulate_polygon(profile)
	if triangles.is_empty():
		print("[build] %s: the profile did not triangulate" % name)
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, triangles.size(), 3):
		var a: Vector2 = profile[triangles[i]]
		var b: Vector2 = profile[triangles[i + 1]]
		var c: Vector2 = profile[triangles[i + 2]]
		var x0 := centre_x + half
		var x1 := centre_x - half
		st.add_vertex(Vector3(x0, a.y, a.x))
		st.add_vertex(Vector3(x0, b.y, b.x))
		st.add_vertex(Vector3(x0, c.y, c.x))
		st.add_vertex(Vector3(x1, a.y, a.x))
		st.add_vertex(Vector3(x1, c.y, c.x))
		st.add_vertex(Vector3(x1, b.y, b.x))
	var count := profile.size()
	for i in count:
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[(i + 1) % count]
		st.add_vertex(Vector3(centre_x + half, p.y, p.x))
		st.add_vertex(Vector3(centre_x + half, q.y, q.x))
		st.add_vertex(Vector3(centre_x - half, q.y, q.x))
		st.add_vertex(Vector3(centre_x + half, p.y, p.x))
		st.add_vertex(Vector3(centre_x - half, q.y, q.x))
		st.add_vertex(Vector3(centre_x - half, p.y, p.x))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat(colour))
	_add(parent, mesh, Vector3.ZERO, name)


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
	# Both sides drawn on every material, so the extruded shell needs no second material of its own
	# and the model stays inside the four the conventions allow.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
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
