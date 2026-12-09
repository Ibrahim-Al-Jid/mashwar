extends SceneTree
## A junction at the morning rush with someone in the carriageway: the pavement on both sides
## populated, and one person walking across between the kerbs.
##   MASHWAR_PREVIEW=/tmp/crossing xvfb-run -a godot --path . --script res://tests/preview_crossing.gd
## writes /tmp/crossing.png

const FRAMES := 6

var _frames := 0
var _base := ""
var _street: StreetLife
var _clock: GameClock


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
	_clock = life.clock
	_clock.set_minutes(480.0)
	_street.tick(0.0, _clock.minutes)
	# Walk the rush forward until somebody is in the road on a crossing, which is the frame the
	# pavement rule is about.
	# The busiest crossing in the first few minutes: somebody in the road, and as many people as
	# possible within sight of them, so both pavements are populated in the same frame.
	var crossing_person: PedestrianAgent = null
	var best := -1
	for i in 6000:
		_street.step(_street.step_seconds)
		for person in _street.people:
			if not person.crossing():
				continue
			var near := 0
			for other in _street.people:
				if other.pos.distance_to(person.pos) < 26.0:
					near += 1
			if near > best:
				best = near
				crossing_person = person
		if best >= 6:
			break
	# The city keeps its own clock on every frame; the picture is of this instant, so it stops.
	life.set_process(false)
	var at := Vector3(spawn.x, 0.0, spawn.y)
	if crossing_person != null:
		at = Vector3(crossing_person.pos.x, 0.0, crossing_person.pos.y)
		print("crossing at %.1f, %.1f after %d steps, %d people within 30 m" % [at.x, at.z, _street.steps, best])
	else:
		print("nobody was crossing; the camera stays on the player")
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.near = 0.2
	camera.far = 600.0
	root.add_child(camera)
	# High and to one side: the two pavements, the crossing, and the queue at the kerb all read.
	camera.look_at_from_position(at + Vector3(-11.0, 8.0, 11.0), at + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52.0, 34.0, 0.0)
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
