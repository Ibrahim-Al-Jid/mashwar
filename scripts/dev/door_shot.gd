extends SceneTree
## One picture of a home's doorway, from the pavement in front of it.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##     --script res://scripts/dev/door_shot.gd -- <district_id> <out.png> <home index>

var _frames := 0
var _out := "/downloads/door.png"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var district := String(args[0]) if args.size() > 0 else "ain_shams"
	_out = String(args[1]) if args.size() > 1 else _out
	var index := int(args[2]) if args.size() > 2 else 0
	var spec := DistrictSpec.load_file("res://data/districts/%s.json" % district)
	var city := CityGenerator.generate(spec, 20260501)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var node := int((city["homes"] as Array)[index])
	var door: Vector2 = view.home_doors[node]
	var graph: CityGraph = city["graph"]
	var facing := (door - graph.node_pos(node))
	var camera := Camera3D.new()
	camera.fov = 65.0
	root.add_child(camera)
	var outward := (door - graph.node_pos(node)).normalized()
	var stand := door + outward * 5.0 + Vector2(1.6, 1.6)
	camera.look_at_from_position(Vector3(stand.x, 1.7, stand.y), Vector3(door.x, 1.4, door.y), Vector3.UP)
	camera.current = true
	print("[door] %s home %d at %.1f, %.1f facing %.2f, %.2f" % [district, index, door.x, door.y, facing.x, facing.y])


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 8:
		return false
	var image := root.get_texture().get_image()
	var error := image.save_png(_out)
	print("[door] saved %s, error %d" % [_out, error])
	quit(0)
	return true
