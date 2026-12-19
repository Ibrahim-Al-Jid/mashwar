extends SceneTree
## A screenshot of the on-screen controls as they render, for judging them as a picture rather
## than as code. Boots the real scene with the touch pad forced on, lets it settle, and saves the
## frame.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/controls_shot.gd \
##       -- [out.png] [pressed]

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/downloads/controls.png"
	var pressed: bool = args.size() > 1 and args[1] == "pressed"
	var at_station: bool = args.size() > 2 and args[2] == "station"
	var show_map: bool = args.size() > 1 and args[1] == "map"
	var at_garage: bool = args.size() > 1 and args[1] == "garage"
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in 20:
		await process_frame
	var touch = game.get("touch")
	if at_station:
		# Park the vehicle at the first station the city built, so the metro strip has a line to
		# show and the frame is the one a player standing at a station sees.
		var view = game.get("view")
		var vehicle = game.get("vehicle")
		if view != null and view.metro != null and vehicle != null and not view.metro.stations.is_empty():
			var station: Dictionary = view.metro.stations[0]
			var pos: Vector2 = station["pos"]
			vehicle.global_position = Vector3(pos.x, vehicle.global_position.y, pos.y)
			for i in 12:
				await process_frame
	if at_garage:
		var city_data = game.get("city")
		var vehicle_g = game.get("vehicle")
		if city_data is Dictionary and vehicle_g != null:
			var rect: Rect2 = city_data["garage"]["rect"]
			vehicle_g.global_position = Vector3(rect.get_center().x, vehicle_g.global_position.y, rect.get_center().y + 22.0)
			for i in 14:
				await process_frame
	if show_map:
		# The whole-area page, opened the way the player opens it, so the frame is what he sees.
		if game.has_method("_open_map"):
			game.call("_open_map")
		for i in 20:
			await process_frame
	if touch != null and pressed:
		# A real press, through the input system, so what is photographed is the state the player
		# sees under his thumb and not a value set behind the button's back.
		var button: Button = touch.get_node("Root/Accelerate")
		var centre := button.get_global_rect().get_center()
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = centre
		Input.parse_input_event(down)
		for i in 8:
			await process_frame
		print("[shot] accelerate pressed=%s scale=%s" % [str(button.is_pressed()), str(button.scale)])
	await RenderingServer.frame_post_draw
	if touch != null:
		for child in touch.get_node("Root").get_children():
			print("[shot] %s size %s pos %s min %s" % [child.name, str(child.size), str(child.position), str(child.get_combined_minimum_size())])
	var image := root.get_texture().get_image()
	var err := image.save_png(out)
	print("[shot] %s -> %s (%dx%d)" % [out, "ok" if err == OK else str(err), image.get_width(), image.get_height()])
	quit(0)
