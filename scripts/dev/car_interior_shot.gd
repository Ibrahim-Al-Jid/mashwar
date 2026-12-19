extends SceneTree
## One set on a straight track, seen from inside its leading car. Nothing else in the scene, so a
## black frame can only be the carriage, not the station around it.

const Visual = preload("res://scripts/metro/metro_train_visual.gd")

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(640, 360)
	var points := PackedVector2Array([Vector2(0, 0), Vector2(400, 0)])
	var set := Visual.new()
	root.add_child(set)
	set.setup("1000 Series", 9)
	set.pose(points, 200.0, 1, 0.0, 0.0, 0.0)
	var frame: Transform3D = set.car_frame(points, 200.0, 1, 0.0, 0.0, 0)
	print("[car] lead car at %s" % str(frame.origin.round()))
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.1, 0.2, 0.3)
	world.environment.ambient_light_energy = 1.0
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 74.0
	camera.far = 200.0
	camera.near = 0.05
	camera.current = true
	var from := frame * Vector3(0.55, 1.55, 1.2)
	var to := frame * Vector3(0.0, 1.45, 6.0)
	camera.look_at_from_position(from, to, Vector3.UP)
	print("[car] camera at %s" % str(from.round()))
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/downloads/car-interior.png")
	print("[car] saved")
	quit(0)
