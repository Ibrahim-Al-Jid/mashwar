extends SceneTree
## Which meshes carry the bright green slab, and the bright red one: name, position, size, parent.
##
##   godot --headless --path . --script res://scripts/dev/green_probe.gd -- [district]

const SETTLE_FRAMES := 40


func _albedo(mi: MeshInstance3D, surface: int) -> Variant:
	var m: Material = mi.material_override
	if m == null and mi.mesh != null and surface < mi.mesh.get_surface_count():
		m = mi.mesh.surface_get_material(surface)
	if m is StandardMaterial3D:
		return (m as StandardMaterial3D).albedo_color
	return null


func _walk(node: Node, path: String, hits: Array) -> void:
	for child in node.get_children():
		var here := path + "/" + String(child.name)
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var c: Variant = _albedo(mi, s)
					if c == null:
						continue
					var col := c as Color
					var green := col.g > 0.45 and col.g > col.r * 1.6 and col.g > col.b * 1.6
					var red := col.r > 0.45 and col.r > col.g * 1.6 and col.r > col.b * 1.6
					if green or red:
						var aabb: AABB = mi.mesh.surface_get_aabb(s) if mi.mesh.get_surface_count() > 1 else mi.mesh.get_aabb()
						hits.append({"path": here, "parent": String(child.get_parent().name), "what": "green" if green else "red", "colour": col, "pos": mi.global_position, "size": aabb.size, "aabb_pos": aabb.position})
		_walk(child, here, hits)


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "downtown"
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	for frame in SETTLE_FRAMES:
		streamer.update_for(Vector2(size.x * 0.5, size.y * 0.5))
	var hits: Array = []
	_walk(view, "view", hits)
	print("[green] %s: %d surfaces with a saturated green or red albedo" % [id, hits.size()])
	for h in hits:
		print("[green] %s %s under %s at (%.1f, %.1f, %.1f) size (%.1f, %.1f, %.1f) colour %s" % [h["what"], h["path"], h["parent"], h["pos"].x, h["pos"].y, h["pos"].z, h["size"].x, h["size"].y, h["size"].z, str(h["colour"])])
	quit(0)