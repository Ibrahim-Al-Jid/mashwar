class_name CityView
extends Node3D
## Turns a generated district into meshes and collision.
##
## Phase 1 block-out: flat colour, no textures, no props. The point is that the streets,
## the blocks, the station and the anchors are all visible and solid, so the vehicle can
## be driven against them.

const ASPHALT := Color(0.21, 0.20, 0.19)
const PAVEMENT := Color(0.44, 0.41, 0.37)
const STATION_COLOUR := Color(0.72, 0.18, 0.16)  # Line 1 red, as a placeholder marker
const SHOP_COLOUR := Color(0.93, 0.60, 0.16)
const HOME_COLOUR := Color(0.22, 0.52, 0.58)
const GARAGE_COLOUR := Color(0.24, 0.55, 0.28)
const PETROL_COLOUR := Color(0.85, 0.78, 0.20)

var city: Dictionary = {}

var _materials: Dictionary = {}
var _collision: StaticBody3D
var _built := false


func build(city_data: Dictionary) -> void:
	city = city_data
	if _built:
		for child in get_children():
			child.queue_free()
		_materials.clear()
	_built = true
	_collision = StaticBody3D.new()
	_collision.name = "CityCollision"
	add_child(_collision)
	_build_ground()
	_build_blocks()
	_build_landmarks()
	_build_anchor_markers()


func _build_ground() -> void:
	var size: Vector2 = city["size"]
	_box(Vector3(size.x + 160.0, 0.4, size.y + 160.0), Vector3(size.x * 0.5, -0.2, size.y * 0.5), ASPHALT, true)


func _build_blocks() -> void:
	for block in city["blocks"]:
		var rect: Rect2 = block["rect"]
		var centre := Vector3(rect.get_center().x, 0.09, rect.get_center().y)
		_box(Vector3(rect.size.x, 0.18, rect.size.y), centre, PAVEMENT)
		var lots: Array = block.get("lots", [])
		var heights: Array = block.get("heights", [])
		var colour := Color(String(block.get("colour", "#c9b49a")))
		var anchor_lot: int = int(block.get("anchor_lot", -1))
		var anchor_kind: String = String(block.get("anchor_kind", ""))
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var height: float = heights[i]
			var pos := Vector3(lot.get_center().x, height * 0.5 + 0.18, lot.get_center().y)
			var shade := colour.darkened(float(i % 3) * 0.06)
			if i == anchor_lot:
				shade = SHOP_COLOUR if anchor_kind == "shop" else HOME_COLOUR
			_box(Vector3(lot.size.x * 0.94, height, lot.size.y * 0.94), pos, shade, true)


func _build_landmarks() -> void:
	# The station: a plaza slab, a canopy on columns, and a line coloured marker you can
	# see from a moving vehicle.
	var station_rect: Rect2 = city["station"]["rect"]
	var plaza := Vector3(station_rect.get_center().x, 0.24, station_rect.get_center().y)
	_box(Vector3(station_rect.size.x, 0.1, station_rect.size.y), plaza, Color(0.55, 0.53, 0.50))
	var canopy_height := 7.0
	_box(Vector3(station_rect.size.x * 0.55, 0.5, station_rect.size.y * 0.5), plaza + Vector3(0, canopy_height, 0), STATION_COLOUR, true)
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
		var offset: Vector3 = Vector3(corner.x * station_rect.size.x * 0.24, canopy_height * 0.5, corner.z * station_rect.size.y * 0.22)
		_box(Vector3(0.8, canopy_height, 0.8), plaza + offset, Color(0.62, 0.60, 0.56), true)

	# The garage: where the player starts, marked so it can be found again.
	var garage_rect: Rect2 = city["garage"]["rect"]
	_box(Vector3(garage_rect.size.x * 0.5, 5.0, garage_rect.size.y * 0.5),
		Vector3(garage_rect.get_center().x, 2.7, garage_rect.get_center().y), GARAGE_COLOUR, true)

	# The petrol station.
	var petrol_node: int = city["petrol"]["node"]
	var graph: CityGraph = city["graph"]
	var petrol_pos: Vector2 = graph.node_pos(petrol_node)
	_box(Vector3(14.0, 1.2, 10.0), Vector3(petrol_pos.x, 0.9, petrol_pos.y), PETROL_COLOUR, true)


func _build_anchor_markers() -> void:
	var graph: CityGraph = city["graph"]
	for node_id in city["shops"]:
		_marker(graph.node_pos(node_id), SHOP_COLOUR)
	for node_id in city["homes"]:
		_marker(graph.node_pos(node_id), HOME_COLOUR)


func _marker(pos: Vector2, colour: Color) -> void:
	_box(Vector3(1.6, 4.0, 1.6), Vector3(pos.x, 2.2, pos.y), colour)


func _box(size: Vector3, pos: Vector3, colour: Color, collide: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(colour)
	instance.position = pos
	add_child(instance)
	if collide:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = pos
		_collision.add_child(shape)
	return instance


func _material(colour: Color) -> StandardMaterial3D:
	var key := colour.to_html()
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.95
	_materials[key] = material
	return material
