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


## Record one piece. False means this kind has no shipped model and the caller keeps its boxes.
func add(kind: String, at: Transform3D) -> bool:
	if not Library.has_model(kind):
		return false
	if not _transforms.has(kind):
		_transforms[kind] = []
	_transforms[kind].append(at)
	_placed += 1
	return true


func add_at(kind: String, pos: Vector3, yaw: float) -> bool:
	return add(kind, Transform3D(Basis(Vector3.UP, yaw), pos))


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


func _instances_for(kind: String, transforms: Array) -> Array:
	var out: Array = []
	var scene := Library.model_for(kind)
	if scene == null:
		return out
	var model := scene.instantiate()
	var scale := Library.scale_for(kind)
	var parts: Array = []
	_collect(model, Transform3D(Basis().scaled(Vector3.ONE * scale), Vector3.ZERO), parts)
	for entry in parts:
		var mesh: Mesh = entry["mesh"]
		var instance: MeshInstance3D = entry["node"]
		var local: Transform3D = entry["transform"]
		for surface in mesh.get_surface_count():
			var single := _surface_mesh(mesh, surface, instance.get_active_material(surface))
			if single == null:
				continue
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = single
			multi.instance_count = transforms.size()
			for i in transforms.size():
				multi.set_instance_transform(i, (transforms[i] as Transform3D) * local)
			var node := MultiMeshInstance3D.new()
			node.name = "Prop_%s_%d" % [kind, surface]
			node.multimesh = multi
			out.append(node)
	model.free()
	return out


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
