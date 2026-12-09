extends SceneTree
## Where the seven districts' instances go, by layer, and the five heaviest chunks. Measurement
## only, run when the ring is over budget and the next cut needs a target.
##
##   Geometry   69608    6.3%   the building boxes themselves
##   Detail    715026   64.5%   windows, ledges, balconies, air conditioners, parapets, roofs, signs
##   Interior  324225   29.2%   the rooms behind the shopfront openings
##
##   godot --headless --path . --script res://scripts/dev/where.gd

const DISTRICTS := ["ain_shams", "nasr_city", "heliopolis", "matariya", "shubra", "downtown", "el_marg"]

func _initialize() -> void:
	var totals := {}
	var grand := 0
	var worst: Array = []
	for id in DISTRICTS:
		var city := CityGenerator.generate(DistrictSpec.load_id(id), 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		view.streamer.build_all_full()
		for cell in view.streamer.chunks:
			var chunk: Chunk = view.streamer.chunks[cell]
			if chunk.level != Chunk.LEVEL_FULL:
				continue
			var mine := 0
			for child in chunk.get_children():
				if child is MultiMeshInstance3D and (child as MultiMeshInstance3D).multimesh != null:
					var n := (child as MultiMeshInstance3D).multimesh.instance_count
					var key: String = String(child.name)
					totals[key] = int(totals.get(key, 0)) + n
					grand += n
					mine += n
			worst.append({"name": "%s %s" % [id, str(cell)], "n": mine})
		view.queue_free()
	for key in totals:
		print("%-16s %7d  %5.1f%%" % [key, int(totals[key]), 100.0 * float(totals[key]) / float(grand)])
	print("ring instances %d, triangles %d" % [grand, grand * 12])
	worst.sort_custom(func(a, b): return int(a["n"]) > int(b["n"]))
	for i in 5:
		print("   %s %d" % [String(worst[i]["name"]), int(worst[i]["n"])])
	quit(0)
