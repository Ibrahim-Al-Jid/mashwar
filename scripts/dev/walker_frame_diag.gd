extends SceneTree
## One walker, one spot, every frame: position, vertical speed, floor contact and slide collisions,
## printed beside a plain body of the same size dropped from the same place in the same scene.

func _initialize() -> void:
	await process_frame
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == "Sadat":
			report = r
	var flight: Dictionary = report.get("flight_platform", {})
	var mouth: Vector3 = flight.get("mouth", Vector3.ZERO)
	var bottom: Vector3 = flight.get("bottom", Vector3.ZERO)
	var walker := Walker.new()
	root.add_child(walker)
	walker.setup(null, [])
	walker.state = Walker.State.ON_FOOT
	walker._apply_mode()
	for i in 4:
		await physics_frame
	walker.global_position = mouth + Vector3(0.0, 0.4, 0.0)
	# Walking, which is what the stair probe does: does he still land and then step down the treads.
	var axis: Vector2 = flight.get("dir", Vector2(1.0, 0.0))
	var towards := axis.normalized()
	if Vector2(bottom.x - mouth.x, bottom.z - mouth.z).dot(towards) < 0.0:
		towards = -towards
	walker.reference_yaw = atan2(towards.x, towards.y)
	walker.move_input = Vector2(0.0, -1.0)
	var last := walker.global_position
	for i in 30:
		# The game streams chunks around the player every frame; this probe did not, and that is the
		# only difference between the two runs that disagree.
		view.streamer.update_for(Vector2(walker.global_position.x, walker.global_position.z))
		await physics_frame
		var moved := walker.global_position - last
		print("[frame] %02d y %.3f dy %.4f vy %.2f floor %s hits %d snap %.2f" % [i,
			walker.global_position.y, moved.y, walker.velocity.y, str(walker.is_on_floor()),
			walker.get_slide_collision_count(), walker.floor_snap_length])
		last = walker.global_position
	quit(0)
