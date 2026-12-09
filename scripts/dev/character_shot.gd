extends SceneTree
## A frame of the built pedestrian in the real street, at the distance a player sees one: five of
## them mid walk cycle on the pavement of a real district's widest street.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/character_shot.gd \
##       -- /tmp/characters.png [district]
##
## `street_life.gd` draws a pedestrian today as three merged boxes in a MultiMesh. This photographs
## what `scripts/dev/build_characters.gd` builds instead, so the two can be compared before the
## street is rewired to it.

const MODEL := "res://assets/models/characters/pedestrian_01.glb"
const SETTLE_FRAMES := 40
const COUNT := 5


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/characters.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)

	var graph: CityGraph = city["graph"]
	var best_width := 0.0
	var best_mid := centre
	var best_dir := Vector2(0, 1)
	for edge in graph.edges:
		var width := float(edge["width"])
		if width < best_width:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var mid := (a + b) * 0.5
		if mid.distance_to(centre) > maxf(size.x, size.y) * 0.45:
			continue
		best_width = width
		best_mid = mid
		best_dir = (b - a).normalized()
	for frame in SETTLE_FRAMES:
		streamer.update_for(best_mid)

	var along := Vector3(best_dir.x, 0.0, best_dir.y)
	var across := Vector3(-along.z, 0.0, along.x)
	var scene: PackedScene = load(MODEL)
	if scene == null:
		print("[characters] no model at %s" % MODEL)
		quit(1)
		return

	# The pavement on one side of the street, a metre off the kerb, is where a pedestrian walks.
	var pavement: Vector3 = Vector3(best_mid.x, 0.0, best_mid.y) + across * (best_width * 0.5 + 1.0)
	var players: Array[AnimationPlayer] = []
	for i in COUNT:
		var person: Node3D = scene.instantiate()
		root.add_child(person)
		person.position = pavement + along * (float(i) - 2.0) * 1.05
		# Facing back down the street towards the camera, which is what a frame of them walking at
		# the player looks like.
		person.rotation.y = atan2(-along.x, -along.z)
		var player := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player == null:
			print("[characters] the model carries no AnimationPlayer")
			quit(1)
			return
		player.play("walk")
		player.seek(float(i) * 0.2, true)
		players.append(player)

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
	camera.fov = 62.0
	root.add_child(camera)
	camera.global_position = pavement + along * 4.0 + Vector3(0.0, 1.5, 0.0) + across * 1.5
	camera.look_at(pavement + Vector3(0.0, 0.95, 0.0), Vector3.UP)
	camera.current = true

	for frame in 30:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[characters] %d pedestrians on a %.1f m street -> %s (%dx%d)" % [
		COUNT, best_width, out, image.get_width(), image.get_height()])
	quit(0)
