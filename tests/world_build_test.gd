extends SceneTree
## One world, joined up. If this passes the districts are generated, placed, clipped to their
## own territory and connected, and the whole thing is deterministic from the seed.
##   godot --headless --path . --script res://tests/world_build_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== world build test")
	WorldLayout.reload()
	var a := WorldBuilder.new()
	a.build(555000111)
	var b := WorldBuilder.new()
	b.build(555000111)

	check(a.graph.fingerprint() == b.graph.fingerprint(), "the same seed builds the same world")
	check(a.blocks.size() == b.blocks.size(), "the same seed builds the same blocks (%d)" % a.blocks.size())
	var district_count := DistrictSpec.all_ids().size()
	check(a.district_junctions.size() == district_count, "every district is in the world (%d of %d)" % [a.district_junctions.size(), district_count])
	var district_connectors := a.connectors.size()
	check(district_connectors == district_count - 1, "a connector joins each district to the next (%d for %d districts)" % [district_connectors, district_count])

	var start := -1
	for id in a.district_junctions:
		if start < 0:
			start = int((a.district_junctions[id] as Array)[0])
	var ratio := a.graph.reachable_ratio(start)
	check(ratio > 0.999, "every junction in the world is reachable from the first district (%.3f)" % ratio)
	# Named, per district: a single global ratio is what let twelve percent hide behind a decimal.
	var on_network := {}
	for node in a.graph.reachable_nodes(start, [CityGraph.NodeKind.JUNCTION]):
		on_network[int(node)] = true
	var islands: Array = []
	for id in a.district_junctions:
		var junctions: Array = a.district_junctions[id]
		var reachable := 0
		for node in junctions:
			if on_network.has(int(node)):
				reachable += 1
		if reachable < junctions.size():
			islands.append("%s %d/%d" % [id, reachable, junctions.size()])
	check(islands.is_empty(), "and every district's junctions are on it (%s)" % str(islands))

	# Strong connectivity, in those words: every junction reaches the network and is reached from
	# it. A pocket a driver can enter and never leave is the failure this names, by district and
	# by junction, because a count alone is what let twelve percent hide.
	var pockets: Array = a.graph.strong_pockets(start)
	var pocket_names: Array = []
	for node in pockets:
		var pos: Vector2 = a.graph.node_pos(int(node))
		pocket_names.append("%s junction %d at %.0f, %.0f" % [a.world.district_of(pos), int(node), pos.x, pos.y])
	check(pockets.is_empty(), "every junction can drive back to the network (strong connectivity, %d pocket junctions %s)" % [pockets.size(), str(pocket_names.slice(0, 6))])

	var owned := true
	var outside := 0
	var per_district := {}
	for block in a.blocks:
		var id := String(block["district"])
		per_district[id] = int(per_district.get(id, 0)) + 1
		var d := a.world.district(id)
		if d.is_empty():
			owned = false
			continue
		var patch: Vector2 = d["patch"]
		var rect := Rect2((d["centre"] as Vector2) - patch * 0.5, patch)
		var block_rect: Rect2 = block["rect"]
		if not rect.encloses(block_rect):
			outside += 1
	check(owned, "every block names a district that exists")
	check(outside == 0, "every block sits inside its own district patch (%d outside)" % outside)

	var anchors_ok := true
	for id in a.district_junctions:
		var has_garage := false
		var has_station := false
		for node in a.graph.nodes:
			var tags: Dictionary = node["tags"]
			if String(tags.get("district", "")) != id:
				continue
			if int(node["kind"]) == CityGraph.NodeKind.GARAGE:
				has_garage = true
			if int(node["kind"]) == CityGraph.NodeKind.STATION_ENTRANCE:
				has_station = true
		if not has_garage or not has_station:
			anchors_ok = false
	check(anchors_ok, "every district keeps its garage and its station")

	for id in per_district:
		print("      %-12s %3d blocks" % [String(id), int(per_district[id])])
	print("      the world holds %d nodes, %d edges and %d blocks in %.0f by %.0f m" % [
		a.graph.nodes.size(), a.graph.edges.size(), a.blocks.size(), a.size.x, a.size.y])

	print("== world build test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
