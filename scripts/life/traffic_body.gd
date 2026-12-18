extends RefCounted
## Low-detail traffic shell in metres. Paint is the instance colour; black tyres, blue glass,
## bumpers and lens tones are vertices of the same mesh, not extra materials or draw calls.
const TYRE := Color("22242a")
const GLASS := Color("344d61")
const TRIM := Color("525658")
const PAINT := Color("c4c9ca")
const ROOF := Color("a7b0b7")
const LENS := Color("d8c59b")
const TAIL := Color("a83835")
const WIDTHS := {"car":1.76, "taxi":1.76, "microbus":1.88, "pickup":1.90,
	"lorry":2.45, "bus":2.51, "tuk_tuk":1.34, "motorcycle":0.66, "bicycle":0.53}

static func build(id: String, length: float) -> ArrayMesh:
	var field := SurfaceTool.new()
	field.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := float(WIDTHS.get(id, 1.76))
	if id in ["motorcycle", "bicycle"]:
		_light_vehicle(field, id, length, width)
	else:
		_road_vehicle(field, id, length, width)
	field.index()
	return field.commit()

static func _light_vehicle(f: SurfaceTool, id: String, l: float, w: float) -> void:
	var pedal := id == "bicycle"
	for side in [-1.0, 1.0]:
		_wheel(f, Vector3(0.0, 0.33, float(side) * l * 0.32), 0.33, 0.06 if pedal else 0.13)
	_box(f, Vector3(0.0, 0.61, 0.0), Vector3(w * (0.29 if pedal else 0.62), 0.21, l * 0.62), PAINT)
	_box(f, Vector3(0.0, 0.78, 0.07), Vector3(w * 0.55, 0.12, l * 0.29), TYRE)
	_box(f, Vector3(0.0, 0.95, -l * 0.28), Vector3(w, 0.07, 0.11), TRIM)
	_box(f, Vector3(0.0, 1.20, 0.06), Vector3(w * 0.63, 0.64, 0.29), Color("625451"))

static func _road_vehicle(f: SurfaceTool, id: String, l: float, w: float) -> void:
	var radius := 0.32
	var sill := 0.33
	var shoulder := 0.83
	var top := 1.44
	var cabin_front := -l * 0.26
	var cabin_rear := l * 0.30
	match id:
		"microbus":
			shoulder = 1.08
			top = 2.02
			cabin_front = -l * 0.40
			cabin_rear = l * 0.46
		"bus":
			radius = 0.49
			sill = 0.48
			shoulder = 1.29
			top = 2.91
			cabin_front = -l * 0.46
			cabin_rear = l * 0.46
		"lorry":
			radius = 0.43
			sill = 0.58
			shoulder = 1.33
			top = 2.46
			cabin_front = -l * 0.43
			cabin_rear = -l * 0.16
			_box(f, Vector3(0.0, 1.84, l * 0.16), Vector3(w * 0.98, 1.65, l * 0.61), PAINT)
			_box(f, Vector3(0.0, 2.70, l * 0.16), Vector3(w, 0.10, l * 0.61), ROOF)
		"pickup":
			shoulder = 1.00
			top = 1.73
			cabin_front = -l * 0.29
			cabin_rear = l * 0.04
			_box(f, Vector3(0.0, 1.04, l * 0.26), Vector3(w * 0.80, 0.09, l * 0.40), TRIM)
		"tuk_tuk":
			radius = 0.25
			sill = 0.30
			shoulder = 0.67
			top = 1.73
			cabin_front = -l * 0.23
			cabin_rear = l * 0.44
	_box(f, Vector3(0.0, (sill + shoulder) / 2.0, 0.0), Vector3(w * 0.92, shoulder - sill, l * 0.99), PAINT)
	var cabin_l := cabin_rear - cabin_front
	var cabin_z := (cabin_front + cabin_rear) * 0.5
	var pane_h := top - shoulder
	_box(f, Vector3(0.0, shoulder + pane_h * 0.49, cabin_z), Vector3(w * 0.80, pane_h * 0.97, cabin_l), GLASS)
	_box(f, Vector3(0.0, top, cabin_z + 0.075), Vector3(w * 0.86, 0.10, cabin_l * 0.94), ROOF)
	for side in [-1.0, 1.0]:
		var x := w * 0.405 * float(side)
		var pillars := 3 if id in ["bus", "microbus"] else 1
		for i in pillars:
			var z := cabin_front + cabin_l * float(i + 1) / float(pillars + 1)
			_box(f, Vector3(x, shoulder + pane_h * 0.5, z), Vector3(0.068, pane_h, 0.082), PAINT)
		_wheel(f, Vector3(w * 0.415 * float(side), radius, l * 0.31), radius, 0.19)
		if id != "tuk_tuk":
			_wheel(f, Vector3(w * 0.415 * float(side), radius, -l * 0.31), radius, 0.19)
	if id == "tuk_tuk":
		_wheel(f, Vector3(0.0, radius, -l * 0.37), radius, 0.13)
	_box(f, Vector3(0.0, sill + 0.09, -l * 0.49), Vector3(w * 0.95, 0.15, 0.09), TRIM)
	_box(f, Vector3(0.0, sill + 0.09, l * 0.49), Vector3(w * 0.95, 0.13, 0.09), TRIM)
	for side in [-1.0, 1.0]:
		var x := float(side) * w * 0.33
		_box(f, Vector3(x, shoulder - 0.09, -l * 0.50), Vector3(w * 0.18, 0.13, 0.045), LENS)
		_box(f, Vector3(x, shoulder - 0.09, l * 0.50), Vector3(w * 0.13, 0.13, 0.045), TAIL)

static func _wheel(f: SurfaceTool, at: Vector3, r: float, thickness: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = thickness
	mesh.radial_segments = 7
	mesh.rings = 0
	_append(f, mesh, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), at), TYRE)

static func _box(f: SurfaceTool, at: Vector3, size: Vector3, c: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_append(f, mesh, Transform3D(Basis.IDENTITY, at), c)

static func _append(f: SurfaceTool, mesh: PrimitiveMesh, xf: Transform3D, c: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in arrays[Mesh.ARRAY_INDEX]:
		f.set_color(c)
		f.set_normal(xf.basis * normals[index])
		f.add_vertex(xf * vertices[index])
