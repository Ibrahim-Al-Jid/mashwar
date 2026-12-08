class_name CityGenerator
extends RefCounted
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
	var palette: Array = spec.get("palette", ["#c9b49a"])
	for block in blocks:
		var index: int = block["index"]
		var rect: Rect2 = block["rect"]
		if reserved.has(index):
			block["lots"] = []
			continue
		var lots := _subdivide_lots(rect, lot_range, rng)
		var heights: Array = []
		for lot in lots:
			heights.append(rng.randf_range(height_range.x, height_range.y))
		block["lots"] = lots
		block["heights"] = heights
		block["colour"] = palette[rng.randi() % palette.size()]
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


static func _subdivide_lots(rect: Rect2, lot_range: Vector2, rng: RandomNumberGenerator) -> Array[Rect2]:
	# Lots sit inside the block, leaving a pavement strip on every side, and a deep block
	# gets two rows of lots with a courtyard between them, which is how a Cairo block reads.
	var inner := rect.grow(-3.0)
	if inner.size.x < 10.0 or inner.size.y < 10.0:
		inner = rect
	var rows := 1
	if inner.size.y > 36.0 and inner.size.x > 34.0:
		rows = 2
	var lots: Array[Rect2] = []
	var row_depth: float = inner.size.y / float(rows)
	for row in rows:
		var row_top: float = inner.position.y + row_depth * float(row)
		var offset := 0.0
		while offset < inner.size.x - 8.0:
			var depth := rng.randf_range(lot_range.x, lot_range.y)
			var length: float = minf(depth, inner.size.x - offset)
			lots.append(Rect2(inner.position.x + offset, row_top + 0.6, length, row_depth - 1.2))
			offset += length
	return lots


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
