extends SceneTree
## On-screen draw counts from real play, not a mesh/shadow estimate. The driver view does not
## use autoplay's pickup teleports. For a video memory / load / autoplay report use perf_probe.
const LIMIT := 220
const FRAMES := 16
var _failures := 0

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	SaveSystem.clear()
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in 24:
		await process_frame
	var vehicle: Vehicle = game.get("vehicle")
	var touch: TouchControls = game.get("touch")
	var life: CityLife = game.get("life")
	if vehicle == null or touch == null or life == null:
		print("FAIL driving scene did not build")
		quit(1)
		return
	await _sample("first offer")
	touch.visible = true
	touch._on_accelerate(true)
	var start := vehicle.global_position
	await _sample("driving with touch held")
	touch._on_accelerate(false)
	if vehicle.global_position.distance_to(start) < 1.0:
		_failures += 1
		print("FAIL touch test did not move the vehicle")
	life.clock.set_minutes(1320.0)
	for i in 6:
		await process_frame
	await _sample("night with player headlights")
	SaveSystem.clear()
	print("== driving budget frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)

func _sample(when: String) -> void:
	var high := 0
	var values: Array[int] = []
	for i in FRAMES:
		await process_frame
		var count := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		high = maxi(high, count)
		values.append(count)
	values.sort()
	print("[budget] %s: median %d, peak %d draw calls" % [when, values[FRAMES / 2], high])
	if high < 20 or high > LIMIT:
		_failures += 1
		print("FAIL %s did not render within the %d draw call budget (%d)" % [when, LIMIT, high])
	if OS.has_environment("MASHWAR_SHOTS"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/downloads/mashwar-perf-%s.png" % when.replace(" ", "-"))
