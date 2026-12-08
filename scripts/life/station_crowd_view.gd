class_name StationCrowdView
extends Node3D
## Draws the crowd at one station. Two MultiMeshInstance3D layers, bodies and heads, and
## nothing else: one draw call each, no collision body, no per person node. The people are
## data in StationCrowd; this node is the only thing that turns them into pixels.
##
## Lane A makes one of these per station and calls refresh() after the crowd steps. Call it at
## the crowd's own rate rather than every frame: the people move at walking pace, and a station
## of forty costs 2 draw calls and a third of a millisecond a refresh.

const BODY_SIZE := Vector3(0.42, 1.30, 0.28)
const HEAD_SIZE := Vector3(0.20, 0.22, 0.20)

var crowd: StationCrowd
var station_name := ""

var _bodies: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _capacity := 0
var _shown := 0


func setup(crowd_data: StationCrowd, for_station: String, capacity: int = StationCrowd.CAP) -> bool:
	if crowd_data == null:
		return false
	crowd = crowd_data
	station_name = for_station
	_capacity = maxi(capacity, 1)
	_bodies = _layer("crowd_bodies", BODY_SIZE, BODY_SIZE.y * 0.5)
	_heads = _layer("crowd_heads", HEAD_SIZE, BODY_SIZE.y + HEAD_SIZE.y * 0.5)
	return _bodies != null and _heads != null


func _layer(layer_name: String, size: Vector3, centre_y: float) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = _capacity
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = layer_name
	node.multimesh = mm
	node.set_meta("centre_y", centre_y)
	add_child(node)
	return node


## Redraw from the crowd's own state: where each person is, and which way they are facing.
func refresh() -> void:
	if crowd == null or _bodies == null or _heads == null:
		return
	var shown := 0
	# Straight off the crowd's own people, not a snapshot copy: this runs while the frame is
	# being built, and a dictionary per person per frame is work the phone does not need.
	for agent in crowd.agents:
		if shown >= _capacity:
			break
		if String(agent.get("station", "")) != station_name:
			continue
		var flat: Vector2 = agent["pos"]
		var pos := Vector3(flat.x, 0.0, flat.y)
		var basis := Basis(Vector3.UP, float(agent.get("yaw", 0.0)))
		_bodies.multimesh.set_instance_transform(shown, Transform3D(basis, pos + Vector3(0.0, float(_bodies.get_meta("centre_y")), 0.0)))
		_heads.multimesh.set_instance_transform(shown, Transform3D(basis, pos + Vector3(0.0, float(_heads.get_meta("centre_y")), 0.0)))
		shown += 1
	_shown = shown
	_bodies.multimesh.visible_instance_count = shown
	_heads.multimesh.visible_instance_count = shown


func visible_people() -> int:
	return _shown


## One draw call per MultiMeshInstance3D that carries a multimesh, counted rather than claimed.
func draw_calls() -> int:
	var count := 0
	for child in get_children():
		var node := child as MultiMeshInstance3D
		if node != null and node.multimesh != null and node.multimesh.visible_instance_count > 0:
			count += 1
	return count


## Anything in this subtree that collides. The player is the only thing in a station that does.
func bodies() -> int:
	var count := 0
	for node in find_children("*", "CollisionObject3D", true, false):
		count += 1
	for node in find_children("*", "CollisionShape3D", true, false):
		count += 1
	return count


## Triangles this view asks the frame to draw, from the meshes it actually holds.
func triangles() -> int:
	var count := 0
	for child in get_children():
		var node := child as MultiMeshInstance3D
		if node == null or node.multimesh == null or node.multimesh.mesh == null:
			continue
		var arrays: Array = node.multimesh.mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var per_instance: int = 0
		if indices.size() > 0:
			per_instance = indices.size() / 3
		else:
			per_instance = vertices.size() / 3
		count += per_instance * node.multimesh.visible_instance_count
	return count
