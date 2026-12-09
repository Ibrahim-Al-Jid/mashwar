extends SceneTree
## What the player is standing in, in the real main scene: the surface under him, what is beside him
## and what is above him, by ray, with the collider and the distance. Answers "is the collider's road
## where the mesh's road is" without a picture.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/walker_diag.gd

const WARMUP := 40


func _initialize() -> void:
	await process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var at: Vector3 = game.vehicle.global_position
	print("[diag] vehicle at %s, walker state %d at %s" % [at, game.walker.state, game.walker.global_position])

	Input.action_press("enter_exit")
	await process_frame
	Input.action_release("enter_exit")
	for i in 6:
		await process_frame
	var here: Vector3 = game.walker.global_position
	print("[diag] out at %s (y %.3f), door point y %.3f" % [here, here.y, game.walker.driver_door_point().y])

	var space: PhysicsDirectSpaceState3D = game.walker.get_world_3d().direct_space_state
	_ray(space, "down from 6 m", here + Vector3(0, 6, 0), here + Vector3(0, -3, 0))
	_ray(space, "up from 0.2 m", here + Vector3(0, 0.2, 0), here + Vector3(0, 8, 0))
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		_ray(space, "sideways %s at 0.9 m" % d, here + Vector3(0, 0.9, 0), here + Vector3(0, 0.9, 0) + d * 4.0)
		_ray(space, "sideways %s at 0.3 m" % d, here + Vector3(0, 0.3, 0), here + Vector3(0, 0.3, 0) + d * 4.0)

	# The same downward ray at the vehicle, so the walker's floor and the vehicle's floor are one number
	# apart or not.
	_ray(space, "down under the vehicle", at + Vector3(0, 6, 0), at + Vector3(0, -3, 0))
	quit(0)


func _ray(space: PhysicsDirectSpaceState3D, label: String, from: Vector3, to: Vector3) -> void:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 0xFFFFFFFF
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		print("[diag] %-28s nothing" % label)
		return
	var collider: Object = hit["collider"]
	var detail := ""
	var body := collider as StaticBody3D
	if body != null:
		var idx: int = hit["shape"]
		var shape = body.shape_owner_get_shape(0, idx)
		var at: Transform3D = body.shape_owner_get_transform(idx)
		if shape is BoxShape3D:
			detail = " box %s centre %s top %.2f" % [shape.size, at.origin, at.origin.y + shape.size.y * 0.5]
	print("[diag] %-28s hit %s at %s (%.2f m along)%s" % [
		label, collider.get_path() if collider != null else "?", hit["position"],
		from.distance_to(hit["position"]), detail])
