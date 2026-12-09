class_name CityGraph
extends RefCounted
## The single core of the game: a seeded graph of nodes and edges.
##
## Districts are named regions of it, the metro is track edges and station nodes on it,
## a job is two nodes plus a cargo and a clock, vehicles are bodies bound to its road
## edges, and progression is reputation per region. Nothing else keeps its own copy of
## the world.

enum NodeKind { JUNCTION, STATION_ENTRANCE, PLATFORM, SHOP, HOME, PETROL, GARAGE, LOADING }
enum EdgeKind { ROAD, FOOTPATH, TRACK }

const NODE_KIND_NAMES := {
	NodeKind.JUNCTION: "junction",
	NodeKind.STATION_ENTRANCE: "station_entrance",
	NodeKind.PLATFORM: "platform",
	NodeKind.SHOP: "shop",
	NodeKind.HOME: "home",
	NodeKind.PETROL: "petrol",
	NodeKind.GARAGE: "garage",
	NodeKind.LOADING: "loading",
}

const EDGE_KIND_NAMES := {
	EdgeKind.ROAD: "road",
	EdgeKind.FOOTPATH: "footpath",
	EdgeKind.TRACK: "track",
}

var nodes: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var district_id: String = ""

## How many one-way streets the generator had to open to make the district strongly connected.
## Recorded so the number is one a person can check instead of a shape that quietly changed.
var opened_one_ways: int = 0

var _adjacency: Array = []  # node id -> Array[int] of edge ids
var _router := AStar2D.new()


func add_node(kind: int, pos: Vector2, tags: Dictionary = {}) -> int:
	var id := nodes.size()
	nodes.append({"id": id, "kind": kind, "pos": pos, "tags": tags})
	_adjacency.append([])
	return id


func add_edge(a: int, b: int, kind: int, width: float, one_way: bool = false) -> int:
	if a < 0 or b < 0 or a >= nodes.size() or b >= nodes.size() or a == b:
		push_error("CityGraph.add_edge: bad node ids %d, %d" % [a, b])
		return -1
	var index := edges.size()
	var length: float = nodes[a]["pos"].distance_to(nodes[b]["pos"])
	var lanes := lanes_for_width(width, one_way)
	edges.append({
		"id": index, "a": a, "b": b, "kind": kind,
		"width": width, "one_way": one_way, "length": length,
		"lanes": lanes,
	})
	_adjacency[a].append(index)
	_adjacency[b].append(index)
	if kind == EdgeKind.ROAD or kind == EdgeKind.FOOTPATH:
		_index_for_routing(a, b, not one_way)
	return index


func _index_for_routing(a: int, b: int, bidirectional: bool) -> void:
	if not _router.has_point(a):
		_router.add_point(a, nodes[a]["pos"])
	if not _router.has_point(b):
		_router.add_point(b, nodes[b]["pos"])
	if not _router.are_points_connected(a, b):
		_router.connect_points(a, b, bidirectional)


## A lane is 3.2 m of carriageway. A two-way street splits what it has; a one-way street
## gives all of it to one direction. This is what traffic follows and what a lane offset
## is measured from.
const LANE_WIDTH_M := 3.2


static func lanes_for_width(width: float, one_way: bool) -> Dictionary:
	var total := maxi(1, int(floor(width / LANE_WIDTH_M)))
	if one_way:
		return {"forward": total, "reverse": 0, "total": total}
	var forward := maxi(1, int(ceil(float(total) * 0.5)))
	var reverse := maxi(1, total - forward)
	return {"forward": forward, "reverse": reverse, "total": forward + reverse}


## How far off the centreline a lane sits, in metres, positive to the right of the edge's
## a to b direction. Traffic uses it to keep left of the line on a two-way street.
func lane_offset(edge_id: int, forward: bool, lane_index: int) -> float:
	var edge: Dictionary = edges[edge_id]
	var lanes: Dictionary = edge.get("lanes", {})
	var count := int(lanes.get("forward" if forward else "reverse", 1))
	var index := clampi(lane_index, 0, maxi(count - 1, 0))
	var offset := (float(index) + 0.5) * LANE_WIDTH_M
	return offset if forward else -offset


func lanes(edge_id: int) -> Dictionary:
	return edges[edge_id].get("lanes", {"forward": 1, "reverse": 1, "total": 2})


## The edges that meet at a node, with the bearing of each arm, which is what a junction
## record is: what comes in, what goes out, and which arms a one-way forbids.
func junction_record(node_id: int) -> Dictionary:
	var arms: Array[Dictionary] = []
	var here: Vector2 = nodes[node_id]["pos"]
	for edge_id in _adjacency[node_id]:
		var edge: Dictionary = edges[edge_id]
		var other := int(edge["b"]) if int(edge["a"]) == node_id else int(edge["a"])
		var bearing: float = (nodes[other]["pos"] - here).angle()
		var outward: bool = int(edge["a"]) == node_id
		var can_leave: bool = not bool(edge["one_way"]) or outward
		var can_enter: bool = not bool(edge["one_way"]) or not outward
		arms.append({
			"edge": edge_id, "to": other, "kind": edge["kind"], "width": edge["width"],
			"bearing": bearing, "one_way": edge["one_way"],
			"can_leave": can_leave, "can_enter": can_enter,
		})
	return {"node": node_id, "pos": here, "degree": arms.size(), "arms": arms,
		"dead_end": arms.size() <= 1}


## Road and footpath neighbours a vehicle may actually travel to from here: a one-way
## edge only leads from its a end to its b end.
func neighbours_out(node_id: int) -> Array[int]:
	var out: Array[int] = []
	for edge_id in _adjacency[node_id]:
		var edge: Dictionary = edges[edge_id]
		var outward: bool = int(edge["a"]) == node_id
		if bool(edge["one_way"]) and not outward:
			continue
		out.append(int(edge["b"]) if outward else int(edge["a"]))
	return out


## Every node reachable from here without breaking a one-way, over road and footpath.
func reachable_nodes(from_id: int, kinds: Array = [], respect_one_way: bool = true) -> Array[int]:
	var seen := {from_id: true}
	var queue: Array[int] = [from_id]
	var out: Array[int] = []
	while not queue.is_empty():
		var current: int = queue.pop_back()
		if kinds.is_empty() or kinds.has(int(nodes[current]["kind"])):
			out.append(current)
		var next_nodes: Array[int] = neighbours_out(current) if respect_one_way else neighbours(current)
		for next in next_nodes:
			if seen.has(next):
				continue
			seen[next] = true
			queue.append(next)
	return out


## The share of a kind of node that can be reached from here. The gate for a district is
## that this stays at or above 0.98 from the garage.
func reachable_ratio(from_id: int, kinds: Array = [NodeKind.JUNCTION]) -> float:
	var total := 0
	for node in nodes:
		if kinds.has(int(node["kind"])):
			total += 1
	if total == 0:
		return 0.0
	return float(reachable_nodes(from_id, kinds).size()) / float(total)


func neighbours(node_id: int) -> Array[int]:
	var out: Array[int] = []
	for edge_id in _adjacency[node_id]:
		var edge: Dictionary = edges[edge_id]
		out.append(edge["b"] if edge["a"] == node_id else edge["a"])
	return out


## Open a one-way street to two-way traffic. The lane split is recomputed and the router learns
## the reverse direction, so an opened street is drivable both ways by every part of the game and
## not only by the reachability walk.
func open_way(edge_id: int) -> bool:
	var edge: Dictionary = edges[edge_id]
	if not bool(edge["one_way"]):
		return false
	edge["one_way"] = false
	edge["lanes"] = lanes_for_width(float(edge["width"]), false)
	if int(edge["kind"]) == EdgeKind.ROAD or int(edge["kind"]) == EdgeKind.FOOTPATH:
		_router.connect_points(int(edge["a"]), int(edge["b"]), true)
	return true


## The nodes a vehicle can arrive from, the mirror of neighbours_out: a one-way edge leads into
## its b end only.
func neighbours_in(node_id: int) -> Array[int]:
	var out: Array[int] = []
	for edge_id in _adjacency[node_id]:
		var edge: Dictionary = edges[edge_id]
		var outward: bool = int(edge["a"]) == node_id
		if bool(edge["one_way"]) and outward:
			continue
		out.append(int(edge["b"]) if outward else int(edge["a"]))
	return out


## Every node of the kind that is not strongly connected with here: the ones that cannot be
## driven to, and the ones that can be driven to but cannot drive back. A pocket a driver can
## enter and never leave is the case this exists for.
func strong_pockets(from_id: int, kinds: Array = [NodeKind.JUNCTION]) -> Array[int]:
	var reached := {}
	for node in reachable_nodes(from_id, kinds):
		reached[int(node)] = true
	var back := {from_id: true}
	var queue: Array[int] = [from_id]
	while not queue.is_empty():
		var current: int = queue.pop_back()
		for next in neighbours_in(current):
			if back.has(next):
				continue
			back[next] = true
			queue.append(next)
	var out: Array[int] = []
	for node in nodes:
		if not kinds.has(int(node["kind"])):
			continue
		var id := int(node["id"])
		if not reached.has(id) or not back.has(id):
			out.append(id)
	return out


func edge_between(a: int, b: int) -> Dictionary:
	for edge_id in _adjacency[a]:
		var edge: Dictionary = edges[edge_id]
		if (edge["a"] == a and edge["b"] == b) or (edge["b"] == a and edge["a"] == b):
			return edge
	return {}


## Move a node to where the geometry actually put it, keeping the router's copy of the position and
## the lengths of the edges that meet it in step. A station's platforms and its door are drawn by the
## station builder, so the graph follows the building rather than the other way round.
func move_node(node_id: int, pos: Vector2) -> void:
	if node_id < 0 or node_id >= nodes.size():
		return
	nodes[node_id]["pos"] = pos
	if _router.has_point(node_id):
		_router.set_point_position(node_id, pos)
	for edge_id in _adjacency[node_id]:
		var edge: Dictionary = edges[edge_id]
		edge["length"] = (nodes[int(edge["a"])]["pos"] as Vector2).distance_to(nodes[int(edge["b"])]["pos"])


func node_pos(node_id: int) -> Vector2:
	return nodes[node_id]["pos"]


func node_kind(node_id: int) -> int:
	return nodes[node_id]["kind"]


## Shortest path over road and footpath edges, as node ids, endpoints included.
func path(from_id: int, to_id: int) -> PackedInt64Array:
	if not _router.has_point(from_id) or not _router.has_point(to_id):
		return PackedInt64Array()
	return _router.get_id_path(from_id, to_id)


func path_length(points: PackedInt64Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		var edge := edge_between(int(points[i - 1]), int(points[i]))
		if edge.is_empty():
			return -1.0
		total += float(edge["length"])
	return total


## The narrowest road on a path: what a vehicle has to fit through to drive it. Footpaths
## are the last few metres to a shop door and are not driven, so they do not count.
func path_min_width(points: PackedInt64Array) -> float:
	if points.size() < 2:
		return 0.0
	var narrowest := INF
	var roads := 0
	for i in range(1, points.size()):
		var edge := edge_between(int(points[i - 1]), int(points[i]))
		if edge.is_empty():
			return 0.0
		if int(edge["kind"]) != EdgeKind.ROAD:
			continue
		roads += 1
		narrowest = minf(narrowest, float(edge["width"]))
	if roads == 0:
		return 0.0
	return narrowest


func nodes_of_kind(kind: int) -> Array[int]:
	var out: Array[int] = []
	for node in nodes:
		if node["kind"] == kind:
			out.append(node["id"])
	return out


func nearest_node(pos: Vector2, kinds: Array = []) -> int:
	var best := -1
	var best_distance := INF
	for node in nodes:
		if not kinds.is_empty() and not kinds.has(node["kind"]):
			continue
		var distance: float = pos.distance_squared_to(node["pos"])
		if distance < best_distance:
			best_distance = distance
			best = node["id"]
	return best


## Stable hash of the whole graph. Two runs from the same seed must produce the same one.
func fingerprint() -> String:
	var parts := PackedStringArray()
	parts.append("district:%s" % district_id)
	for node in nodes:
		parts.append("n%d:%d:%.3f:%.3f" % [node["id"], node["kind"], node["pos"].x, node["pos"].y])
	for edge in edges:
		parts.append("e%d-%d:%d:%.2f:%s" % [edge["a"], edge["b"], edge["kind"], edge["width"], edge["one_way"]])
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update("\n".join(parts).to_utf8_buffer())
	return context.finish().hex_encode()


func to_dict() -> Dictionary:
	var node_list: Array = []
	for node in nodes:
		node_list.append({
			"kind": node["kind"],
			"pos": [node["pos"].x, node["pos"].y],
			"tags": node["tags"],
		})
	var edge_list: Array = []
	for edge in edges:
		edge_list.append({
			"a": edge["a"], "b": edge["b"], "kind": edge["kind"],
			"width": edge["width"], "one_way": edge["one_way"],
		})
	return {"district": district_id, "nodes": node_list, "edges": edge_list}


static func from_dict(data: Dictionary) -> CityGraph:
	var graph := CityGraph.new()
	graph.district_id = String(data.get("district", ""))
	for node in data.get("nodes", []):
		var pos: Array = node["pos"]
		graph.add_node(int(node["kind"]), Vector2(float(pos[0]), float(pos[1])), node.get("tags", {}))
	for edge in data.get("edges", []):
		graph.add_edge(int(edge["a"]), int(edge["b"]), int(edge["kind"]), float(edge["width"]), bool(edge.get("one_way", false)))
	return graph
