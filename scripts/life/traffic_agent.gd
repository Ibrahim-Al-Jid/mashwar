class_name TrafficAgent
extends RefCounted
## One vehicle in traffic, on rails over the road graph: it holds a lane, keeps a gap to the
## car in front of it in that lane, and gives way at a junction.
##
## Position comes from the edge it is on and how far along it is, not from integrating a
## heading. That is what makes "no pile-up" checkable: two cars in the same lane cannot occupy
## the same metres, because the only thing that moves a car forward is the gap in front of it.
##
## It is a plain object, not a body: the city is flat, only the player needs physics, and a
## plain object can be simulated for ten minutes in a fraction of a second.

const ACCEL_MPS2 := 3.2
const BRAKE_MPS2 := 7.0

var id := 0
var graph: CityGraph
var kind: Dictionary = {}
var route := PackedInt64Array()
var route_index := 1

var edge_id := -1
var a_node := -1
var b_node := -1
var length := 0.0
var progress := 0.0
var lane_offset := 1.6
var pos := Vector2.ZERO
var heading := Vector2.RIGHT
var speed := 0.0

var travelled := 0.0
var stopped_s := 0.0
var worst_stop_s := 0.0
var patience_s := 0.0
var waiting := false
var needs_destination := false
var stalled := false
## Set when the driver has been held long enough to sound the horn, and cleared by whoever reads it:
## one honk per hold, not one per step.
var honked := false
var safe_gap := 7.0
var min_gap := 3.0


func setup(graph_data: CityGraph, kind_data: Dictionary, start_node: int, destination: int, agent_id: int) -> void:
	graph = graph_data
	kind = kind_data
	id = agent_id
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
	var forward: bool = int(edge["a"]) == a_node
	lane_offset = graph.lane_offset(edge_id, forward, 0)
	progress = 0.0
	heading = direction
	pos = a_pos + _lateral()


## `gap_m` is the clear distance to the car in front in this lane, `leader_speed` its speed.
## `blocked` is a junction the car may not enter yet.
func advance(delta: float, gap_m: float, leader_speed: float, blocked: bool) -> void:
	if needs_destination or length <= 0.0:
		return
	var desired := float(kind.get("speed_mps", 9.0))
	if gap_m < safe_gap:
		desired = minf(desired, leader_speed * 0.9)
	if gap_m < min_gap:
		desired = 0.0
	if blocked:
		desired = 0.0
	waiting = desired < 0.05
	if desired > speed:
		speed = minf(desired, speed + ACCEL_MPS2 * delta)
	else:
		speed = maxf(desired, speed - BRAKE_MPS2 * delta)

	var step_distance := speed * delta
	progress += step_distance
	travelled += step_distance
	if speed < 0.3:
		stopped_s += delta
		worst_stop_s = maxf(worst_stop_s, stopped_s)
	else:
		stopped_s = 0.0

	while progress >= length:
		var leftover := progress - length
		route_index += 1
		if route_index >= route.size():
			needs_destination = true
			speed = minf(speed, 2.0)
			progress = length
			break
		_begin_leg()
		progress = minf(leftover, length)
		if length <= 0.1:
			break
	var a_pos: Vector2 = graph.node_pos(a_node)
	pos = a_pos + _lateral() + heading * progress


## Half the body's length: the number that turns a gap between centres into a gap between
## bumpers, which is what a queue at a light is made of.
func half_length() -> float:
	return maxf(float(kind.get("length_m", 4.4)) * 0.5, 0.5)


## The floor under the brake. The gap model brakes for the car ahead, but a leader that stops
## dead - at a red light, say - can be closed on faster than a car can stop, and a step is a
## fifth of a second. This is the position the car may not pass, whatever the brake managed.
## The leader's own speed, when the caller knows it, so a car that has merely closed up does not
## stop dead and then re-accelerate every step: it may keep moving, no faster than the car in
## front. Stopping it dead was a stutter in a queue and, worse, it inflated stopped_s - the number
## the stall detector reads - so a long enough jam could take cars off the road that were queued
## and never stalled.
func hold_behind(limit: float, leader_speed: float = 0.0) -> void:
	if progress <= limit:
		return
	progress = maxf(limit, 0.0)
	speed = minf(speed, maxf(leader_speed, 0.0))
	var a_pos: Vector2 = graph.node_pos(a_node)
	pos = a_pos + _lateral() + heading * progress


## The offset from the edge centreline to this car's own side of the road, always to the right of
## the direction it is travelling. The graph signs the offset by direction and the perpendicular
## flips with the heading as well, so multiplying the two put both directions on the same side of
## the centreline: oncoming cars drove through each other down one lane.
func _lateral() -> Vector2:
	return Vector2(heading.y, -heading.x) * absf(lane_offset)


func next_target_pos() -> Vector2:
	if b_node < 0:
		return pos
	return graph.node_pos(b_node)


func current_edge() -> int:
	return edge_id
