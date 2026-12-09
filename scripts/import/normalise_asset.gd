extends SceneTree
## Turns a source model into the .glb this project ships: the pivot moved to the footprint centre on
## the ground, and the whole thing packed as one binary file so nothing depends on a texture sitting
## beside it. 6.1's pipeline, used by 6.2.
##
##   godot --headless --path . --script res://scripts/import/normalise_asset.gd -- \
##     res://tmp_ingest/street_lamp_01/street_lamp_01_1k.gltf res://assets/models/props/street_lamp_01.glb
##
## It reports what it moved and what came out, so the number in CREDITS.md and the number the gate
## measures are the same number.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("usage: normalise_asset.gd -- <source .gltf or .glb> <destination .glb>")
		quit(2)
		return
	var source: String = args[0]
	var destination: String = args[1]

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(source, state) != OK:
		print("[normalise] could not read %s" % source)
		quit(1)
		return
	var scene := doc.generate_scene(state)
	if scene == null:
		print("[normalise] the loader built no scene for %s" % source)
		quit(1)
		return

	var box := _aabb(scene)
	var centre := Vector3(box.position.x + box.size.x * 0.5, box.position.y, box.position.z + box.size.z * 0.5)
	var shift := Vector3(-centre.x, -box.position.y, -centre.z)
	for child in scene.get_children():
		if child is Node3D:
			(child as Node3D).position += shift

	var out := GLTFDocument.new()
	var out_state := GLTFState.new()
	var err := out.append_from_scene(scene, out_state)
	if err == OK:
		err = out.write_to_filesystem(out_state, destination)
	if err != OK:
		print("[normalise] could not write %s (%d)" % [destination, err])
		quit(1)
		return
	var after := _aabb(scene)
	print("[normalise] %s -> %s: was %.2f x %.2f x %.2f m at %s, moved %s, now lowest %.3f m centred %.3f, %.3f"
		% [source.get_file(), destination.get_file(), box.size.x, box.size.y, box.size.z,
		str(box.position), str(shift), after.position.y, after.position.x + after.size.x * 0.5,
		after.position.z + after.size.z * 0.5])
	scene.free()
	quit(0)


func _aabb(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for child in _walk(node):
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var instance: MeshInstance3D = child
			var placed: AABB = _relative(instance, node) * instance.get_aabb()
			box = placed if first else box.merge(placed)
			first = false
	return box


func _relative(node: Node, ancestor: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var walk := node
	while walk != null and walk != ancestor:
		if walk is Node3D:
			t = (walk as Node3D).transform * t
		walk = walk.get_parent()
	return t


func _walk(node: Node) -> Array:
	var out: Array = [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out
