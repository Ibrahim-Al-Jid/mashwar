extends SceneTree
## Six people at one junction: the pavement on both sides of the street, people at the kerb, and
## people in the road on the crossing. The six are put there on purpose, the way the vehicle
## bodies are lined up on purpose: the frame is evidence of what a crossing looks like, so the
## subjects are chosen rather than waited for.
##   MASHWAR_PREVIEW=/tmp/crossing xvfb-run -a godot --path . --script res://tests/preview_crossing.gd
## writes /tmp/crossing.png

const FRAMES := 6
const WALKERS := 6

var _frames := 0
var _base := ""
var _street: StreetLife


func _initialize() -> void:
	root.size = Vector2i(1600, 900)
	RenderingServer.set_default_clear_color(Color(0.62, 0.66, 0.72))
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()
	var life := CityLife.new()
	root.add_child(life)
	life.setup(city, target, "ain_shams")
	_street = life.street
	life.clock.set_minutes(480.0)
	_street.tick(0.0, life.clock.minutes)
	life.set_process(false)
	var graph := _street.graph

	# A junction near the player with three arms or more, and a street either side of it to walk.
	var centre := Vector2(spawn.x, spawn.y)
	var junction := -1
	for node in graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION):
		if graph.node_pos(node).distance_to(centre) > 80.0:
			continue
		if graph.neighbours(node).size() < 3:
			continue
		junction = node
		break
	if junction < 0:
		print("no junction near the player")
		quit(1)
		return
	var arms: Array = graph.neighbours(junction)
	var here: Vector2 = graph.node_pos(junction)
	var walkers: Array[PedestrianAgent] = []
	for k in WALKERS:
		var start: int = arms[k % arms.size()]
		var destination: int = arms[(k + 1) % arms.size()]
		if destination == start:
			destination = arms[(k + 2) % arms.size()]
		var person := PedestrianAgent.new()
		var side := 1 if k % 2 == 0 else -1
		# Every one of them crosses when they reach the junction: the point of the frame.
		person.setup(graph, start, destination, 5000 + k, 0.9, 1.3, side, 1.0)
		# Staggered so they reach the kerb within a couple of seconds of each other and cross
		# together, rather than one at a time with the rest of the frame empty.
		person.progress = maxf(person.length - 0.7 * float(k), 0.5)
		walkers.append(person)
	# The street draws the people it holds, so the six stand in its list for the length of the
	# frame and the whole street is not respawned around them.
	_street.people.assign(walkers)

	# Walk them in until most of them are on the junction: some at the kerb, some in the road.
	var guard := 0
	while guard < 400:
		guard += 1
		var on_the_junction := 0
		for person in walkers:
			person.advance(_street.step_seconds)
			if person.pos.distance_to(here) < 14.0:
				on_the_junction += 1
		var crossing_now := 0
		for person in walkers:
			if person.crossing():
				crossing_now += 1
		var mid_road := 0
		for person in walkers:
			if person.crossing() and person.pos.distance_to(here) < 7.0:
				mid_road += 1
		if mid_road >= 3:
			break
	var crossing := 0
	var waiting := 0
	var near := 0
	for person in walkers:
		if person.crossing():
			crossing += 1
		elif person.waiting():
			waiting += 1
		if person.pos.distance_to(here) < 16.0:
			near += 1
	print("%d people within 16 m of the junction, %d on the crossing, %d at the kerb" % [near, crossing, waiting])
	_street._refresh_meshes()

	var at := Vector3(here.x, 0.0, here.y)
	var camera := Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.2
	camera.far = 600.0
	root.add_child(camera)
	# Head height, six metres off the junction: the size a player sees people at.
	camera.look_at_from_position(at + Vector3(-8.0, 2.4, 8.0), at + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, 36.0, 0.0)
	light.light_energy = 1.2
	root.add_child(light)
	_base = OS.get_environment("MASHWAR_PREVIEW")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < FRAMES:
		return false
	var image := root.get_texture().get_image()
	var error := image.save_png("%s.png" % _base)
	print("saved %s.png %dx%d, error %d" % [_base, image.get_width(), image.get_height(), error])
	quit(0)
	return false
