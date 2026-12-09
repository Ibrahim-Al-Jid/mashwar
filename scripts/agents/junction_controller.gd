class_name JunctionController
extends RefCounted
## The lights at the junctions: one cycle per junction, offset by where the junction is so the
## whole grid does not change at once, and the rule that a car waits at a red.
##
## A junction is controlled when three or more road arms can be entered from it; a bend is not.
## Each junction gives green to one approach at a time and takes the approaches in turn, with
## amber to clear the box and a moment of all red between phases. A car that is already inside
## its stopping distance when the light changes is committed and goes on: stopping inside a
## junction is worse than clearing it, and that is the only crossing on anything but green this
## file allows.

const GREEN_S := 9.0
const AMBER_S := 3.0
const ALL_RED_S := 2.0
const BOX_M := 3.5
const BRAKE_MPS2 := 7.0
const DEFAULT_STOP_LINE_M := 10.0
## Two approaches whose bearings are this far apart do not cross each other and may go together.
const CLEAR_BEARING_RAD := 1.75
## Two arms this close to the same axis carry traffic over each other's crossings: the arm
## itself, and the arm opposite it. A right angle is a crossing a person walks with.
const WALK_AXIS_RAD := 0.6
## A car in the box closes the crossing it is driving over to cars that are not yet in it. The
## hold is conditional on that car still going somewhere: an unconditional box rule over a lit
## junction deadlocks it, and the only thing that makes this one safe is that it lets go when the
## occupant has stood still for a few steps.
const BOX_MOVING_MPS := 0.2
const BOX_PATIENCE_STEPS := 3

enum Light { RED, GREEN, AMBER }

var graph: CityGraph
var cfg: Dictionary = {}
var junctions: Array[int] = []
var crossings := 0
var violations := 0
var held := 0
var box_expired := 0

var _arms: Dictionary = {}        # node -> Array[int] of approach edge ids
var _groups: Dictionary = {}      # node -> Array of Arrays of edge ids, one group per phase
var _bearing: Dictionary = {}     # node -> {edge id: bearing of the arm}
var _phase: Dictionary = {}       # node -> index into _arms
var _elapsed: Dictionary = {}     # node -> seconds into the current phase
var _committed: Dictionary = {}   # car id -> the junction it is committed through
var _in_box: Dictionary = {}      # car id -> [node, edge_id] while it is inside a junction
var _box_still: Dictionary = {}   # car id -> steps it has been in the box without moving
var _box_seen: Dictionary = {}     # car ids the fleet offered this step
## The people walking these streets, set once by CityLife. A car yields to one already in the road.
var pedestrians: Array = []
## How far the crossing stands from the junction centre: the pavement offset the people walk on.
## A car waits behind it, so its front comes to rest outside the crossing rather than on it.
var crossing_m := 3.4
var _previous: Dictionary = {}    # car id -> [edge_id, b_node] from the last step
var _stop_line := DEFAULT_STOP_LINE_M


func setup(graph_data: CityGraph, traffic_cfg: Dictionary = {}) -> bool:
	graph = graph_data
	cfg = traffic_cfg
	_stop_line = float(cfg.get("stop_line_m", DEFAULT_STOP_LINE_M))
	junctions.clear()
	if graph == null:
		return false
	for node in graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION):
		var record: Dictionary = graph.junction_record(node)
		var arms: Array = []
		var bearings: Dictionary = {}
		for arm in record["arms"]:
			if not bool(arm["can_enter"]):
				continue
			if int(arm["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			arms.append(int(arm["edge"]))
			bearings[int(arm["edge"])] = float(arm["bearing"])
		if arms.size() < 3:
			continue
		junctions.append(node)
		_arms[node] = arms
		_bearing[node] = bearings
		var groups := _group_arms(arms, bearings)
		_groups[node] = groups
		var pos: Vector2 = record["pos"]
		var phase_len := GREEN_S + AMBER_S + ALL_RED_S
		var offset := fposmod(absf(pos.x) * 0.37 + absf(pos.y) * 0.61, phase_len * float(groups.size()))
		_phase[node] = int(offset / phase_len) % groups.size()
		_elapsed[node] = fposmod(offset, phase_len)
	return not junctions.is_empty()


## Approaches that do not cross each other share a phase: opposite arms go together, and a
## junction turns on two phases rather than one arm at a time, which is what keeps the wait
## down to a cycle and a half instead of three.
func _group_arms(arms: Array, bearings: Dictionary) -> Array:
	var sorted := arms.duplicate()
	sorted.sort_custom(func(a: int, b: int) -> bool: return float(bearings[a]) < float(bearings[b]))
	var groups: Array = []
	for edge in sorted:
		var placed := false
		for group in groups:
			var clear := true
			for other in group:
				if absf(angle_difference(float(bearings[edge]), float(bearings[other]))) < CLEAR_BEARING_RAD:
					clear = false
					break
			if clear:
				group.append(edge)
				placed = true
				break
		if not placed:
			groups.append([edge])
	return groups


func phase_seconds() -> float:
	return GREEN_S + AMBER_S + ALL_RED_S


## One tick: every junction moves along its own cycle.
func step(delta: float) -> void:
	# An entry keyed by a car id outlives the car: a car that leaves the fleet, or is rebuilt with
	# a new id, would otherwise keep holding a box it is not in. Forget every id the fleet did not
	# offer this step. An id that survives the thing it names is the defect this is here to stop.
	for car_id in _in_box.keys():
		if not _box_seen.has(car_id):
			_in_box.erase(car_id)
			_box_still.erase(car_id)
			_committed.erase(car_id)
	_box_seen.clear()
	var phase_len := phase_seconds()
	for node in junctions:
		var elapsed := float(_elapsed[node]) + delta
		while elapsed >= phase_len:
			elapsed -= phase_len
			_phase[node] = (int(_phase[node]) + 1) % (_groups[node] as Array).size()
		_elapsed[node] = elapsed


func light(node: int) -> int:
	if not _elapsed.has(node):
		return Light.RED
	var elapsed := float(_elapsed[node])
	if elapsed < GREEN_S:
		return Light.GREEN
	if elapsed < GREEN_S + AMBER_S:
		return Light.AMBER
	return Light.RED


## True when this approach has the right to cross: its own green, or its amber to finish on.
func green_edge(node: int, edge_id: int) -> bool:
	if not _arms.has(node) or light(node) == Light.RED:
		return false
	var groups: Array = _groups[node]
	var group: Array = groups[int(_phase[node]) % groups.size()]
	return group.has(edge_id)


## The approach edges a junction takes in turn.
func approaches(node: int) -> Array:
	return _arms.get(node, [])


## The approaches that share one phase, in the order the junction runs them.
func phases(node: int) -> Array:
	return _groups.get(node, [])


## How far apart two approaches' bearings are, in radians.
func bearing_gap(node: int, a: int, b: int) -> float:
	var bearings: Dictionary = _bearing.get(node, {})
	if not bearings.has(a) or not bearings.has(b):
		return 0.0
	return absf(angle_difference(float(bearings[a]), float(bearings[b])))


## True when a person may step off the kerb and cross the arm `edge_id` at this junction.
##
## The traffic that would drive over that crossing is the traffic on the arm itself and on the
## arm opposite it: a car coming up the arm drives across the stripes at the kerb, and a car
## coming the other way drives out over them. Both have the same bearing, so the rule is one
## line: a crossing is walkable when nothing moving shares its axis. The traffic that runs
## alongside it, at right angles, is the traffic a person walks with.
##
## A person may step off the kerb when their own street is the one flowing - the street they cross
## is then red - and when the green left covers the walk they are about to make. They stand on
## amber and all red, which is when the committed cars clear the box. An uncontrolled junction has
## no phase to wait for.
func walkable(node: int, edge_id: int, walk_seconds: float = 0.0) -> bool:
	if graph == null:
		return false
	if not _arms.has(node):
		return true
	if light(node) != Light.GREEN:
		return false
	var groups: Array = _groups[node]
	var group: Array = groups[int(_phase[node]) % groups.size()]
	# A person walking along one street steps across the other, so the question is whether their
	# own street is the one flowing: when it is, the street they cross is red and the traffic that
	# would drive over them is standing. Ask about the arm they walk along, never the one they cross.
	var own_flowing := group.has(edge_id)
	if not own_flowing:
		for moving in group:
			if shares_axis(node, edge_id, moving):
				own_flowing = true
				break
	if not own_flowing:
		return false
	# Stepping off the kerb is a promise to be across before the other street moves.
	var left := GREEN_S - float(_elapsed[node])
	if left < walk_seconds:
		return false
	# A car already in the box on the street being crossed is the one thing that cannot stop for a
	# person, whatever the light says.
	for car_id in _in_box:
		var where: Array = _in_box[car_id]
		if int(where[0]) == node and not shares_axis(node, edge_id, int(where[1])):
			return false
	return true


## True when traffic on one of these two arms drives over the other's crossing: same direction,
## or the opposite one.
func shares_axis(node: int, a: int, b: int) -> bool:
	var gap := bearing_gap(node, a, b)
	return gap < WALK_AXIS_RAD or gap > PI - WALK_AXIS_RAD


## The arms a person may cross at this junction right now.
func walkable_arms(node: int) -> Array:
	var out: Array = []
	for edge in approaches(node):
		if walkable(node, edge):
			out.append(edge)
	return out


func is_controlled(node: int) -> bool:
	return _arms.has(node)


func is_committed(car_id: int) -> bool:
	return _committed.has(car_id)


## True when the car must stand and wait for the light.
func blocks(car: TrafficAgent) -> bool:
	if car == null or graph == null:
		return false
	_box_seen[car.id] = true
	_observe(car)
	var node: int = car.b_node
	if not _arms.has(node):
		return false
	var to_node: float = car.pos.distance_to(graph.node_pos(node))
	if to_node > _stop_line:
		# A car this far from the junction is not in its box. Without this, an occupant is only
		# ever cleared from inside the box, so cars that drive on keep a phantom entry at every
		# junction they ever committed to, and the box holds traffic that is not there.
		if _in_box.has(car.id):
			_in_box.erase(car.id)
			_box_still.erase(car.id)
			_committed.erase(car.id)
		return false
	var commit_m := maxf(BOX_M, car.speed * car.speed / (2.0 * BRAKE_MPS2) + 1.0)
	# A car whose front has reached the crossing has to clear it: it cannot stop behind a kerb it
	# has already crossed, and the crossing starts where the pavement does.
	var front := to_node - car.half_length()
	if to_node <= commit_m or front <= crossing_m:
		# Close enough that it cannot stop cleanly: it clears the box instead of standing in it,
		# unless a car already in there is crossing its path and still moving.
		if not _committed.has(car.id) and (_box_blocked(node, car.edge_id, car.id) or (front > crossing_m and _person_in_road(node, car.edge_id))):
			held += 1
			return true
		_committed[car.id] = node
		_in_box[car.id] = [node, car.edge_id]
		return false
	if green_edge(node, car.edge_id):
		if _box_blocked(node, car.edge_id, car.id) or (front > crossing_m and _person_in_road(node, car.edge_id)):
			held += 1
			return true
		return false
	held += 1
	return true


## True when a person is walking a crossing over this car's street at this junction. A car yields
## to someone already in the road, the same way the box makes it yield to a car: conditional, and
## it ends by itself when the person reaches the far kerb.
func _person_in_road(node: int, edge_id: int) -> bool:
	for person in pedestrians:
		if person == null or int(person.cross_node) != node:
			continue
		if int(person.cross_state) != 2:
			continue
		if not shares_axis(node, int(person.edge_id), edge_id):
			return true
	return false


## True when a car already inside this junction came in on a different arm and is still going
## somewhere. A car that came in on this one's own arm is the queue ahead of it, which the queue
## floor already holds, so that is the one case the box leaves alone. An occupant that has stood still for the patience does not hold the entrant:
## the hold expires rather than locking the junction.
func _box_blocked(node: int, edge_id: int, self_id: int) -> bool:
	for other_id in _in_box:
		if int(other_id) == self_id:
			continue
		var where: Array = _in_box[other_id]
		if int(where[0]) != node:
			continue
		if int(where[1]) == edge_id:
			continue
		if int(_box_still.get(other_id, 0)) < BOX_PATIENCE_STEPS:
			return true
		box_expired += 1
	return false


## Counts the crossings, and the ones that were not on green and not committed. Kept here so
## the number is taken from the traffic as it runs; the test counts them again on its own.
func _observe(car: TrafficAgent) -> void:
	var previous: Variant = _previous.get(car.id)
	if previous != null:
		var prev_edge := int(previous[0])
		var prev_b := int(previous[1])
		if int(car.a_node) == prev_b and _arms.has(prev_b):
			crossings += 1
			if not green_edge(prev_b, prev_edge) and not is_committed(car.id):
				violations += 1
	_previous[car.id] = [car.edge_id, car.b_node]
	if _in_box.has(car.id):
		if absf(car.speed) < BOX_MOVING_MPS:
			_box_still[car.id] = int(_box_still.get(car.id, 0)) + 1
		else:
			_box_still[car.id] = 0
	if _committed.has(car.id):
		var committed_node: int = _committed[car.id]
		if int(car.a_node) != committed_node and int(car.b_node) != committed_node:
			_committed.erase(car.id)
			_in_box.erase(car.id)
			_box_still.erase(car.id)


func snapshot() -> Dictionary:
	return {
		"junctions": junctions.size(),
		"crossings": crossings,
		"violations": violations,
		"held": held,
		"box_expired": box_expired,
	}
