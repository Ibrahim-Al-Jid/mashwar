extends SceneTree
## Before numbers for the road graph against the building lots: how many nodes of each kind stand
## inside a lot, and whether every garage, station entrance and petrol node is still reachable from
## the spawn along a route that keeps its waypoints out of lots. Read-only.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/graph_lots_probe.gd

const WARMUP := 20


func _initialize() -> void:
	await process_frame
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var city: Dictionary = game.city
	var graph: CityGraph = city["graph"]
	var lots: Array[Rect2] = []
	for block in city["blocks"]:
		for value in block.get("lots", []):
			var lot: Rect2 = value
			lots.append(lot)

	var inside := {}
	var outside := 0
	var by_kind := {}
	for node in graph.nodes:
		var pos: Vector2 = node["pos"]
		var kind := int(node["kind"])
		if not by_kind.has(kind):
			by_kind[kind] = [0, 0]  # [street, inside]
		var in_lot := _in_lots(lots, pos)
		if in_lot:
			inside[node["id"]] = true
			by_kind[kind][1] += 1
		else:
			by_kind[kind][0] += 1
			outside += 1
	print("[graph] %d nodes: %d outside every lot, %d inside one" % [graph.nodes.size(), outside, inside.size()])
	var names := CityGraph.NODE_KIND_NAMES
	for kind in by_kind.keys():
		print("[graph]   %-18s street %-4d inside %-4d" % [names.get(kind, str(kind)), by_kind[kind][0], by_kind[kind][1]])

	# Reachability with interior nodes usable as destinations but never as waypoints.
	var spawn: Vector2 = city["spawn"]
	var start: int = graph.nearest_node(spawn)
	var seen := {}
	var queue: Array[int] = [start]
	seen[start] = true
	while not queue.is_empty():
		var here: int = queue.pop_back()
		for next in graph.neighbours_out(here):
			if seen.has(next):
				continue
			if inside.has(next) and int(graph.nodes[next]["kind"]) == CityGraph.NodeKind.JUNCTION:
				continue  # an interior junction is not a waypoint
			seen[next] = true
			queue.append(next)
	var stranded: Array[String] = []
	var counted := 0
	for node in graph.nodes:
		var kind := int(node["kind"])
		if kind != CityGraph.NodeKind.GARAGE and kind != CityGraph.NodeKind.STATION_ENTRANCE \
				and kind != CityGraph.NodeKind.PETROL:
			continue
		counted += 1
		if not seen.has(node["id"]):
			stranded.append("%s %s at %s" % [names.get(kind, str(kind)), node["id"], node["pos"]])
	print("[graph] %d destinations (garage, station entrance, petrol): %d reachable from spawn without routing through a lot, %d not" % [
		counted, counted - stranded.size(), stranded.size()])
	for line in stranded:
		print("[graph]   stranded: %s" % line)
	quit(0)


func _in_lots(lots: Array[Rect2], pos: Vector2) -> bool:
	for lot in lots:
		if lot.has_point(pos):
			return true
	return false
