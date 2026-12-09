extends SceneTree
## Renders one model file from a fixed three-quarter view, so a decimated asset can be looked at
## beside the original before it ships. 6.2.
##
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 720x720 --script res://scripts/dev/model_shot.gd -- /tmp/lamp.png res://assets/models/props/street_lamp_01.glb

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

	var box := AABB()
	var first := true
	for child in scene.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			var mi: MeshInstance3D = child
			var b: AABB = mi.transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
	var centre := box.position + box.size * 0.5
	var reach := maxf(maxf(box.size.x, box.size.y), box.size.z)

	var camera := Camera3D.new()
	camera.fov = 40.0
	root.add_child(camera)
	camera.global_position = centre + Vector3(reach * 1.5, reach * 0.55, reach * 1.7)
	camera.look_at(centre, Vector3.UP)
	camera.current = true
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("[model] %s -> %s, %.2f x %.2f x %.2f m" % [source.get_file(), out, box.size.x, box.size.y, box.size.z])
	quit(0)
