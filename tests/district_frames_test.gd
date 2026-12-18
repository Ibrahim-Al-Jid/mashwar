extends SceneTree
## The seven districts have to look different, not only carry different numbers. This renders one
## frame of each from the same camera height and compares what the frames actually contain: a coarse
## colour histogram and a spatial edge map, so two districts that share a profile signature but paint
## the same city are caught by the picture rather than by the data.
##   xvfb-run -a godot --path . --script res://tests/district_frames_test.gd

const DISTRICTS := ["ain_shams", "nasr_city", "heliopolis", "matariya", "shubra", "downtown", "el_marg"]
const SEED := 555000111
const CAMERA_HEIGHT := 240.0
const SHOT_SIZE := Vector2i(640, 360)
## Histogram separation measures the palette; a grid of edge densities measures the layout.
## Equal total edge counts alone do not imply equal pictures (two different street grids can
## have the same number of edges), so compare the densities tile by tile.
const MIN_COLOUR_DISTANCE := 0.02
const MIN_EDGE_DISTANCE := 0.035
const EDGE_GRID := Vector2i(8, 6)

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
		# Straight down, with an up vector that is not parallel to the view: look_at on its own
		# takes the world up, which here is exactly the view direction, logs an error and leaves
		# the camera facing wherever it was, so the frame is of something other than the district.
		camera.look_at_from_position(Vector3(size.x * 0.5, CAMERA_HEIGHT, size.y * 0.5),
			Vector3(size.x * 0.5, 0.0, size.y * 0.5), Vector3(0.0, 0.0, -1.0))
		camera.current = true
		camera.fov = 55.0
		for i in 4:
			await process_frame
		var image: Image = root.get_texture().get_image()
		# A frame from a camera that is not pointing at the district is a frame of sky and
		# horizon, and it would still be a different picture for every district: both of these
		# have to hold before the frame counts as a district frame at all.
		var down := -camera.global_transform.basis.z
		check(down.dot(Vector3.DOWN) > 0.98, "%s: the camera looks straight down at the district (%.3f of down)" % [
			id, down.dot(Vector3.DOWN)])
		# Straight down fixes the direction but not the roll, and a camera built with an up vector
		# parallel to the view gets an arbitrary one. The frame has to be the same square of ground
		# every run, so the roll is pinned: up is -Z and the camera's right is +X.
		check(camera.global_transform.basis.x.dot(Vector3.RIGHT) > 0.99, "%s: and the frame is square to the district, not rolled (%.3f of east)" % [
			id, camera.global_transform.basis.x.dot(Vector3.RIGHT)])
		var sky := 0
		var sampled := 0
		for y in range(0, image.get_height(), 3):
			for x in range(0, image.get_width(), 3):
				var c := image.get_pixel(x, y)
				sampled += 1
				if c.b > c.r + 0.08 and c.b > 0.45:
					sky += 1
		var sky_share := float(sky) / float(maxi(sampled, 1))
		check(sky_share < 0.2, "%s: the frame is the district, not the sky (%.1f%% sky)" % [id, sky_share * 100.0])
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
			var edge := _edge_distance(a["edge_map"], b["edge_map"])
			if colour < worst_colour:
				worst_colour = colour
				worst_pair = "%s and %s" % [ids[i], ids[j]]
			worst_edge = minf(worst_edge, edge)
			print("      %s / %s: colour %.4f, edge %.4f" % [ids[i], ids[j], colour, edge])
	check(worst_colour > MIN_COLOUR_DISTANCE, "no two districts paint the same frame (closest %s, colour distance %.4f)" % [
		worst_pair, worst_colour])
	check(worst_edge > MIN_EDGE_DISTANCE, "and no two carry the same edge structure (closest %.4f of the busier frame's)" % worst_edge)
	# Both bars have to be able to fail, and a threshold set just under a measured value has to be
	# shown doing it. One district's frame scored against itself, as if it were another district's,
	# is the case where two districts are the same picture: it has to trip both.
	var same: Dictionary = shots[ids[0]]
	var self_colour := _colour_distance(same["hist"], same["hist"])
	var self_edge := _edge_distance(same["edge_map"], same["edge_map"])
	# The probe must detect spatial structure even at the same mean (equal gradients rearranged).
	check(_edge_distance(PackedFloat32Array([0.1, 0.5]), PackedFloat32Array([0.5, 0.1])) > MIN_EDGE_DISTANCE,
		"the edge test sees different arrangements with identical total density")
	check(self_colour <= MIN_COLOUR_DISTANCE and self_edge <= MIN_EDGE_DISTANCE,
		"and the bars trip when two districts are the same picture (colour %.4f, edge %.4f against bars %.3f and %.3f)" % [
			self_colour, self_edge, MIN_COLOUR_DISTANCE, MIN_EDGE_DISTANCE])
	_finish()


## A 4x4x4 colour histogram and per-tile gradient magnitude over the same samples.
func _measure(image: Image) -> Dictionary:
	var hist := PackedFloat32Array()
	hist.resize(64)
	var edge_map := PackedFloat32Array()
	edge_map.resize(EDGE_GRID.x * EDGE_GRID.y)
	var tile_samples := PackedInt32Array()
	tile_samples.resize(edge_map.size())
	var step := 4
	var samples := 0
	for y in range(0, image.get_height() - step, step):
		for x in range(0, image.get_width() - step, step):
			var c := image.get_pixel(x, y)
			var r := mini(int(c.r * 4.0), 3)
			var g := mini(int(c.g * 4.0), 3)
			var b := mini(int(c.b * 4.0), 3)
			hist[r * 16 + g * 4 + b] += 1.0
			samples += 1
			var row := y * EDGE_GRID.y / image.get_height()
			var column := x * EDGE_GRID.x / image.get_width()
			var tile := row * EDGE_GRID.x + column
			var horizontal := absf(_luma(c) - _luma(image.get_pixel(x + step, y)))
			var vertical := absf(_luma(c) - _luma(image.get_pixel(x, y + step)))
			edge_map[tile] += (horizontal + vertical) * 0.5
			tile_samples[tile] += 1
	for i in hist.size():
		hist[i] /= float(maxi(samples, 1))
	for i in edge_map.size():
		edge_map[i] /= float(maxi(tile_samples[i], 1))
	return {"hist": hist, "edge_map": edge_map}


func _luma(colour: Color) -> float:
	return colour.r * 0.299 + colour.g * 0.587 + colour.b * 0.114


func _edge_distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var change := 0.0
	var total := 0.0
	for i in a.size():
		change += absf(a[i] - b[i])
		total += maxf(a[i], b[i])
	return change / maxf(total, 0.00001)


func _colour_distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var total := 0.0
	for i in a.size():
		total += absf(a[i] - b[i])
	return total


func _finish() -> void:
	print("== district frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
