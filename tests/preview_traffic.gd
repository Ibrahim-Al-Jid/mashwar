extends SceneTree
## Two views of the nine vehicle bodies, so the silhouettes can be measured rather than guessed:
## a side elevation, all on one ground line, orthographic, with a one metre scale bar; and the same
## nine down a street from the chase camera's height.
##   MASHWAR_PREVIEW=/tmp/bodies xvfb-run -a godot --path . --script res://tests/preview_traffic.gd
## writes /tmp/bodies_side.png and /tmp/bodies_chase.png

const SPACING := 3.6
const CHASE_SPACING := 7.0

var _frames := 0
var _side_group: Node3D
var _chase_group: Node3D
var _side: Camera3D
var _chase: Camera3D
var _base := ""


func _initialize() -> void:
	root.size = Vector2i(1280, 720) if OS.has_environment("MASHWAR_CHASE") else Vector2i(2560, 720)
	RenderingServer.set_default_clear_color(Color(0.16, 0.17, 0.19))
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	life.setup(city, target, "ain_shams")
	var street := life.street
	_side_group = Node3D.new()
	root.add_child(_side_group)
	_chase_group = Node3D.new()
	root.add_child(_chase_group)
	var ids := street.kind_ids()
	ids.sort()
	# the side row is laid out by how long each body is, so nothing overlaps and the gaps are even
	var lengths: Array = []
	var width := 0.0
	for id in ids:
		var length := (street.kind_mesh(String(id)) as Mesh).get_aabb().size.z
		lengths.append(length)
		width += length + 1.6
	width -= 1.6
	var cursor := -width * 0.5
	for index in ids.size():
		var id := String(ids[index])
		var colour := Color(0.8, 0.8, 0.82)
		for kind in life.life_data.get("traffic", {}).get("kinds", []):
			if String(kind.get("id", "")) == id:
				colour = Color(String(kind.get("colour", "#c9ccd1")))
		# the side view: one row on the ground line, each body turned so its length faces the camera
		var at_x := cursor + float(lengths[index]) * 0.5
		_add_body(_side_group, street, id, colour, Vector3(at_x, 0.0, 0.0), 90.0)
		_label(_side_group, id, Vector3(at_x, -0.55, 0.9))
		cursor += float(lengths[index]) + 1.6
		# The chase view is the player's own problem, not a line-up. The bus is in the lane ahead
		# and fills the view from behind, which is what a player spends most of the day looking at;
		# the other eight are read side-on, crossing the junction ahead, which is where a player
		# actually meets a bicycle.
		var spot := _chase_spot(id)
		_add_body(_chase_group, street, id, colour, spot["pos"], spot["turn"])
		_label(_chase_group, id, spot["pos"] + Vector3(0.0, spot["label_y"], 0.0), true)

	# the ground the bodies stand on, and the metre they are measured against
	var ground := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(width + 4.0, 0.06, 3.0)
	ground.mesh = slab
	ground.position = Vector3(0.0, -0.03, 0.0)
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.28, 0.29, 0.31)
	ground.material_override = ground_material
	_side_group.add_child(ground)
	var metre := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(1.0, 0.1, 0.1)
	metre.mesh = bar
	metre.position = Vector3(-width * 0.5 - 1.9, 0.06, 0.0)
	var bar_material := StandardMaterial3D.new()
	bar_material.albedo_color = Color(0.95, 0.62, 0.20)
	metre.material_override = bar_material
	_side_group.add_child(metre)
	_label(_side_group, "1 m", Vector3(-width * 0.5 - 1.9, -0.55, 0.9))

	# The road the chase view looks down, so the bodies stand on something: a wide apron, the lane
	# the player is in marked darker, and the crossing strip the small kinds are read on.
	var apron := MeshInstance3D.new()
	var apron_mesh := BoxMesh.new()
	apron_mesh.size = Vector3(90.0, 0.06, 80.0)
	apron.mesh = apron_mesh
	apron.position = Vector3(0.0, -0.03, -18.0)
	var apron_material := StandardMaterial3D.new()
	apron_material.albedo_color = Color(0.34, 0.34, 0.36)
	apron.material_override = apron_material
	_chase_group.add_child(apron)
	var lane_mark := MeshInstance3D.new()
	var lane_mesh := BoxMesh.new()
	lane_mesh.size = Vector3(7.6, 0.07, 80.0)
	lane_mark.mesh = lane_mesh
	lane_mark.position = Vector3(0.0, -0.025, -18.0)
	var lane_material := StandardMaterial3D.new()
	lane_material.albedo_color = Color(0.26, 0.26, 0.28)
	lane_mark.material_override = lane_material
	_chase_group.add_child(lane_mark)
	var crossing_strip := MeshInstance3D.new()
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(56.0, 0.08, 14.0)
	crossing_strip.mesh = strip_mesh
	crossing_strip.position = Vector3(0.0, -0.02, -26.0)
	var strip_material := StandardMaterial3D.new()
	strip_material.albedo_color = Color(0.30, 0.30, 0.32)
	crossing_strip.material_override = strip_material
	_chase_group.add_child(crossing_strip)

	_side = Camera3D.new()
	_side.projection = Camera3D.PROJECTION_ORTHOGONAL
	_side.size = 18.0
	root.add_child(_side)
	_side.look_at_from_position(Vector3(0.0, 1.5, 40.0), Vector3(0.0, 1.5, 0.0), Vector3.UP)
	_side.current = true

	_chase = Camera3D.new()
	_chase.fov = 50.0
	_chase.near = 0.2
	_chase.far = 400.0
	root.add_child(_chase)
	_chase.look_at_from_position(Vector3(-3.2, 5.6, 14.0), Vector3(0.0, 1.4, -24.0), Vector3.UP)
	# The chase view is a second run of the same script, one camera per run: switching cameras
	# between frames did not take in the movie-maker path.
	if OS.has_environment("MASHWAR_CHASE"):
		_side_group.visible = false
		_chase_group.visible = true
		_side.current = false
		_chase.current = true
	else:
		_chase_group.visible = false

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	light.light_energy = 1.25
	root.add_child(light)
	_base = OS.get_environment("MASHWAR_PREVIEW")


func _add_body(parent: Node3D, street: StreetLife, id: String, colour: Color, at: Vector3, turn_deg: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = street.kind_mesh(id)
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	node.material_override = material
	node.position = at
	node.rotation_degrees.y = turn_deg
	parent.add_child(node)


func _label(parent: Node3D, text: String, at: Vector3, fixed := false) -> void:
	var label := Label3D.new()
	label.text = text
	label.modulate = Color(0.94, 0.94, 0.96)
	label.no_depth_test = true
	label.position = at
	if fixed:
		# Screen space, one size for every label however far down the road it stands: a label
		# whose size is in metres shrinks exactly where the player needs to read it.
		label.fixed_size = true
		label.font_size = 22
		label.pixel_size = 0.0006
		label.outline_size = 10
	else:
		label.font_size = 96
		label.pixel_size = 0.0045
	parent.add_child(label)


## Where each body stands in the chase view. The bus is the one in the player's lane, ahead and
## seen from behind, which is most of what a player looks at all day. The other eight are on the
## crossing strip, side-on, four to a row so no label has to fight its neighbour for room.
const CHASE_ROWS := [
	["car", "taxi", "tuk_tuk", "bicycle"],
	["pickup", "lorry", "microbus", "motorcycle"],
]
const CHASE_X := [-20.0, -10.0, 10.0, 20.0]
const CHASE_Z := [-22.0, -30.0]
## The far row's labels stand higher, so a label never sits on the one behind it.
const CHASE_LABEL_Y := [3.0, 5.6]


func _chase_spot(id: String) -> Dictionary:
	if id == "bus":
		return {"pos": Vector3(-2.6, 0.0, -13.0), "turn": 0.0, "label_y": 3.6}
	for row in CHASE_ROWS.size():
		var column: int = (CHASE_ROWS[row] as Array).find(id)
		if column >= 0:
			return {"pos": Vector3(CHASE_X[column], 0.0, CHASE_Z[row]), "turn": 90.0, "label_y": CHASE_LABEL_Y[row]}
	return {"pos": Vector3(0.0, 0.0, -40.0), "turn": 0.0, "label_y": 2.4}


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 6:
		return false
	if OS.has_environment("MASHWAR_CHASE"):
		_save("%s_chase.png" % _base)
	else:
		_save("%s_side.png" % _base)
	quit(0)
	return false


func _save(path: String) -> void:
	var image := root.get_texture().get_image()
	var error := image.save_png(path)
	print("saved %s %dx%d, error %d" % [path, image.get_width(), image.get_height(), error])
