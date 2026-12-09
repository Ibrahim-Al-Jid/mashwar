class_name WorldBuilder
extends RefCounted
## Builds the one world: every district generated on its own, placed where its stations are,
## and joined to its neighbours by a road, so the corridor is a place you can drive rather
## than seven rooms you teleport between.

const CONNECTOR_WIDTH_M := 26.0

var world: WorldLayout = null
var graph: CityGraph = null
var blocks: Array = []          # every block, carrying the district that owns it
var size := Vector2.ZERO
var district_junctions := {}    # district id -> Array[int] of junction node ids
## district id -> the junctions of its largest connected component, worked out once per build.
var _main_components := {}
var connectors: Array = []      # {a: district, b: district, length}


func build(seed_value: int) -> void:
	world = WorldLayout.shared()
	graph = CityGraph.new()
	graph.district_id = "world"
	blocks.clear()
	district_junctions.clear()
	_main_components.clear()
	connectors.clear()

	for d in world.districts:
		var id := String(d["id"])
		var patch: Vector2 = d["patch"]
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			continue
		spec = spec.duplicate(true)
		spec["size_m"] = [patch.x, patch.y]
		var city := CityGenerator.generate(spec, seed_value + _seed_for(id))
		var offset: Vector2 = (d["centre"] as Vector2) - patch * 0.5
		var node_map := {}
		for node in city["graph"].nodes:
			var tags: Dictionary = (node["tags"] as Dictionary).duplicate()
			tags["district"] = id
			var merged := graph.add_node(int(node["kind"]), (node["pos"] as Vector2) + offset, tags)
			node_map[int(node["id"])] = merged
			if int(node["kind"]) == CityGraph.NodeKind.JUNCTION:
				if not district_junctions.has(id):
					district_junctions[id] = []
				(district_junctions[id] as Array).append(merged)
		for edge in city["graph"].edges:
			graph.add_edge(node_map[int(edge["a"])], node_map[int(edge["b"])],
				int(edge["kind"]), float(edge["width"]), bool(edge["one_way"]))

		# The station, the garage and the petrol station are the district's anchors, so the
		# blocks that hold them stay even where the boundary between two districts runs
		# through them.
		var anchors: Array = []
		for key in ["station", "garage", "petrol"]:
			var anchor: Dictionary = city.get(key, {})
			if anchor.has("rect"):
				anchors.append((anchor["rect"] as Rect2).get_center() + offset)
		for block in city["blocks"]:
			var rect: Rect2 = block["rect"]
			rect.position += offset
			var centre := rect.get_center()
			var mine := world.district_of(centre) == id
			for anchor in anchors:
				if rect.has_point(anchor):
					mine = true
			if not mine:
				continue
			var copy: Dictionary = block.duplicate(true)
			copy["rect"] = rect
			var lots: Array = []
			for lot in block.get("lots", []):
				var lot_rect: Rect2 = lot
				lot_rect.position += offset
				lots.append(lot_rect)
			copy["lots"] = lots
			copy["district"] = id
			blocks.append(copy)

	_connect_districts()
	size = world.bounds.size


## Join the districts to each other, nearest pair first, until every one is reachable. The
## connector is a main street, so a vehicle can drive between neighbourhoods.
func _connect_districts() -> void:
	var ids: Array = district_junctions.keys()
	if ids.size() < 2:
		return
	var joined: Array = [ids[0]]
	var waiting: Array = ids.slice(1)
	while not waiting.is_empty():
		var best_a := ""
		var best_b := ""
		var best_distance := INF
		var best_pair := Vector2i(-1, -1)
		for a in joined:
			for b in waiting:
				var pair := _nearest_junctions(String(a), String(b))
				if int(pair.x) < 0 or int(pair.y) < 0:
					continue
				var distance: float = graph.node_pos(int(pair.x)).distance_to(graph.node_pos(int(pair.y)))
				if distance < best_distance:
					best_distance = distance
					best_a = String(a)
					best_b = String(b)
					best_pair = pair
		if int(best_pair.x) < 0:
			break
		graph.add_edge(int(best_pair.x), int(best_pair.y), CityGraph.EdgeKind.ROAD, CONNECTOR_WIDTH_M)
		connectors.append({"a": best_a, "b": best_b, "length": best_distance})
		joined.append(best_b)
		waiting.erase(best_b)
	_join_stray_components()


## Every junction has to be on the road network a driver can reach, including the ones a
## district's own graph left on their own. The nearest pair between the network and a stray piece
## is joined, once per piece, until nothing is left off it. No junction is dropped and no
## distance is invented: the pair chosen is the shortest one that exists.
func _join_stray_components() -> void:
	for pass_index in 64:
		var junctions: Array = graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
		if junctions.size() < 2:
			return
		var reached: Array = graph.reachable_nodes(int(junctions[0]), [CityGraph.NodeKind.JUNCTION])
		var inside := {}
		for node in reached:
			inside[int(node)] = true
		var best_a := -1
		var best_b := -1
		var best_distance := INF
		for na in reached:
			for nb in junctions:
				if inside.has(int(nb)):
					continue
				var distance: float = graph.node_pos(int(na)).distance_to(graph.node_pos(int(nb)))
				if distance < best_distance:
					best_distance = distance
					best_a = int(na)
					best_b = int(nb)
		if best_b < 0:
			return
		graph.add_edge(best_a, best_b, CityGraph.EdgeKind.ROAD, CONNECTOR_WIDTH_M)
		# Named, so a repair of the join rule's blind spot reads as one in the build log instead of
		# being a number that appeared out of nowhere.
		var from_id := world.district_of(graph.node_pos(best_a))
		var to_id := world.district_of(graph.node_pos(best_b))
		connectors.append({"a": "stray", "b": "stray", "length": best_distance, "from": from_id, "to": to_id})
		print("[mashwar] stray join %s -> %s, %.1f m" % [from_id, to_id, best_distance])


## A connector may only attach where the district can actually drive to it. Attaching to a
## junction the rest of the district cannot reach joins nothing, and the loop used to count that
## as the district joining, which is how four districts ended up in the world and off the map.
func _main_component(id: String) -> Array:
	if _main_components.has(id):
		return _main_components[id]
	var junctions: Array = district_junctions.get(id, [])
	var best: Array = []
	var seen := {}
	for node in junctions:
		if seen.has(int(node)):
			continue
		var reached: Array = graph.reachable_nodes(int(node), [CityGraph.NodeKind.JUNCTION])
		var mine: Array = []
		for other in junctions:
			if reached.has(int(other)):
				mine.append(int(other))
				seen[int(other)] = true
		if mine.size() > best.size():
			best = mine
	if best.is_empty():
		for node in junctions:
			best.append(int(node))
	_main_components[id] = best
	return best


func _nearest_junctions(a: String, b: String) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for na in _main_component(a):
		for nb in _main_component(b):
			var distance: float = graph.node_pos(int(na)).distance_to(graph.node_pos(int(nb)))
			if distance < best_distance:
				best_distance = distance
				best = Vector2i(int(na), int(nb))
	return best


func blocks_in(district_id: String) -> Array:
	var out: Array = []
	for block in blocks:
		if String(block["district"]) == district_id:
			out.append(block)
	return out


func _seed_for(id: String) -> int:
	var total := 0
	for i in id.length():
		total = (total * 31 + id.unicode_at(i)) % 100000
	return total
