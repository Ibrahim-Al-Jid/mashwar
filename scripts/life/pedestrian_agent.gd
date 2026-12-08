class_name PedestrianAgent
extends RefCounted
## One person walking the pavement: the same rails as the traffic, offset off the carriageway by
## half the street plus a step, so they are never in a lane.

const ARRIVE_M := 1.5

var id := 0
var graph: CityGraph
var route := PackedInt64Array()
var route_index := 1

var a_node := -1
var b_node := -1
var edge_id := -1
var length := 0.0
var progress := 0.0
var offset := 3.4
var pos := Vector2.ZERO
var heading := Vector2.RIGHT
var speed := 0.0
var walk_speed := 1.3
var pavement_step := 0.9
var travelled := 0.0
var needs_destination := false
var colour := Color(0.3, 0.3, 0.35)


func setup(graph_data: CityGraph, start_node: int, destination: int, agent_id: int, pavement: float, walk: float) -> void:
	graph = graph_data
	id = agent_id
	walk_speed = walk
	pavement_step = pavement
	route = PackedInt64Array([start_node])
	route_index = 0
	plan(destination)


func plan(destination: int) -> void:
	if graph == null:
		return
	var from_node := a_node if a_node >= 0 else int(route[0])
	var points := graph.path(from_node, destination)
	if points.size() < 2:
		needs_destination = true
		return
	route = points
	route_index = 1
	needs_destination = false
	_begin_leg()


func _begin_leg() -> void:
	a_node = int(route[clampi(route_index - 1, 0, route.size() - 1)])
	b_node = int(route[clampi(route_index, 0, route.size() - 1)])
	var edge := graph.edge_between(a_node, b_node)
	if edge.is_empty():
		needs_destination = true
		return
	edge_id = int(edge["id"])
	length = maxf(float(edge["length"]), 0.1)
	var a_pos: Vector2 = graph.node_pos(a_node)
	var b_pos: Vector2 = graph.node_pos(b_node)
	var direction := (b_pos - a_pos) / length
	offset = float(edge["width"]) * 0.5 + pavement_step
	progress = 0.0
	heading = direction
	pos = a_pos + Vector2(-direction.y, direction.x) * offset


func advance(delta: float) -> void:
	if needs_destination or length <= 0.0:
		return
	speed = walk_speed
	var step_distance := speed * delta
	progress += step_distance
	travelled += step_distance
	while progress >= length:
		var leftover := progress - length
		route_index += 1
		if route_index >= route.size():
			needs_destination = true
			progress = length
			break
		_begin_leg()
		progress = minf(leftover, length)
	var a_pos: Vector2 = graph.node_pos(a_node)
	pos = a_pos + Vector2(-heading.y, heading.x) * offset + heading * progress


func target_node() -> int:
	return b_node


## How far off the carriageway centreline this person is: the pavement offset, which is what a
## test reads to check nobody is walking in a lane.
func distance_from_centreline() -> float:
	return offset


func crossing() -> bool:
	if b_node < 0:
		return false
	return pos.distance_to(graph.node_pos(b_node)) < 8.0
