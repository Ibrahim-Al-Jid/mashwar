extends SceneTree
## A street name plate on a real corner, seen from a driver's eye down the street it names. 3.8.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/plate_shot.gd \
##       -- <out.png> [district] [back_m]
##
## The plate is 1.1 m wide on a 2.4 m post, so the frame has to be close enough for the lettering to
## be readable in a 1280 pixel image: the eye stands back down the street the board faces, at a
## windscreen's height.

const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/plate.png"
	var id: String = args[1] if args.size() > 1 else "downtown"
	var back := float(args[2]) if args.size() > 2 else 7.0
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	streamer.build_all_full()

	var found := 0
	var chosen: Dictionary = {}
	var best := INF
	for value in streamer.chunks.values():
		var chunk := value as Chunk
		if chunk == null or chunk.level != Chunk.LEVEL_FULL:
			continue
		for plate_value in chunk.plates():
			var plate: Dictionary = plate_value
			found += 1
			var anchor: Transform3D = chunk.transform * (plate["anchor"] as Transform3D)
			var flat := Vector2(anchor.origin.x, anchor.origin.z)
			if float(plate["width"]) < 1.1:
				continue
			var d := flat.distance_to(centre)
			if d < best:
				best = d
				chosen = {"anchor": anchor, "text": plate["text"], "width": plate["width"]}
	if chosen.is_empty():
		print("[plate] no plate in %s" % id)
		quit(1)
		return

	var anchor: Transform3D = chosen["anchor"]
	var at := anchor.origin
	var forward := Vector3(anchor.basis.z.x, 0.0, anchor.basis.z.z).normalized()
	var right := Vector3(anchor.basis.x.x, 0.0, anchor.basis.x.z).normalized()
	# Stand in the carriageway rather than against the wall the plate is fixed beside, so the frame
	# is the plate and the street rather than a building at arm's length.
	var eye := at + forward * back + right * 2.4
	var camera := Camera3D.new()
	camera.fov = 38.0
	root.add_child(camera)
	camera.global_position = Vector3(eye.x, 1.45, eye.z)
	camera.look_at(at + Vector3(0.0, 0.05, 0.0), Vector3.UP)
	camera.current = true

	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.look_at_from_position(Vector3(eye.x, 22.0, eye.z) - forward * 12.0, at, Vector3.UP)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.8
	root.add_child(world)

	# How wide the board is on screen, in pixels, measured rather than eyeballed: a plate that is
	# edge-on to the camera reads as a few pixels however close it is.
	var half := Vector3(anchor.basis.x.x, 0.0, anchor.basis.x.z).normalized() * float(chosen["width"]) * 0.5
	var left_px := camera.unproject_position(at - half)
	var right_px := camera.unproject_position(at + half)
	var board_px := absf(right_px.x - left_px.x)
	view.plates.update_from(camera.global_position, streamer.chunks)
	view.signs.update_from(camera.global_position, streamer.chunks)
	for frame in 12:
		await process_frame
	# The corner check main asked for: the four corners of the lettering and the four of the enamel,
	# projected into this frame, with every label corner required inside the board's.
	var label: Label3D = null
	for child in view.plates.get_children():
		var candidate := child as Label3D
		if candidate != null and candidate.visible and candidate.text == String(chosen["text"]):
			label = candidate
			break
	var board: MeshInstance3D = null
	if label != null:
		for child in label.get_children():
			if child is MeshInstance3D:
				board = child as MeshInstance3D
				break
	var inside := false
	if label != null and board != null:
		var label_basis := label.global_transform.basis
		var font := label.font as FontFile
		var widest := 0.0
		for line in label.text.split("\n"):
			widest = maxf(widest, font.get_string_size(String(line), HORIZONTAL_ALIGNMENT_CENTER, -1,
				label.font_size).x)
		var half_w := widest * label.pixel_size * label.global_transform.basis.get_scale().x * 0.5
		var half_h := float(label.font_size) * ShopSigns.LINE_HEIGHT_EM * label.pixel_size \
			* label.global_transform.basis.get_scale().x * 0.5
		var label_centre := label.global_position
		var x_axis := label_basis.x.normalized()
		var y_axis := label_basis.y.normalized()
		var text_corners := [
			camera.unproject_position(label_centre - x_axis * half_w - y_axis * half_h),
			camera.unproject_position(label_centre + x_axis * half_w - y_axis * half_h),
			camera.unproject_position(label_centre + x_axis * half_w + y_axis * half_h),
			camera.unproject_position(label_centre - x_axis * half_w + y_axis * half_h),
		]
		var board_basis := board.global_transform.basis
		var board_scale := board_basis.get_scale()
		var quad := board.mesh as QuadMesh
		var board_centre := board.global_position
		var bx := board_basis.x.normalized() * quad.size.x * board_scale.x * 0.5
		var by := board_basis.y.normalized() * quad.size.y * board_scale.y * 0.5
		var board_corners := [
			camera.unproject_position(board_centre - bx - by),
			camera.unproject_position(board_centre + bx - by),
			camera.unproject_position(board_centre + bx + by),
			camera.unproject_position(board_centre - bx + by),
		]
		var min_x := 1e9
		var max_x := -1e9
		var min_y := 1e9
		var max_y := -1e9
		for corner in board_corners:
			min_x = minf(min_x, (corner as Vector2).x)
			max_x = maxf(max_x, (corner as Vector2).x)
			min_y = minf(min_y, (corner as Vector2).y)
			max_y = maxf(max_y, (corner as Vector2).y)
		inside = true
		for corner in text_corners:
			var point: Vector2 = corner
			if point.x < min_x or point.x > max_x or point.y < min_y or point.y > max_y:
				inside = false
		print("[plate] board corners %s" % str(board_corners))
		print("[plate] label corners %s" % str(text_corners))
		print("[plate] every label corner inside the enamel: %s" % str(inside))
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[plate] %d plates in %s; showing %s %.2f m wide at %s, eye %.1f m back, plates visible %d -> %s (%dx%d)" % [
		found, id, String(chosen["text"]), float(chosen["width"]), str(at), back,
		view.plates.visible_count, out, image.get_width(), image.get_height()])
	print("[plate] board is %.0f px wide on screen" % board_px)
	quit(0)
