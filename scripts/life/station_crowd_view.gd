class_name StationCrowdView
extends Node3D
## Draws the crowd at one station. Two MultiMeshInstance3D layers, bodies and heads, and
## nothing else: one draw call each, no collision body, no per person node. The people are
## data in StationCrowd; this node is the only thing that turns them into pixels.
##
## Lane A makes one of these per station and calls refresh() after the crowd steps. Call it at
## the crowd's own rate rather than every frame: the people move at walking pace, and a station
## of forty costs 2 draw calls and a third of a millisecond a refresh.

## The waiting people are drawn from the same baked poses the pavement uses - three shirt colours,
## each one surface with its colours in the vertices - instead of two plain boxes. A crowd of grey
## dominoes in a ring around the station was the phase 4 placeholder, and it read exactly as badly
## on screen as it sounds: nothing about it said "people".
const SHIRTS := 3
const POSE_DIR := "res://assets/models/characters"

var crowd: StationCrowd
var station_name := ""

var _layers: Array = []
var _capacity := 0
var _shown := 0
var pavement_height := 0.0


func setup(crowd_data: StationCrowd, for_station: String, capacity: int = StationCrowd.CAP) -> bool:
	if crowd_data == null:
		return false
	crowd = crowd_data
	station_name = for_station
	_capacity = maxi(capacity, 1)
	_layers.clear()
	for shirt in SHIRTS:
		# The idle clip's first pose: a person waiting at a station stands still, and a still person
		# needs one pose rather than an animation.
		var path := "%s/idle_pose_%d_00.res" % [POSE_DIR, shirt]
		var mesh: Mesh = load(path) if ResourceLoader.exists(path) else null
		if mesh == null:
			continue
		_layers.append(_layer("crowd_shirt_%d" % shirt, mesh))
	return not _layers.is_empty()


## One layer per shirt colour, each one surface, so a station of forty people costs three draw
## calls and every one of them is a person.
func _layer(layer_name: String, mesh: Mesh) -> MultiMeshInstance3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = _capacity
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = layer_name
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Redraw from the crowd's own state: where each person is, and which way they are facing.
func refresh() -> void:
	if crowd == null or _layers.is_empty():
		return
	var counts: Array = []
	for layer in _layers:
		counts.append(0)
	var shown := 0
	for agent in crowd.agents:
		if shown >= _capacity:
			break
		if String(agent.get("station", "")) != station_name:
			continue
		var flat: Vector2 = agent["pos"]
		var pos := Vector3(flat.x, pavement_height, flat.y)
		var basis := Basis(Vector3.UP, float(agent.get("yaw", 0.0)))
		# The shirt is the person's own identity, so the same person keeps the same colour from one
		# refresh to the next instead of flickering between layers.
		var bucket := int(agent.get("id", shown)) % _layers.size()
		var layer: MultiMeshInstance3D = _layers[bucket]
		layer.multimesh.set_instance_transform(int(counts[bucket]), Transform3D(basis, pos))
		counts[bucket] = int(counts[bucket]) + 1
		shown += 1
	_shown = shown
	for i in _layers.size():
		(_layers[i] as MultiMeshInstance3D).multimesh.visible_instance_count = int(counts[i])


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
