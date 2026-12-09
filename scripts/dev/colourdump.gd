extends SceneTree
func _initialize() -> void:
	await process_frame
	Chunk.record_all = true
	Chunk.recorded.clear()
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	# The ring has to be built, not merely asked for: build_all_full is what the other dev tools use.
	streamer.build_all_full()
	var walls := {}
	var bands := 0
	for value in Chunk.recorded:
		var b: Dictionary = value
		var size: Vector3 = b["size"]
		var pos: Vector3 = b["pos"]
		if pos.distance_to(Vector3(541.0, 0.7, 170.0)) > 6.0:
			continue
		if absf(size.y - Facade.PLINTH_H) < 0.02 and String(b["layer"]) != "box":
			bands += 1
			if bands <= 4:
				print("band size %s at %s colour %s" % [str(size), str(pos), str(b["colour"])])
		elif String(b["layer"]) == "box" and size.y > 10.0:
			var key := str(b["colour"])
			walls[key] = int(walls.get(key, 0)) + 1
	print("bands near the seam: %d" % bands)
	for k in walls:
		print("wall colour %s used %d times" % [k, walls[k]])
	quit(0)
