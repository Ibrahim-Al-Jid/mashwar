extends SceneTree
## The street the player is standing on, at a chosen hour, from the game's own camera.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/hour_street_shot.gd \
##       -- /tmp/street_2200.png 1320
##
## The clock is the game's clock and the camera is the game's camera, so the frame is what the
## player sees at that hour rather than a second lighting rig built for the photograph.

const WIDTH := 1280
const HEIGHT := 720
const WARMUP := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/downloads/street_hour.png"
	var minutes: float = float(args[1]) if args.size() > 1 else 1320.0
	root.size = Vector2i(WIDTH, HEIGHT)
	var game: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var life: CityLife = game.get("life")
	await process_frame
	life.clock.set_minutes(minutes)
	for i in WARMUP:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(out) != OK:
		quit(1)
		return
	var camera: Camera3D = game.get("camera")
	print("[hour] %s at %.0f minutes: %d calls, %d triangles, far %.0f m" % [out, minutes,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), camera.far])
	quit()
