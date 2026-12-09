extends SceneTree
## The seven districts have to look different, not only carry different numbers. This renders one
## frame of each from the same camera height and compares what the frames actually contain: a coarse
## colour histogram and an edge density, so two districts that share a profile signature but paint
## the same city are caught by the picture rather than by the data.
##   xvfb-run -a godot --path . --script res://tests/district_frames_test.gd

const DISTRICTS := ["ain_shams", "nasr_city", "heliopolis", "matariya", "shubra", "downtown", "el_marg"]
const SEED := 555000111
const CAMERA_HEIGHT := 240.0
const SHOT_SIZE := Vector2i(640, 360)
## How far apart two frames have to be: the colour histogram as a fraction of the frame, and the
## edge density as a fraction of the edge the busiest frame carries.
const MIN_COLOUR_DISTANCE := 0.02
const MIN_EDGE_DISTANCE := 0.02

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== district frames test")
	_run()


func _run() -> void:
	root.size = SHOT_SIZE
	# The game scene carries its own light and sky; a bare SceneTree has neither and every frame
	# renders black, which would pass a histogram check for the worst possible reason.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.25
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.7
	root.add_child(world)
	var shots := {}
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			check(false, "%s: the district loads" % id)
			continue
		var city := CityGenerator.generate(spec, SEED)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var size: Vector2 = city["size"]
		# The city streams: nothing is built until the streamer is driven, and a frame taken before
		# it is a picture of the sky and a few props.
		if view.streamer != null:
			for i in 240:
				view.streamer.update_for(size * 0.5)
		var camera := Camera3D.new()
		root.add_child(camera)
		await process_frame
		camera.global_position = Vector3(size.x * 0.5, CAMERA_HEIGHT, size.y * 0.5)
		camera.look_at(Vector3(size.x * 0.5, 0.0, size.y * 0.5))
		camera.current = true
		camera.fov = 55.0
		for i in 4:
			await process_frame
		var image: Image = root.get_texture().get_image()
		shots[id] = _measure(image)
		# With MASHWAR_SHOTS set the frames are kept, so the picture the check reads can be looked
		# at rather than only measured.
		if OS.get_environment("MASHWAR_SHOTS") != "":
			image.save_png("/downloads/district_%s.png" % id)
		camera.queue_free()
		view.free()
	check(shots.size() == DISTRICTS.size(), "every district rendered a frame (%d)" % shots.size())
	if shots.size() < 2:
		_finish()
		return
	var worst_colour := 1.0
	var worst_edge := 1.0
	var worst_pair := ""
	var ids: Array = shots.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Dictionary = shots[ids[i]]
			var b: Dictionary = shots[ids[j]]
			var colour := _colour_distance(a["hist"], b["hist"])
			var grad_a := float(a["edge_sum"])
			var grad_b := float(b["edge_sum"])
			var edge := absf(grad_a - grad_b) / maxf(maxf(grad_a, grad_b), 0.000001)
			if colour < worst_colour:
				worst_colour = colour
				worst_pair = "%s and %s" % [ids[i], ids[j]]
			worst_edge = minf(worst_edge, edge)
			print("      %s / %s: colour %.4f, edge %.4f" % [ids[i], ids[j], colour, edge])
	check(worst_colour > MIN_COLOUR_DISTANCE, "no two districts paint the same frame (closest %s, colour distance %.4f)" % [
		worst_pair, worst_colour])
	check(worst_edge > MIN_EDGE_DISTANCE, "and no two carry the same edge structure (closest %.4f of the busier frame's)" % worst_edge)
	_finish()


## A 4x4x4 colour histogram over the frame and the edge density of it, both as fractions.
func _measure(image: Image) -> Dictionary:
	var hist := PackedFloat32Array()
	hist.resize(64)
	var step := 4
	var samples := 0
	var edges := 0
	var edge_sum := 0.0
	for y in range(0, image.get_height() - step, step):
		for x in range(0, image.get_width() - step, step):
			var c := image.get_pixel(x, y)
			var r := mini(int(c.r * 4.0), 3)
			var g := mini(int(c.g * 4.0), 3)
			var b := mini(int(c.b * 4.0), 3)
			hist[r * 16 + g * 4 + b] += 1.0
			samples += 1
			var next := image.get_pixel(x + step, y)
			var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			var luma_next := next.r * 0.299 + next.g * 0.587 + next.b * 0.114
			var diff := absf(luma - luma_next)
			edge_sum += diff
			if diff > 0.08:
				edges += 1
	for i in hist.size():
		hist[i] = hist[i] / float(maxi(samples, 1))
	return {"hist": hist, "edge": float(edges) / float(maxi(samples, 1)), "edge_sum": edge_sum / float(maxi(samples, 1))}


func _colour_distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var total := 0.0
	for i in a.size():
		total += absf(a[i] - b[i])
	return total


func _finish() -> void:
	print("== district frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
