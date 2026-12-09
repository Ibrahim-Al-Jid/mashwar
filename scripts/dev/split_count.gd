extends SceneTree
## Which districts' own road graph is split before any world placement touches them. A district
## that is whole on its own and split in the world was cut by the world stage, not by its
## generator, and the two want different fixes.
##   godot --headless --path . --script res://scripts/dev/split_count.gd
func _initialize() -> void:
	var split: Array = []
	var total := 0
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			continue
		total += 1
		var city := CityGenerator.generate(spec, 1234567)
		var graph: CityGraph = city["graph"]
		var junctions: Array = graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
		if junctions.is_empty():
			continue
		var reached: Array = graph.reachable_nodes(int(junctions[0]), [CityGraph.NodeKind.JUNCTION])
		if reached.size() < junctions.size():
			split.append("%s %d/%d" % [id, reached.size(), junctions.size()])
	print("STANDALONE %d districts, %d split: %s" % [total, split.size(), str(split)])
	quit(0)
