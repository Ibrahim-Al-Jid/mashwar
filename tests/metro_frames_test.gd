extends SceneTree
## The Shubra viaduct looked at, not only measured: a frame from the street, eye height, looking
## along the deck where no station stands. The deck is tinted a colour of its own for the shot,
## because the station canopy is the same concrete on the same columns and in an untinted frame a
## person cannot tell the viaduct from the canopy.
##   xvfb-run -a godot --path . --script res://tests/metro_frames_test.gd
##   MASHWAR_SHOTS=1 keeps the frame at /downloads/viaduct_shubra.png

const SEED := 555000111
const SHOT_SIZE := Vector2i(960, 540)
const EYE_HEIGHT := 1.7
const DECK_TINT := Color(1.0, 0.05, 0.75)  # magenta, a colour no material in the world uses

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== metro frames test")
	_run()


func _run() -> void:
	root.size = SHOT_SIZE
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

	var spec := DistrictSpec.load_id("shubra")
	var city := CityGenerator.generate(spec, SEED)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var size: Vector2 = city["size"]
	if view.streamer != null:
		for i in 240:
			view.streamer.update_for(size * 0.5)

	var deck := PackedVector2Array()
	for seg in view.metro.segments:
		if str((seg as Dictionary)["depth"]) == MetroAlignment.DEPTH_ELEVATED:
			deck = (seg as Dictionary)["points"]
			break
	check(deck.size() >= 2, "the Shubra district carries an elevated segment (%d points)" % deck.size())
	if deck.size() < 2:
		_finish()
		return

	# The stretch of deck that runs with no station on it: a camera that sees a station's canopy
	# is looking at the same concrete on the same columns and cannot tell one from the other.
	var stations: Array = []
	for st in view.metro.stations:
		stations.append((st as Dictionary)["pos"] as Vector2)
	var run_from: Vector2 = deck[0]
	var run_to: Vector2 = deck[1]
	var clear := -1.0
	for i in deck.size() - 1:
		var a: Vector2 = deck[i]
		var b: Vector2 = deck[i + 1]
		var room := 9999.0
		for s in stations:
			room = minf(room, minf(a.distance_to(s), b.distance_to(s)))
		if room > clear:
			clear = room
			run_from = a
			run_to = b
	check(clear > 25.0, "the deck has a stretch running clear of any station (%.0f m from the nearest)" % clear)

	# The deck is one MultiMesh instance per box, so the shot can tint the deck alone: the boxes the
	# view committed at deck height along the line, and nothing else in the frame changes colour.
	var tinted := 0
	var original := {}
	var metro_node := view.get_node_or_null("Metro") as MultiMeshInstance3D
	check(metro_node != null, "the metro geometry is in the scene to be looked at")
	if metro_node != null:
		for i in view.metro_boxes.size():
			var box: Dictionary = view.metro_boxes[i]
			var box_size: Vector3 = box["size"]
			var at: Vector3 = box["pos"]
			if is_equal_approx(box_size.x, MetroAlignment.TRACK_WIDTH_M) and is_equal_approx(box_size.y, 0.3) \
					and at.y > 1.0:
				original[i] = metro_node.multimesh.get_instance_color(i)
				metro_node.multimesh.set_instance_color(i, DECK_TINT)
				tinted += 1
	check(tinted >= 4, "the elevated deck is %d boxes at %.1f m, and the shot tints them" % [
		tinted, MetroAlignment.DECK_HEIGHT_M])

	var along := (run_to - run_from).normalized()
	var across := Vector2(-along.y, along.x)
	var camera := Camera3D.new()
	root.add_child(camera)
	await process_frame
	camera.fov = 65.0
	# Standing in the street beside the start of that stretch, eye height, looking along the deck:
	# the deck runs from the near edge of the frame away into the distance on its piers, the way a
	# person on the pavement sees a viaduct.
	var start := run_from - along * 7.0 + across * 20.0
	camera.global_position = Vector3(start.x, EYE_HEIGHT, start.y)
	var far := run_to + along * 60.0
	camera.look_at(Vector3(far.x, MetroAlignment.DECK_HEIGHT_M, far.y), Vector3.UP)
	camera.current = true
	for i in 6:
		await process_frame
	var image: Image = root.get_texture().get_image()
	if OS.get_environment("MASHWAR_SHOTS") != "":
		image.save_png("/downloads/viaduct_shubra.png")

	# The tint in the upper half of the frame, column by column: a viaduct is a continuous deck, so
	# what the frame has to show is the tint carried across the picture without a gap, not a row of
	# separate slabs.
	var above := 0
	var covered := {}
	for y in range(0, image.get_height() / 2):
		for x in range(0, image.get_width()):
			var c := image.get_pixel(x, y)
			if c.r > 0.25 and c.g < c.r * 0.5 and c.b > c.r * 0.5:
				above += 1
				covered[x] = true
	var best_run := 0
	var run := 0
	for x in range(0, image.get_width()):
		if covered.has(x):
			run += 1
			best_run = maxi(best_run, run)
		else:
			run = 0
	print("      deck pixels above the middle: %d, over %d columns; longest unbroken run across the frame %d px (%.0f%%)" % [
		above, covered.size(), best_run, 100.0 * float(best_run) / float(image.get_width())])
	check(above > 200, "the viaduct deck is in the frame above the street (%d deck pixels in the upper half)" % above)
	check(best_run > image.get_width() / 4, "and it reads as a continuous deck, not separate slabs (unbroken across %d px of %d)" % [
		best_run, image.get_width()])

	# The same camera again with the tint taken off, so the two frames side by side show that the
	# tint is the only difference between them and the world looks like itself.
	if metro_node != null:
		for i in original:
			metro_node.multimesh.set_instance_color(int(i), original[i])
	for i in 6:
		await process_frame
	if OS.get_environment("MASHWAR_SHOTS") != "":
		root.get_texture().get_image().save_png("/downloads/viaduct_shubra_untinted.png")
	_finish()


func _finish() -> void:
	print("== metro frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
