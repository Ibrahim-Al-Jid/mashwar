extends SceneTree
## The city the game builds has every district the game ships. A district file the layout never
## places is a district no player can reach, and every test that reads the files instead of the
## layout still passes, which is exactly how twenty-four of them were invisible.
##   godot --headless --path . --script res://tests/districts_placed_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== districts placed test")
	var files: Array = []
	for file_name in DirAccess.get_files_at(DistrictSpec.DISTRICT_DIR):
		if str(file_name).get_extension().to_lower() == "json":
			files.append(str(file_name).get_basename())
	files.sort()
	var ids := DistrictSpec.all_ids()
	check(ids.size() == files.size(), "the district list is every district file (%d files, %d ids)" % [files.size(), ids.size()])
	var unlisted: Array = []
	for id in files:
		if not ids.has(id):
			unlisted.append(id)
	check(unlisted.is_empty(), "and leaves none of them out (%s)" % str(unlisted))

	var layout := WorldLayout.build()
	var placed: Array = []
	for district in layout.districts:
		placed.append(String(district["id"]))
	check(placed.size() == files.size(), "the layout places every one of them (%d placed, %d files)" % [placed.size(), files.size()])
	var missing: Array = []
	for id in files:
		if not placed.has(id):
			missing.append(id)
	check(missing.is_empty(), "and names any file it did not place (%s)" % str(missing))
	var line_order := DistrictSpec.line_order()
	check(not line_order.is_empty() and String(placed[0]) == String(line_order[0]),
		"the first district placed is the first the line reaches (%s)" % str(placed.slice(0, 3)))
	if _failures == 0:
		print("== districts placed test: 0 failures")
	else:
		print("== districts placed test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
