extends SceneTree
## Boots the real scene, presses the on-screen throttle the way a finger does, and prints what
## the vehicle's speed does frame by frame.

func _initialize() -> void:
	await process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in 10:
		await physics_frame
	var touch = game.get("touch")
	print("[probe] touch is ", "null" if touch == null else ("visible=" + str(touch.visible)))
	var vehicle = game.get("vehicle")
	print("[probe] vehicle speed before: ", vehicle.speed, " fuel ", vehicle.fuel_l, " throttle ", vehicle.throttle)
	if touch != null:
		touch._on_accelerate(true)
		print("[probe] touch.throttle now ", touch.throttle)
	for i in 120:
		await physics_frame
		if i % 20 == 0:
			var names := []
			for k in vehicle.get_slide_collision_count():
				var c = vehicle.get_slide_collision(k)
				names.append(str(c.get_collider().name if c.get_collider() != null else "?"))
			print("[probe] frame %d: speed %.3f m/s, pos %s, collisions %d %s" % [
				i, vehicle.speed, str(vehicle.position), vehicle.get_slide_collision_count(), str(names)])
	print("[probe] final speed %.3f, km/h %.1f" % [vehicle.speed, vehicle.speed_kmh()])
	quit(0)
