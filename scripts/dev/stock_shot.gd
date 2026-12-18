extends SceneTree
## The four generations of stock side by side, so "a player can tell them apart" is a frame and
## not a claim. 6.5.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/stock_shot.gd \
##       -- docs/screenshots/stock_lineup.png
##
## One cab car of each generation, noses level on the same rail line, seen from the platform side
## at eye height: the same view a rider has when two of them are in the station together.

const Stock = preload("res://scripts/metro/metro_stock.gd")


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/stock.png"
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.55, 0.6, 0.66)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	world.environment.ambient_light_energy = 0.9
	root.add_child(world)
	# A concrete platform under them, so the wheels sit on something and the height reads.
	var deck := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(74.0, 0.4, 12.0)
	deck.mesh = plane
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.62, 0.6, 0.57)
	deck.material_override = concrete
	deck.position = Vector3(0.0, -0.2, 0.0)
	root.add_child(deck)
	var x := -21.0
	for stock in Stock.PROFILES:
		var car := MeshInstance3D.new()
		car.mesh = Stock.body(String(stock), true)
		# Godot's forward is -Z, so a nose-to-tail line along X is each car turned a quarter turn.
		car.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		car.position = Vector3(x, 0.0, 0.0)
		root.add_child(car)
		var doors := MeshInstance3D.new()
		doors.mesh = Stock.doors(String(stock), 0.0)
		doors.rotation_degrees = car.rotation_degrees
		doors.position = car.position
		root.add_child(doors)
		x += 14.0
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 50.0
	camera.position = Vector3(0.0, 5.2, 48.0)
	camera.look_at(Vector3(0.0, 2.4, 0.0), Vector3.UP)
	camera.current = true
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("[stock] four generations in one frame -> %s (%dx%d)" % [out, root.get_texture().get_image().get_width(), root.get_texture().get_image().get_height()])
	quit(0)
