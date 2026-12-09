extends SceneTree
## Renders a street's worth of batched props, so the MultiMesh transforms can be looked at instead of
## trusted: six lamps and six bins along one line, every one of them an instance in six nodes. 6.2.
##
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 960x540 --script res://scripts/dev/batch_shot.gd -- /tmp/batch.png

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/batch.png"

	var batch := PropBatch.new()
	for i in 6:
		batch.add_at("lamp", Vector3(float(i) * 8.0, 0.0, 0.0), 0.0)
		batch.add_at("bin", Vector3(float(i) * 8.0 + 3.0, 0.0, 1.6), 0.0)
	var pieces := batch.count()
	var holder := Node3D.new()
	holder.name = "Street"
	root.add_child(holder)
	var nodes := batch.build()
	for node in nodes:
		holder.add_child(node)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90.0, 30.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.42, 0.40)
	ground.material_override = mat
	ground.position = Vector3(20.0, 0.0, 0.0)
	root.add_child(ground)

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

	var camera := Camera3D.new()
	camera.fov = 45.0
	root.add_child(camera)
	camera.global_position = Vector3(20.0, 9.0, 34.0)
	camera.look_at(Vector3(20.0, 2.2, 0.0), Vector3.UP)
	camera.current = true
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("[batch] %d pieces in %d nodes -> %s" % [pieces, nodes.size(), out])
	quit(0)
