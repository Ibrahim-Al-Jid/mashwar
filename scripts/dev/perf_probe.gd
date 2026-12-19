extends SceneTree
## Baseline numbers for the performance track: the real main scene, autoplay, sampled over a fixed
## number of frames, with the same numbers again with the sun's shadow off. Nothing here changes the
## game; it only reads what the renderer and the frame loop already report.
##
##   MASHWAR_AUTOPLAY=1 xvfb-run -a godot --path . --rendering-driver opengl3 \
##       --script res://scripts/dev/perf_probe.gd

const WARMUP := 20
const SAMPLES := 35
const SHADOW_SAMPLES := 25


func _initialize() -> void:
	await process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		print("[perf] the main scene did not load")
		quit(1)
		return
	var load_start := Time.get_ticks_usec()
	var game: Node = packed.instantiate()
	root.add_child(game)
	var ready_us := Time.get_ticks_usec() - load_start
	for i in WARMUP:
		await process_frame

	var with_shadow := await _sample(SAMPLES)
	var sun := _sun(game)
	if OS.get_environment("MASHWAR_PERF_SHOT") != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("MASHWAR_PERF_SHOT"))
	var short := OS.has_environment("MASHWAR_PERF_SHORT")
	var without_shadow := {}
	if sun != null and not short:
		sun.shadow_enabled = false
		for i in 30:
			await process_frame
		without_shadow = await _sample(SHADOW_SAMPLES)

	var meshes := 0
	var materials := {}
	var nodes := 0
	var stack: Array[Node] = [game]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		nodes += 1
		if node is MeshInstance3D:
			meshes += 1
			var mesh: MeshInstance3D = node
			if mesh.material_override != null:
				materials[mesh.material_override] = true
			elif mesh.mesh != null:
				for s in mesh.mesh.get_surface_count():
					var material: Material = mesh.mesh.surface_get_material(s)
					if material != null:
						materials[material] = true
		for child in node.get_children():
			stack.append(child)

	print("[perf] window: %d warmup frames, %d sampled frames, %d frames with the shadow off, %.1f s of wall clock" % [
		WARMUP, SAMPLES, 0 if short else SHADOW_SAMPLES, float(Time.get_ticks_msec()) / 1000.0])
	print("[perf] frame %.2f ms median, %.2f ms p95, %.2f ms worst over %d frames" % [
		with_shadow["median_ms"], with_shadow["p95_ms"], with_shadow["worst_ms"], SAMPLES])
	# What the engine calls TIME_PROCESS is the whole frame, not the scripts: the manual says "Time
	# it took to complete one frame". It is printed as the frame, and the script share is measured
	# by turning the scripts off, below.
	print("[perf] engine TIME_PROCESS %.2f ms (the whole frame, per the class reference), %.2f ms physics per frame" % [
		with_shadow["process_ms"], with_shadow["physics_ms"]])
	print("[perf] cold scene instantiate + ready %.1f ms (project already loaded), engine heap %.1f MiB" % [
		ready_us / 1000.0, OS.get_static_memory_usage() / 1048576.0])
	print("[perf] draw calls p95 %d, peak %d" % [with_shadow["p95_calls"], with_shadow["peak_calls"]])
	print("[perf] %d draw calls, %d objects in frame, %d triangles, %.0f MB video" % [
		with_shadow["draw_calls"], with_shadow["objects"], with_shadow["primitives"], with_shadow["video_mb"]])
	print("[perf] scene: %d nodes, %d mesh instances, %d distinct materials, %d nodes in the tree total" % [
		nodes, meshes, materials.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	print("[perf] physics: %d active 3D bodies, %d collision pairs, %d active 2D" % [
		int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
		int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS))])
	if not without_shadow.is_empty():
		print("[perf] with the sun's shadow off: frame %.2f ms median, %.2f ms p95, %d draw calls, %d triangles" % [
			without_shadow["median_ms"], without_shadow["p95_ms"], without_shadow["draw_calls"],
			without_shadow["primitives"]])
		print("[perf] so the shadow costs %.2f ms of frame time, %d draw calls and %d triangles" % [
			with_shadow["median_ms"] - without_shadow["median_ms"],
			with_shadow["draw_calls"] - without_shadow["draw_calls"],
			with_shadow["primitives"] - without_shadow["primitives"]])
	if short:
		quit()
		return
	# The frozen sample is diagnostic only; the scene may be at a different point in the run.
	if sun != null:
		sun.shadow_enabled = true
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 10:
		await process_frame
	var no_scripts := await _sample(25)
	print("[perf] same scene with every script stopped: frame %.2f ms median, %.2f ms p95, %d draw calls, %d triangles" % [
		no_scripts["median_ms"], no_scripts["p95_ms"], no_scripts["draw_calls"], no_scripts["primitives"]])
	print("[perf] the frozen sample is a different point in the run; do not subtract it as script cost")

	# The floor: what this box costs with nothing to draw. If this is large, the milliseconds are the
	# software rasteriser and only the counts travel.
	game.queue_free()
	await process_frame
	var empty_camera := Camera3D.new()
	root.add_child(empty_camera)
	empty_camera.current = true
	for i in 5:
		await process_frame
	var empty := await _sample(15)
	print("[perf] an empty scene on this box: frame %.2f ms median, %.2f ms p95" % [
		empty["median_ms"], empty["p95_ms"]])
	quit(0)


func _sun(node: Node) -> DirectionalLight3D:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var here: Node = stack.pop_back()
		if here is DirectionalLight3D:
			return here
		for child in here.get_children():
			stack.append(child)
	return null


func _sample(count: int) -> Dictionary:
	var times: Array[float] = []
	var draw_call_samples: Array[int] = []
	var draw_calls := 0
	var objects := 0
	var primitives := 0
	var process_ms := 0.0
	var physics_ms := 0.0
	var video_mb := 0.0
	for i in count:
		var started := Time.get_ticks_usec()
		await process_frame
		times.append(float(Time.get_ticks_usec() - started) / 1000.0)
		var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		draw_calls += calls
		draw_call_samples.append(calls)
		objects += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		primitives += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		video_mb += Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	times.sort()
	draw_call_samples.sort()
	return {
		"p95_calls": draw_call_samples[int(count * 0.95)],
		"peak_calls": draw_call_samples[count - 1],
		"median_ms": times[times.size() / 2],
		"p95_ms": times[int(times.size() * 0.95)],
		"worst_ms": times[times.size() - 1],
		"draw_calls": draw_calls / count,
		"objects": objects / count,
		"primitives": primitives / count,
		"process_ms": process_ms / count,
		"physics_ms": physics_ms / count,
		"video_mb": video_mb / count,
	}
