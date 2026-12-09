extends SceneTree
## The dressing the districts name, measured on the shipped files. 3.8.
##
## Twenty-three dressing kinds are named across the district profiles - an awning, a split-unit air
## conditioner, a satellite dish, a crate, a roof water tank, a palm - and until this box every one
## of them drew as a block-out box, because the prop library had no model for the kind. This is the
## check that the six the data asks for most exist, load, stand on the ground, stay inside the prop
## ceiling, and are the size the library says they are.
##
## It also prints the gap that is left: which named kinds still have no model, with the number of
## districts that ask for each, so the rest of the dressing is a list with numbers rather than a
## feeling.
##
##   godot --headless --path . --script res://tests/dressing_test.gd

const Library := preload("res://scripts/import/prop_library.gd")
const Rules := preload("res://scripts/import/asset_rules.gd")

## The kinds the district data asks for, in the order this box built them: the six the data asks for
## most first, then the ones with a clear shape that the districts name.
const SHIPPED := ["awning", "ac", "satellite", "crate", "water_tank", "palm", "billboard",
	"cafe_furniture", "market_stall", "hedge", "tree", "brick_pile", "hand_cart", "workshop",
	"shop_sign", "laundry", "donkey_cart"]

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


## How many district profiles name each dressing kind.
func _district_kinds() -> Dictionary:
	var counts := {}
	var dir := DirAccess.open("res://data/districts")
	if dir == null:
		return counts
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/districts/%s" % file))
		if not parsed is Dictionary:
			continue
		for kind in (parsed as Dictionary).get("props", []):
			counts[String(kind)] = int(counts.get(String(kind), 0)) + 1
	return counts


func _initialize() -> void:
	print("== dressing test")
	var named := _district_kinds()
	check(named.size() >= 6, "the district profiles name dressing kinds (%d)" % named.size())

	for kind in SHIPPED:
		var path: String = String(Library.MODELS.get(kind, ""))
		check(not path.is_empty(), "%s: the library carries a model for the kind" % kind)
		if path.is_empty():
			continue
		check(ResourceLoader.exists(path), "%s: the model exists (%s)" % [kind, path])
		if not ResourceLoader.exists(path):
			continue
		var scene := (load(path) as PackedScene).instantiate()
		check(scene != null, "%s: the loader opens it" % kind)
		if scene == null:
			continue
		scene.free()
		var m := Rules.measure(path, Library.scale_for(kind))
		check(bool(m["ok"]), "%s: the loader reads it back (%s)" % [kind, String(m["error"])])
		var faults := Rules.check(m, "props")
		check(faults.is_empty(), "%s: it meets the prop conventions (%s)" % [kind, str(faults)])
		var size: Vector3 = m["size"]
		check(float(m["triangles"]) <= 2000.0,
			"%s: %d triangles, inside the 2,000 prop ceiling" % [kind, int(m["triangles"])])
		# The library's table is what a caller reads instead of loading the file, so it has to be
		# the size of the file that shipped.
		var stated: Vector3 = Library.SIZES.get(kind, Vector3.ZERO)
		var drift := maxf(absf(stated.x - size.x), maxf(absf(stated.y - size.y), absf(stated.z - size.z)))
		check(drift < 0.01, "%s: the library's size matches the file (%.2f x %.2f x %.2f m, off by %.3f m)" % [
			kind, size.x, size.y, size.z, drift])
		check(named.has(kind) or int(named.get(kind, 0)) > 0,
			"%s: the districts ask for it (%d of them)" % [kind, int(named.get(kind, 0))])

	# The gap that is left, printed rather than failed: a kind with no model still draws as a
	# block-out, which is a box on the street rather than a hole in it.
	var missing: Array = []
	for kind in named.keys():
		if not Library.MODELS.has(kind):
			missing.append("%s(%d)" % [kind, int(named[kind])])
	missing.sort()
	print("       %d of %d named dressing kinds still draw as boxes: %s" % [
		missing.size(), named.size(), ", ".join(missing)])

	print("dressing_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
