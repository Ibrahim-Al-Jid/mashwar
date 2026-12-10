extends SceneTree
## A vendor's stall as the game draws it: the pavement, the cart, and the person behind it from the
## baked idle poses.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/vendor_shot.gd \
##       -- /tmp/vendor.png [district]
##
## The camera stands where a customer would: a couple of metres in front of the counter, at eye
## height, looking at the vendor.

const SETTLE_FRAMES := 30
const RUSH_MINUTES := 480.0


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/vendor.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var size: Vector2 = city["size"]
	var here := Vector2(size.x * 0.5, size.y * 0.5)
	var vehicle: Vehicle = VehicleSpec.make("microbus")
	vehicle.position = Vector3(here.x, Vehicle.ROAD_Y, here.y)
	root.add_child(vehicle)
	var life := CityLife.new()
	root.add_child(life)
	if not life.setup(city, vehicle, id):
		print("[vendor] the city's day did not build")
		quit(1)
		return
	life.clock.set_minutes(RUSH_MINUTES)
	var street := life.street
	street.tick(0.0, life.clock.minutes)
	if street.vendors().is_empty():
		print("[vendor] the street placed no stall")
		quit(1)
		return
	var vendor: Dictionary = street.vendors()[0]
	var at: Vector2 = vendor["pos"]
	var heading: Vector2 = vendor["heading"]

	var streamer: ChunkManager = view.streamer
	for frame in SETTLE_FRAMES:
		streamer.update_for(at)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.7
	root.add_child(world)

	var camera := Camera3D.new()
	camera.fov = 60.0
	root.add_child(camera)
	var forward := Vector3(heading.x, 0.0, heading.y)
	camera.global_position = Vector3(at.x, 1.6, at.y) + forward * 2.6 + Vector3(heading.y, 0.0, -heading.x) * 0.6
	camera.look_at(Vector3(at.x, 1.15, at.y) + forward * 0.85, Vector3.UP)
	camera.current = true

	for frame in 20:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[vendor] stall at (%.1f, %.1f) facing (%.2f, %.2f), street draws %d calls and %d triangles -> %s (%dx%d)" % [
		at.x, at.y, heading.x, heading.y, street.draw_calls(), street.triangles(),
		out, image.get_width(), image.get_height()])
	quit(0)
