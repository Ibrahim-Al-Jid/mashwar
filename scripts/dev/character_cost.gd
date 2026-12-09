extends SceneTree
## What one pedestrian costs if the game instantiates the built rig: the triangles in the model and
## the number of separate surfaces it draws them in, which is the draw calls per instance.
##
##   godot --headless --path . --script res://scripts/dev/character_cost.gd
##
## The street draws 200 pedestrians today as three merged boxes in a MultiMesh: 960 triangles and
## 10 draw calls for the whole crowd. This is the number that decides how the rig can replace them.

const MODEL := "res://assets/models/characters/pedestrian_01.glb"


func _initialize() -> void:
	var scene: PackedScene = load(MODEL)
	if scene == null:
		print("[cost] no model at %s" % MODEL)
		quit(1)
		return
	var person: Node = scene.instantiate()
	root.add_child(person)
	var surfaces := 0
	var triangles := 0
	for node in person.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			surfaces += 1
			# Counted the way the renderer counts: an indexed surface draws its indices. The vertex
			# count divided by three undercounts a box by a third, which is how the first figure for
			# this model came out at 168 triangles when it draws 252.
			var arrays := mesh.surface_get_arrays(s)
			if arrays[Mesh.ARRAY_INDEX] != null and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			else:
				triangles += mesh.surface_get_array_len(s) / 3
	print("[cost] one pedestrian: %d surfaces (draw calls per instance), %d triangles" % [surfaces, triangles])
	print("[cost] 200 of them instanced as scenes: %d draw calls, %d triangles" % [surfaces * 200, triangles * 200])
	quit(0)
