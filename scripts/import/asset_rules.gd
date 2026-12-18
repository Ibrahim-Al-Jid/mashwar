class_name AssetRules
extends RefCounted
## The asset conventions of this project, as code, so a dropped-in model is checked against them
## rather than trusted. 6.1.
##
## Scale: one glTF unit is one metre and the root carries no scale. A model is dropped into
## `assets/models/<category>/` and its measured size has to land inside that category's band, which
## is how "correctly scaled" is a measurement instead of an opinion.
## Pivot: the lowest point sits on y = 0 and the footprint is centred on x and z, so a model stands
## on the ground where it is placed instead of sinking or floating.
## LOD: `<name>.glb`, `<name>_lod1.glb`, `<name>_lod2.glb` in the same folder, each with at most
## 70 per cent of the triangles of the one before it and the same footprint.
## Compression: no Draco (the loader's support is not something this game relies on), textures at
## most 1024 pixels a side, at most four materials, and a file under 8 MB, because the APK is
## downloaded once and the phone has to keep the map in memory.
## Forward: -Z, Godot's own forward, so nothing has to be rotated at the call site.

## Real-world size bands, in metres. "any" is the largest dimension.
const BANDS := {
	"buildings": {"height": [3.0, 80.0], "footprint": [2.0, 80.0]},
	"props": {"any": [0.05, 8.0]},
	"vehicles": {"length": [1.2, 14.0], "width": [0.6, 3.2], "height": [0.6, 4.5]},
	"characters": {"height": [1.4, 2.2]},
	"trains": {"length": [8.0, 140.0], "width": [2.4, 3.4], "height": [2.4, 5.0]},
}
const PIVOT_TOLERANCE_M := 0.005
const CENTRE_TOLERANCE_FRACTION := 0.02
const CENTRE_TOLERANCE_MIN_M := 0.01
const LOD_TRIANGLE_FRACTION := 0.7
const LOD_FOOTPRINT_TOLERANCE_M := 0.05
const MAX_TEXTURE_PX := 1024
## The longest side a texture may be, per category. A prop the player walks past gets 1024; the
## things they stand next to and look at, a vehicle or a shopfront, get 2048.
const TEXTURE_MAX_PX := {"props": 1024, "buildings": 1024, "vehicles": 2048, "characters": 1024,
	"trains": 2048}
## The whole shipped prop library, in bytes. Four Poly Haven props came to 20.7 MB, so thirty of them
## at that weight would put a 150 MB APK in someone's hands before a single building exists.
const LIBRARY_MAX_BYTES := 60 * 1024 * 1024
const MAX_FILE_BYTES := 8 * 1024 * 1024
const MAX_MATERIALS := 4
## Materials per band, because what a material costs depends on how many of the thing are in the
## frame. A prop is placed by the hundred by the dressing, so its four surfaces are four hundred
## draw calls and the ceiling stays at four. A hero vehicle is one object the camera never leaves:
## six surfaces on it are six draw calls in the whole frame, and its trim, glass, metal and livery
## are what make it read as a vehicle rather than a box. A train car is the same argument at a
## bigger size, and its livery and window band are what tell the four generations apart.
const MATERIALS := {
	"props": 4, "buildings": 4, "characters": 4, "vehicles": 4, "vehicles/fleet": 4,
	"vehicles/hero": 6, "trains": 6,
}
## Triangle ceilings, counted on the shipped file: one number for what the player is close to and one
## for what is far away, per band. A band is a folder under `assets/models`: a model that cannot name
## its band is a fault, because a ceiling only means something if the file knows which one it is in.
## Every row carries the reason for its number, so the next asset knows which band it belongs to
## without having to ask.
const CEILINGS := {
	"props": {"near": 2000, "far": 400,
		"why": "street furniture the player walks past; 2,000 is generous at that size"},
	"buildings": {"near": 2000, "far": 400,
		"why": "a facade is drawn in the detail ring and dropped to a block-out beyond it"},
	"characters": {"near": 4000, "far": 400,
		"why": "faces and hands are what give a person away at close range"},
	"vehicles/hero": {"near": 8000, "far": 8000,
		"why": "the three vehicles the player drives never leave the camera's few metres"},
	"vehicles/fleet": {"near": 2000, "far": 400,
		"why": "background traffic nobody looks at; the fleet is what gets cut if the frame budget goes"},
	"trains": {"near": 4000, "far": 400,
		"why": "a train car is the biggest single object in the game and fills the frame when the player passes an elevated line, so its windows and livery have to read at that distance; still a guess until 6.5 measures one"},
}
const TRIANGLE_CEILING_NEAR := 2000
const TRIANGLE_CEILING_FAR := 400
const NEAR_DISTANCE_M := 20.0
const DRACO_EXTENSION := "KHR_draco_mesh_compression"


## Reads a .glb and measures it: the numbers every other function here judges.
## `scale` is the uniform scale the piece is placed at, so a gate can judge the size the player sees
## rather than the size in the file. 1.0 measures the file itself.
static func measure(path: String, scale := 1.0) -> Dictionary:
	var out := {"path": path, "ok": false, "error": "", "size": Vector3.ZERO, "min_y": 0.0,
		"centre": Vector3.ZERO, "triangles": 0, "materials": 0, "textures": [], "bytes": 0,
		"draco": false, "root_scale": Vector3.ONE, "meshes": 0}
	if not FileAccess.file_exists(path):
		out["error"] = "no such file"
		return out
	var bytes := FileAccess.get_file_as_bytes(path)
	out["bytes"] = bytes.size()
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
		out["error"] = "not a binary .glb"
		return out
	out["draco"] = has_draco(bytes)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		out["error"] = "the glTF loader refused it"
		return out
	var scene := doc.generate_scene(state)
	if scene == null:
		out["error"] = "the glTF loader built no scene"
		return out
	var root := Node3D.new()
	root.add_child(scene)

	var box := _aabb(scene)
	var triangles := 0
	var materials := {}
	var textures: Array = []
	var meshes := 0
	for node in _walk(scene):
		if node is MeshInstance3D and node.mesh != null:
			var instance: MeshInstance3D = node
			meshes += 1
			var mesh: Mesh = instance.mesh
			triangles += mesh.get_faces().size() / 3
			for s in mesh.get_surface_count():
				var mat: Material = instance.get_active_material(s)
				if mat == null:
					continue
				materials[mat.get_instance_id()] = true
				if mat is StandardMaterial3D:
					for tex in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture]:
						if tex is Texture2D:
							textures.append(Vector2i(tex.get_width(), tex.get_height()))
	out["size"] = box.size * scale
	out["min_y"] = box.position.y * scale
	out["centre"] = Vector3(box.position.x + box.size.x * 0.5, box.position.y,
		box.position.z + box.size.z * 0.5) * scale
	out["triangles"] = triangles
	out["materials"] = materials.size()
	out["textures"] = textures
	out["meshes"] = meshes
	out["root_scale"] = scene.scale if scene is Node3D else Vector3.ONE
	out["ok"] = meshes > 0
	if meshes == 0:
		out["error"] = "no mesh in the file"
	root.free()
	return out


## Is this a Draco-compressed mesh? The extension lives in the JSON chunk at the head of the file,
## and a byte buffer read as a string stops at the first null, so the search runs over the bytes as
## hex instead.
static func has_draco(bytes: PackedByteArray) -> bool:
	var head := bytes.slice(0, mini(bytes.size(), 262144))
	return head.hex_encode().find(DRACO_EXTENSION.to_ascii_buffer().hex_encode()) >= 0


## Everything the conventions demand of one measured model. An empty list is a pass.
static func check(m: Dictionary, category: String, lod := 0, previous: Dictionary = {},
		distance_m := 0.0, band := "") -> Array:
	var faults: Array = []
	if not bool(m.get("ok", false)):
		faults.append("%s: %s" % [String(m.get("path", "?")), String(m.get("error", "unreadable"))])
		return faults
	if bool(m.get("draco", false)):
		faults.append("Draco-compressed mesh: the loader support this game needs is not there")
	if int(m.get("bytes", 0)) > MAX_FILE_BYTES:
		faults.append("%.1f MB is over the 8 MB a model may take" % (float(m["bytes"]) / 1048576.0))
	var max_materials := materials_for(band if not band.is_empty() else category)
	if int(m.get("materials", 0)) > max_materials:
		faults.append("%d materials, the convention allows %d in this band" % [
			int(m["materials"]), max_materials])
	var px: int = int(TEXTURE_MAX_PX.get(category, MAX_TEXTURE_PX))
	for size in m.get("textures", []):
		var s: Vector2i = size
		if maxi(s.x, s.y) > px:
			faults.append("a %dx%d texture is over the %d pixels a %s may take" % [s.x, s.y, px, category])
	var root_scale: Vector3 = m.get("root_scale", Vector3.ONE)
	if absf(root_scale.x - 1.0) > 0.001 or absf(root_scale.y - 1.0) > 0.001 \
			or absf(root_scale.z - 1.0) > 0.001:
		faults.append("the root carries a scale of %s; bake it into the mesh" % str(root_scale))
	faults.append_array(check_pivot(m))
	faults.append_array(check_band(m, category))
	faults.append_array(check_ceiling(m, band if not band.is_empty() else category, distance_m))
	if lod > 0:
		faults.append_array(check_lod(m, previous))
	return faults


## The ceiling for a band at a distance from the player, or -1 when the band has no ceiling, which
## is a fault rather than a pass: an unbanded model is one nobody has decided a number for.
## The materials a band may use, or the flat convention for a band nobody has decided for.
static func materials_for(band: String) -> int:
	return int(MATERIALS.get(band, MAX_MATERIALS))


static func ceiling_for(band: String, distance_m := 0.0) -> int:
	if not CEILINGS.has(band):
		return -1
	var row: Dictionary = CEILINGS[band]
	return int(row["near"]) if distance_m <= NEAR_DISTANCE_M else int(row["far"])


## Why that band has that number, for the conventions and for a fault message.
static func ceiling_reason(band: String) -> String:
	return String(CEILINGS.get(band, {}).get("why", ""))


## The measured triangle count against the ceiling. This is the rule that keeps the pipeline
## decimating to a number instead of shipping whatever the source happened to be.
static func check_ceiling(m: Dictionary, band: String, distance_m := 0.0) -> Array:
	var ceiling := ceiling_for(band, distance_m)
	if ceiling < 0:
		return ["%s names no band this project has a ceiling for (%s)" % [
			String(m.get("path", "?")), band]]
	var tris := int(m.get("triangles", 0))
	if tris > ceiling:
		return ["%d triangles is over the %d ceiling for %s within %.0f m of the player" % [
			tris, ceiling, band, distance_m]]
	return []


## The lowest point on y = 0 and the footprint centred, so a model stands where it is put.
static func check_pivot(m: Dictionary) -> Array:
	var faults: Array = []
	var size: Vector3 = m.get("size", Vector3.ZERO)
	var lowest := float(m.get("min_y", 0.0))
	if absf(lowest) > PIVOT_TOLERANCE_M:
		faults.append("the lowest point is %.3f m off the ground" % lowest)
	var centre: Vector3 = m.get("centre", Vector3.ZERO)
	var tolerance := maxf(maxf(size.x, size.z) * CENTRE_TOLERANCE_FRACTION, CENTRE_TOLERANCE_MIN_M)
	if absf(centre.x) > tolerance or absf(centre.z) > tolerance:
		faults.append("the footprint is centred %.3f, %.3f m off the pivot" % [centre.x, centre.z])
	return faults


## The measured size against the category's band: this is what "correctly scaled" means.
static func check_band(m: Dictionary, category: String) -> Array:
	var faults: Array = []
	if not BANDS.has(category):
		return faults
	var size: Vector3 = m.get("size", Vector3.ZERO)
	var band: Dictionary = BANDS[category]
	if band.has("any"):
		var longest := maxf(maxf(size.x, size.y), size.z)
		if not _in_band(longest, band["any"]):
			faults.append("longest side %.2f m is outside %s for %s" % [longest, str(band["any"]), category])
		return faults
	if band.has("height") and not _in_band(size.y, band["height"]):
		faults.append("height %.2f m is outside %s for %s" % [size.y, str(band["height"]), category])
	if band.has("length"):
		var length := maxf(size.x, size.z)
		if not _in_band(length, band["length"]):
			faults.append("length %.2f m is outside %s for %s" % [length, str(band["length"]), category])
	if band.has("width"):
		var width := minf(size.x, size.z)
		if not _in_band(width, band["width"]):
			faults.append("width %.2f m is outside %s for %s" % [width, str(band["width"]), category])
	if band.has("footprint"):
		var foot := maxf(size.x, size.z)
		if not _in_band(foot, band["footprint"]):
			faults.append("footprint %.2f m is outside %s for %s" % [foot, str(band["footprint"]), category])
	return faults


## A level of detail has to be cheaper than the one before it and stand in the same place.
static func check_lod(m: Dictionary, previous: Dictionary) -> Array:
	var faults: Array = []
	if previous.is_empty():
		return faults
	var tris := int(m.get("triangles", 0))
	var before := int(previous.get("triangles", 0))
	if before > 0 and float(tris) > float(before) * LOD_TRIANGLE_FRACTION:
		faults.append("%d triangles is not under 70 per cent of the %d before it" % [tris, before])
	var a: Vector3 = m.get("size", Vector3.ZERO)
	var b: Vector3 = previous.get("size", Vector3.ZERO)
	if absf(a.x - b.x) > LOD_FOOTPRINT_TOLERANCE_M or absf(a.y - b.y) > LOD_FOOTPRINT_TOLERANCE_M \
			or absf(a.z - b.z) > LOD_FOOTPRINT_TOLERANCE_M:
		faults.append("its footprint %s does not match the %s of the level before it" % [str(a), str(b)])
	return faults


## Does CREDITS.md name this file, or the folder it lives in? The build fails on a no.
static func credits_has(credits_text: String, relative_path: String) -> bool:
	# Only the tables count: a path named in the prose above them is not a credit line.
	var tables := ""
	for line in credits_text.split("\n"):
		if line.begins_with("|"):
			tables += line + "\n"
	credits_text = tables
	var probe := relative_path.replace("\\", "/").trim_prefix("res://")
	while true:
		if credits_text.find("`%s`" % probe) >= 0:
			return true
		if probe.ends_with("/"):
			probe = probe.substr(0, probe.length() - 1)
		var cut := probe.rfind("/")
		if cut <= 0:
			return false
		probe = probe.substr(0, cut + 1)
	return false


static func _in_band(value: float, band: Array) -> bool:
	return value >= float(band[0]) and value <= float(band[1])


static func _aabb(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for entry in _walk(node):
		if entry is MeshInstance3D and entry.mesh != null:
			var child: MeshInstance3D = entry
			var local: AABB = child.get_aabb()
			var placed: AABB = child.global_transform * local if child.is_inside_tree() else \
				_relative(child, node) * local
			box = placed if first else box.merge(placed)
			first = false
	return box


static func _relative(node: Node, ancestor: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var walk := node
	while walk != null and walk != ancestor:
		if walk is Node3D:
			t = (walk as Node3D).transform * t
		walk = walk.get_parent()
	return t


static func _walk(node: Node) -> Array:
	var out: Array = [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out
