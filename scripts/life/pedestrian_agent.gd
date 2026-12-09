class_name PedestrianAgent
extends RefCounted
## One person walking the pavement: the same rails as the traffic, offset off the carriageway by
## half the street plus a step, so they are never in a lane.
##
## A person keeps to one side of the street and only leaves the pavement to cross, at a junction
## and nowhere else. The crossing is a walk across the carriageway from one pavement to the other,
## and where there is a light it is walked on the light's say so: the person stands at the kerb
## until `light_query` allows it.

const ARRIVE_M := 1.5
## A person will not stand at a kerb for ever on a query that never says yes: a broken light must
## not turn the pavement into a queue of statues.
const CROSS_WAIT_MAX_S := 45.0

enum Cross { NONE, WAITING, WALKING }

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

## Which pavement of the street this person walks: +1 or -1 against the edge's own direction, so
## it is a physical side of the road and not a side of the direction they happen to be going.
var side := 1
## How often a person crosses when they reach a junction, 0 to 1. Most people walk on past.
var cross_share := 0.35
## Asked with a junction's node id; true means the walk signal is with them. Empty means there is
## no light at this crossing and the person crosses when they reach it.
var light_query := Callable()

var cross_state := Cross.NONE
var cross_node := -1
var cross_from := Vector2.ZERO
var cross_to := Vector2.ZERO
var cross_t := 0.0
var cross_seconds := 1.0
var waited_s := 0.0
var waiting_for_light := false
var crossings_made := 0
var crossings_unmarked := 0

var _rng := RandomNumberGenerator.new()


func setup(graph_data: CityGraph, start_node: int, destination: int, agent_id: int, pavement: float,
		walk: float, side_value: int = 1, cross_every: float = 0.35) -> void:
	graph = graph_data
	id = agent_id
	walk_speed = walk
	pavement_step = pavement
	side = 1 if side_value >= 0 else -1
	cross_share = clampf(cross_every, 0.0, 1.0)
	_rng.seed = agent_id * 7919 + 104729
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
	var travel: Vector2 = graph.node_pos(b_node) - graph.node_pos(a_node)
	var direction := travel / maxf(length, 0.001)
	# The pavement is a side of the street, measured off the edge's own direction, so the same
	# person stays on the same pavement whichever way along the street they are walking.
	var canonical: Vector2 = graph.node_pos(int(edge["b"])) - graph.node_pos(int(edge["a"]))
	if canonical.length_squared() < 0.0001:
		canonical = travel
	canonical = canonical.normalized()
	offset = float(edge["width"]) * 0.5 + pavement_step
	progress = 0.0
	heading = direction
	pos = graph.node_pos(a_node) + Vector2(-canonical.y, canonical.x) * float(side) * offset


func advance(delta: float) -> void:
	if cross_state == Cross.WAITING:
		waited_s += delta
		var allowed := true
		if light_query.is_valid():
			var arm := cross_arm()
			if arm >= 0:
				allowed = bool(light_query.call(cross_node, arm))
		if allowed or waited_s >= CROSS_WAIT_MAX_S:
			_start_across()
		return
	if cross_state == Cross.WALKING:
		cross_t += delta
		var t := clampf(cross_t / maxf(cross_seconds, 0.001), 0.0, 1.0)
		pos = cross_from.lerp(cross_to, t)
		speed = walk_speed
		if cross_t >= cross_seconds:
			cross_state = Cross.NONE
			side = -side
			crossings_made += 1
			waited_s = 0.0
			_begin_leg()
		return
	if needs_destination or length <= 0.0:
		return
	speed = walk_speed
	var step_distance := speed * delta
	progress += step_distance
	travelled += step_distance
	while progress >= length:
		var leftover := progress - length
		if not _finish_leg():
			progress = length
			return
		progress = minf(leftover, length)
	if cross_state != Cross.NONE:
		return
	var a_pos: Vector2 = graph.node_pos(a_node)
	var edge := graph.edges[edge_id]
	var canonical: Vector2 = graph.node_pos(int(edge["b"])) - graph.node_pos(int(edge["a"]))
	if canonical.length_squared() < 0.0001:
		canonical = heading
	canonical = canonical.normalized()
	pos = a_pos + Vector2(-canonical.y, canonical.x) * float(side) * offset + heading * progress


## Arriving at the end of a leg: cross here if this is a junction and the person chose to, else
## walk on along the next leg. Returns false when the route has run out.
func _finish_leg() -> bool:
	route_index += 1
	if route_index >= route.size():
		needs_destination = true
		return false
	if _should_cross(b_node):
		_begin_crossing(b_node)
		return true
	_begin_leg()
	return true


## A crossing point is a junction: the street's own crossings are drawn at junctions, and a person
## who stepped off the kerb mid-block would be crossing where there is nothing to cross on.
func _should_cross(node: int) -> bool:
	if graph.neighbours(node).size() < 3:
		return false
	return _rng.randf() < cross_share


func _begin_crossing(node: int) -> void:
	if graph.neighbours(node).size() < 3:
		crossings_unmarked += 1
		_begin_leg()
		return
	var here: Vector2 = graph.node_pos(node)
	cross_from = pos
	# Straight across the street: the point opposite, mirrored through the junction's centre. The
	# walk is timed by the width of the road, not by how far back along the street the person was
	# standing when they reached the junction - that distance is their approach, not their crossing.
	cross_to = here + (here - pos)
	cross_node = node
	var span := 2.0 * offset
	cross_seconds = maxf(span / maxf(walk_speed, 0.2), 0.4)
	cross_t = 0.0
	waited_s = 0.0
	heading = (cross_to - cross_from).normalized()
	cross_state = Cross.WAITING
	waiting_for_light = light_query.is_valid()


## The arm whose carriageway this crossing walks over: the street at the junction running across
## the person's direction of travel. Their own `edge_id` is the street they walked in on, and the
## arm straight ahead is the one that flows when the light is green, so neither is the arm to ask
## about - the perpendicular one is the traffic that can actually hit them.
func cross_arm() -> int:
	if cross_node < 0 or graph == null:
		return -1
	var best := -1
	var best_off := 2.0
	for other in graph.neighbours(cross_node):
		var edge := graph.edge_between(cross_node, other)
		if edge.is_empty():
			continue
		var dir := (graph.node_pos(other) - graph.node_pos(cross_node)).normalized()
		var off := absf(dir.dot(heading))
		if off < best_off:
			best_off = off
			best = int(edge["id"])
	return best


func _start_across() -> void:
	cross_state = Cross.WALKING
	cross_t = 0.0
	waiting_for_light = false


func target_node() -> int:
	return b_node


## How far off the carriageway centreline this person is: the pavement offset, which is what a
## test reads to check nobody is walking in a lane. Inside a crossing it is the distance left to
## the far kerb, because that is where the person actually is.
func distance_from_centreline() -> float:
	return offset


## In the carriageway, walking from one kerb to the other. This is the only time a person is off
## the pavement.
func crossing() -> bool:
	return cross_state == Cross.WALKING


## Standing at the kerb with the light against them.
func waiting() -> bool:
	return cross_state == Cross.WAITING
