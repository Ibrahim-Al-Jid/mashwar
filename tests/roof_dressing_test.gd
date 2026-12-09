extends SceneTree
## The wall kinds, the roof kinds and the roof props, measured on the built world. 3.8.
##
## The district profiles have weighted their archetypes since the first district was authored, and
## they have named the kinds they want on their buildings, and until this box nothing read either of
## them: every wall was one colour from the plinth to the parapet, every roof was one flat deck, and
## the one piece of roof furniture in the city was a box the facade added per side whatever the
## district asked for. This walks the seven districts, builds them, and fails on:
##
##   - a district whose roofs carry a kind its own profile never named, or stop carrying one it did
##   - a building whose roof furniture falls outside the counts PLAN 10.2.3 gives for a building
##   - a roof piece that stands anywhere but on its own building's roof, or a wall unit anywhere but
##     on a wall
##   - a district whose walls and roofs are not the ones its archetype mix asks for
##   - a profile that names a roof kind it never lists in `props`, which is a district disagreeing
##     with itself
##   - two districts dressed the same way, which is the bug this box exists to fix
##
##   godot --headless --path . --script res://tests/roof_dressing_test.gd

const Library := preload("res://scripts/import/prop_library.gd")
const PROPS := ["ac", "water_tank", "satellite"]
const DISTRICTS := ["ain_shams", "matariya", "el_marg", "shubra", "downtown", "heliopolis", "nasr_city"]
## How far a piece may stand from the wall or the roof it belongs to before it is somewhere else.
const ROOF_SLOP := 0.8
const WALL_SLOP := 1.2

## Records what a dressing call hands it, so the treatment is checked as data rather than read back
## out of a MultiMesh: under the headless renderer an instance transform reads as zero.
class Recorder:
	extends RefCounted
	var details: Array = []
	var props: Array = []

	func add_detail(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
		details.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})

	func add_prop(kind: String, at: Transform3D, colour: Color = Color(1, 1, 1)) -> void:
		props.append({"kind": kind, "at": at, "colour": colour})


var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _district_ids() -> Array:
	var ids: Array = []
	var dir := DirAccess.open("res://data/districts")
	if dir == null:
		return ids
	for file in dir.get_files():
		if file.ends_with(".json"):
			ids.append(file.get_basename())
	ids.sort()
	return ids


## Every prop of a kind the built world draws in this view, counted off the batches themselves.
func _drawn(view: CityView) -> Dictionary:
	var out := {}
	for value in view.streamer.chunks.values():
		var chunk := value as Chunk
		if chunk == null or chunk.level != Chunk.LEVEL_FULL:
			continue
		for child in chunk.get_children():
			var multi := child as MultiMeshInstance3D
			if multi == null or multi.multimesh == null:
				continue
			var node_name := String(child.name)
			for kind in PROPS:
				if node_name.begins_with("Prop_%s_" % kind):
					out[kind] = int(out.get(kind, 0)) + multi.multimesh.instance_count
	return out


## The key set of a dictionary, sorted, for comparing two answers that must agree as sets.
func _keys_sorted(values: Dictionary) -> Array:
	var out: Array = values.keys()
	out.sort()
	return out


## The kinds a district's mix asks for that no building wears.
func _missing(wanted: Array, applied: Dictionary) -> Array:
	var out: Array = []
	for kind in wanted:
		if int(applied.get(kind, 0)) <= 0:
			out.append(kind)
	return out


## The kinds worn by more than a handful of a district's buildings that its mix never asked for.
## One building in a hundred is the lot builder's fallback and is reported, not failed.
func _stray(wanted: Array, applied: Dictionary, buildings: int) -> Array:
	var out: Array = []
	var allowed := maxi(2, int(float(buildings) * 0.02))
	for kind in applied.keys():
		if wanted.has(kind):
			continue
		if int(applied[kind]) > allowed:
			out.append("%s on %d of %d" % [kind, int(applied[kind]), buildings])
	return out


func _initialize() -> void:
	print("== roof dressing test")

	# 1. Every profile on disk, not only the seven: a district that names a roof kind in
	# `roof_props` and not in `props` is asking for something it does not ask for, and one that
	# lists a kind with no model would draw a box on its roof.
	var disagreeing: Array = []
	var weightless: Array = []
	var unmodelled: Array = []
	for id in _district_ids():
		var spec := DistrictSpec.load_id(String(id))
		if spec.is_empty():
			continue
		var props: Array = []
		for value in spec.get("props", []):
			props.append(String(value))
		var stated: Dictionary = spec.get("roof_props", {})
		for kind in stated.keys():
			if not props.has(String(kind)):
				disagreeing.append("%s:%s" % [id, kind])
			if not Library.has_model(String(kind)):
				unmodelled.append("%s:%s" % [id, kind])
		for kind in PROPS:
			if props.has(kind) and int(stated.get(kind, 0)) <= 0:
				weightless.append("%s:%s" % [id, kind])
	check(disagreeing.is_empty(), "every roof kind a profile weights is one its props list names (%s)" % str(disagreeing))
	check(unmodelled.is_empty(), "every roof kind a profile names has a shipped model (%s)" % str(unmodelled))
	check(weightless.is_empty(), "every roof kind a profile lists carries a weight (%s)" % str(weightless))

	# 2. The treatments are distinct, and each one is geometry a player can read. Measured on a face
	# and a roof of the same size, so the difference between two kinds is the treatment and not the
	# building.
	var wall_shapes := {}
	for kind in WallKinds.kinds():
		var recorder := Recorder.new()
		var wall := Rect2(Vector2(10.0, 10.0), Vector2(9.0, 9.0))
		var added := WallKinds.dress(recorder, wall, 1, 12.0, Color(0.7, 0.6, 0.5), String(kind))
		var off_wall := 0
		var signature := ""
		for entry in recorder.details:
			var piece: Dictionary = entry
			var pos: Vector3 = piece["pos"]
			if absf(pos.x - wall.end.x) > 0.3:
				off_wall += 1
			signature += "%s" % str(piece["size"])
		check(added > 0 and recorder.details.size() == added,
			"%s: the treatment puts pieces on the wall (%d)" % [kind, added])
		check(off_wall == 0, "%s: every piece stands on the wall it belongs to (%d did not)" % [kind, off_wall])
		wall_shapes[signature] = true
	check(wall_shapes.size() >= 4,
		"the wall kinds are different treatments and not one repeated (%d distinct of %d)" % [
			wall_shapes.size(), WallKinds.kinds().size()])

	var roof_shapes := {}
	for kind in RoofKinds.kinds():
		var recorder := Recorder.new()
		var roof := Rect2(Vector2(10.0, 10.0), Vector2(9.0, 9.0))
		# A stair head is one building in N, so the kind is measured on a building that has one and
		# on one that does not: what the kind always adds is what is left.
		var with_head := RoofKinds.dress(recorder, roof, 12.0, Color(0.7, 0.6, 0.5), String(kind), 0)
		var bare := Recorder.new()
		var without_head := RoofKinds.dress(bare, roof, 12.0, Color(0.7, 0.6, 0.5), String(kind), 1)
		var outside := 0
		for entry in recorder.details:
			var piece: Dictionary = entry
			var pos: Vector3 = piece["pos"]
			if pos.y < 12.0 - 0.01 or pos.x < roof.position.x - 0.01 or pos.x > roof.end.x + 0.01 \
					or pos.z < roof.position.y - 0.01 or pos.z > roof.end.y + 0.01:
				outside += 1
		check(outside == 0, "%s: every piece stands on the deck inside the parapet (%d did not)" % [kind, outside])
		var signature := "%d|%d" % [with_head, without_head]
		roof_shapes[signature] = true
	check(roof_shapes.size() >= 3,
		"the roof kinds are different treatments and not one repeated (%d distinct of %d)" % [
			roof_shapes.size(), RoofKinds.kinds().size()])

	# 2b. Which way a prop points. The placement turns a piece about the vertical, so the piece's up
	# axis has to come back as the roof normal: a basis that tips it lays the tank on the deck, and
	# that reads as a tank on its side from any height above the roof. Position and count do not
	# catch it, which is why this is measured on the transform rather than on where the piece stands.
	for kind in RoofProps.KINDS:
		var recorder := Recorder.new()
		var counts := {}
		var weights := {}
		weights[kind] = 1
		RoofProps.place_building(recorder, Rect2(Vector2(10.0, 10.0), Vector2(9.0, 9.0)),
			[0, 1, 2, 3], 12.0, weights, 424242, counts)
		var tipped: Array = []
		var worst_tilt := 0.0
		for entry in recorder.props:
			var piece: Dictionary = entry
			var up: Vector3 = (piece["at"] as Transform3D).basis.y.normalized()
			var tilt := rad_to_deg(acos(clampf(up.dot(Vector3.UP), -1.0, 1.0)))
			worst_tilt = maxf(worst_tilt, tilt)
			if tilt > 2.0:
				tipped.append("%s at %s tipped %.1f deg" % [String(piece["kind"]),
					str((piece["at"] as Transform3D).origin), tilt])
		check(recorder.props.size() > 0,
			"%s: the roof places at least one piece to look at (%d)" % [kind, recorder.props.size()])
		check(tipped.is_empty(),
			"%s: every piece's up axis is the roof normal, within 2 degrees (%d tipped, worst %.2f deg)" % [
				kind, tipped.size(), worst_tilt])

	# 3. The whole point of the box, on the built world: each district's roofs carry the props its
	# own profile names, in its own proportion, and no others.
	BuildingDressing.record = true
	Chunk.record_all = true
	var roof_sets := {}
	var worst_off_roof := 0
	var worst_where := ""
	var thin := 0
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			check(false, "%s: the district spec loads" % id)
			continue
		var expected := RoofProps.weights_for(spec)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		BuildingDressing.reset()
		Chunk.recorded.clear()
		view.streamer.build_all_full()
		var drawn := _drawn(view)
		var wanted := _keys_sorted(expected)
		var got := _keys_sorted(drawn)
		check(not wanted.is_empty(), "%s: the profile asks for roof props (%s)" % [id, str(wanted)])
		check(got == wanted, "%s: its roofs carry exactly the props it asks for (%s drawn, %s asked)" % [
			id, str(got), str(wanted)])
		roof_sets[id] = got

		# Every building's own count, against PLAN 10.2.3's per-building range for that kind. A
		# building with one storey of wall above its shop has no room for two units and carries what
		# fits, which is a fact about the building and not a shortfall in the dressing.
		var buildings := BuildingDressing.records.size()
		var out_of_range: Array = []
		var unasked := 0
		for entry in BuildingDressing.records:
			var row: Dictionary = entry
			var counts: Dictionary = row.get("props", {})
			for kind in counts.keys():
				if not wanted.has(kind):
					unasked += 1
					continue
				var span: Vector2i = RoofProps.PLAN_COUNTS.get(kind, Vector2i(0, 0))
				var least := span.x
				if kind == "ac":
					least = mini(span.x, RoofProps.ac_room(float(row["height"])))
				var many := int(counts[kind])
				if many < least or many > span.y:
					out_of_range.append("%s %d of %d..%d" % [kind, many, least, span.y])
		check(buildings > 0, "%s: the build dressed %d buildings" % [id, buildings])
		check(unasked == 0, "%s: no building carries a kind its district never asked for (%d did)" % [id, unasked])
		check(out_of_range.is_empty(), "%s: every building's roof furniture is inside the plan's range (%s)" % [
			id, str(out_of_range.slice(0, 6))])

		# Where the pieces stand: a roof piece on a roof at that roof's own height, a wall unit on a
		# wall. Read off the props the chunks committed, so this is the built world and not a
		# prediction.
		var off_roof := 0
		var first_bad := ""
		for value in Chunk.recorded:
			var piece: Dictionary = value
			if String(piece.get("layer", "")) != "prop":
				continue
			var kind := String(piece.get("kind", ""))
			if not PROPS.has(kind):
				continue
			var pos: Vector3 = piece["pos"]
			var placed := false
			for entry in BuildingDressing.records:
				var row: Dictionary = entry
				var roof: Rect2 = row["roof_rect"]
				var height := float(row["height"])
				if pos.x < roof.position.x - ROOF_SLOP or pos.x > roof.end.x + ROOF_SLOP \
						or pos.z < roof.position.y - ROOF_SLOP or pos.z > roof.end.y + ROOF_SLOP:
					continue
				if kind == "ac":
					if pos.y > Facade.SHOPFRONT_H - 0.01 and pos.y < height:
						placed = true
						break
				elif absf(pos.y - height) < 0.05:
					placed = true
					break
			if not placed:
				off_roof += 1
				if first_bad.is_empty():
					first_bad = "%s at %s" % [kind, str(pos)]
		if off_roof > 0 and off_roof > worst_off_roof:
			worst_off_roof = off_roof
			worst_where = "%s: %s" % [id, first_bad]
		check(off_roof == 0, "%s: every roof prop stands on a roof and every wall unit on a wall (%d did not)" % [
			id, off_roof])

		# The walls and the roofs are the ones the district's archetype mix asks for. Two answers are
		# faults: a kind the mix asks for that no building wears, and a kind worn by more than a
		# handful of buildings that the mix never asked for. The handful is the lot builder's own
		# fallback - a corner where no weighted archetype fits takes one that is not its neighbour -
		# so it is counted rather than hidden.
		var want_walls := BuildingDressing.expected_wall_kinds(spec)
		var want_roofs := BuildingDressing.expected_roof_kinds(spec)
		var missing_walls := _missing(want_walls, BuildingDressing.wall_kinds_applied)
		var missing_roofs := _missing(want_roofs, BuildingDressing.roof_kinds_applied)
		var stray_walls := _stray(want_walls, BuildingDressing.wall_kinds_applied, buildings)
		var stray_roofs := _stray(want_roofs, BuildingDressing.roof_kinds_applied, buildings)
		check(missing_walls.is_empty(), "%s: every wall kind its archetype mix asks for is standing (%s missing)" % [
			id, str(missing_walls)])
		check(missing_roofs.is_empty(), "%s: every roof kind its archetype mix asks for is standing (%s missing)" % [
			id, str(missing_roofs)])
		check(stray_walls.is_empty(), "%s: no wall kind outside its archetype mix covers its buildings (%s)" % [
			id, str(stray_walls)])
		check(stray_roofs.is_empty(), "%s: no roof kind outside its archetype mix covers its buildings (%s)" % [
			id, str(stray_roofs)])
		if not missing_walls.is_empty() or not missing_roofs.is_empty():
			thin += 1
		print("      %s: %d buildings, walls %s, roofs %s, roof props %s" % [
			id, buildings, str(_keys_sorted(BuildingDressing.wall_kinds_applied)),
			str(_keys_sorted(BuildingDressing.roof_kinds_applied)), str(drawn)])
		view.queue_free()
		BuildingDressing.reset()
		Chunk.recorded.clear()
	check(worst_off_roof == 0, "no roof prop anywhere stands off its own roof (%d%s)" % [
		worst_off_roof, (", " + worst_where) if worst_where != "" else ""])

	# 4. Two districts are not dressed the same way. This is the whole item: before it, every roof in
	# the city carried the facade's one box and every district looked alike.
	var distinct := {}
	for id in roof_sets.keys():
		distinct[str(roof_sets[id])] = true
	check(distinct.size() >= 2, "the districts are not all dressed alike (%d distinct roof prop sets)" % distinct.size())
	check(roof_sets.get("el_marg", []).size() < roof_sets.get("downtown", []).size(),
		"El Marg carries fewer roof kinds than Downtown, because its profile names fewer (%s of %s)" % [
			str(roof_sets.get("el_marg", [])), str(roof_sets.get("downtown", []))])

	# 5. The check that fails when a district's roofs stop carrying its own props: the same district
	# with its roof kinds taken out of the data places none, and with them back places them again.
	var stripped := DistrictSpec.load_id("ain_shams")
	var bare_props: Array = []
	for value in stripped.get("props", []):
		if not PROPS.has(String(value)):
			bare_props.append(value)
	stripped["props"] = bare_props
	stripped["roof_props"] = {}
	check(RoofProps.weights_for(stripped).is_empty(),
		"a district whose props list names no roof kind asks for none (%s)" % str(RoofProps.weights_for(stripped)))
	var stripped_city := CityGenerator.generate(stripped, 555000111)
	var stripped_view := CityView.new()
	root.add_child(stripped_view)
	stripped_view.build(stripped_city)
	stripped_view.streamer.build_all_full()
	var stripped_drawn := _drawn(stripped_view)
	check(stripped_drawn.is_empty(),
		"and its roofs carry none of them (%s)" % str(stripped_drawn))
	stripped_view.queue_free()

	var restored := DistrictSpec.load_id("ain_shams")
	var restored_city := CityGenerator.generate(restored, 555000111)
	var restored_view := CityView.new()
	root.add_child(restored_view)
	restored_view.build(restored_city)
	restored_view.streamer.build_all_full()
	var restored_drawn := _drawn(restored_view)
	check(_keys_sorted(restored_drawn) == _keys_sorted(RoofProps.weights_for(restored)),
		"put the kinds back in the data and the roofs carry them again (%s)" % str(restored_drawn))
	restored_view.queue_free()

	BuildingDressing.record = false
	Chunk.record_all = false
	print("roof_dressing_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
