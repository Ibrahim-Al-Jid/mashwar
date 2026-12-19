extends SceneTree
## Renders one shadow edge on a sunlit pavement from ten metres straight above, so every pixel in
## the frame is the same ten metres from the camera and the edge's stair step can be read off in
## screen pixels. The light is the game's own SkyLight at a fixed hour; the second argument picks
## the light config: "old" is the 4096 map over 120 m that 4.11 was measured with, "new" leaves
## whatever SkyLight sets, and anything else is passed straight through as a number of metres.
##
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://scripts/dev/shadow_step.gd -- before old
##
## Two renders of the same world in one process are identical even when the light changed between
## them (the traps in docs/BUILD.md), so a before and after pair is two processes.
##
## Measured with it and scripts/dev/measure_shadow_step.py on 9 December, a 9 m wall square to the
## sun, the camera ten metres straight above the edge, the shipped 4096 map over 120 m, median / p90 /
## max / edge residual in screen pixels over 398 stations: 06:30 no edge at all, the fit finds rows and
## no station reads, every pixel 155; 07:00 0.13 / 0.63 / 0.88 / 0.97; 08:00 0.49 / 0.85 / 1.13 /
## 1.37; 09:00 0.15 / 0.39 / 0.58 / 0.67; 10:00 0.14 / 0.23 / 0.33 / 0.60; 11:00 0.13 / 0.21 / 0.36 /
## 0.51; 12:00 0.13 / 0.64 / 0.88 / 0.98; 13:00 0.14 / 0.22 / 0.30 / 0.53; 14:00 0.13 / 0.22 / 0.32 /
## 0.54; 15:00 0.16 / 0.38 / 0.65 / 0.68; 16:00 0.48 / 0.84 / 1.11 / 1.48; 17:00 0.13 / 0.62 / 0.88 /
## 0.96. The worst is the pair 08:00 and 16:00, the same sun height of 25.65 degrees at opposite ends of
## the day, and they agree to 0.02 px on the max, which is the consistency check on the rig.
##
## Two known limits, both closed by the roll. 12:00 and 17:00 read a perfect 0.00 with every station
## still until CAMERA_ROLL_DEG existed, because the edge landed parallel to the pixel grid and a
## parallel edge cannot step; they are measured now and read 0.88 px max each. 06:30 is not a gap but a
## fact: at 6.49 degrees of sun the wall casts no shadow into this frame and every pixel is 155.
##
## Controls, all at 09:00. The shipped config reads 0.15 / 0.39 / 0.58 / 0.67, and with the roll removed
## it reads 0.16 / 0.39 / 0.61 / 0.66, so the roll changes the frame without changing the answer. A 512
## atlas over the same 120 m, eight times coarser per texel, reads 0.13 / 0.65 / 0.88 / 0.97. A 27 m
## reach reads 0.17 / 0.40 / 0.67 / 0.82. A 400 m reach leaves no readable profile at all once the roll
## exists, 0 of 398 stations, and on the unrolled rig it read a residual of 1.67 px against the shipped
## 0.66, the strongest degradation any lever gave.
##
## Two findings worth keeping. A four-cascade rig renders the identical frame, so the Compatibility
## renderer ignores the cascade modes. And the texel grid does not reach the screen as a staircase at
## all: at 07:00 the sun's slant puts a texel 131 mm across on the ground, seven pixels' worth, and the
## rendered edge still moves in 0.13 px steps, because the sampler interpolates between texels. No rig
## we can build produces a two-pixel step, which is why 29.3 mm per texel bounds the texel and not the
## rendered edge.

const PAVEMENT_Y := 0.0
## The camera looks straight down, so its roll is the only thing that can set the edge's angle in
## the frame. A wall square to the sun throws an edge parallel to the wall, and a frame whose up axis
## is the wall's direction then puts that edge exactly on a column boundary: it cannot step, and the
## measurement reads a perfect 0.00 for a reason that has nothing to do with the shadow. Four
## degrees off the wall is enough to make every edge oblique to the pixel grid.
const CAMERA_ROLL_DEG := 4.0
var wall_height := 9.0
var hour := 540.0
var yaw := 0.0


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var tag := String(args[0]) if args.size() > 0 else "shot"
	var config := String(args[1]) if args.size() > 1 else "new"
	if args.size() > 2:
		wall_height = float(args[2])
	if args.size() > 3:
		hour = float(args[3])
	if args.size() > 4:
		yaw = float(args[4])

	var clock := GameClock.new()
	clock.set_minutes(hour)
	var sky := SkyLight.new()
	root.add_child(sky)
	sky.setup(_sky_data(), clock)
	if config == "old":
		RenderingServer.directional_shadow_atlas_set_size(4096, false)
		sky.sun.directional_shadow_max_distance = 120.0
		sky.sun.shadow_blur = 1.0
	elif config == "atlas512":
		# The reach is a weak lever: 400 m and 800 m render a frame that differs from the shipped one
		# on about one pixel in a hundred, so the atlas is the lever that can actually show a staircase.
		RenderingServer.directional_shadow_atlas_set_size(512, false)
		sky.sun.directional_shadow_max_distance = 120.0
		sky.sun.shadow_blur = 1.0
	elif config == "cascade":
		# Four cascades over the same 120 m, so the near one carries far smaller texels.
		sky.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	elif config != "new":
		sky.sun.directional_shadow_max_distance = float(config)

	# A pavement, and one wall standing on it with its face down the z axis, so the shadow it
	# throws is a straight edge across the frame.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	ground.mesh = plane
	var pavement := StandardMaterial3D.new()
	pavement.albedo_color = CityView.PAVEMENT
	pavement.roughness = 0.9
	ground.material_override = pavement
	root.add_child(ground)

	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.8, wall_height, 40.0)
	wall.mesh = box
	var brick := StandardMaterial3D.new()
	brick.albedo_color = Color(0.55, 0.50, 0.44)
	wall.material_override = brick
	wall.position = Vector3(-0.4, wall_height * 0.5, 0.0)
	root.add_child(wall)

	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.near = 0.05
	camera.far = 400.0
	root.add_child(camera)
	# Straight down from ten metres, centred on the edge the wall's top throws on the pavement, so
	# the frame carries the edge from side to side with lit ground on one side and shade on the
	# other. The edge of a point h up lands at -h * sun.x / sun.y across the pavement.
	# The wall can be yawed, because a wall square to the sun throws an edge that runs along one axis
	# of the shadow map's grid and cannot show a staircase however coarse the map is.
	var sun_v := SkyLight.sun_vector(sky.latitude_deg, hour)
	var along := Vector3(sin(deg_to_rad(yaw)), 0.0, cos(deg_to_rad(yaw)))
	wall.rotation.y = deg_to_rad(yaw)
	var edge := Vector3(-0.4, 0.0, 0.0) + Vector3(-wall_height * sun_v.x / sun_v.y, 0.0,
		-wall_height * sun_v.z / sun_v.y)
	var edge_x := edge.x
	var eye := Vector3(edge.x, PAVEMENT_Y + 10.0, edge.z)
	var frame_up := along.rotated(Vector3.UP, deg_to_rad(CAMERA_ROLL_DEG))
	camera.look_at_from_position(eye, eye + Vector3.DOWN, frame_up)
	camera.current = true
	for frame in 12:
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("/tmp/shadow_%s.png" % tag)
	var texel_mm := 1000.0 * sky.sun.directional_shadow_max_distance / float(
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	print("[shadow] %s config=%s %dx%d max_distance=%.1f atlas=%s texel=%.2f mm eye=%s fov=%.1f" % [
		tag, config, img.get_width(), img.get_height(), sky.sun.directional_shadow_max_distance,
		str(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)),
		texel_mm, str(eye), camera.fov])
	print("[shadow] %02d:%02d, edge_x=%.2f m across the pavement, sun elevation %.2f" % [
		int(hour) / 60, int(hour) % 60, edge_x, SkyLight.sun_elevation_deg(sky.latitude_deg, hour)])
	quit(0)


func _sky_data() -> Dictionary:
	var f := FileAccess.open("res://data/time/sky.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	return data
