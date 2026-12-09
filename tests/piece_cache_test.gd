extends SceneTree
## A chunk is rebuilt from scratch every time it streams back in, so a building's pieces are kept
## and replayed instead. That is only safe if a replayed building is the same building: this builds
## each district twice, once cold and once from the cache, and fails if any block's pieces differ,
## or if the second build had to decide a single building again.
##   godot --headless --path . --script res://tests/piece_cache_test.gd

const DISTRICTS := ["nasr_city", "ain_shams"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


## Every built chunk's piece hash, keyed by cell.
func _build(id: String) -> Dictionary:
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()
	var out := {}
	for cell in view.streamer.chunks:
		var chunk: Chunk = view.streamer.chunks[cell]
		out[str(cell)] = chunk.last_signature
	view.queue_free()
	return out


func _initialize() -> void:
	print("== piece cache test")
	Chunk.record_signature = true
	for id in DISTRICTS:
		PieceCache.clear()
		var first := _build(id)
		var misses_first := PieceCache.misses
		check(first.size() > 0, "%s: the district builds (%d chunks)" % [id, first.size()])
		check(PieceCache.hits == 0, "%s: the first build misses the cache everywhere (%d misses, %d hits)" % [id, misses_first, PieceCache.hits])
		var second := _build(id)
		check(PieceCache.misses == misses_first,
			"%s: the second build decides no building again (%d new misses)" % [id, PieceCache.misses - misses_first])
		check(PieceCache.hits > 0, "%s: the cache served %d buildings" % [id, PieceCache.hits])
		var differ: Array = []
		for cell in first:
			if String(second.get(cell, "")) != String(first[cell]):
				differ.append(cell)
		check(differ.is_empty(),
			"%s: every block rebuilt from the cache is identical to a fresh build (%d of %d differ)" % [
				id, differ.size(), first.size()])
	print("== piece cache test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
