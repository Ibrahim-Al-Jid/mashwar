extends SceneTree
## Where the draw calls go: the same frame with the world, then with the street life, then with the
## interface hidden in turn, so the biggest contributor is a number rather than a guess. Nothing is
## changed in the game; nodes are hidden for a measurement and shown again.
##
##   MASHWAR_AUTOPLAY=1 xvfb-run -a godot --path . --rendering-driver opengl3 \
##       --script res://scripts/dev/draw_split.gd

const WARMUP := 15
const SAMPLES := 20


func _initialize() -> void:
	await process_frame
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var base := await _sample(SAMPLES)
	_print("everything", base)

	var hidden := [
		["the city (chunks, blocks, props)", game.view],
		["the street life (crowd, cars, shops)", game.life],
		["the vehicle", game.vehicle],
		["the interface", game.hud],
	]
	for pair in hidden:
		var node = pair[1]
		if node == null or not (node is Node3D or node is CanvasLayer or node is Control):
			print("[split] %s: not in the scene" % pair[0])
			continue
		var was_visible := true
		if node is Node3D:
			was_visible = node.visible
			node.visible = false
		elif node is CanvasLayer:
			was_visible = node.visible
			node.visible = false
		elif node is Control:
			was_visible = node.visible
			node.visible = false
		for i in 4:
			await process_frame
		var off := await _sample(SAMPLES)
		_print("without %s" % pair[0], off)
		print("[split] so %s costs %d draw calls and %d triangles" % [
			pair[0], int(base["draw_calls"]) - int(off["draw_calls"]),
			int(base["primitives"]) - int(off["primitives"])])
		if node is Node3D:
			node.visible = was_visible
		elif node is CanvasLayer:
			node.visible = was_visible
		elif node is Control:
			node.visible = was_visible
		for i in 4:
			await process_frame
	quit(0)


func _print(label: String, s: Dictionary) -> void:
	print("[split] %-38s %d draw calls, %d triangles, %d objects" % [
		label, int(s["draw_calls"]), int(s["primitives"]), int(s["objects"])])


func _sample(count: int) -> Dictionary:
	var calls := 0
	var prims := 0
	var objects := 0
	for i in count:
		await process_frame
		calls += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		objects += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	return {"draw_calls": calls / count, "primitives": prims / count, "objects": objects / count}
