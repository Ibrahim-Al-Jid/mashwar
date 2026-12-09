extends SceneTree
## Builds the two street props no CC0 source supplied under the triangle ceiling: a bin and a fire
## hydrant, both from primitives with flat colours and both well under 500 triangles. 6.2.
##
##   godot --headless --path . --script res://scripts/dev/build_props.gd
##
## Poly Haven's only bin is 13,960 triangles and its only hydrant 86,316, and neither decimates under
## the ceiling, so the street gets its own: a cylinder with a lid and a lathe-shaped hydrant, which
## is all either piece is at the size the player sees them. The geometry is this repo's own, so the
## credit is MIT rather than CC0.

const OUT := "res://assets/models/props"
const IRON := Color(0.20, 0.21, 0.22)
const BIN_BODY := Color(0.27, 0.31, 0.28)
const HYDRANT_RED := Color(0.55, 0.16, 0.12)


func _initialize() -> void:
	_save("street_bin_01", _bin())
	_save("fire_hydrant_01", _hydrant())
	quit(0)


## 0.52 m across the lid, 0.97 m tall: a city bin beside a lamp post.
func _bin() -> Node3D:
	var root := Node3D.new()
	root.name = "street_bin_01"
	_cylinder(root, 0.225, 0.90, Vector3(0, 0.45, 0), 12, BIN_BODY, "body")
	_cylinder(root, 0.240, 0.05, Vector3(0, 0.86, 0), 12, IRON, "collar")
	_cylinder(root, 0.260, 0.07, Vector3(0, 0.935, 0), 12, IRON, "lid")
	return root


## 0.32 m across the caps, 0.92 m tall: a pillar hydrant with a domed head and two side outlets.
func _hydrant() -> Node3D:
	var root := Node3D.new()
	root.name = "fire_hydrant_01"
	_cylinder(root, 0.160, 0.10, Vector3(0, 0.05, 0), 12, HYDRANT_RED, "base")
	_cylinder(root, 0.115, 0.55, Vector3(0, 0.375, 0), 12, HYDRANT_RED, "body")
	_cylinder(root, 0.145, 0.06, Vector3(0, 0.68, 0), 12, HYDRANT_RED, "collar")
	var dome := SphereMesh.new()
	dome.radial_segments = 12
	dome.rings = 4
	dome.radius = 0.115
	dome.height = 0.23
	dome.material = _mat(HYDRANT_RED)
	_add(root, dome, Vector3(0, 0.80, 0), "dome")
	_cylinder(root, 0.050, 0.05, Vector3(0, 0.925, 0), 6, IRON, "nut")
	for side in [-1.0, 1.0]:
		_cylinder(root, 0.060, 0.10, Vector3(0.145 * side, 0.55, 0), 8, IRON,
			"outlet_%s" % ("l" if side < 0 else "r"), Vector3(0, 0, 90))
	return root


func _cylinder(root: Node3D, radius: float, height: float, at: Vector3, segments: int,
		colour: Color, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = _mat(colour)
	_add(root, mesh, at, name, rotate_degrees)


func _add(root: Node3D, mesh: Mesh, at: Vector3, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.position = at
	instance.rotation_degrees = rotate_degrees
	root.add_child(instance)


## One material per colour, shared by every mesh that uses it: the conventions allow four materials a
## model, and a fresh material per mesh would spend one on each piece of the same colour.
var _materials := {}


func _mat(colour: Color) -> StandardMaterial3D:
	if _materials.has(colour):
		return _materials[colour]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.85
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
