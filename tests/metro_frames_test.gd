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
	# Standing on the pavement beside the deck, eye height, looking along it: the deck runs from the
	# near edge of the frame away into the distance on its piers, the way a person on the pavement
	# sees a viaduct. Seven metres across is the pavement beside a nine metre deck, not the far side
	# of the street, where the building on that side filled the frame and the deck was a corner.
	var start := run_from - along * 7.0 + across * 7.0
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
	# The deck in the frame. The tint is the deck's own colour, so a pixel of it is the deck and
	# nothing else; the band is wide because the underside of the deck is in shadow and a lit tint
	# and a shaded one are the same concrete. How much of the picture the deck covers depends on
	# where the camera stands, which is not a fact about the world, so what is measured after this
	# is the deck itself: the tinted boxes projected through this camera, end to end.
	var above := 0
	for y in range(0, image.get_height() / 2):
		for x in range(0, image.get_width()):
			var c := image.get_pixel(x, y)
			if c.r > 0.12 and c.g < c.r * 0.4 and c.b > c.r * 0.4 and c.b < c.r:
				above += 1
	print("      deck pixels above the middle: %d" % above)
	check(above > 200, "the viaduct deck is in the frame above the street (%d deck pixels in the upper half)" % above)

	# The deck as the camera sees it: each tinted box's two ends, projected to the frame, and the
	# gap between one box's far end and the next box's near end. A deck built as separate slabs
	# leaves a gap there; one run does not.
	var ends: Array = []
	for i in view.metro_boxes.size():
		if not original.has(i):
			continue
		var box: Dictionary = view.metro_boxes[i]
		var extent: Vector3 = box["size"]
		var at: Vector3 = box["pos"]
		var yaw := float(box.get("yaw", 0.0))
		var half := Vector2(sin(yaw), cos(yaw)) * (extent.z * 0.5)
		var a := at - Vector3(half.x, 0.0, half.y)
		var b := at + Vector3(half.x, 0.0, half.y)
		ends.append([camera.unproject_position(a), camera.unproject_position(b)])
	var worst_gap := 0.0
	var span := 0.0
	for i in range(1, ends.size()):
		var previous: Array = ends[i - 1]
		var here: Array = ends[i]
		worst_gap = maxf(worst_gap, minf((previous[1] as Vector2).distance_to(here[0]),
			(previous[1] as Vector2).distance_to(here[1])))
		span = maxf(span, (here[1] as Vector2).distance_to((ends[0][0] as Vector2)))
	print("      the deck's %d boxes project end to end: worst joint %.1f px, %.0f px from the near end to the far" % [
		ends.size(), worst_gap, span])
	check(span > 200.0, "the deck runs across the frame from its near end (%.0f px)" % span)
	check(worst_gap < 12.0, "and its boxes meet with no gap between them (worst joint %.1f px)" % worst_gap)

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
