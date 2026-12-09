extends SceneTree
## One hero vehicle at full compression, on a road, so the settled body and the tyres still touching
## the ground can be looked at rather than read off a number. 6.3.
##
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 720x720 --script res://scripts/dev/settle_shot.gd -- /tmp/settle.png \
##     res://assets/models/vehicles/hero/tuk_tuk.glb

const TRAVEL := 0.08


func _meshes(node: Node, parent: Transform3D) -> Array:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	var out: Array = []
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"mesh": node, "transform": here})
	for child in node.get_children():
		out.append_array(_meshes(child, here))
	return out


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/settle.png"
	var source: String = args[1] if args.size() > 1 else "res://assets/models/vehicles/hero/tuk_tuk.glb"

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(source, state) != OK:
		print("[settle] could not read %s" % source)
		quit(1)
		return
	var scene := doc.generate_scene(state)
	root.add_child(scene)

	# The road, so a tyre that floats or sinks has something to float or sink against.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12.0, 12.0)
	ground.mesh = plane
	var road := StandardMaterial3D.new()
	road.albedo_color = Color(0.30, 0.31, 0.33)
	ground.material_override = road
	root.add_child(ground)
	# A kerb line beside the vehicle, at the same height as the road: a straight edge to judge the
	# contact against instead of an empty plane.
	var kerb := MeshInstance3D.new()
	var kerb_mesh := BoxMesh.new()
	kerb_mesh.size = Vector3(0.3, 0.12, 12.0)
	kerb.mesh = kerb_mesh
	kerb.position = Vector3(1.6, 0.06, 0.0)
	var kerb_mat := StandardMaterial3D.new()
	kerb_mat.albedo_color = Color(0.62, 0.60, 0.56)
	kerb.material_override = kerb_mat
	root.add_child(kerb)

	var body: Node3D = scene.get_node_or_null("Body")
	if body != null:
		body.position.y -= TRAVEL

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -55, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.36, 0.38, 0.42)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.55, 0.57, 0.60)
	world.environment.ambient_light_energy = 0.9
	root.add_child(world)

	var box := AABB()
	var first := true
	for entry in _meshes(scene, Transform3D.IDENTITY):
		var placed: AABB = (entry["transform"] as Transform3D) * (entry["mesh"] as MeshInstance3D).get_aabb()
		box = placed if first else box.merge(placed)
		first = false
	var centre := box.position + box.size * 0.5
	var reach := maxf(maxf(box.size.x, box.size.y), box.size.z)

	# Low and close, so the tyres and the road are in the same part of the frame.
	var camera := Camera3D.new()
	camera.fov = 42.0
	root.add_child(camera)
	camera.global_position = Vector3(centre.x - reach * 1.5, 0.75, centre.z - reach * 1.5)
	camera.look_at(Vector3(centre.x, 0.45, centre.z), Vector3.UP)
	camera.current = true
	for i in 10:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("[settle] %s at %.2f m compression, body %.3f m off the road -> %s" % [
		source.get_file(), TRAVEL, box.position.y, out])
	quit(0)
