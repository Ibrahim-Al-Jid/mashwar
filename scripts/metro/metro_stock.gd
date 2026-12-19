extends RefCounted
## Four original, metre-scale silhouettes. All livery colours are vertex colours so each car
## has one body surface. Godot local forward is -Z. The doors are a separate moving layer.
const PROFILES := {
	"5000 Series": {"id":"5000", "size":Vector3(2.87, 3.72, 22.1), "base":Color("ddd6bc"), "accent":Color("204f8a"), "national":Color("eea036"), "nose":0.04, "roof":0.25, "doors":3, "panto":true},
	"1000 Series": {"id":"1000", "size":Vector3(2.95, 3.77, 21.9), "base":Color("d1dde2"), "accent":Color("a03740"), "national":Color("e4a253"), "nose":0.20, "roof":0.36, "doors":3, "panto":true},
	"6000 Series": {"id":"6000", "size":Vector3(2.86, 3.60, 17.6), "base":Color("c8c9bd"), "accent":Color("3a70a2"), "national":Color("2b4681"), "nose":0.12, "roof":0.23, "doors":3, "panto":false},
	"7000 Series": {"id":"7000", "size":Vector3(2.98, 3.78, 19.8), "base":Color("e8e8e0"), "accent":Color("266c58"), "national":Color("d8b964"), "nose":0.37, "roof":0.30, "doors":4, "panto":false},
}
const DARK := Color("262b32")
const GLASS := Color("253847")
const METAL := Color("777e82")
const LIGHT := Color("fff5cc")
const DOOR_W := 1.44
static var _material: StandardMaterial3D
static var _cabin: StandardMaterial3D
static var _templates := {}


static func body(stock: String, cab: bool) -> Mesh:
	var key := "%s|%s" % [stock, cab]
	if _templates.has(key):
		return _templates[key]
	var spec: Dictionary = PROFILES[stock]
	var path := "res://assets/models/trains/series_%s_%s.glb" % [spec["id"], "cab" if cab else "trailer"]
	if ResourceLoader.exists(path):
		var scene := (load(path) as PackedScene).instantiate()
		var mesh := scene.get_child(0) as MeshInstance3D
		if mesh != null:
			_templates[key] = mesh.mesh
			_templates[key].surface_set_material(0, _paint())
		scene.free()
	if not _templates.has(key):
		_templates[key] = build_body(spec, cab)
	return _templates[key]


static func doors(stock: String, opening: float) -> Mesh:
	var phase := clampi(roundi(opening * 5.0), 0, 5)
	var key := "%s|door|%d" % [stock, phase]
	if _templates.has(key):
		return _templates[key]
	var spec: Dictionary = PROFILES[stock]
	var size: Vector3 = spec["size"]
	var t := _surface()
	for side in [-1.0, 1.0]:
		for centre in _door_centres(spec):
			for leaf in [-1.0, 1.0]:
				var z := centre + float(leaf) * (DOOR_W * 0.25 + 0.55 * float(phase) / 5.0)
				var x := float(side) * (size.x * 0.5 + 0.022 - 0.019 * float(phase) / 5.0)
				_box(t, Vector3(x, 1.78, z), Vector3(0.09, 1.86, DOOR_W * 0.5 - 0.026), spec["accent"])
				_box(t, Vector3(x + float(side) * 0.053, 2.10, z), Vector3(0.022, 0.72, 0.35), GLASS)
	_templates[key] = t.commit()
	return _templates[key]


static func build_body(spec: Dictionary, cab: bool) -> ArrayMesh:
	var t := _surface()
	var size: Vector3 = spec["size"]
	var width := size.x
	var edge := width * 0.5
	var half := size.z * 0.5
	var base: Color = spec["base"]
	var trim: Color = spec["accent"]
	var belt: Color = spec["national"]
	var roof: float = spec["roof"]
	var nose: float = spec["nose"] if cab else 0.02
	_box(t, Vector3(0.0, 0.78, 0.0), Vector3(width * 0.86, 0.30, size.z - 0.06), DARK)
	_box(t, Vector3(0.0, 0.93, 0.0), Vector3(width, 0.24, size.z - 0.10), base)
	_box(t, Vector3(0.0, 2.91, 0.0), Vector3(width, 0.39, size.z - 0.16), base)
	var roof_colour := trim.darkened(0.12) if spec["id"] in ["5000", "7000"] else base.darkened(0.22)
	_box(t, Vector3(0.0, 3.16, 0.0), Vector3(width * 0.91, 0.28, size.z - 0.25), roof_colour)
	_box(t, Vector3(0.0, 3.27, 0.0), Vector3(width * 0.74, 0.22, size.z - 0.6), roof_colour)
	for side in [-1.0, 1.0]:
		_box(t, Vector3(width * 0.32 * float(side), 3.387, 0.0), Vector3(0.08, 0.025, size.z - 0.95), belt)
	for offset in [-4.5, 4.5]:
		_box(t, Vector3(0.0, 3.34 + roof * 0.5, offset), Vector3(width * 0.58, roof, 2.9), METAL)
		for grille in [-0.84, -0.55, -0.26, 0.03, 0.32, 0.61, 0.90]:
			_box(t, Vector3(0.0, 3.34 + roof + 0.013, offset + grille), Vector3(width * 0.45, 0.028, 0.074), DARK)
	if bool(spec["panto"]) and cab:
		_box(t, Vector3(0.0, 3.42, -0.45), Vector3(1.8, 0.11, 1.55), DARK)
		_beam(t, Vector3(0.0, 3.42, -1.05), Vector3(0.0, size.y - 0.03, -0.23), 0.08, DARK)
		_box(t, Vector3(0.0, size.y - 0.025, -0.23), Vector3(1.54, 0.05, 0.19), DARK)
	for z in [-half * 0.69, half * 0.69]:
		_box(t, Vector3(0.0, 0.50, z), Vector3(width * 0.72, 0.56, 2.85), DARK)
		for axle in [-0.94, 0.94]:
			for side in [-1.0, 1.0]:
				_wheel(t, Vector3(float(side) * 0.72, 0.42, z + axle))
	for side in [-1.0, 1.0]:
		var x := edge * float(side)
		var start := -half + 0.12
		for d in _door_centres(spec):
			_side_panel(t, x, start, d - DOOR_W * 0.5, base, trim, belt)
			var frame_z := float(d)
			_box(t, Vector3(x, 0.98, frame_z), Vector3(0.11, 0.13, DOOR_W), trim)
			_box(t, Vector3(x, 2.78, frame_z), Vector3(0.12, 0.16, DOOR_W), trim)
			_box(t, Vector3(x * 0.38, 1.77, frame_z), Vector3(0.06, 1.74, DOOR_W), DARK)
			start = d + DOOR_W * 0.5
		_side_panel(t, x, start, half - 0.12, base, trim, belt)
	for end in [-1.0, 1.0]:
		var is_cab := cab and float(end) < 0.0
		var z := (half - 0.12) * float(end)
		var face_width := width - (nose if is_cab else 0.02)
		_box(t, Vector3(0.0, 1.83, z), Vector3(face_width, 1.82, 0.20), trim if is_cab else base)
		if is_cab:
			_box(t, Vector3(0.0, 2.35, z - 0.115), Vector3(face_width * 0.82, 0.88, 0.08), GLASS)
			if String(spec["id"]) == "5000" or String(spec["id"]) == "6000":
				_box(t, Vector3(0.0, 2.36, z - 0.167), Vector3(0.11, 0.84, 0.038), METAL)
			_box(t, Vector3(0.0, 2.97, z - 0.122), Vector3(0.62, 0.16, 0.075), DARK)
			_box(t, Vector3(0.0, 1.70, z - 0.124), Vector3(face_width * 0.96, 0.17, 0.08), belt)
			for side in [-1.0, 1.0]:
				_box(t, Vector3(float(side) * width * 0.35, 1.36, z - 0.13), Vector3(0.29, 0.23, 0.08), LIGHT)
		else:
			_box(t, Vector3(0.0, 1.85, z + 0.10 * end), Vector3(0.85, 1.70, 0.18), DARK)
		_box(t, Vector3(0.0, 0.66, z + 0.18 * end), Vector3(0.43, 0.22, 0.23), METAL)
	var mesh := t.commit()
	# The rule is that a car's lowest point is y = 0, and a wheel is a ten-sided cylinder, so its
	# flat bottom sits 21 mm above the ideal radius: 0.42 m * (1 - cos(18 degrees)). The body is
	# therefore moved down by its own lowest vertex rather than by a constant, which is right for
	# one profile and wrong for the next.
	return _on_the_ground(mesh)


## Move a body down until its lowest vertex is on y = 0, so it stands on the ground it is put on.
static func _on_the_ground(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.get_surface_count() == 0:
		return mesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var lowest := INF
	for v in verts:
		lowest = minf(lowest, v.y)
	if not is_finite(lowest) or absf(lowest) < 0.0005:
		return mesh
	for k in verts.size():
		verts[k].y -= lowest
	arrays[Mesh.ARRAY_VERTEX] = verts
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

static func _door_centres(spec: Dictionary) -> Array[float]:
	var result: Array[float] = []
	var size: Vector3 = spec["size"]
	for i in int(spec["doors"]):
		result.append(lerpf(-size.z * 0.32, size.z * 0.32, float(i) / float(int(spec["doors"]) - 1)))
	return result


static func _side_panel(t: SurfaceTool, x: float, start: float, finish: float, base: Color, trim: Color, belt: Color) -> void:
	var room := finish - start
	if room < 0.03:
		return
	var z := (start + finish) * 0.5
	_box(t, Vector3(x * 0.96, 1.89, z), Vector3(0.11, 1.85, room), base)
	_box(t, Vector3(x * 1.003, 1.44, z), Vector3(0.115, 0.37, room), trim)
	_box(t, Vector3(x * 1.01, 1.70, z), Vector3(0.115, 0.11, room), belt)
	var windows := maxi(1, int(round(room / 1.57)))
	for i in windows:
		var pitch := room / float(windows)
		_box(t, Vector3(x * 1.01, 2.21, start + (float(i) + 0.5) * pitch), Vector3(0.137, 0.73, maxf(0.28, pitch - 0.26)), GLASS)


## The inside of a carriage. Not the outer shell seen from behind: its own inward-facing skin, with
## a floor, a ceiling, two side walls pierced by a window band, and an end wall with a gangway in it,
## so a look down the train sees through the set instead of at the back of a painted panel. It carries
## its own unshaded material for the same reason a shop interior does - a room lit only by its own
## fittings reads as a shadow if it is shaded - and it is what a passenger sitting in the set sees.
static func interior(spec: Dictionary) -> ArrayMesh:
	var size: Vector3 = spec["size"]
	# Inset from the shell: a body is 3.6 to 3.8 m tall and its floor sits on the frame, so a cabin
	# laid on the profile's own figures pokes through the roof and sinks through the floor. The
	# numbers are the room inside a metro car, not the outside of one.
	var width := size.x - 0.5
	var length := size.z - 0.9
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	t.set_material(_cabin_paint())
	var floor_y := 0.95
	var ceil_y := 2.80
	var sill := floor_y + 0.52
	var head := minf(floor_y + 1.92, ceil_y - 0.32)
	var skin := 0.08
	_box(t, Vector3(0.0, floor_y, 0.0), Vector3(width, skin, length), Color("b9b4a6"))
	_box(t, Vector3(0.0, ceil_y, 0.0), Vector3(width, skin, length), Color("d8d3c4"))
	# The light strip down the middle of the ceiling, which is the light the cabin is read by.
	_box(t, Vector3(0.0, ceil_y - 0.07, 0.0), Vector3(0.42, 0.05, length * 0.9), Color("fff6d8"))
	# Side walls: a sill below the windows, a header above them, and a pier between each pair, so the
	# window band is a band of glass rather than a painted stripe.
	var bays := maxi(1, int(round(length / 3.2)))
	var bay_pitch := length / float(bays)
	# The near wall and the far wall are the same colour in the same light, and the cabin is unshaded,
	# so without a tone that falls away along the car the two walls read as one flat panel. Each bay
	# carries a slightly deeper tone than the one in front of it.
	var deep := Color("6f6a5e")
	for side in [-1.0, 1.0]:
		var x := float(side) * (width * 0.5 - skin * 0.5)
		for i in bays:
			var z0 := -length * 0.5 + float(i) * bay_pitch
			var tone: Color = Color("cfc9b8").lerp(deep, 0.42 * float(i) / float(maxi(bays - 1, 1)))
			var shade: Color = Color("b4ada0").lerp(deep, 0.42 * float(i) / float(maxi(bays - 1, 1)))
			_box(t, Vector3(x, (floor_y + sill) * 0.5, z0 + bay_pitch * 0.5),
				Vector3(skin, sill - floor_y, bay_pitch), shade)
			_box(t, Vector3(x, (head + ceil_y) * 0.5, z0 + bay_pitch * 0.5),
				Vector3(skin, ceil_y - head, bay_pitch), tone)
			_box(t, Vector3(x, (sill + head) * 0.5, z0), Vector3(skin, head - sill, 0.7), tone)
		_box(t, Vector3(x, (sill + head) * 0.5, length * 0.5), Vector3(skin, head - sill, 0.7), deep)
		for i in bays:
			var zc := -length * 0.5 + (float(i) + 0.5) * bay_pitch
			_box(t, Vector3(x, (sill + head) * 0.5, zc),
				Vector3(0.04, head - sill - 0.12, maxf(0.4, bay_pitch - 0.8)), GLASS)
		# A bench down each side, its plinth, and a grab rail above the window.
		_box(t, Vector3(float(side) * (width * 0.5 - 0.44), floor_y + 0.46, 0.0),
			Vector3(0.62, 0.1, length * 0.82), Color("4a5a72"))
		_box(t, Vector3(float(side) * (width * 0.5 - 0.44), floor_y + 0.24, 0.0),
			Vector3(0.5, 0.36, length * 0.8), Color("33414f"))
		_box(t, Vector3(float(side) * (width * 0.5 - 0.26), floor_y + 2.06, 0.0),
			Vector3(0.05, 0.05, length * 0.8), Color("9aa3ad"))
	# End walls, each with a gangway in it: a look down the carriage carries on into the next one.
	for end in [-1.0, 1.0]:
		var z := float(end) * (length * 0.5 - skin * 0.5)
		var gangway := 1.1
		var gangway_top := floor_y + 1.95
		_box(t, Vector3(0.0, (floor_y + gangway_top) * 0.5, z),
			Vector3(gangway, gangway_top - floor_y, skin), Color("7d8894"))
		_box(t, Vector3(0.0, (gangway_top + ceil_y) * 0.5, z),
			Vector3(gangway, ceil_y - gangway_top, skin), Color("cfc9b8"))
		for side in [-1.0, 1.0]:
			var wing := (width - gangway) * 0.5
			_box(t, Vector3(float(side) * (gangway * 0.5 + wing * 0.5), (floor_y + ceil_y) * 0.5, z),
				Vector3(wing, ceil_y - floor_y, skin), Color("cfc9b8"))
	return t.commit()


static func _stock_name(spec: Dictionary) -> String:
	for name in PROFILES:
		if String(PROFILES[name]["id"]) == String(spec["id"]):
			return String(name)
	return ""


static func _cabin_paint() -> StandardMaterial3D:
	if _cabin == null:
		_cabin = StandardMaterial3D.new()
		_cabin.vertex_color_use_as_albedo = true
		_cabin.vertex_color_is_srgb = true
		_cabin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_cabin.roughness = 0.9
		if OS.has_environment("MASHWAR_CABIN_TEST"):
			_cabin.cull_mode = BaseMaterial3D.CULL_DISABLED
			_cabin.albedo_color = Color(1, 0, 0)
	return _cabin


static func _paint() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.70
	return _material


static func _surface() -> SurfaceTool:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	t.set_material(_paint())
	return t


static func _wheel(t: SurfaceTool, centre: Vector3) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.42
	cylinder.bottom_radius = 0.42
	cylinder.height = 0.16
	cylinder.radial_segments = 10
	cylinder.rings = 0
	_append(t, cylinder, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), centre), DARK)


static func _beam(t: SurfaceTool, a: Vector3, b: Vector3, width: float, c: Color) -> void:
	var m := BoxMesh.new()
	m.size = Vector3(width, width, a.distance_to(b))
	_append(t, m, Transform3D(Basis.looking_at(b - a), a.lerp(b, 0.5)), c)


static func _box(t: SurfaceTool, at: Vector3, size: Vector3, colour: Color) -> void:
	var m := BoxMesh.new()
	m.size = size
	_append(t, m, Transform3D(Basis.IDENTITY, at), colour)


static func _append(t: SurfaceTool, primitive: PrimitiveMesh, xf: Transform3D, colour: Color) -> void:
	var arrays := primitive.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in arrays[Mesh.ARRAY_INDEX]:
		t.set_color(colour)
		t.set_normal(xf.basis * normals[i])
		t.add_vertex(xf * verts[i])
