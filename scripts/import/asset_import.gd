extends SceneTree
## Walks `assets/models` and measures every .glb against the conventions in AssetRules: the scale its
## category allows, the pivot on the ground, the level of detail ladder, the texture and file limits,
## and whether CREDITS.md names it. 6.1, plus the triangle ceilings of 6.2. A model the prop library
## places at a scale is measured at that scale, so the gate judges the size the player sees.
##
##   godot --headless --path . --script res://scripts/import/asset_import.gd            # report
##   godot --headless --path . --script res://scripts/import/asset_import.gd -- --strict # build gate
##
## With no model in the tree it still checks the credits of everything under `assets/`, which is the
## half of the box that has files to check today.

const Rules := preload("res://scripts/import/asset_rules.gd")
const Library := preload("res://scripts/import/prop_library.gd")

const MODELS := "res://assets/models"
const ASSETS := "res://assets"
const CREDITS := "res://CREDITS.md"


func _initialize() -> void:
	var strict := OS.get_cmdline_user_args().has("--strict")
	var faults: Array = []

	var credits_text := _read(CREDITS)
	if credits_text.is_empty():
		faults.append("CREDITS.md is missing or empty")

	var credit_files := _files_under(ASSETS)
	var uncredited := 0
	for entry in credit_files:
		var path: String = entry
		if not Rules.credits_has(credits_text, path):
			faults.append("%s has no line in CREDITS.md" % path)
			uncredited += 1

	var models := _files_under(MODELS, ".glb")
	models.sort()
	var checked := 0
	var previous := {}
	var previous_name := ""
	for entry in models:
		var path: String = entry
		var category := _category(path)
		var lod := _lod(path)
		var name := path.get_file().get_basename()
		var m := Rules.measure(path, Library.scale_for_path(path))
		var band := _band(path)
		var found: Array = Rules.check(m, category, lod, previous if lod > 0 and
			name.begins_with(previous_name) else {}, 0.0, band)
		# A file with no level of detail is the one the game draws up close, so it is judged
		# against the near ceiling; the ladder itself is judged against the same ceiling.
		found.append_array(Rules.check_ceiling(m, band, 0.0))
		checked += 1
		print("  %-52s %-14s %5.2f x %5.2f x %5.2f m  %6d/%d tris  %2d mats  %s" % [path, band,
			m["size"].x, m["size"].y, m["size"].z, int(m["triangles"]),
			Rules.ceiling_for(band), int(m["materials"]),
			"ok" if found.is_empty() else "FAULT"])
		for fault in found:
			faults.append("%s: %s" % [path, fault])
		if lod == 0:
			previous = m
			previous_name = name

	# The library as a whole, not just each file: a cap per model still lets thirty heavy props ship.
	var library_bytes := 0
	for entry in models:
		library_bytes += FileAccess.get_file_as_bytes(String(entry)).size()
	if library_bytes > Rules.LIBRARY_MAX_BYTES:
		faults.append("the model library is %.1f MB, over the %.0f MB the whole prop library may take" % [
			float(library_bytes) / 1048576.0, float(Rules.LIBRARY_MAX_BYTES) / 1048576.0])
	print("  library: %.1f MB of %.0f MB" % [float(library_bytes) / 1048576.0,
		float(Rules.LIBRARY_MAX_BYTES) / 1048576.0])

	print("== assets: %d files under assets/, %d models, %d uncredited, %d faults" % [
		credit_files.size(), checked, uncredited, faults.size()])
	for fault in faults:
		print("  FAULT %s" % fault)
	quit(1 if (strict and not faults.is_empty()) else 0)


func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	var text := f.get_as_text()
	f.close()
	return text


## Every file under `root` with the given extension (empty for all), as res:// paths, leaving out
## what Godot writes beside a file and the .gitkeep that holds an empty folder.
func _files_under(root: String, extension := "") -> Array:
	var out: Array = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	for name in dir.get_files():
		if name.ends_with(".import") or name.ends_with(".uid") or name == ".gitkeep":
			continue
		if extension.is_empty() or name.ends_with(extension):
			out.append("%s/%s" % [root, name])
	for sub in dir.get_directories():
		out.append_array(_files_under("%s/%s" % [root, sub], extension))
	return out


## `props` and `characters` are bands; `vehicles/hero` and `vehicles/fleet` are the two vehicle bands,
## which is why the subfolder has to be there: a file loose in `vehicles/` names no band and fails.
func _band(path: String) -> String:
	var parts := path.trim_prefix(MODELS + "/").split("/")
	if parts.size() < 2:
		return ""
	if parts.size() > 2:
		return "%s/%s" % [parts[0], parts[1]]
	return parts[0]


## `res://assets/models/props/crate.glb` is a prop.
func _category(path: String) -> String:
	var parts := path.trim_prefix(MODELS + "/").split("/")
	return parts[0] if parts.size() > 1 else ""


## `crate_lod2.glb` is level 2, and a file with no suffix is level 0.
func _lod(path: String) -> int:
	var base := path.get_file().get_basename()
	var at := base.rfind("_lod")
	if at < 0:
		return 0
	return int(base.substr(at + 4))
