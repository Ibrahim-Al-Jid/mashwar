extends SceneTree
## The building's own dressing, measured on the built world. 3.8.
##
## The awning used to be a single box added to a building's detail layer, and a box is what a
## shopfront got on twenty-eight districts. It is a shipped model now, placed through the same
## props channel a water tank or a dish will use, so this checks the three things that can go wrong
## when a model replaces a box:
##
##   - the model is actually placed, on the frontages that carry an awning
##   - the box canopy is gone everywhere, not only where the eye happened to look
##   - what hangs over the pavement clears a pedestrian's head and stays over the pavement
##
##   godot --headless --path . --script res://tests/facade_dressing_test.gd

const SETTLE_FRAMES := 60
const DISTRICTS := ["downtown", "ain_shams", "helwan"]
## The colour the box canopy was drawn in, which nothing should carry now.
const CANOPY_COLOUR := Color(0.62, 0.30, 0.24)
const HEAD_CLEAR := 2.1

## Records what a facade hands it, so the awning's height and spacing are checked as data rather
## than read back out of a MultiMesh: under the headless renderer a MultiMesh's instance
## transforms read as zero, which is a fact about the renderer and not about the awning.
class Recorder:
	extends RefCounted
	var props: Array = []

	func add_prop(kind: String, at: Transform3D) -> void:
		props.append({"kind": kind, "transform": at})


var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== facade dressing test")
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var streamer: ChunkManager = view.streamer
		var size: Vector2 = city["size"]
		for frame in SETTLE_FRAMES:
			streamer.update_for(Vector2(size.x * 0.5, size.y * 0.5))
		var awnings := 0
		var lowest := INF
		var boxes_left := 0
		var over_road := 0
		for value in streamer.chunks.values():
			var chunk := value as Chunk
			if chunk == null or chunk.level != Chunk.LEVEL_FULL:
				continue
			for child in chunk.get_children():
				var multi := child as MultiMeshInstance3D
				if multi == null or multi.multimesh == null:
					continue
				var name := String(child.name)
				var count := multi.multimesh.instance_count
				if name.begins_with("Prop_awning_"):
					awnings += count
				elif name == "Detail":
					for i in count:
						var colour := multi.multimesh.get_instance_color(i)
						if absf(colour.r - CANOPY_COLOUR.r) < 0.02 \
								and absf(colour.g - CANOPY_COLOUR.g) < 0.02 \
								and absf(colour.b - CANOPY_COLOUR.b) < 0.02:
							boxes_left += 1
		check(awnings > 0, "%s: the shopfronts carry the awning model (%d placed)" % [id, awnings])
		check(boxes_left == 0, "%s: no box canopy is drawn anywhere (%d left)" % [id, boxes_left])
		print("      %s: %d awning instances in the ring" % [id, awnings])
		view.queue_free()

	# The awning's own numbers, as the facade hands them over: a run of 2.4 m awnings over the
	# frontage, every one of them above head height and on the wall it belongs to.
	for face_len in [2.0, 5.0, 9.0]:
		var recorder := Recorder.new()
		var face := Vector3(10.0, 0.0, 0.0)
		var outward := Vector3(1.0, 0.0, 0.0)
		var along := Vector3(0.0, 0.0, 1.0)
		var placed := Facade._add_awnings(recorder, face, outward, along, face_len)
		var wanted := maxi(1, int(round(face_len * 0.8 / 2.4)))
		check(placed == wanted and recorder.props.size() == wanted,
			"a %.1f m frontage gets %d awnings, not a stretched one (%d placed)" % [
				face_len, wanted, recorder.props.size()])
		var lowest := INF
		var spread := 0.0
		var off_wall := 0
		for entry in recorder.props:
			var at: Transform3D = entry["transform"]
			lowest = minf(lowest, at.origin.y)
			spread = maxf(spread, absf(at.origin.z - face.z))
			if absf(at.origin.x - face.x) > 0.6:
				off_wall += 1
		check(lowest >= HEAD_CLEAR, "a %.1f m frontage's awnings clear head height (lowest %.2f m)" % [
			face_len, lowest])
		check(off_wall == 0, "every awning hangs off the wall it belongs to (%d did not)" % off_wall)
		check(spread <= face_len * 0.5 + 0.01, "the run stays on its own frontage (%.2f m either side)" % spread)

	print("facade_dressing_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
