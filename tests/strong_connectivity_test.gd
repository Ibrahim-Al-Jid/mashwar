extends SceneTree
## Strong connectivity is asserted, so the detector that asserts it is tested against the pockets
## it has to find: a one-way ring is strongly connected, a junction you can enter and not leave is
## a pocket, and so is one you can leave and not enter.
##   godot --headless --path . --script res://tests/strong_connectivity_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== strong connectivity test")
	# A one-way ring of four junctions: every junction reaches every other, so nothing is a pocket.
	var ring := CityGraph.new()
	var a := ring.add_node(CityGraph.NodeKind.JUNCTION, Vector2(0, 0))
	var b := ring.add_node(CityGraph.NodeKind.JUNCTION, Vector2(100, 0))
	var c := ring.add_node(CityGraph.NodeKind.JUNCTION, Vector2(100, 100))
	var d := ring.add_node(CityGraph.NodeKind.JUNCTION, Vector2(0, 100))
	ring.add_edge(a, b, CityGraph.EdgeKind.ROAD, 8.0, true)
	ring.add_edge(b, c, CityGraph.EdgeKind.ROAD, 8.0, true)
	ring.add_edge(c, d, CityGraph.EdgeKind.ROAD, 8.0, true)
	ring.add_edge(d, a, CityGraph.EdgeKind.ROAD, 8.0, true)
	check(ring.strong_pockets(a).is_empty(), "a one-way ring is strongly connected")

	# A pocket a driver can enter and never leave: one way in, no way back out.
	var in_only := ring.add_node(CityGraph.NodeKind.JUNCTION, Vector2(200, 0))
	ring.add_edge(b, in_only, CityGraph.EdgeKind.ROAD, 8.0, true)
	var pockets := ring.strong_pockets(a)
	check(pockets.size() == 1 and int(pockets[0]) == in_only, "a junction that can be entered but not left is a pocket (%s)" % str(pockets))
	check(ring.reachable_nodes(a).has(in_only), "and it is reachable, which is how reachability alone passed it")

	# A junction you can leave but not enter is the other half of the same rule.
	var out_only := ring.add_node(CityGraph.NodeKind.JUNCTION, Vector2(300, 0))
	ring.add_edge(out_only, b, CityGraph.EdgeKind.ROAD, 8.0, true)
	pockets = ring.strong_pockets(a)
	check(pockets.size() == 2, "a junction that can be left but not entered is a pocket too (%s)" % str(pockets))

	# The fix opens the fewest one-ways that unseal it, and an opened street is drivable both ways
	# afterwards: two-way lanes, and the router knows the reverse direction.
	var opened: int = CityGenerator._open_pockets(ring)
	check(opened > 0, "opening the way back opens one-way streets (%d)" % opened)
	check(ring.opened_one_ways == opened, "and the graph records how many it opened")
	check(ring.strong_pockets(a).is_empty(), "and after it every junction can drive back to the network")
	var two_way_here := false
	for edge in ring.edges:
		if int(edge["a"]) == b and int(edge["b"]) == in_only and not bool(edge["one_way"]):
			two_way_here = true
			check(int((edge["lanes"] as Dictionary).get("reverse", 0)) > 0, "an opened street keeps lanes in both directions")
	check(two_way_here, "the street into the pocket is two-way now")
	check(ring.path(b, in_only).size() == 2 and ring.path(in_only, b).size() == 2, "and the router drives it both ways")

	print("== strong connectivity test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
