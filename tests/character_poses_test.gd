extends SceneTree
## The baked walk poses: eight of them, one surface each, coloured, the rig's own triangle count,
## and actually different from each other. A bake that silently fails writes eight identical meshes
## or eight black ones, and both would look like a working crowd in a log.
##
##   godot --headless --path . --script res://tests/character_poses_test.gd

const DIR := "res://assets/models/characters"
const POSES := 8
const SHIRTS := 3
const RIG := "res://assets/models/characters/pedestrian_01.glb"
const TRIANGLES := 252

var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL %s" % what)


func _triangles(mesh: Mesh, surface: int) -> int:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays[Mesh.ARRAY_INDEX] != null and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return mesh.surface_get_array_len(surface) / 3


func _initialize() -> void:
	var meshes: Array[Mesh] = []
	for shirt in SHIRTS:
		for i in POSES:
			var path := "%s/walk_pose_%d_%02d.res" % [DIR, shirt, i]
			var mesh: Mesh = load(path) if ResourceLoader.exists(path) else null
			check(mesh != null, "shirt %d pose %02d exists at %s" % [shirt, i, path])
			if mesh == null:
				continue
			meshes.append(mesh)
			check(mesh.get_surface_count() == 1,
				"shirt %d pose %02d is one surface, so a crowd is one draw call: %d" % [shirt, i, mesh.get_surface_count()])
			check(_triangles(mesh, 0) == TRIANGLES,
				"shirt %d pose %02d carries the rig's %d triangles: %d" % [shirt, i, TRIANGLES, _triangles(mesh, 0)])
			var arrays := mesh.surface_get_arrays(0)
			var colours = arrays[Mesh.ARRAY_COLOR]
			check(colours != null and (colours as PackedColorArray).size() > 0,
				"shirt %d pose %02d carries its colours in the mesh, so one material draws a dressed person" % [shirt, i])
			if colours != null and (colours as PackedColorArray).size() > 0:
				var distinct := {}
				for c in (colours as PackedColorArray):
					distinct[c.to_html(false)] = true
				check(distinct.size() >= 3,
					"shirt %d pose %02d is more than one colour, not a black body: %d colours" % [shirt, i, distinct.size()])

	# A bake that never moved the rig writes the same vertices eight times, which is a crowd that
	# stands still while it slides along the pavement. Checked per shirt, since each shirt is its own
	# run of eight poses.
	if meshes.size() == POSES * SHIRTS:
		for shirt in SHIRTS:
			var base := shirt * POSES
			var first := _vertices(meshes[base])
			var differences := 0
			for i in range(1, POSES):
				if _vertices(meshes[base + i]) != first:
					differences += 1
			check(differences == POSES - 1,
				"shirt %d: every other pose differs from the first, so the cycle has phases: %d of %d" % [shirt, differences, POSES - 1])
		# And the shirts differ from each other, or the crowd is back in a uniform.
		var shirt_colours := {}
		for shirt in SHIRTS:
			var colours = meshes[shirt * POSES].surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var tally := {}
			for c in (colours as PackedColorArray):
				tally[c.to_html(false)] = tally.get(c.to_html(false), 0) + 1
			shirt_colours[str(tally.keys())] = true
		check(shirt_colours.size() == SHIRTS,
			"the %d shirts are different colours, not one crowd in a uniform: %d" % [SHIRTS, shirt_colours.size()])

	# And the poses are the rig's own geometry, not a re-modelled stand-in.
	var scene: PackedScene = load(RIG)
	check(scene != null, "the rig the poses were baked from is still there")
	if scene != null and meshes.size() > 0:
		var person: Node = scene.instantiate()
		root.add_child(person)
		var rig_triangles := 0
		for node in person.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			if mesh == null:
				continue
			for s in mesh.get_surface_count():
				rig_triangles += _triangles(mesh, s)
		check(rig_triangles == TRIANGLES,
			"the rig draws the same %d triangles the poses do: %d" % [TRIANGLES, rig_triangles])

	print("character_poses_test: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _vertices(mesh: Mesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
