class_name Chunk
extends Node3D
## One 64 m cell of the city. It collects every box drawn into it and commits them as a
## single MultiMesh, so a chunk costs one draw call, and it owns its collision body so
## streaming the chunk out frees the geometry and the collider together.

const LEVEL_EMPTY := 0
const LEVEL_BLOCKOUT := 1
const LEVEL_FULL := 2

var coord := Vector2i.ZERO
var blocks: Array = []
var roads: Array = []
var level := LEVEL_EMPTY
var body: StaticBody3D = null

var _boxes: Array = []
var _details: Array = []
var _interior: Array = []
var _signs: Array = []

static var _material: StandardMaterial3D = null
static var _interior_material: StandardMaterial3D = null
## Every solid the world builds passes through a chunk. A piece with a negative side is an
## inverted solid: it draws inside out and its collider refuses the size, so the built world
## counts them and the furniture test fails on the count instead of letting them stand.
static var negative_sides: Array = []


static func _check_size(size: Vector3, pos: Vector3, what: String) -> void:
	if size.x < -0.001 or size.y < -0.001 or size.z < -0.001:
		if negative_sides.size() < 20:
			negative_sides.append({"what": what, "size": size, "pos": pos})


static func shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.95
	return _material


## The inside of a shop is lit by its own lamps, so it is drawn unshaded: a surface in a cavity
## only receives the sky that reaches into it, and a room lit that way reads as a shadow however
## bright it is painted. One extra draw call per chunk, and the room reads from the pavement.
static func interior_material() -> StandardMaterial3D:
	if _interior_material == null:
		_interior_material = StandardMaterial3D.new()
		_interior_material.vertex_color_use_as_albedo = true
		_interior_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_interior_material.roughness = 0.9
	return _interior_material


var cell := Vector2i.ZERO


func setup(cell: Vector2i, block_list: Array) -> void:
	self.cell = cell
	coord = cell
	blocks = block_list
	name = "Chunk_%d_%d" % [cell.x, cell.y]


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	body = null
	_boxes.clear()
	_details.clear()
	_interior.clear()
	_signs.clear()
	level = LEVEL_EMPTY


## A box the view wants drawn here. Colour rides on the instance, so every box in the
## chunk shares one material and one draw call.
func add_box(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_check_size(size, pos, "box")
	_boxes.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


## Something inside a shop, drawn unshaded because it is lit by the shop's own lamps.
func add_interior(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_check_size(size, pos, "interior")
	_interior.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


## A piece of facade detail: a shopfront band, an awning, a window, a parapet. Same shape as a
## box, drawn from its own MultiMesh so the chunk costs one more draw call and no more, and so
## detail can be dropped without touching the mass of the building.
func add_detail(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_check_size(size, pos, "detail")
	_details.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


func detail_count() -> int:
	return _details.size()


## Where a name board is and which name belongs on it. The board's geometry is detail; the name
## is drawn by the sign pool, so a chunk carries the anchors and the pool decides which ones are
## near enough to read. Streaming the chunk out drops its anchors with it.
func add_sign(anchor: Transform3D, width: float, name_index: int) -> void:
	_signs.append({"anchor": anchor, "width": width, "index": name_index})


func signs() -> Array:
	return _signs


func sign_count() -> int:
	return _signs.size()


func build_blockout(view: CityView) -> void:
	clear()
	_ensure_body()
	for block in blocks:
		view.draw_blockout(block, self, body)
	for edge in roads:
		view.draw_road(edge, self)
	_commit()
	level = LEVEL_BLOCKOUT


func build_full(view: CityView) -> void:
	clear()
	_ensure_body()
	for block in blocks:
		view.draw_block(block, self, body)
	for edge in roads:
		view.draw_road(edge, self)
	_commit()
	level = LEVEL_FULL


func box_count() -> int:
	return _boxes.size()


## What this chunk costs to draw, for the budget test in PLAN 12: one MultiMesh, so one draw
## call, twelve triangles an instance, and a transform and a colour per instance.
func stats() -> Dictionary:
	var instances := 0
	var draw_calls := 0
	for child in get_children():
		if child is MultiMeshInstance3D:
			var instance := child as MultiMeshInstance3D
			if instance.multimesh != null:
				instances += instance.multimesh.instance_count
			draw_calls += 1
		elif child is MeshInstance3D:
			draw_calls += 1
	return {
		"instances": instances,
		"draw_calls": draw_calls,
		"triangles": instances * 12,
		"mesh_bytes": instances * 64,
		"level": level,
	}


func _commit() -> void:
	_commit_layer(_boxes, "Geometry")
	_commit_layer(_details, "Detail")
	_commit_layer(_interior, "Interior", interior_material())
	_boxes.clear()
	_details.clear()
	_interior.clear()


func _commit_layer(list: Array, node_name: String, material: Material = null) -> void:
	if list.is_empty():
		return
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	multimesh.instance_count = list.size()
	for i in list.size():
		var b: Dictionary = list[i]
		var basis := Basis.from_euler(Vector3(0, float(b.get("yaw", 0.0)), 0)).scaled(b["size"])
		multimesh.set_instance_transform(i, Transform3D(basis, b["pos"]))
		multimesh.set_instance_color(i, b["colour"])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material if material != null else shared_material()
	add_child(instance)


func _ensure_body() -> void:
	if body == null:
		body = StaticBody3D.new()
		body.name = "Body"
		add_child(body)
