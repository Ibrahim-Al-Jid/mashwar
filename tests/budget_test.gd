extends SceneTree
## The budgets in PLAN 12, measured on the world that exists.
##
## A chunk is one MultiMesh, so its draw calls are its surfaces and its triangles are its
## instances times twelve. This builds every chunk of all seven districts, adds up the worst
## ring a player can stand in, and fails the suite when anything is over budget. The fix is
## always the geometry, never the number.
##   godot --headless --path . --script res://tests/budget_test.gd

const BUDGET := {
	"draw_calls": 48,
	"triangles": 120000,
	"instances": 6000,
	"mesh_bytes": 3 * 1024 * 1024,
}
const FRAME_BUDGET := {"draw_calls": 220, "triangles": 800000}
## The ceiling the dressing work is not allowed to cross without someone deciding to. The frame
## budget is what the hardware can draw; this is the number left for the rest of phase 3, so the
## next piece of detail cannot quietly eat it. The measured value is printed every run.
const RING_CEILING := 700000
## What the ring measured when the flanks landed. The ceiling is what the frame cannot cross; this
## is what the build is expected to cost, and a change that spends more than RING_TOLERANCE over it
## fails while the absolute number is still legal, so creep shows up as a ratio. D-033.
const RING_BASELINE := 478000
const RING_TOLERANCE := 0.15
const METRO_TRIANGLE_BUDGET := 160000
const DISTRICTS := ["ain_shams", "nasr_city", "heliopolis", "matariya", "shubra", "downtown", "el_marg"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== budget test")
	var all_full: Array = []
	var all_blockout: Array = []
	var worst := {"triangles": 0, "name": ""}
	var metro_worst := 0
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			check(false, "%s: the district spec loads" % id)
			continue
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var built := view.streamer.build_all_full()
		var over := 0
		var district_worst := 0
		var draw_worst := 0
		var instances := 0
		for chunk in view.streamer.chunks.values():
			var stats: Dictionary = (chunk as Chunk).stats()
			instances += int(stats["instances"])
			district_worst = maxi(district_worst, int(stats["triangles"]))
			draw_worst = maxi(draw_worst, int(stats["draw_calls"]))
			all_full.append({"district": id, "triangles": int(stats["triangles"]),
				"draw_calls": int(stats["draw_calls"]), "instances": int(stats["instances"]),
				"mesh_bytes": int(stats["mesh_bytes"])})
			if int(stats["draw_calls"]) > int(BUDGET["draw_calls"]) \
					or int(stats["triangles"]) > int(BUDGET["triangles"]) \
					or int(stats["instances"]) > int(BUDGET["instances"]) \
					or int(stats["mesh_bytes"]) > int(BUDGET["mesh_bytes"]):
				over += 1
				if int(stats["triangles"]) > int(worst["triangles"]):
					worst = {"triangles": int(stats["triangles"]),
						"name": "%s chunk %s" % [id, str((chunk as Chunk).coord)]}
		if district_worst > int(worst["triangles"]):
			worst = {"triangles": district_worst, "name": "%s heaviest chunk" % id}
		# The blockout ring: what the same chunk costs at low detail.
		var blockout := Chunk.new()
		root.add_child(blockout)
		blockout.setup(Vector2i.ZERO, city["blocks"])
		blockout.build_blockout(view)
		all_blockout.append(blockout.stats())
		blockout.queue_free()

		var metro := 0
		for child in view.get_children():
			if child is MultiMeshInstance3D and String(child.name) == "Metro":
				metro = (child as MultiMeshInstance3D).multimesh.instance_count * 12
		metro_worst = maxi(metro_worst, metro)
		check(over == 0, "%s: %d chunks built, %d over budget, heaviest %d triangles, most draw calls %d, metro %d triangles"
			% [id, built, over, district_worst, draw_worst, metro])
		view.queue_free()

	check(metro_worst <= METRO_TRIANGLE_BUDGET,
		"the metro layer stays inside its own budget (%d of %d triangles)" % [metro_worst, METRO_TRIANGLE_BUDGET])

	# The worst ring a player can stand in: nine full chunks and sixteen blockout ones.
	all_full.sort_custom(func(a, b): return int(a["triangles"]) > int(b["triangles"]))
	var ring_draw := 0
	var ring_triangles := 0
	for i in mini(9, all_full.size()):
		ring_draw += int(all_full[i]["draw_calls"])
		ring_triangles += int(all_full[i]["triangles"])
	for i in mini(16, all_blockout.size()):
		ring_draw += int((all_blockout[i] as Dictionary)["draw_calls"])
		ring_triangles += int((all_blockout[i] as Dictionary)["triangles"])
	# The metro, the ground plane and the job markers are drawn on top of the ring.
	ring_draw += 6
	ring_triangles += metro_worst
	check(ring_draw <= int(FRAME_BUDGET["draw_calls"]),
		"the worst ring is inside the frame draw call budget (%d of %d)" % [ring_draw, int(FRAME_BUDGET["draw_calls"])])
	check(ring_triangles <= int(FRAME_BUDGET["triangles"]),
		"the worst ring is inside the frame triangle budget (%d of %d)" % [ring_triangles, int(FRAME_BUDGET["triangles"])])

	check(ring_triangles <= RING_CEILING,
		"the worst ring is under the dressing ceiling (%d of %d triangles)" % [ring_triangles, RING_CEILING])
	check(float(ring_triangles) <= float(RING_BASELINE) * (1.0 + RING_TOLERANCE),
		"the worst ring is within %d%% of the %d triangle baseline (%d triangles)" % [
			roundi(RING_TOLERANCE * 100.0), RING_BASELINE, ring_triangles])
	print("      %d chunks measured across %d districts" % [all_full.size(), DISTRICTS.size()])
	print("== budget test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
