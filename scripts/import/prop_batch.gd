class_name PropBatch
extends RefCounted
## The shipped props one chunk places, gathered so each kind is drawn from one MultiMeshInstance3D
## per surface rather than one node per piece. 6.2.
##
## A lamp has three surfaces, so a street of forty lamps drawn node by node is a hundred and twenty
## draw calls. Batched by kind and surface it is three, and the instances are the same geometry: the
## transforms differ, nothing else does.
##
## The call site keeps the shape of the box path: `add()` per piece returns false when that kind has
## no model, and the caller draws its boxes in that case, so a missing file still degrades to a
## block-out. The one difference from the node-per-piece version is a single `build()` at the end of
## the chunk build, which is what makes the batching possible.

## Preloaded rather than named, so this file parses even when Godot's global class cache is stale: a
## script that only fails to parse prints nothing at all, which reads as a passing gate.
const Library := preload("res://scripts/import/prop_library.gd")

var _transforms := {}
var _placed := 0

## Merged meshes by kind, and the one material they share, both built once for the process.
static var _meshes := {}
static var _material: StandardMaterial3D = null


## Whether a kind can be drawn as a model at all, without gathering a batch to find out.
static func has_model(kind: String) -> bool:
	return Library.has_model(kind)


## Record one piece. False means this kind has no shipped model and the caller keeps its boxes.
func add(kind: String, at: Transform3D, colour: Color = Color(1, 1, 1)) -> bool:
	if not Library.has_model(kind):
		return false
	if not _transforms.has(kind):
		_transforms[kind] = []
	_transforms[kind].append({"at": at, "colour": colour})
	_placed += 1
	return true


func add_at(kind: String, pos: Vector3, yaw: float, colour: Color = Color(1, 1, 1)) -> bool:
	return add(kind, Transform3D(Basis(Vector3.UP, yaw), pos), colour)


func count(kind := "") -> int:
	if kind.is_empty():
		return _placed
	return _transforms.get(kind, []).size()


func kinds() -> Array:
	return _transforms.keys()


## One MultiMeshInstance3D per surface per kind. The caller adds them to the chunk.
func build() -> Array:
	var out: Array = []
	for kind in _transforms.keys():
		out.append_array(_instances_for(String(kind), _transforms[kind]))
	_transforms.clear()
	_placed = 0
	return out


## One node per kind, not one per surface: the merged mesh of every part carries its part's colour
## on the vertices, so a kind costs one draw call per chunk however many materials it was authored
## with. Measured on El Marg, which is the densest district: the per-surface version cost up to 91
## draw calls in a single chunk against a ceiling of 48, and most of them were the same prop's
## parts.
func _instances_for(kind: String, transforms: Array) -> Array:
	var merged := _merged_mesh(kind)
	if merged == null:
		return []
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = merged
	# Instance colour multiplies the vertex colour, which is how one white canvas becomes a street
	# of awnings in a shop's own colour without a material per shop. The flag is set before the
	# count: Godot refuses to toggle it once the MultiMesh has instances.
	var tinted := false
	for entry in transforms:
		if (entry as Dictionary)["colour"] != Color(1, 1, 1):
			tinted = true
			break
	multi.use_colors = tinted
	multi.instance_count = transforms.size()
	for i in transforms.size():
		var entry: Dictionary = transforms[i]
		multi.set_instance_transform(i, entry["at"])
		if tinted:
			multi.set_instance_color(i, entry["colour"])
	var node := MultiMeshInstance3D.new()
	node.name = "Prop_%s_0" % kind
	node.multimesh = multi
	# The street and building masses cast the shadows that matter at driving speed. Small
	# dressing still receives them but does not redraw in each directional shadow cascade.
	if kind not in ["lamp", "market_stall"]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [node]


## How big one prop of this kind stands, in metres: the merged mesh's own bounds. A chunk records
## it with each prop so every record the world hands a test carries a size, whether it was drawn as
## a box or as a shipped model.
func size_of(kind: String) -> Vector3:
	var mesh := _merged_mesh(kind)
	if mesh == null:
		return Vector3.ZERO
	return mesh.get_aabb().size


## The whole model as one surface in its own space, each part's colour baked onto its vertices.
## Built once per kind and kept: every chunk that draws a crate draws the same mesh.
func _merged_mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var scene := Library.model_for(kind)
	if scene == null:
		_meshes[kind] = null
		return null
	var model := scene.instantiate()
	var scale := Library.scale_for(kind)
	var parts: Array = []
	_collect(model, Transform3D(Basis().scaled(Vector3.ONE * scale), Vector3.ZERO), parts)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for entry in parts:
		var mesh: Mesh = entry["mesh"]
		var instance: MeshInstance3D = entry["node"]
		var local: Transform3D = entry["transform"]
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			if arrays.is_empty():
				continue
			var material := instance.get_active_material(surface) as StandardMaterial3D
			var colour := Color(1.0, 1.0, 1.0)
			if material != null:
				colour = material.albedo_color
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var directions: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var offset := vertices.size()
			for i in points.size():
				vertices.append(local * points[i])
				if i < directions.size():
					normals.append((local.basis * directions[i]).normalized())
				else:
					normals.append(Vector3.UP)
				colours.append(colour)
			var order = arrays[Mesh.ARRAY_INDEX]
			if order != null and (order as PackedInt32Array).size() > 0:
				for index in (order as PackedInt32Array):
					indices.append(offset + index)
			else:
				for i in points.size():
					indices.append(offset + i)
	var merged := ArrayMesh.new()
	var arrays_out := []
	arrays_out.resize(Mesh.ARRAY_MAX)
	arrays_out[Mesh.ARRAY_VERTEX] = vertices
	arrays_out[Mesh.ARRAY_NORMAL] = normals
	arrays_out[Mesh.ARRAY_COLOR] = colours
	arrays_out[Mesh.ARRAY_INDEX] = indices
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_out)
	merged.surface_set_material(0, _shared_material())
	model.free()
	_meshes[kind] = merged
	return merged


## One material for every prop in the city, taking its colour from the vertices. That is what makes
## the merge possible: parts keep the colours they were authored with without needing a material
## each, so a kind is one draw call rather than one per surface.
static func _shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.85
	return _material


## Every mesh in the model with its transform relative to the model root, so a piece's parts keep
## their places inside the instance.
func _collect(node: Node, parent: Transform3D, out: Array) -> void:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		# One entry per mesh instance, not per surface: the surface loop below is what makes one
		# MultiMeshInstance3D per surface, and looping here as well counted each surface twice.
		var instance: MeshInstance3D = node
		out.append({"mesh": instance.mesh, "node": instance, "transform": here})
	for child in node.get_children():
		_collect(child, here, out)


## One surface of a mesh as a mesh of its own, because a MultiMesh draws a single surface.
func _surface_mesh(mesh: Mesh, surface: int, material: Material) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.is_empty():
		return null
	var single := ArrayMesh.new()
	single.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		single.surface_set_material(0, material)
	return single
