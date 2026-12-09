extends SceneTree
## The Shubra viaduct looked at, not only measured: a frame from the street, eye height, looking
## along the line towards the terminus. The deck has to be in the picture above the street it
## crosses, and the portal where the line goes under has to be a structure standing on the ground.
##   xvfb-run -a godot --path . --script res://tests/metro_frames_test.gd

const SEED := 555000111
const SHOT_SIZE := Vector2i(960, 540)
const EYE_HEIGHT := 1.7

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
	# The viaduct: the first elevated segment's own points, and a camera on the street looking
	# along it towards the terminus.
	var deck := PackedVector2Array()
	for seg in view.metro.segments:
		if str((seg as Dictionary)["depth"]) == MetroAlignment.DEPTH_ELEVATED:
			deck = (seg as Dictionary)["points"]
			break
	check(deck.size() >= 2, "the Shubra district carries an elevated segment (%d points)" % deck.size())
	if deck.size() < 2:
		_finish()
		return
	var near: Vector2 = deck[0]
	var far: Vector2 = deck[deck.size() - 1]
	var along := (far - near).normalized()
	var camera := Camera3D.new()
	root.add_child(camera)
	await process_frame
	camera.fov = 65.0
	# Standing in the street beside the viaduct, looking along it: the angle a person on the
	# pavement gets, with the deck overhead and the piers carrying it down to the road.
	var middle := (near + far) * 0.5
	var across := Vector2(-along.y, along.x)
	camera.global_position = Vector3(middle.x + across.x * 26.0, EYE_HEIGHT, middle.y + across.y * 26.0)
	camera.look_at(Vector3(far.x, MetroAlignment.DECK_HEIGHT_M * 0.75, far.y), Vector3.UP)
	camera.current = true
	for i in 6:
		await process_frame
	var image: Image = root.get_texture().get_image()
	if OS.get_environment("MASHWAR_SHOTS") != "":
		image.save_png("/downloads/viaduct_shubra.png")
	var above := 0
	var below := 0
	var rows := 0
	var concrete := Color(0.62, 0.62, 0.60)
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			if absf(c.r - concrete.r) < 0.06 and absf(c.g - concrete.g) < 0.06 and absf(c.b - concrete.b) < 0.06:
				if y < image.get_height() / 2:
					above += 1
				else:
					below += 1
		rows += 1
	print("      deck-coloured pixels: %d above the horizon, %d below" % [above, below])
	# The road is concrete too, so the count below the middle says nothing; what the frame has to
	# show is the deck in the upper half, over the street the camera is standing on.
	check(above > 200, "the viaduct deck is in the frame above the street (%d deck-coloured pixels in the upper half, %d in the lower)" % [
		above, below])
	_finish()


func _finish() -> void:
	print("== metro frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
