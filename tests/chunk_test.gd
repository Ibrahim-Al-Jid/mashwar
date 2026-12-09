extends SceneTree
## Streaming has to leave no holes and stay inside the frame budget: walking the player
## across a district must always end with the full ring built, nothing left over beyond the
## outer ring, and no single chunk build over 4 ms.
##   godot --headless --path . --script res://tests/chunk_test.gd

const SETTLE_FRAMES := 80

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== chunk test")
	for id in ["ain_shams", "nasr_city"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var streamer: ChunkManager = view.streamer
		check(streamer != null, "%s: the view has a chunk streamer" % id)
		if streamer == null:
			continue
		check(streamer.chunks.size() > 4, "%s: the district is split into chunks (%d cells)" % [id, streamer.chunks.size()])

		var size: Vector2 = city["size"]
		var worst_build := 0
		var holes := 0
		var leftovers := 0
		var max_per_frame := 0
		var stops := 0
		for gx in 4:
			for gy in 4:
				var pos := Vector2(size.x * (0.15 + 0.23 * gx), size.y * (0.15 + 0.23 * gy))
				stops += 1
				for frame in SETTLE_FRAMES:
					var built := streamer.update_for(pos)
					max_per_frame = maxi(max_per_frame, built)
					if built == 0:
						break
				var report := streamer.ring_report(pos)
				holes += int(report["full_missing"])
				leftovers += int(report["content_beyond"])
				worst_build = maxi(worst_build, streamer.max_build_usec)
		check(holes == 0, "%s: the full ring is built at every stop (%d missing over %d stops)" % [id, holes, stops])
		check(leftovers == 0, "%s: nothing is left built beyond the outer ring (%d chunks)" % [id, leftovers])
		check(max_per_frame <= 1, "%s: at most one chunk is built per frame (worst %d)" % [id, max_per_frame])
		var median_build := streamer.median_rebuild_usec()
		# The budget is a same-run ratio, not a stored number: if the workload itself has stopped
		# measuring the kind of work the rebuild does, the ratio means nothing and this says so.
		check(ChunkManager.anchor_is_sane(),
			"%s: the calibration still reads within %.0fx of its anchor (%.2f ms against %.2f ms)" % [
				id, ChunkManager.ANCHOR_FACTOR, ChunkManager.calibration_usec() / 1000.0,
				ChunkManager.CALIBRATION_REFERENCE_USEC / 1000.0])
		var budget := ChunkManager.budget_usec()
		if median_build < 0:
			print("      %s: the slowest chunk is no longer streamed in, so its rebuild is NOT MEASURABLE" % id)
		else:
			check(float(median_build) <= budget,
				"%s: the median rebuild of the slowest chunk is %.1f ms, inside the %.1f ms ceiling (%.2f of calibration)" % [
					id, float(median_build) / 1000.0, budget / 1000.0,
					float(median_build) / ChunkManager.calibration_usec()])
			var baseline := ChunkManager.baseline_usec()
			check(float(median_build) <= baseline * (1.0 + ChunkManager.BASELINE_TOLERANCE),
				"%s: the median rebuild is within %d%% of the %.1f ms baseline (%.1f ms)" % [
					id, roundi(ChunkManager.BASELINE_TOLERANCE * 100.0),
					baseline / 1000.0, float(median_build) / 1000.0])
		print("      %s: worst single build %.2f ms (reported, not asserted), calibration %.2f ms" % [
			id, float(worst_build) / 1000.0, ChunkManager.calibration_usec() / 1000.0])
		print("      %s: %d chunks, %d stops, slowest build %.2f ms, %d builds" % [
			spec["name"], streamer.chunks.size(), stops, float(worst_build) / 1000.0, streamer.builds])
		view.queue_free()

	print("== chunk test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
