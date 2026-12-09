class_name CityGenerator
extends RefCounted
const StreetNamesLib := preload("res://scripts/world/street_names.gd")
## Turns one district spec plus one seed into the city graph and the geometry data.
##
## Deterministic: the same spec and seed always produce the same graph, the same blocks
## and the same anchors, in the same order. Nothing here touches the scene tree, so the
## whole city can be generated and tested headless.

const MIN_BLOCK_M := 24.0
const MIN_CELL_M := 10.0


static func generate(spec: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var size := DistrictSpec.size(spec)
	var block_range := DistrictSpec.range_of(spec, "block_size_m")
	var street_range := DistrictSpec.range_of(spec, "street_width_m")
	var height_range := DistrictSpec.range_of(spec, "building_height_m")
	var lot_range := DistrictSpec.range_of(spec, "lot_depth_m")
	var main_width := float(spec.get("main_street_width_m", street_range.y))

	var xs := _street_positions(size.x, block_range, street_range, main_width, rng)
	var ys := _street_positions(size.y, block_range, street_range, main_width, rng)

	var graph := CityGraph.new()
	graph.district_id = String(spec["id"])
	var junction := {}  # Vector2i(col, row) -> node id
	for row in ys.size():
		for col in xs.size():
			var pos := Vector2(xs[col]["pos"], ys[row]["pos"])
			junction[Vector2i(col, row)] = graph.add_node(CityGraph.NodeKind.JUNCTION, pos)

	# Streets become road edges between neighbouring junctions. Some minor streets are
	# one-way, alternating direction, which is what makes Downtown feel like Downtown.
	for row in ys.size():
		for col in range(xs.size() - 1):
			var a: int = junction[Vector2i(col, row)]
			var b: int = junction[Vector2i(col + 1, row)]
			var one_way: bool = bool(ys[row]["minor"]) and row % 3 == 1
			if one_way and row % 2 == 1:
				var swap := a
				a = b
				b = swap
			graph.add_edge(a, b, CityGraph.EdgeKind.ROAD, float(ys[row]["width"]), one_way)

	for col in xs.size():
		for row in range(ys.size() - 1):
			var a2: int = junction[Vector2i(col, row)]
			var b2: int = junction[Vector2i(col, row + 1)]
			var one_way2: bool = bool(xs[col]["minor"]) and col % 3 == 1
			if one_way2 and col % 2 == 1:
				var swap2 := a2
				a2 = b2
				b2 = swap2
			graph.add_edge(a2, b2, CityGraph.EdgeKind.ROAD, float(xs[col]["width"]), one_way2)

	# Strong connectivity is the rule the streets keep: a one-way pattern that seals a loop off from
	# the rest of the district is a pocket a driver can enter and never leave. The generator opens
	# the fewest one-way streets that unseal it, before the blocks are cut.
	_open_pockets(graph)

	# Blocks are the cells between streets, inset by half the street width on each side.
	var blocks: Array[Dictionary] = []
	for row in range(ys.size() - 1):
		for col in range(xs.size() - 1):
			var left: float = xs[col]["pos"] + float(xs[col]["width"]) * 0.5
			var right: float = xs[col + 1]["pos"] - float(xs[col + 1]["width"]) * 0.5
			var top: float = ys[row]["pos"] + float(ys[row]["width"]) * 0.5
			var bottom: float = ys[row + 1]["pos"] - float(ys[row + 1]["width"]) * 0.5
			if right - left < MIN_CELL_M or bottom - top < MIN_CELL_M:
				continue
			blocks.append({
				"index": blocks.size(),
				"rect": Rect2(left, top, right - left, bottom - top),
				"col": col,
				"row": row,
				"corner": [junction[Vector2i(col, row)], junction[Vector2i(col + 1, row)],
					junction[Vector2i(col, row + 1)], junction[Vector2i(col + 1, row + 1)]],
			})

	# The station block: the biggest block near the middle of the district.
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var station_block_index := _pick_block(blocks, centre, rng)
	var station_rect: Rect2 = blocks[station_block_index]["rect"]
	var station_pos := station_rect.get_center()
	var station_entrance := graph.add_node(CityGraph.NodeKind.STATION_ENTRANCE, station_pos,
		{"name": String(spec.get("station", {}).get("name", "Station"))})
	var platform := graph.add_node(CityGraph.NodeKind.PLATFORM, station_pos + Vector2(0, station_rect.size.y * 0.35),
		{"name": String(spec.get("station", {}).get("name", "Station"))})
	graph.add_edge(station_entrance, platform, CityGraph.EdgeKind.FOOTPATH, 4.0)
	_attach_to_nearest_junction(graph, station_entrance, blocks[station_block_index]["corner"])

	# The garage sits on the block next to the station: the player starts there.
	var garage_block_index := _pick_block(blocks, station_pos + Vector2(station_rect.size.x * 1.4, 0), rng, [station_block_index])
	var garage_rect: Rect2 = blocks[garage_block_index]["rect"]
	var garage := graph.add_node(CityGraph.NodeKind.GARAGE, garage_rect.get_center(), {"name": "Garage"})
	var garage_junction := _attach_to_nearest_junction(graph, garage, blocks[garage_block_index]["corner"])

	# One petrol station, out towards a corner of the district.
	var petrol_block_index := _pick_block(blocks, Vector2(size.x * 0.12, size.y * 0.12), rng, [station_block_index, garage_block_index])
	var petrol := graph.add_node(CityGraph.NodeKind.PETROL, blocks[petrol_block_index]["rect"].get_center(), {"name": "Petrol"})
	_attach_to_nearest_junction(graph, petrol, blocks[petrol_block_index]["corner"])

	# Lots inside every block, and one anchor per block: a shop to collect from or a home
	# to deliver to. The station, garage and petrol blocks stay clear.
	var reserved := [station_block_index, garage_block_index, petrol_block_index]
	var shops: Array[int] = []
	var homes: Array[int] = []

	# Landmarks first: the biggest blocks that are not already spoken for carry the
	# district's landmark kinds in turn, so each kind the district lists lands somewhere.
	var eligible: Array[int] = []
	for block in blocks:
		var index: int = block["index"]
		if reserved.has(index):
			continue
		var rect: Rect2 = block["rect"]
		if rect.size.x * rect.size.y >= 1400.0:
			eligible.append(index)
	eligible.sort_custom(func(a: int, b: int) -> bool:
		var ra: Rect2 = blocks[a]["rect"]
		var rb: Rect2 = blocks[b]["rect"]
		return ra.size.x * ra.size.y > rb.size.x * rb.size.y)
	var landmark_of := {}
	var slot := 0
	for i in eligible.size():
		if i % 3 != 0:
			continue
		landmark_of[eligible[i]] = LotBuilder.landmark_for_block(spec, slot)
		slot += 1

	for block in blocks:
		var index: int = block["index"]
		var rect: Rect2 = block["rect"]
		if reserved.has(index):
			block["lots"] = []
			block["kinds"] = []
			continue
		var landmark := String(landmark_of.get(index, ""))
		var dressed := LotBuilder.dress_block(rect, spec, rng, landmark)
		var lots: Array[Rect2] = dressed["lots"]
		block["lots"] = lots
		block["kinds"] = dressed["kinds"]
		block["heights"] = dressed["heights"]
		block["colours"] = dressed["colours"]
		block["landmark"] = landmark
		block["colour"] = dressed["base"]
		var anchor_index: int = rng.randi() % lots.size()
		var anchor_lot: Rect2 = lots[anchor_index]
		var anchor_pos := anchor_lot.get_center()
		block["anchor_lot"] = anchor_index
		block["anchor_kind"] = "shop" if rng.randf() < 0.5 else "home"
		if block["anchor_kind"] == "shop":
			var shop := graph.add_node(CityGraph.NodeKind.SHOP, anchor_pos, {"block": index})
			shops.append(shop)
			_attach_to_nearest_junction(graph, shop, block["corner"])
		else:
			var home := graph.add_node(CityGraph.NodeKind.HOME, anchor_pos, {"block": index})
			homes.append(home)
			_attach_to_nearest_junction(graph, home, block["corner"])

	# Every junction carries its street's name, generated from the seed and stored on the node, so a
	# plate can be drawn on the corner without a second source of names.
	StreetNamesLib.assign(graph, seed_value)

	return {
		"graph": graph,
		"spec": spec,
		"seed": seed_value,
		"size": size,
		"streets_x": xs,
		"streets_y": ys,
		"blocks": blocks,
		"station": {"node": station_entrance, "rect": station_rect, "block": station_block_index},
		"garage": {"node": garage, "rect": garage_rect, "block": garage_block_index},
		"petrol": {"node": petrol, "block": petrol_block_index},
		"spawn": graph.node_pos(garage_junction),
		"shops": shops,
		"homes": homes,
	}


static func _street_positions(extent: float, block_range: Vector2, street_range: Vector2, main_width: float, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pos := 0.0
	var index := 0
	while pos < extent:
		var width := main_width if index == 3 else rng.randf_range(street_range.x, street_range.y)
		out.append({"pos": pos, "width": width, "minor": index != 3})
		pos += rng.randf_range(block_range.x, block_range.y) + width
		index += 1
	if out.size() < 2:
		out.append({"pos": extent, "width": street_range.y, "minor": true})
	return out


static func _pick_block(blocks: Array[Dictionary], near: Vector2, rng: RandomNumberGenerator, exclude: Array = []) -> int:
	var best := -1
	var best_score := INF
	for block in blocks:
		var index: int = block["index"]
		if exclude.has(index):
			continue
		var rect: Rect2 = block["rect"]
		var distance: float = rect.get_center().distance_to(near)
		var score: float = distance - rect.get_area() * 0.0005 + rng.randf() * 6.0
		if score < best_score:
			best_score = score
			best = index
	return best


static func _attach_to_nearest_junction(graph: CityGraph, node: int, corners: Array) -> int:
	var best := -1
	var best_distance := INF
	for corner in corners:
		var distance: float = graph.node_pos(node).distance_to(graph.node_pos(int(corner)))
		if distance < best_distance:
			best_distance = distance
			best = int(corner)
	if best >= 0:
		graph.add_edge(node, best, CityGraph.EdgeKind.FOOTPATH, 2.0)
	return best


## Every junction of a district has to be strongly connected with every other: reachable from the
## rest and able to drive back to it. The one-way pattern is what breaks that, so the pattern is
## what gets mended, in the generator, once, for every district and every seed alike.
static func _open_pockets(graph: CityGraph) -> int:
	var junctions: Array = graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	if junctions.size() < 2:
		return 0
	var root: int = int(junctions[0])
	var opened := 0
	for pass_index in 1024:
		var pockets: Array = graph.strong_pockets(root)
		if pockets.is_empty():
			break
		opened += _open_way_back(graph, int(pockets[0]), root)
	graph.opened_one_ways = opened
	return opened


## Open the shortest way back from a pocket to the rest of the district: the one-way edges on the
## shortest undirected path between the two become two-way. One-way streets stay one-way
## everywhere else, so only the streets that close a loop open, and only as many as strong
## connectivity needs.
static func _open_way_back(graph: CityGraph, pocket: int, from_id: int) -> int:
	var previous := {pocket: pocket}
	var queue: Array[int] = [pocket]
	var found := false
	while not queue.is_empty() and not found:
		var current: int = queue.pop_front()
		for next in graph.neighbours(current):
			if previous.has(next):
				continue
			previous[next] = current
			if next == from_id:
				found = true
				break
			queue.append(next)
	if not found:
		return 0
	var opened := 0
	var node := from_id
	while node != pocket:
		var before: int = int(previous[node])
		var edge: Dictionary = graph.edge_between(node, before)
		if not edge.is_empty() and graph.open_way(int(edge["id"])):
			opened += 1
		node = before
	return opened
