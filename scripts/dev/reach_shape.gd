extends SceneTree
## The two questions that decide what the reachability rule should be: is the road network one
## piece when direction is ignored, and can a driver get into every district from the start.
##   godot --headless --path . --script res://scripts/dev/reach_shape.gd
func _initialize() -> void:
	WorldLayout.reload()
	var a := WorldBuilder.new()
	a.build(555000111)
	var junctions: Array = a.graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	var start := int(junctions[0])
	var weak: Array = a.graph.reachable_nodes(start, [CityGraph.NodeKind.JUNCTION], false)
	print("WEAK %d of %d junctions in one piece" % [weak.size(), junctions.size()])
	var strong: Array = a.graph.reachable_nodes(start, [CityGraph.NodeKind.JUNCTION], true)
	var strong_set := {}
	for node in strong:
		strong_set[int(node)] = true
	var no_entry: Array = []
	for id in a.district_junctions:
		var inside := 0
		for node in a.district_junctions[id]:
			if strong_set.has(int(node)):
				inside += 1
		if inside == 0:
			no_entry.append(id)
	print("STRONG %d of %d, districts with no way in from the start: %s" % [strong.size(), junctions.size(), str(no_entry)])
	quit(0)
