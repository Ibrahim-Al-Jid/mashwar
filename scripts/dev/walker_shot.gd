extends SceneTree
## The step-1 gate: the player out of the vehicle and walking, in the real main scene, with the
## camera on his head; plus a frame of the same camera in the vehicle before he gets out, so the
## switch can be looked at rather than described. The walking is the game's own input path: this
## presses the action the pad presses and lets `_walk_input` read it.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/walker_shot.gd \
##       -- /tmp/walker_in.png /tmp/walker_out.png /tmp/walker_walk.png

const WARMUP_FRAMES := 45


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out_in: String = args[0] if args.size() > 0 else "/tmp/walker_in.png"
	var out_out: String = args[1] if args.size() > 1 else "/tmp/walker_out.png"
	var out_walk: String = args[2] if args.size() > 2 else "/tmp/walker_walk.png"

	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		print("[walker] the main scene did not load")
		quit(1)
		return
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in WARMUP_FRAMES:
		await process_frame

	if game.walker == null or game.vehicle == null:
		print("[walker] no walker (%s) or no vehicle (%s) in the running scene" % [game.walker, game.vehicle])
		quit(1)
		return

	# In the vehicle: the chase rig behind the tuk-tuk.
	await process_frame
	_shot(out_in)
	print("[walker] in the vehicle: state %d, camera %.2f m from the vehicle" % [
		game.walker.state, game.camera.global_position.distance_to(game.vehicle.global_position)])

	# Out, on the driver's side.
	var vehicle_pos: Vector3 = game.vehicle.global_position
	# Out the way a player gets out: the action the pad and the keyboard press, read by the game.
	Input.action_press("enter_exit")
	await process_frame
	Input.action_release("enter_exit")
	for i in 8:
		await process_frame
	var door: Vector3 = game.walker.driver_door_point()
	_shot(out_out)
	print("[walker] he stepped out %.2f m from the door point" % [game.walker.global_position.distance_to(door)])
	print("[walker] on foot: on_foot=%s state %d at (%.2f, %.2f), door point (%.2f, %.2f), %.2f m from the vehicle, camera %.2f m from his head" % [
		game._on_foot, game.walker.state, game.walker.global_position.x, game.walker.global_position.z,
		door.x, door.z, game.walker.global_position.distance_to(vehicle_pos),
		game.camera.global_position.distance_to(game.walker.head_anchor.global_position)])

	# What is above and below him? A small sphere at five heights, and the size and place of every
	# box it touches, so the answer is the geometry rather than a guess.
	var sp2: PhysicsDirectSpaceState3D = game.walker.get_world_3d().direct_space_state
	for h in [0.2, 0.9, 1.6, 2.4, 3.5]:
		var ball := SphereShape3D.new()
		ball.radius = 0.1
		var qq := PhysicsShapeQueryParameters3D.new()
		qq.shape = ball
		qq.collision_mask = 0xFFFFFFFF
		qq.transform = Transform3D(Basis(), game.walker.global_position + Vector3(0, h, 0))
		var got: Array[Dictionary] = sp2.intersect_shape(qq, 6)
		var out := []
		for g in got:
			var co = g.collider
			var si: int = g.shape
			var line := String(co.name)
			if co is StaticBody3D:
				var owner_id: int = co.find_shape_owner(co.shape_owner_get_owner(co.shape_owner_get_owner(0).get_index()) if false else null) if false else -1
				var sh = co.shape_owner_get_shape(0, si)
				if sh is BoxShape3D:
					line += " box size %s centre %s" % [sh.size, co.shape_owner_get_transform(0, si).origin]
			out.append(line)
		print("[walker] at y+%.1f: %s" % [h, out])

	# Where can he stand and walk at all? Four points around the vehicle, each tried with the pad's
	# own forward action, so a "cannot walk" answer names the spot rather than the walker.
	var dirs := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	for d in dirs:
		var spot: Vector3 = vehicle_pos + d * 4.0
		spot.y = 0.05
		game.walker.global_position = spot
		await process_frame
		var from: Vector3 = game.walker.global_position
		Input.action_press("drive_accelerate")
		for i in 12:
			await process_frame
		Input.action_release("drive_accelerate")
		var got: float = Vector2(game.walker.global_position.x - from.x, game.walker.global_position.z - from.z).length()
		print("[walker] from %s 4 m away: moved %.2f m in 12 frames, floor=%s" % [d, got, game.walker.is_on_floor()])

	# A wall he cannot cross: the nearest building lot, approached from outside it. The game's own
	# per-frame input is stopped for this so the walker is driven straight at the wall, and the
	# question is whether he stops at the footprint or walks into the building.
	var best_lot := Rect2()
	var best_d := INF
	for block in game.city["blocks"]:
		for value in block.get("lots", []):
			var lot: Rect2 = value
			var d: float = absf(lot.position.y - vehicle_pos.z) + absf(lot.get_center().x - vehicle_pos.x)
			if d < best_d:
				best_d = d
				best_lot = lot
	var edge_z: float = best_lot.position.y
	game.set_physics_process(false)
	game.walker.global_position = Vector3(best_lot.get_center().x, 0.05, edge_z - 1.8)
	await process_frame
	var wall_from: Vector3 = game.walker.global_position
	for i in 30:
		game.walker.set_move_input(Vector2(0, 1), false, PI)
		await process_frame
	var wall_to: Vector3 = game.walker.global_position
	game.walker.set_move_input(Vector2.ZERO, false, 0.0)
	game.set_physics_process(true)
	_shot(out_walk)
	print("[walker] wall at z %.2f: he went from z %.2f to z %.2f, %.2f m short of the wall" % [
		edge_z, wall_from.z, wall_to.z, edge_z - wall_to.z])

	# Walking, through the same actions the pad and keyboard press.
	var start: Vector3 = game.walker.global_position
	Input.action_press("drive_accelerate")
	for i in 40:
		await process_frame
		if i % 10 == 0:
			var hit: KinematicCollision3D = game.walker.get_last_slide_collision()
			var collider := "<none>"
			if hit != null:
				var c = hit.get_collider()
				collider = "%s(%s) at %s" % [c.name, c.get_class(), c.get_path()] if c != null else "<null>"
			print("[dbg] proc=%s phys=%s layer=%d mask=%d y=%.2f veh_y=%.2f" % [game.walker.is_processing(), game.walker.is_physics_processing(), game.walker.collision_layer, game.walker.collision_mask, game.walker.global_position.y, game.vehicle.global_position.y])
			var sp: PhysicsDirectSpaceState3D = game.walker.get_world_3d().direct_space_state
			var probe_shape := CapsuleShape3D.new()
			probe_shape.radius = 0.41
			probe_shape.height = 1.7
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = probe_shape
			q.collision_mask = 0xFFFFFFFF
			q.transform = Transform3D(Basis(), game.walker.global_position + Vector3(0, 0.91, 0))
			var variants := []
			for m in [1, 0xFFFFFFFF]:
				for ex in [false, true]:
					var qq := PhysicsShapeQueryParameters3D.new()
					qq.shape = probe_shape
					qq.collision_mask = m
					qq.transform = q.transform
					if ex:
						qq.exclude = [game.walker.get_rid(), game.vehicle.get_rid()]
					variants.append("mask=%d exclude=%s hits=%d" % [m, ex, sp.intersect_shape(qq, 8).size()])
			print("[dbg] variants: %s" % [variants])
			var hits: Array[Dictionary] = sp.intersect_shape(q, 8)
			var names := []
			for h in hits:
				names.append(str(h.collider.get_path()))
			print("[dbg] all-mask query hits %d: %s" % [hits.size(), names])
			for k in game.walker.get_slide_collision_count():
				var col: KinematicCollision3D = game.walker.get_slide_collision(k)
				print("[dbg]   contact %d normal %s depth %.3f collider %s" % [k, col.get_normal(), col.get_depth(), col.get_collider().get_path()])
			print("[dbg] f%d speed=%.2f vel=%s pos=(%.2f,%.2f) wall=%s floor=%s slides=%d hit=%s heading=%.2f" % [
				i, game.walker.speed, game.walker.velocity,
				game.walker.global_position.x, game.walker.global_position.z,
				game.walker.is_on_wall(), game.walker.is_on_floor(),
				game.walker.get_slide_collision_count(), collider, game.walker.heading])
	Input.action_release("drive_accelerate")
	for i in 3:
		await process_frame
	var moved: float = Vector2(game.walker.global_position.x - start.x, game.walker.global_position.z - start.z).length()
	_shot(out_walk)
	print("[walker] walked %.2f m in 40 frames, state %d, on_foot=%s, camera still on the head anchor" % [
		moved, game.walker.state, game._on_foot])
	quit(0 if moved > 1.0 else 1)


func _shot(path: String) -> void:
	var image := root.get_texture().get_image()
	image.save_png(path)
	print("[walker] frame -> %s (%dx%d)" % [path, image.get_width(), image.get_height()])
