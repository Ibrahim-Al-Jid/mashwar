extends SceneTree
## Bakes the built pedestrian's walk cycle into still poses, one mesh each, so a street can draw
## walking people from a handful of MultiMeshes instead of one scene per person.
##
##   godot --headless --path . --script res://scripts/dev/bake_walk_poses.gd
##
## The rig draws a pedestrian in 21 surfaces, so instancing the scene costs 21 draw calls a person:
## 4200 for the 200 people the rush puts in the street. A pose baked here is one surface with the
## colours in its vertices, so a crowd is one draw call per pose however many people wear it. The
## animation is then the street's job: pick the pose that matches each person's phase.

const MODEL := "res://assets/models/characters/pedestrian_01.glb"
const OUT_DIR := "res://assets/models/characters"
const POSES := 8
const WALK_SECONDS := 1.0
## The standing clip the vendors use, and how many phases of it to bake: a vendor shifts weight and
## looks about, but a still figure is what most of the frame sees, so three is enough.
const IDLE := "idle"
const IDLE_POSES := 3
const IDLE_SECONDS := 2.0
## The shirt colours a street needs: a crowd in one shirt reads as a uniform. A MultiMesh instance
## colour does not tint a mesh that already carries vertex colours, so variety costs one mesh per
## shirt: 3 shirts x 8 poses is 24 meshes, 24 draw calls for a whole crowd.
const SHIRTS: Array[Color] = [Color(0.28, 0.40, 0.52), Color(0.78, 0.76, 0.70), Color(0.36, 0.30, 0.26)]
const RIG_SHIRT := Color(0.28, 0.40, 0.52)


func _initialize() -> void:
	var scene: PackedScene = load(MODEL)
	if scene == null:
		print("[bake] no model at %s" % MODEL)
		quit(1)
		return
	var person: Node3D = scene.instantiate()
	root.add_child(person)
	var player := person.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		print("[bake] the model carries no AnimationPlayer")
		quit(1)
		return
	var baked := 0
	baked += await _bake_clip(person, player, "walk", POSES, WALK_SECONDS, "walk_pose")
	baked += await _bake_clip(person, player, IDLE, IDLE_POSES, IDLE_SECONDS, "idle_pose")
	print("[bake] %d meshes of %d" % [baked, (POSES + IDLE_POSES) * SHIRTS.size()])
	quit(0 if baked == (POSES + IDLE_POSES) * SHIRTS.size() else 1)


## One clip, frozen at `poses` points across `seconds`, in every shirt. Returns how many meshes it
## saved.
func _bake_clip(person: Node3D, player: AnimationPlayer, clip: String, poses: int, seconds: float,
		prefix: String) -> int:
	player.play(clip)
	await process_frame
	var baked := 0
	for shirt in SHIRTS.size():
		for i in poses:
			player.seek(seconds * float(i) / float(poses), true)
			await process_frame
			var mesh := _bake(person, SHIRTS[shirt])
			if mesh == null:
				print("[bake] pose %d baked nothing" % i)
				continue
			var path := "%s/%s_%d_%02d.res" % [OUT_DIR, prefix, shirt, i]
			var err := ResourceSaver.save(mesh, path)
			if err != OK:
				print("[bake] could not save %s: %d" % [path, err])
				continue
			baked += 1
			print("[bake] %s shirt %d pose %02d -> %s (%d triangles, 1 surface)" % [
				clip, shirt, i, path, _triangles(mesh)])
	return baked


## The triangles a baked mesh draws, counted the way the renderer counts them: an indexed surface
## draws its indices, not its vertices.
func _triangles(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_INDEX] != null and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return mesh.surface_get_array_len(0) / 3


## Every mesh under the figure, in the figure's own space, as one surface with the part's colour in
## its vertices: the same trick the vehicles use to draw a whole body in one call.
func _bake(person: Node3D, shirt: Color) -> ArrayMesh:
	var to_root := person.global_transform.affine_inverse()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := 0
	for node in person.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var mesh: Mesh = instance.mesh
		if mesh == null:
			continue
		var colour := _colour_of(instance)
		if colour.is_equal_approx(RIG_SHIRT):
			colour = shirt
		var xf := to_root * instance.global_transform
		# The colour is set per vertex here rather than by append_from: that call copies the mesh's
		# own arrays and drops the colour the tool was holding, which bakes a crowd of black bodies.
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.is_empty():
			for v in vertices:
				tool.set_color(colour)
				tool.add_vertex(xf * v)
		else:
			for i in indices:
				tool.set_color(colour)
				tool.add_vertex(xf * vertices[i])
		parts += 1
	if parts == 0:
		return null
	tool.index()
	var baked := tool.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	baked.surface_set_material(0, material)
	return baked


func _colour_of(instance: MeshInstance3D) -> Color:
	if instance.material_override is StandardMaterial3D:
		return (instance.material_override as StandardMaterial3D).albedo_color
	var mesh: Mesh = instance.mesh
	if mesh != null and mesh.get_surface_count() > 0:
		var material := mesh.surface_get_material(0)
		if material is StandardMaterial3D:
			return (material as StandardMaterial3D).albedo_color
	return Color(0.6, 0.5, 0.4)
