extends SceneTree
## Is the walker's capsule in the physics space, and does a direct move onto a named tread stop on it.
## Rays with the walker's own mask already hit the stair, so the question is his body, not the world.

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
	for i in 6:
		await physics_frame
	print("[cap] physics tick %d hz, frame %d" % [Engine.physics_ticks_per_second, Engine.get_physics_frames()])
	print("[cap] capsule disabled %s  shape %s" % [str(walker._capsule.disabled), str(walker._capsule.shape)])
	print("[cap] body shape owners %d  rid valid %s  in tree %s" % [walker.get_shape_owners().size(),
		str(walker.get_rid().is_valid()), str(walker.is_inside_tree())])
	for owner_id in walker.get_shape_owners():
		print("[cap] owner %d shapes %d disabled %s" % [owner_id, walker.shape_owner_get_shape_count(owner_id),
			str(walker.shape_owner_get_shape(owner_id, 0))])
	# A control: stand the capsule over a tread and move it straight down.
	var at := mouth.lerp(bottom, 0.25)
	walker.global_position = at + Vector3(0.0, 1.2, 0.0)
	await physics_frame
	var hit := walker.move_and_collide(Vector3(0.0, -2.0, 0.0))
	print("[cap] move_and_collide from y %.2f: %s" % [at.y + 1.2, str(hit.get_position()) if hit != null else "passed through"])
	# The same fall through move_and_slide, with nothing of the walker's own logic in it.
	var body := CharacterBody3D.new()
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.85, 0.0)
	body.add_child(shape)
	body.collision_layer = 1
	body.collision_mask = 1
	body.global_position = mouth + Vector3(0.0, 0.6, 0.0)
	await physics_frame
	var vy := 0.0
	for i in 60:
		vy -= 9.8 * (1.0 / 60.0)
		body.velocity = Vector3(0.0, vy, 0.0)
		body.move_and_slide()
		if i % 10 == 0:
			print("[cap] slide %d y %.3f on_floor %s" % [i, body.global_position.y, str(body.is_on_floor())])
	print("[cap] slide ended y %.3f" % body.global_position.y)
	# The real Walker, standing still on the same spot: does it land at all.
	var idle := Walker.new()
	root.add_child(idle)
	idle.setup(null, [])
	idle.state = Walker.State.ON_FOOT
	idle._apply_mode()
	idle.global_position = mouth + Vector3(0.0, 0.6, 0.0)
	for i in 60:
		await physics_frame
		if i % 10 == 0:
			print("[cap] walker idle %d y %.3f floor %s vy %.2f" % [i, idle.global_position.y,
				str(idle.is_on_floor()), idle.velocity.y])
	quit(0)
