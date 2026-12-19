extends SceneTree
## The station sequence in one continuous shot, first person, from the street into the platform:
## the corridor wall and its catenary from the road, in through the station door, across the ticket
## hall past the machines and the gate line, and down the stair to the platform.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/station_walk_video.gd -- stills
##   xvfb-run -a godot --path . --script res://scripts/dev/station_walk_video.gd -- video 640 360 12

const DISTRICT := "ain_shams"
const SEED := 555000111

var view: CityView
var station: Dictionary = {}
var report: Dictionary = {}
var camera: Camera3D


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "stills"
	var width := int(args[1]) if args.size() > 1 else 640
	var height := int(args[2]) if args.size() > 2 else 360
	var fps := int(args[3]) if args.size() > 3 else 12
	root.size = Vector2i(width, height)
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	view = CityView.new()
	root.add_child(view)
	view.build(city)
	if not _pick_station():
		print("[walk] no at-grade station with a corridor here")
		quit(1)
		return
	var door: Vector2 = report["door"]
	for i in 30:
		view.streamer.update_for(door)
	_lights()
	camera = Camera3D.new()
	root.add_child(camera)
	camera.fov = 74.0
	camera.far = 480.0
	camera.near = 0.08
	camera.current = true
	var keys := _keys()
	print("[walk] %s, %d keys, %.1f s" % [String(station["name"]), keys.size(), float(keys[keys.size() - 1]["t"])])
	if mode == "stills":
		for i in keys.size():
			_place(keys[i])
			for f in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := "/downloads/walk-%02d.png" % i
			root.get_texture().get_image().save_png(path)
			print("[walk] %s" % path)
		quit(0)
		return
	var total := float(keys[keys.size() - 1]["t"])
	var frames := int(ceil(total * float(fps)))
	var first := int(args[4]) if args.size() > 4 else 0
	var last := int(args[5]) if args.size() > 5 else frames
	DirAccess.make_dir_recursive_absolute("/downloads/walkframes")
	for index in range(first, last):
		var t := float(index) / float(fps)
		_place(_sample(keys, t))
		for f in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/downloads/walkframes/frame_%04d.png" % index)
		if index % 20 == 0:
			print("[walk] frame %d of %d" % [index, frames])
	quit(0)


## The at-grade station of this district that carries a corridor, and its own report.
func _pick_station() -> bool:
	for candidate in view.metro.stations:
		var st: Dictionary = candidate
		if String(st.get("depth", "")) != MetroAlignment.DEPTH_AT_GRADE:
			continue
		for r in view.station_reports:
			var rep: Dictionary = r
			if String(rep.get("name", "")) == String(st.get("name", "")):
				station = st
				report = rep
				return true
	return false


func _lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 1.0
	root.add_child(world)
	# The hall has a roof over it, so the sun never reaches the machines or the gate line. Three
	# fittings stand in the ceiling over the hall, which is what the real hall has and what makes
	# the gates readable from the door.
	var centre: Vector2 = report["centre"]
	var face := float(report["face_yaw"])
	var out := Vector2(sin(face), cos(face))
	for step: float in [0.0, -4.0, -8.0]:
		var at: Vector2 = centre + out * step
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(at.x, 3.6, at.y)
		lamp.light_energy = 0.85
		lamp.omni_range = 9.0
		lamp.light_color = Color(1.0, 0.96, 0.88)
		root.add_child(lamp)


## Where the camera stands and what it looks at, in order. The walk is one line: pavement, door,
## concourse, gate line, stair, platform.
func _keys() -> Array:
	var centre: Vector2 = report["centre"]
	var door: Vector2 = report["door"]
	var face := float(report["face_yaw"])
	var out := Vector2(sin(face), cos(face))
	var along := Vector2(-out.y, out.x)
	var platforms: Array = report.get("platforms", [])
	var platform: Vector3 = platforms[0] if not platforms.is_empty() else Vector3(centre.x, 0.0, centre.y)
	var pl := Vector2(platform.x, platform.z)
	var keys: Array = []
	# 1. The street beside the corridor: the wall, the road beyond it and the catenary, with the
	#    station front coming up on the left.
	keys.append({"t": 0.0, "pos": Vector3(door.x + out.x * 20.0 + along.x * 16.0, 1.7,
		door.y + out.y * 20.0 + along.y * 16.0), "look": Vector3(door.x + out.x * 4.0 + along.x * 2.0,
		2.6, door.y + out.y * 4.0 + along.y * 2.0)})
	keys.append({"t": 4.0, "pos": Vector3(door.x + out.x * 12.0 + along.x * 6.0, 1.7,
		door.y + out.y * 12.0 + along.y * 6.0), "look": Vector3(door.x, 2.6, door.y)})
	# 2. At the door, then through it.
	keys.append({"t": 7.0, "pos": Vector3(door.x + out.x * 4.0, 1.7, door.y + out.y * 4.0),
		"look": Vector3(door.x, 2.2, door.y)})
	keys.append({"t": 9.0, "pos": Vector3(door.x + out.x * 0.4, 1.9, door.y + out.y * 0.4),
		"look": Vector3(centre.x, 2.0, centre.y)})
	# 3. Inside the hall. The camera line runs down the machine side of the floor, so the bank
	#    along the wall passes the frame as the walk goes on, and the gate line is read from a few
	#    metres back rather than from on top of it.
	keys.append({"t": 11.0, "pos": Vector3(door.x - out.x * 2.0 - along.x * 4.0, 2.35,
		door.y - out.y * 2.0 - along.y * 4.0), "look": Vector3(centre.x - out.x * 1.5 + along.x * 5.0,
		1.7, centre.y - out.y * 1.5 + along.y * 5.0)})
	keys.append({"t": 13.5, "pos": Vector3(door.x - out.x * 4.5 - along.x * 3.0, 2.3,
		door.y - out.y * 4.5 - along.y * 3.0), "look": Vector3(centre.x - out.x * 2.0 + along.x * 7.0,
		1.5, centre.y - out.y * 2.0 + along.y * 7.0)})
	keys.append({"t": 16.0, "pos": Vector3(door.x - out.x * 7.0 + along.x * 1.0, 2.3,
		door.y - out.y * 7.0 + along.y * 1.0), "look": Vector3(centre.x - out.x * 2.0, 1.3,
		centre.y - out.y * 2.0)})
	# 4. Out to the platform and down the line. The platform sits on the track side of the
	#    building, so the walk steps out of the hall onto it rather than through a side wall.
	keys.append({"t": 18.5, "pos": Vector3(pl.x + out.x * 1.2 + along.x * 2.0, 1.85,
		pl.y + out.y * 1.2 + along.y * 2.0), "look": Vector3(pl.x + along.x * 20.0, 1.7,
		pl.y + along.y * 20.0)})
	keys.append({"t": 21.5, "pos": Vector3(pl.x + out.x * 2.0 + along.x * 6.0, 1.8,
		pl.y + out.y * 2.0 + along.y * 6.0), "look": Vector3(pl.x - out.x * 3.0 + along.x * 10.0,
		1.5, pl.y - out.y * 3.0 + along.y * 10.0)})
	# 5. On the platform, looking down the line.
	keys.append({"t": 25.0, "pos": Vector3(pl.x + out.x * 2.4 + along.x * 10.0, 1.75,
		pl.y + out.y * 2.4 + along.y * 10.0), "look": Vector3(pl.x + along.x * 50.0, 1.6,
		pl.y + along.y * 50.0)})
	return keys


func _sample(keys: Array, t: float) -> Dictionary:
	for i in range(1, keys.size()):
		var a: Dictionary = keys[i - 1]
		var b: Dictionary = keys[i]
		if t <= float(b["t"]):
			var k := clampf((t - float(a["t"])) / maxf(float(b["t"]) - float(a["t"]), 0.001), 0.0, 1.0)
			var eased := k * k * (3.0 - 2.0 * k)
			var pa: Vector3 = a["pos"]
			var pb: Vector3 = b["pos"]
			var la: Vector3 = a["look"]
			var lb: Vector3 = b["look"]
			return {"pos": pa.lerp(pb, eased), "look": la.lerp(lb, eased)}
	return keys[keys.size() - 1]


func _place(key: Dictionary) -> void:
	var pos: Vector3 = key["pos"]
	var look: Vector3 = key["look"]
	if pos.distance_to(look) < 0.2:
		look = pos + Vector3(0.0, 0.0, -1.0)
	camera.look_at_from_position(pos, look, Vector3.UP)
	view.streamer.update_for(Vector2(pos.x, pos.z))
