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

static var _material: StandardMaterial3D = null


static func shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.95
	return _material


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
	level = LEVEL_EMPTY


## A box the view wants drawn here. Colour rides on the instance, so every box in the
## chunk shares one material and one draw call.
func add_box(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_boxes.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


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
	if _boxes.is_empty():
		return
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	multimesh.instance_count = _boxes.size()
	for i in _boxes.size():
		var b: Dictionary = _boxes[i]
		var basis := Basis.from_euler(Vector3(0, float(b.get("yaw", 0.0)), 0)).scaled(b["size"])
		multimesh.set_instance_transform(i, Transform3D(basis, b["pos"]))
		multimesh.set_instance_color(i, b["colour"])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Geometry"
	instance.multimesh = multimesh
	instance.material_override = shared_material()
	add_child(instance)
	_boxes.clear()


func _ensure_body() -> void:
	if body == null:
		body = StaticBody3D.new()
		body.name = "Body"
		add_child(body)
