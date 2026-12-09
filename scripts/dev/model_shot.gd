extends SceneTree
## Renders one model file from a fixed three-quarter view, so a decimated asset can be looked at
## beside the original before it ships. 6.2.
##
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 720x720 --script res://scripts/dev/model_shot.gd -- /tmp/lamp.png res://assets/models/props/street_lamp_01.glb

func _meshes(node: Node, parent: Transform3D) -> Array:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	var out: Array = []
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"mesh": node, "transform": here})
	for child in node.get_children():
		out.append_array(_meshes(child, here))
	return out


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/model.png"
	var source: String = args[1] if args.size() > 1 else ""

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(source, state) != OK:
		print("[model] could not read %s" % source)
		quit(1)
		return
	var scene := doc.generate_scene(state)
	root.add_child(scene)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.32, 0.34, 0.38)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.5, 0.52, 0.55)
	world.environment.ambient_light_energy = 0.8
	root.add_child(world)

	# Every mesh in the file, not just the ones at the top: a vehicle is a Body node with its wheels
	# beside it, and walking only the root's children framed an empty box.
	var box := AABB()
	var first := true
	for entry in _meshes(scene, Transform3D.IDENTITY):
		var placed: AABB = (entry["transform"] as Transform3D) * (entry["mesh"] as MeshInstance3D).get_aabb()
		box = placed if first else box.merge(placed)
		first = false
	var centre := box.position + box.size * 0.5
	var reach := maxf(maxf(box.size.x, box.size.y), box.size.z)

	var camera := Camera3D.new()
	camera.fov = 40.0
	root.add_child(camera)
	# From the front, because forward is -Z: the three-quarter that shows the face of a vehicle, not
	# its back. A second argument of "rear" keeps the old view for the props that read better there.
	var view: String = String(args[2]) if args.size() > 2 else "front"
	if view == "ref":
		# The angle the reference photograph was shot from: three-quarter front from the left, the
		# camera at about 1.5 m, so a frame can be put beside the photograph and judged against it.
		camera.fov = 50.0
		camera.global_position = Vector3(centre.x - reach * 1.05, 1.5, centre.z - reach * 1.05)
		camera.look_at(Vector3(centre.x, centre.y, centre.z), Vector3.UP)
	elif view == "side":
		# A plain side elevation with no perspective: the silhouette is what a shape is judged on.
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = reach * 1.25
		camera.global_position = centre + Vector3(reach * 3.0, 0.0, 0.0)
		camera.look_at(centre, Vector3.UP)
	else:
		var z := reach * 1.7 * (1.0 if view == "rear" else -1.0)
		camera.global_position = centre + Vector3(reach * 1.5, reach * 0.55, z)
		camera.look_at(centre, Vector3.UP)
	camera.current = true
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("[model] %s -> %s, %.2f x %.2f x %.2f m" % [source.get_file(), out, box.size.x, box.size.y, box.size.z])
	quit(0)
