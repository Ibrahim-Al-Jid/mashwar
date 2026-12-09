extends SceneTree
## Every prop the chunks placed, by kind: how many, which way each one's up axis points, and the
## world size of the model it draws, so "is the tank standing up" is a number and not a look.
##
##   godot --headless --path . --script res://scripts/dev/prop_probe.gd -- [district]

const SETTLE_FRAMES := 40


func _walk(node: Node, out: Array) -> void:
	if node.get("_props") != null:
		out.append(node)
	for child in node.get_children():
		_walk(child, out)


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "downtown"
	var city := CityGenerator.generate(DistrictSpec.load_id(id), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	for frame in SETTLE_FRAMES:
		streamer.update_for(Vector2(size.x * 0.5, size.y * 0.5))
	var chunks: Array = []
	_walk(view, chunks)
	var by_kind := {}
	for c in chunks:
		for p in c.get("_props"):
			var kind := String(p["kind"])
			if not by_kind.has(kind):
				by_kind[kind] = []
			by_kind[kind].append(p["transform"])
	print("[prop] %s: %d chunks, %d kinds" % [id, chunks.size(), by_kind.size()])
	for kind in ["water_tank", "satellite", "ac"]:
		if not by_kind.has(kind):
			print("[prop] %s: none placed" % kind)
			continue
		var list: Array = by_kind[kind]
		var lowest := 1.0
		var sample: Transform3D = list[0]
		for t in list:
			var up: Vector3 = (t as Transform3D).basis.y.normalized()
			lowest = minf(lowest, up.y)
		print("[prop] %s: %d placed, lowest up-axis y %.4f, sample up %s" % [kind, list.size(), lowest, str(sample.basis.y.normalized())])
	quit(0)