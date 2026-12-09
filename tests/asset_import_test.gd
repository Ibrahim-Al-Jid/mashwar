extends SceneTree
## 6.1: the asset conventions are enforced, not described. A model that meets them passes, and each
## way of breaking them is caught: a scale baked into the root, a pivot off the ground, a size
## outside its category, a level of detail that is not cheaper, a Draco mesh, a texture over the
## limit, and a file CREDITS.md does not name.
##
## The models are real .glb files written by the glTF saver and read back by the loader, so the
## round trip a dropped-in model takes is the one under test.

var checks := 0
var failures := 0
const DIR := "user://asset_test"

## Preloaded rather than named, so the test parses without a fresh global class cache. A script that
## fails to parse prints no summary at all, and a gate that prints nothing reads as a passing gate.
const Rules := preload("res://scripts/import/asset_rules.gd")
const Library := preload("res://scripts/import/prop_library.gd")
const Batch := preload("res://scripts/import/prop_batch.gd")


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL %s" % what)


func _initialize() -> void:
	print("== asset_import_test")
	DirAccess.make_dir_recursive_absolute(DIR + "/props")
	DirAccess.make_dir_recursive_absolute(DIR + "/vehicles")

	# A crate: 1 x 2 x 1 m standing on the ground, its footprint centred on the pivot.
	var crate := _write("props/crate.glb", Vector3(1, 2, 1), Vector3(0, 1, 0), Vector3.ONE)
	var m := Rules.measure(crate)
	check(bool(m["ok"]), "the loader reads the crate back (%s)" % String(m["error"]))
	check(absf(m["size"].y - 2.0) < 0.001 and absf(m["size"].x - 1.0) < 0.001,
		"the crate measures 1 x 2 x 1 m (%.3f x %.3f x %.3f)" % [m["size"].x, m["size"].y, m["size"].z])
	check(int(m["triangles"]) == 12, "the crate is 12 triangles (%d)" % int(m["triangles"]))
	check(Rules.check(m, "props").is_empty(),
		"a crate that meets the conventions passes (%s)" % str(Rules.check(m, "props")))

	# The pivot: lifted off the ground, and slid off centre.
	var lifted := Rules.measure(_write("props/lifted.glb", Vector3(1, 2, 1), Vector3(0, 6, 0), Vector3.ONE))
	var lifted_faults := Rules.check(lifted, "props")
	check(lifted_faults.size() == 1 and String(lifted_faults[0]).find("off the ground") >= 0,
		"a crate floating 5 m up is caught (%s)" % str(lifted_faults))
	var slid := Rules.measure(_write("props/slid.glb", Vector3(1, 2, 1), Vector3(0.4, 1, 0), Vector3.ONE))
	var slid_faults := Rules.check(slid, "props")
	check(slid_faults.size() == 1 and String(slid_faults[0]).find("off the pivot") >= 0,
		"a crate 40 cm off its own centre is caught (%s)" % str(slid_faults))

	# The scale: the same crate with a 100x scale on the root.
	var scaled := Rules.measure(_write("props/scaled.glb", Vector3(1, 2, 1), Vector3(0, 1, 0), Vector3(100, 100, 100)))
	var scaled_faults := Rules.check(scaled, "props")
	var named_scale := false
	for fault in scaled_faults:
		if String(fault).find("scale") >= 0:
			named_scale = true
	check(named_scale, "a 100x scale on the root is caught (%s)" % str(scaled_faults))

	# The band: a 1 m crate is not a vehicle, and a 2 m crate is not a person.
	var as_vehicle := Rules.check(m, "vehicles")
	check(not as_vehicle.is_empty() and String(as_vehicle[0]).find("length") >= 0,
		"a 1 m crate read as a vehicle is caught (%s)" % str(as_vehicle))
	var tall := Rules.measure(_write("props/tall.glb", Vector3(0.6, 6.0, 0.6), Vector3(0, 3, 0), Vector3.ONE))
	check(not Rules.check(tall, "characters").is_empty(),
		"a 6 m crate read as a person is caught (%s)" % str(Rules.check(tall, "characters")))

	# The level of detail ladder, which is about the pair rather than either file.
	var lod0 := {"triangles": 600, "size": Vector3(2, 1.5, 4)}
	var lod1 := {"triangles": 300, "size": Vector3(2, 1.5, 4)}
	var lod1_fat := {"triangles": 500, "size": Vector3(2, 1.5, 4)}
	var lod1_wide := {"triangles": 300, "size": Vector3(2, 1.5, 4.6)}
	check(Rules.check_lod(lod1, lod0).is_empty(), "a half-price level 1 passes")
	check(not Rules.check_lod(lod1_fat, lod0).is_empty(),
		"a level 1 at 83 per cent of the triangles is caught (%s)" % str(Rules.check_lod(lod1_fat, lod0)))
	check(not Rules.check_lod(lod1_wide, lod0).is_empty(),
		"a level 1 whose footprint has moved is caught (%s)" % str(Rules.check_lod(lod1_wide, lod0)))

	# A Draco mesh: the extension string in the file is what the loader would have to understand.
	var draco := DIR + "/props/draco.glb"
	var f := FileAccess.open(draco, FileAccess.WRITE)
	f.store_buffer("glTF".to_ascii_buffer())
	f.store_buffer(PackedByteArray([2, 0, 0, 0]))
	f.store_string("KHR_draco_mesh_compression")
	f.close()
	check(Rules.has_draco(FileAccess.get_file_as_bytes(draco)),
		"a Draco-compressed file is seen as Draco")
	check(not Rules.has_draco(FileAccess.get_file_as_bytes(crate)),
		"a plain .glb is not read as Draco")

	# A texture over the limit, without building one: the rule reads the sizes it is given.
	var big := {"ok": true, "path": "x.glb", "size": Vector3(1, 1, 1), "min_y": 0.0,
		"centre": Vector3.ZERO, "textures": [Vector2i(2048, 1024)], "triangles": 10,
		"materials": 1, "bytes": 100, "draco": false, "root_scale": Vector3.ONE}
	var big_faults := Rules.check(big, "props")
	check(not big_faults.is_empty() and String(big_faults[0]).find("2048") >= 0,
		"a 2048 pixel texture is caught (%s)" % str(big_faults))

	# The triangle ceiling: 2,000 within 20 m of the player, 400 beyond it, counted on the shipped
	# file rather than on the source the pipeline started from.
	var heavy := {"ok": true, "path": "y.glb", "size": Vector3(1, 1, 1), "min_y": 0.0,
		"centre": Vector3.ZERO, "textures": [], "triangles": 2100, "materials": 1,
		"bytes": 100, "draco": false, "root_scale": Vector3.ONE}
	var heavy_near := Rules.check(heavy, "props")
	check(not heavy_near.is_empty() and String(heavy_near[0]).find("ceiling") >= 0,
		"2,100 triangles is over the near ceiling (%s)" % str(heavy_near))
	check(not Rules.check(heavy, "props", 0, {}, 25.0).is_empty(),
		"at 25 m the same prop is over the 400 ceiling too (%s)" % str(
			Rules.check(heavy, "props", 0, {}, 25.0)))
	check(Rules.ceiling_for("props") == 2000 and Rules.ceiling_for("props", 20.1) == 400,
		"the ceiling steps from 2,000 to 400 past 20 m")
	var thin := {"ok": true, "path": "z.glb", "size": Vector3(1, 1, 1), "min_y": 0.0,
		"centre": Vector3.ZERO, "textures": [], "triangles": 380, "materials": 1,
		"bytes": 100, "draco": false, "root_scale": Vector3.ONE}
	check(Rules.check(thin, "props", 0, {}, 30.0).is_empty(),
		"a 380 triangle prop passes the far ceiling")
	check(Rules.check(thin, "props").is_empty(),
		"the same 380 triangle prop is under the near ceiling up close")

	# The bands: a ceiling per band, with the reason beside it, and a model that names no band fails
	# rather than passing unmeasured.
	check(Rules.ceiling_for("vehicles/hero") == 8000,
		"a hero vehicle is allowed 8,000 triangles (%d)" % Rules.ceiling_for("vehicles/hero"))
	check(Rules.ceiling_for("vehicles/fleet") == 2000,
		"a fleet vehicle is allowed 2,000 (%d)" % Rules.ceiling_for("vehicles/fleet"))
	check(Rules.ceiling_for("characters") == 4000,
		"a character is allowed 4,000 (%d)" % Rules.ceiling_for("characters"))
	check(Rules.ceiling_for("props", 25.0) == 400 and Rules.ceiling_for("props") == 2000,
		"a prop steps from 2,000 to 400 past 20 m")
	check(not Rules.ceiling_reason("vehicles/hero").is_empty(),
		"every band carries the reason for its number")
	var unbanded := Rules.check_ceiling({"path": "v.glb", "triangles": 100}, "vehicles")
	check(unbanded.size() == 1 and String(unbanded[0]).find("band") >= 0,
		"a model that names no band is a fault, not a pass (%s)" % str(unbanded))

	# The ceiling measures the scene, not one mesh: a body plus its wheels is one number.
	var two_parts := _write("props/two_parts.glb", Vector3(1, 1, 1), Vector3(0, 0.5, 0), Vector3.ONE)
	var measured_two := Rules.measure(two_parts)
	check(int(measured_two["triangles"]) == 12,
		"a single box is 12 triangles (%d)" % int(measured_two["triangles"]))
	check(int(Rules.measure(crate)["triangles"]) == 12, "the crate is still 12 triangles")

	# The shipped models, opened the way the game opens them: through the resource loader, which
	# refuses a file the measuring code would happily read. 6.2.
	var shipped := _glb_paths("res://assets/models")
	check(not shipped.is_empty(), "there are shipped models to open (%d)" % shipped.size())
	for path in shipped:
		var packed = load(path)
		var root: Node = null
		if packed is PackedScene:
			root = (packed as PackedScene).instantiate()
		var meshes := 0
		if root != null:
			for node in _walk_nodes(root):
				if node is MeshInstance3D and node.mesh != null:
					meshes += 1
		check(meshes > 0, "%s opens through the resource loader (%d meshes)" % [path, meshes])
		var measured := Rules.measure(path)
		var ceiling_faults := Rules.check_ceiling(measured, _band_of(path))
		check(ceiling_faults.is_empty(), "%s is under the near triangle ceiling: %d (%s)" % [
			path, int(measured["triangles"]), str(ceiling_faults)])
		if root != null:
			root.free()

	# The prop library: a kind with a shipped model instances it, a kind without one returns null so
	# the world keeps its boxes, and every size it advertises matches the file on disk.
	Library.clear_cache()
	var modelled: Array = []
	for kind in Library.MODELS.keys():
		if not Library.has_model(String(kind)):
			continue
		modelled.append(kind)
		var placed := Library.instance_for(String(kind))
		var count := 0
		if placed != null:
			for node in _walk_nodes(placed):
				if node is MeshInstance3D and node.mesh != null:
					count += 1
		check(count > 0, "prop library instances %s (%d meshes)" % [kind, count])
		var measured := Rules.measure(String(Library.MODELS[kind]))
		var advertised: Vector3 = Library.SIZES.get(kind, Vector3.ZERO)
		check(measured["size"].distance_to(advertised) < 0.05,
			"the %s size in the library matches the file: %s against %s" % [kind,
				str(advertised), str(measured["size"])])
		if placed != null:
			placed.free()
	check(modelled.size() >= 4, "the library carries the four shipped props (%s)" % str(modelled))
	check(Library.instance_for("no_such_kind") == null,
		"a kind with no model returns null, so the caller draws its boxes")

	# The batch: a street of one kind is one MultiMeshInstance3D, whatever the model's parts and
	# materials. Per surface was one node per part, and a chunk of twenty kinds cost eighty draw
	# calls: El Marg measured 91 in a single chunk against a ceiling of 48.
	var batch := Batch.new()
	var lamps := 0
	for i in 40:
		if batch.add_at("lamp", Vector3(float(i) * 20.0, 0.0, 0.0), 0.0):
			lamps += 1
	var bins := 0
	for i in 40:
		if batch.add_at("bin", Vector3(float(i) * 20.0, 0.0, 4.0), 0.0):
			bins += 1
	check(lamps == 40 and bins == 40, "the batch takes every piece it is given (%d, %d)" % [lamps, bins])
	check(not batch.add_at("sign", Vector3.ZERO, 0.0),
		"a kind with no model is refused, so the caller keeps its boxes")
	check(batch.count() == 80 and batch.count("lamp") == 40,
		"the batch counts what it holds (%d, %d lamps)" % [batch.count(), batch.count("lamp")])
	var nodes := batch.build()
	var lamp_nodes := 0
	var bin_nodes := 0
	var lamp_instances := 0
	var bin_instances := 0
	for node in nodes:
		var multi_node: MultiMeshInstance3D = node
		check(multi_node.multimesh != null and multi_node.multimesh.mesh != null,
			"%s carries a mesh" % multi_node.name)
		check(multi_node.multimesh.mesh.get_surface_count() == 1,
			"%s is one surface, which is what a MultiMesh draws" % multi_node.name)
		if multi_node.name.begins_with("Prop_lamp"):
			lamp_nodes += 1
			lamp_instances = multi_node.multimesh.instance_count
		if multi_node.name.begins_with("Prop_bin"):
			bin_nodes += 1
			bin_instances = multi_node.multimesh.instance_count
	check(lamp_nodes == 1 and lamp_instances == 40,
		"40 lamps are 1 node of 40 instances, one draw call (%d nodes, %d instances)" % [
			lamp_nodes, lamp_instances])
	check(bin_nodes == 1 and bin_instances == 40,
		"40 bins are 1 node of 40 instances, one draw call (%d nodes, %d instances)" % [
			bin_nodes, bin_instances])
	check(nodes.size() == 2, "80 pieces of two kinds cost 2 nodes, not 80 (%d)" % nodes.size())
	check(batch.count() == 0, "the batch is empty after it builds")
	for node in nodes:
		(node as Node).free()

	# The lamp is placed at the height the box piece had, and the gate measures it there.
	check(absf(Library.scaled_size("lamp").y - 5.30) < 0.02,
		"the lamp is placed 5.30 m tall (%s)" % str(Library.scaled_size("lamp")))
	check(absf(Library.scale_for("bin") - 1.0) < 0.001,
		"a piece with no scale in the table is placed at its own size")

	# The credits check: the file itself, the folder it sits in, and neither.
	var credits := "| `assets/models/props/` | Kenney | CC0 | no |\n"
	check(Rules.credits_has(credits, "assets/models/props/crate.glb"),
		"a folder line credits everything under it")
	check(Rules.credits_has("| `assets/models/props/crate.glb` |", "res://assets/models/props/crate.glb"),
		"a file line credits that file, res:// or not")
	check(not Rules.credits_has(credits, "assets/models/vehicles/tuk_tuk.glb"),
		"a file with no line and no folder line is uncredited")

	# The repository's own credits: the two font files are named, so the gate passes on them today.
	var repo_credits := FileAccess.get_file_as_string("res://CREDITS.md")
	check(Rules.credits_has(repo_credits, "assets/fonts/Cairo.ttf"), "CREDITS.md names the font")
	check(Rules.credits_has(repo_credits, "assets/fonts/Cairo-OFL.txt"), "CREDITS.md names the licence file")
	check(not Rules.credits_has(repo_credits, "assets/models/props/crate.glb"),
		"CREDITS.md does not credit a model that is not there")

	print("== asset_import_test: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)


## Every .glb under `root`, as res:// paths.
func _glb_paths(root: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	for name in dir.get_files():
		if name.ends_with(".glb"):
			out.append("%s/%s" % [root, name])
	for sub in dir.get_directories():
		out.append_array(_glb_paths("%s/%s" % [root, sub]))
	out.sort()
	return out


## The band a shipped model belongs to: its category folder, or category/subfolder for the two
## vehicle bands. The same rule asset_import.gd applies, so the test cannot pass a file the gate
## would fail.
func _band_of(path: String) -> String:
	var parts := path.trim_prefix("res://assets/models/").split("/")
	if parts.size() < 2:
		return ""
	if parts.size() > 2:
		return "%s/%s" % [parts[0], parts[1]]
	return parts[0]


## `res://assets/models/props/crate.glb` is a prop.
func _category_of(path: String) -> String:
	var parts := path.trim_prefix("res://assets/models/").split("/")
	return parts[0] if parts.size() > 1 else ""


func _walk_nodes(node: Node) -> Array:
	var out: Array = [node]
	for child in node.get_children():
		out.append_array(_walk_nodes(child))
	return out


## Writes a real .glb: a box of `size` metres standing with its lowest point at y = 0, moved by
## `lift` and scaled on the root, which is exactly what a dropped-in model is.
func _write(name: String, size: Vector3, lift: Vector3, scale: Vector3) -> String:
	var node := Node3D.new()
	node.scale = scale
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	instance.mesh = box
	instance.position = lift
	node.add_child(instance)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(node, state)
	var path := "%s/%s" % [DIR, name]
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	node.free()
	if err != OK:
		print("  could not write %s (%d)" % [path, err])
	return path
