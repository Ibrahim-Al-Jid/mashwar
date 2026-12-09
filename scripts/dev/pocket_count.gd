extends SceneTree
## How much of each district's one-way pattern has to open for strong connectivity, across the
## whole roster, at one seed. The counts are the evidence that the pattern is what moved.
##   godot --headless --path . --script res://scripts/dev/pocket_count.gd

func _initialize() -> void:
	var ids: Array = DistrictSpec.all_ids()
	var roads := 0
	var one_ways := 0
	var opened := 0
	var pockets := 0
	for id in ids:
		var spec: Dictionary = DistrictSpec.load_id(String(id))
		var built: Dictionary = CityGenerator.generate(spec, 1234567)
		var graph: CityGraph = built["graph"]
		var junctions: Array = graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
		var district_roads := 0
		var district_one_ways := 0
		for edge in graph.edges:
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			district_roads += 1
			if bool(edge["one_way"]):
				district_one_ways += 1
		var district_pockets: int = graph.strong_pockets(int(junctions[0])).size()
		roads += district_roads
		one_ways += district_one_ways
		opened += graph.opened_one_ways
		pockets += district_pockets
		print("%-20s %3d junctions %3d roads %3d one-way kept %3d opened  pockets %d" % [
			String(id), junctions.size(), district_roads, district_one_ways, graph.opened_one_ways, district_pockets])
	print("TOTAL %d districts, %d roads, %d one-way kept, %d opened, %d pocket junctions" % [
		ids.size(), roads, one_ways, opened, pockets])
	quit(0)
