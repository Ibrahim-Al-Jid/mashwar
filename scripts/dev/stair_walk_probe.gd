extends SceneTree
## Put the player at the top of the station stair and walk him down it, watching his height every
## step. A stair the player cannot walk is the same as no stair, so this is measured rather than
## looked at: the trace of his feet is printed and frames are saved along the way.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/stair_walk_probe.gd

const SEED := 555000111


func _initialize() -> void:
	await process_frame
	root.size = Vector2i(960, 540)
	var args := OS.get_cmdline_user_args()
	var district := String(args[1]) if args.size() > 1 else "ain_shams"
	var FROM := String(args[2]) if args.size() > 2 else "Ain Shams"
	var city := CityGenerator.generate(DistrictSpec.load_id(district), SEED)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == FROM:
			report = r
	if report.is_empty():
		print("[stair] no station")
		quit(1)
		return
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_energy = 1.0
	root.add_child(world)
	var top: Vector3 = report.get("stair_pos", Vector3.ZERO)
	var platform: Vector3 = (report.get("platforms", [Vector3.ZERO]) as Array)[0]
	print("[stair] top %.2f %.2f %.2f  platform %.2f %.2f %.2f" % [top.x, top.y, top.z, platform.x, platform.y, platform.z])
	# The platform is under the street at an underground station and the sun never reaches it, so
	# the fittings over the platform are what light the walk.
	for lamp_x in [-8.0, 0.0, 8.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(platform.x + lamp_x, platform.y + 3.2, platform.z)
		lamp.light_energy = 1.6
		lamp.omni_range = 12.0
		lamp.light_color = Color(1.0, 0.96, 0.88)
		root.add_child(lamp)
	var walker := Walker.new()
	root.add_child(walker)
	walker.setup(null, [])
	# The flight runs along the station's own axis, so the walk follows the stair and not the
	# straight line to the platform, which crosses the street exit first.
	# The flight down to the platform, by name: a station has two flights and only one of them ends
	# where the train is.
	var flight: Dictionary = report.get("flight_platform", {})
	var mouth: Vector3 = flight.get("mouth", top)
	var bottom: Vector3 = flight.get("bottom", platform)
	var axis: Vector2 = flight.get("dir", Vector2.ZERO)
	var towards := axis.normalized() if axis.length() > 0.01 else Vector2(platform.x - top.x, platform.z - top.z).normalized()
	if Vector2(bottom.x - mouth.x, bottom.z - mouth.z).dot(towards) < 0.0:
		towards = -towards
	print("[stair] flight steps %d drop %.2f m, mouth %.2f %.2f %.2f, bottom %.2f %.2f %.2f" % [
		int(flight.get("steps", 0)), float(flight.get("drop_m", 0.0)), mouth.x, mouth.y, mouth.z,
		bottom.x, bottom.y, bottom.z])
	top = mouth
	print("[stair] mouth %.2f %.2f %.2f  bottom %.2f %.2f %.2f" % [top.x, top.y, top.z, bottom.x, bottom.y, bottom.z])
	walker.state = Walker.State.ON_FOOT
	walker.reference_yaw = atan2(towards.x, towards.y)
	# He starts on the top tread of the flight, not a metre and a half short of it: the well is open
	# and a body placed before the mouth falls past the stair instead of onto it.
	walker.global_position = top + Vector3(0.0, 0.40, 0.0)
	walker._apply_mode()
	for i in 4:
		await physics_frame
	# What the walker's own body would find under it, with the mask it actually uses.
	for i in 3:
		await physics_frame
	var space := walker.get_world_3d().direct_space_state
	var probe := PhysicsRayQueryParameters3D.create(walker.global_position + Vector3(0.0, 1.0, 0.0),
		walker.global_position + Vector3(0.0, -6.0, 0.0))
	probe.collision_mask = walker.collision_mask
	probe.exclude = [walker.get_rid()]
	var under := space.intersect_ray(probe)
	print("[stair] under the walker with his own mask: %s" % (str(under.get("position", "nothing"))))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 70.0
	camera.current = true
	var frames := 0
	for step in 600:
		walker.move_input = Vector2(0.0, -1.0) if step < 400 else Vector2.ZERO
		await physics_frame
		if step < 22:
			print("[f] %02d y %.3f vy %.2f floor %s hits %d" % [step, walker.global_position.y,
				walker.velocity.y, str(walker.is_on_floor()), walker.get_slide_collision_count()])
		if step % 40 == 0:
			print("[stair] step %d  y %.3f  xz %.1f %.1f  floor %s  vy %.2f  hits %d  speed %.2f" % [
				step, walker.global_position.y, walker.global_position.x, walker.global_position.z,
				str(walker.is_on_floor()), walker.velocity.y, walker.get_slide_collision_count(), walker.speed])
			camera.look_at_from_position(walker.global_position + Vector3(2.6, 1.8, 2.6),
				walker.global_position + Vector3(0.0, 0.6, 0.0), Vector3.UP)
			for f in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("/downloads/stair-%02d.png" % frames)
			frames += 1
	print("[stair] down: ended at y %.3f, platform at %.3f" % [walker.global_position.y, bottom.y])
	# The return leg: the same flight walked the other way, which is what a passenger who got off
	# at the platform and is leaving the station does.
	walker.reference_yaw = atan2(-towards.x, -towards.y)
	walker.debug_steps = true
	var topped := false
	walker.move_input = Vector2(0.0, -1.0)
	for step in 900:
		if step >= 700 or topped:
			walker.move_input = Vector2.ZERO
		if walker.global_position.y >= mouth.y - 0.15:
			topped = true
		await physics_frame
		if step % 120 == 0:
			print("[stair] up %d  y %.3f  xz %.1f %.1f  floor %s" % [step, walker.global_position.y,
				walker.global_position.x, walker.global_position.z, str(walker.is_on_floor())])
	print("[stair] up: ended at y %.3f, concourse at %.3f" % [walker.global_position.y, mouth.y])
	# The step-up ray at the stall, printed exactly as the walker casts it.
	var st := walker.get_world_3d().direct_space_state
	var fwd := Vector3(sin(walker.reference_yaw), 0.0, cos(walker.reference_yaw))
	var ahead := fwd.normalized() * (Walker.BODY_RADIUS + 0.10)
	var from := walker.global_position + ahead + Vector3(0.0, Walker.STEP_UP_M + 0.06, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -(Walker.STEP_UP_M + 0.12), 0.0))
	q.collision_mask = walker.collision_mask
	q.exclude = [walker.get_rid()]
	var h := st.intersect_ray(q)
	print("[stair] stall at y %.3f z %.2f: ray from %.3f to %.3f -> %s" % [walker.global_position.y,
		walker.global_position.z, from.y, from.y - (Walker.STEP_UP_M + 0.12),
		str(h.get("position", "nothing"))])
	var room := walker.test_move(Transform3D(walker.global_transform.basis,
		walker.global_position + Vector3(0.0, 0.31, 0.0)), Vector3.ZERO)
	print("[stair] room one step up: blocked %s" % str(room))
	for i in walker.get_slide_collision_count():
		var hit := walker.get_slide_collision(i)
		var col: Variant = hit.get_collider()
		print("[stair] touching %s at %s normal %s" % [str((col as Node).get_path()) if col is Node else str(col),
			str(hit.get_position()), str(hit.get_normal())])
	print("[stair] travel %s speed %.2f" % [str(walker._travel), walker.speed])
	quit(0)
