class_name Chunk
extends Node3D
## One 64 m cell of the city. It collects every box drawn into it and commits them as a
## single MultiMesh, so a chunk costs one draw call, and it owns its collision body so
## streaming the chunk out frees the geometry and the collider together.

const LEVEL_EMPTY := 0
const LEVEL_BLOCKOUT := 1
const LEVEL_FULL := 2

## Preloaded by path so a stale class cache cannot silence the batching.
const PropBatch := preload("res://scripts/import/prop_batch.gd")

var coord := Vector2i.ZERO
var blocks: Array = []
var roads: Array = []
var level := LEVEL_EMPTY
var body: StaticBody3D = null

var _boxes: Array = []
var _details: Array = []
var _interior: Array = []
var _signs: Array = []
var _plates: Array = []
var _props: Array = []
var _colliders: Array = []
## A hash of every piece this chunk was built from, so a rebuild can be compared against the
## build it replaced instead of being taken on trust.
var last_signature := ""
## The hash is what a test uses to prove a rebuild from the cache is the same build. It costs a
## few mixes per piece, so it is asked for rather than paid for on every commit.
static var record_signature := false
## Every piece the view makes, when a test or a measurement asks for it. Off in the game: the arrays
## cost memory and nothing reads them, and this is the only way to ask what a frame is actually
## made of instead of guessing from the picture.
static var record_all := false
static var recorded: Array = []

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
	_plates.clear()
	_colliders.clear()
	last_signature = ""
	level = LEVEL_EMPTY


## A box the view wants drawn here. Colour rides on the instance, so every box in the
## chunk shares one material and one draw call.
func add_box(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_check_size(size, pos, "box")
	_boxes.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})
	if record_all:
		recorded.append({"size": size, "pos": pos, "colour": colour, "layer": "box"})


## Something inside a shop, drawn unshaded because it is lit by the shop's own lamps.
func add_interior(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_check_size(size, pos, "interior")
	_interior.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})
	if record_all:
		recorded.append({"size": size, "pos": pos, "colour": colour, "layer": "interior"})


## A piece of facade detail: a shopfront band, an awning, a window, a parapet. Same shape as a
## box, drawn from its own MultiMesh so the chunk costs one more draw call and no more, and so
## detail can be dropped without touching the mass of the building.
func add_detail(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	_check_size(size, pos, "detail")
	_details.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})
	if record_all:
		recorded.append({"size": size, "pos": pos, "colour": colour, "layer": "detail"})


## A shipped model the view wants standing here: a lamp, a bin, a crate. The chunk gathers them by
## kind and commits one MultiMesh per kind, so a street of forty crates is one draw call rather than
## forty nodes. Returns false when that kind has no model, and the caller draws its boxes instead.
##
## Roads go through this rather than building their own batch: a chunk with two streets in it used
## to end up with two nodes called Prop_crate_0, Godot renamed the second one, and every count of
## the built world read one street's worth short. A name that a reader can trust is worth the
## indirection.
func add_prop(kind: String, at: Transform3D, colour: Color = Color(1, 1, 1)) -> bool:
	if not PropBatch.has_model(kind):
		return false
	_props.append({"kind": kind, "transform": at, "colour": colour})
	return true


## A solid that also stops the player, recorded so a rebuild from the cache can make it again.
func add_collider(size: Vector3, pos: Vector3) -> void:
	_check_size(size, pos, "collider")
	_colliders.append({"size": size, "pos": pos})
	_add_collision_shape(size, pos)


func detail_count() -> int:
	return _details.size()


## Where a name board is and which name belongs on it. The board's geometry is detail; the name
## is drawn by the sign pool, so a chunk carries the anchors and the pool decides which ones are
## near enough to read. Streaming the chunk out drops its anchors with it.
func add_sign(anchor: Transform3D, width: float, name_index: int) -> void:
	_signs.append({"anchor": anchor, "width": width, "index": name_index})


func signs() -> Array:
	return _signs


## Where a street name plate stands and what it says. Its own list, not the shop boards': a plate
## is drawn by its own pool, so street names cannot take a shop's name off the street.
func add_plate(anchor: Transform3D, width: float, text: String, board_h: float) -> void:
	_plates.append({"anchor": anchor, "width": width, "text": text, "board_h": board_h})


func plates() -> Array:
	return _plates


func plate_count() -> int:
	return _plates.size()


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
	# The wall kind, the roof kind and the roof props of every building come from the district, so
	# they are applied here rather than inside the facade: the chunk owns the detail layer and the
	# props batch, and this pass writes into both.
	var spec: Dictionary = view.city.get("spec", {})
	for block in blocks:
		view.draw_block(block, self, body)
		BuildingDressing.dress_block(self, block, spec)
	for edge in roads:
		view.draw_road(edge, self)
	_commit()
	level = LEVEL_FULL


## Take a building's pieces as they were made the first time, instead of making them again.
func absorb(pieces: PieceSet) -> void:
	_boxes.append_array(pieces.boxes)
	_details.append_array(pieces.details)
	_interior.append_array(pieces.interiors)
	_signs.append_array(pieces.signs)
	_plates.append_array(pieces.plates)
	for value in pieces.props:
		var prop: Dictionary = value
		_props.append({"kind": String(prop["kind"]), "transform": prop["transform"],
			"colour": prop.get("colour", Color(1, 1, 1))})
	_colliders.append_array(pieces.colliders)
	if record_all:
		for pair in [["box", pieces.boxes], ["detail", pieces.details], ["interior", pieces.interiors]]:
			for value in pair[1]:
				var piece: Dictionary = value
				recorded.append({"size": piece["size"], "pos": piece["pos"],
					"colour": piece["colour"], "layer": String(pair[0])})
	for value in pieces.colliders:
		var collider: Dictionary = value
		_add_collision_shape(collider["size"], collider["pos"])


func _add_collision_shape(size: Vector3, pos: Vector3) -> void:
	if body == null:
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = pos
	body.add_child(shape)


## Every piece in the order it will be drawn, as one number. Integer arithmetic, because this
## runs on every commit and formatting a few thousand floats to text is not a rebuild cost the
## player should pay.
func _piece_signature() -> String:
	var h := 2166136261
	h = _mix_pieces(h, _boxes, 1)
	h = _mix_pieces(h, _details, 2)
	h = _mix_pieces(h, _interior, 3)
	for p in _props:
		var at: Transform3D = p["transform"]
		h = _mix(h, 4)
		h = _mix(h, String(p["kind"]).hash())
		h = _mix(h, roundi(at.origin.x * 1000.0))
		h = _mix(h, roundi(at.origin.y * 1000.0))
		h = _mix(h, roundi(at.origin.z * 1000.0))
		h = _mix(h, roundi(rad_to_deg(atan2(at.basis.z.x, at.basis.z.z)) * 10.0))
	for s in _signs:
		var anchor: Transform3D = s["anchor"]
		h = _mix(h, roundi(anchor.origin.x * 1000.0))
		h = _mix(h, roundi(anchor.origin.y * 1000.0))
		h = _mix(h, roundi(anchor.origin.z * 1000.0))
		h = _mix(h, int(s["index"]))
	return "%d,%d,%d,%d,%d,%d" % [h, _boxes.size(), _details.size(), _interior.size(),
		_colliders.size(), _props.size()]


static func _mix_pieces(h: int, list: Array, kind: int) -> int:
	for b in list:
		var size: Vector3 = b["size"]
		var pos: Vector3 = b["pos"]
		var colour: Color = b["colour"]
		h = _mix(h, kind)
		h = _mix(h, roundi(size.x * 1000.0))
		h = _mix(h, roundi(size.y * 1000.0))
		h = _mix(h, roundi(size.z * 1000.0))
		h = _mix(h, roundi(pos.x * 1000.0))
		h = _mix(h, roundi(pos.y * 1000.0))
		h = _mix(h, roundi(pos.z * 1000.0))
		h = _mix(h, roundi(colour.r * 10000.0))
		h = _mix(h, roundi(colour.g * 10000.0))
		h = _mix(h, roundi(colour.b * 10000.0))
		h = _mix(h, roundi(float(b.get("yaw", 0.0)) * 1000.0))
	return h


static func _mix(h: int, value: int) -> int:
	return ((h ^ value) * 16777619) & 0x7fffffff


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
	last_signature = _piece_signature() if record_signature else ""
	_commit_layer(_boxes, "Geometry")
	_commit_layer(_details, "Detail")
	_commit_layer(_interior, "Interior", interior_material())
	_commit_props()
	_boxes.clear()
	_details.clear()
	_interior.clear()


## The models a building carries, one MultiMesh per kind, the same batching the street's dressing
## goes through: a district's roofs would otherwise be one draw call per tank.
func _commit_props() -> void:
	if _props.is_empty():
		return
	var batch := PropBatch.new()
	for value in _props:
		var entry: Dictionary = value
		var colour: Color = entry.get("colour", Color(1, 1, 1))
		batch.add(String(entry["kind"]), entry["transform"], colour)
		# What the chunk was asked to draw, with the colour it was given: a MultiMesh's instance
		# colours read back as black under the headless renderer, so this is the only way a test can
		# ask whether the street's awnings are more than one canvas.
		if record_all:
			recorded.append({"kind": String(entry["kind"]), "pos": (entry["transform"] as Transform3D).origin,
				"size": batch.size_of(String(entry["kind"])), "colour": colour, "layer": "prop"})
	for node in batch.build():
		add_child(node)
	_props.clear()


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
	# Building volumes still cast. Drawing decorative bands, roof trim and shop interiors again
	# into both shadow splits obscures the pavement without adding the street's main shadows.
	if node_name != "Geometry":
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _ensure_body() -> void:
	if body == null:
		body = StaticBody3D.new()
		body.name = "Body"
		add_child(body)
