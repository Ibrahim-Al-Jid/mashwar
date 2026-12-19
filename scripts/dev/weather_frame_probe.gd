extends SceneTree
## Side-by-side gameplay frames and renderer counts on one camera pose, at 14:00.
## Use an isolated XDG_DATA_HOME. This does not benchmark an Android device.
const WIDTH := 960
const HEIGHT := 540
const WARMUP := 12
const SAMPLES := 12

func _initialize() -> void:
	await process_frame
	if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):
		push_error("use an isolated XDG_DATA_HOME under /tmp")
		quit(1)
		return
	root.size = Vector2i(WIDTH, HEIGHT)
	var game: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var life: CityLife = game.get("life")
	await process_frame
	life.clock.set_minutes(840.0)
	for i in WARMUP:
		await process_frame
	life.set_process(false)
	for id in ["clear", "haze", "khamsin"]:
		var sample := life.weather.sample(life.weather.by_id[id], life.clock.minutes)
		life.sky.apply_weather(sample)
		life.lights.set_visibility(float(sample["visibility_scale"]))
		for i in 6:
			await process_frame
		var camera: Camera3D = game.get("camera")
		var elapsed: Array[float] = []
		var calls: Array[int] = []
		var triangles: Array[int] = []
		for i in SAMPLES:
			var start := Time.get_ticks_usec()
			await process_frame
			elapsed.append((Time.get_ticks_usec() - start) * 0.001)
			calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			triangles.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		elapsed.sort()
		calls.sort()
		triangles.sort()
		await RenderingServer.frame_post_draw
		var out := "/downloads/mashwar-weather-%s.png" % id
		var code := root.get_texture().get_image().save_png(out)
		if code != OK:
			quit(1)
			return
		print("[weather] %s: far %.0f m, %d calls, %d triangles, %.1f ms median (software renderer)" % [
			id, camera.far, calls[SAMPLES / 2], triangles[SAMPLES / 2], elapsed[SAMPLES / 2]])
	quit()
