extends SceneTree
## The shop names have to be readable on the street and bounded in cost. Every street-facing
## frontage records a board with a name from `data/shop_names.json`, the pool shows only the
## nearest names and never more than its cap, and walking to another corner shows a different set.
##   godot --headless --path . --script res://tests/signs_test.gd

const SETTLE_FRAMES := 60

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== signs test")
	for id in ["ain_shams", "nasr_city"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var streamer: ChunkManager = view.streamer
		check(view.signs != null, "%s: the view owns a sign pool" % id)
		if streamer == null or view.signs == null:
			continue
		var size: Vector2 = city["size"]
		var here := Vector2(size.x * 0.5, size.y * 0.5)
		for frame in SETTLE_FRAMES:
			streamer.update_for(here)

		var full := 0
		var boards := 0
		var unnamed := 0
		var nearest := INF
		var in_range := 0
		var centre := Vector3(here.x, 1.0, here.y)
		for value in streamer.chunks.values():
			var chunk := value as Chunk
			if chunk == null or chunk.level != Chunk.LEVEL_FULL:
				continue
			full += 1
			boards += chunk.sign_count()
			for entry_value in chunk.signs():
				var entry: Dictionary = entry_value
				var anchor: Transform3D = entry["anchor"]
				if Facade.shop_name(int(entry["index"])) == "":
					unnamed += 1
				var distance := (chunk.transform * anchor.origin).distance_to(centre)
				nearest = minf(nearest, distance)
				if distance <= ShopSigns.RANGE:
					in_range += 1
		check(full > 0, "%s: the full-detail ring is built (%d chunks)" % [id, full])
		check(boards > 0, "%s: the ring carries name boards (%d)" % [id, boards])
		check(unnamed == 0, "%s: every board carries a name (%d without)" % [id, unnamed])

		var shown := view.signs.update_from(centre, streamer.chunks)
		check(shown > 0, "%s: names are showing where the player stands (%d)" % [id, shown])
		check(shown <= ShopSigns.MAX_VISIBLE, "%s: the pool holds its cap (%d of %d)" % [id, shown, ShopSigns.MAX_VISIBLE])
		check(shown == mini(ShopSigns.MAX_VISIBLE, in_range), "%s: the pool fills with every board in range (%d of %d in range)" % [id, shown, in_range])

		var texts: Array = view.signs.texts()
		check(texts.size() == shown, "%s: one name per shown board" % id)
		var both_scripts := 0
		for text in texts:
			if String(text).contains("\n"):
				both_scripts += 1
		check(both_scripts == texts.size(), "%s: every shown name carries the Arabic and the Latin line" % id)

		var shown_nearest := INF
		for point_value in view.signs.shown_positions():
			var point: Vector3 = point_value
			shown_nearest = minf(shown_nearest, point.distance_to(centre))
		check(absf(shown_nearest - nearest) < 0.01, "%s: the pool starts at the nearest board (%.2f m)" % [id, shown_nearest])

		var before := view.signs.refreshes
		view.signs.update_from(centre, streamer.chunks)
		check(view.signs.refreshes == before, "%s: a still player does not rebuild the pool" % id)

		# The cap itself, measured where it would bind: the position in this district with the most
		# boards in range. "40 visible maximum" is a pool size that doubles as a cap, so the number
		# that matters is the demand against it, and the pool must hold exactly the cap when the
		# demand is over and exactly the demand when it is under.
		var busiest := Vector3(centre.x, 1.0, centre.y)
		var most := 0
		var graph: CityGraph = city["graph"]
		for node in graph.nodes:
			var node_id := int(node["id"])
			var point: Vector3 = Vector3(graph.node_pos(node_id).x, 1.0, graph.node_pos(node_id).y)
			var demand := 0
			for value in streamer.chunks.values():
				var chunk := value as Chunk
				if chunk == null or chunk.level != Chunk.LEVEL_FULL:
					continue
				for entry_value in chunk.signs():
					var entry: Dictionary = entry_value
					if (chunk.transform * (entry["anchor"] as Transform3D).origin).distance_to(point) <= ShopSigns.RANGE:
						demand += 1
			if demand > most:
				most = demand
				busiest = Vector3(graph.node_pos(node_id).x, 1.0, graph.node_pos(node_id).y)
		var at_busiest := view.signs.update_from(busiest, streamer.chunks)
		check(at_busiest == mini(ShopSigns.MAX_VISIBLE, most),
			"%s: the busiest corner shows the cap or the demand, whichever is smaller (%d shown, %d in range, cap %d)" % [
				id, at_busiest, most, ShopSigns.MAX_VISIBLE])
		var labels_visible := 0
		var stale := 0
		for child in view.signs.get_children():
			var label := child as Label3D
			if label == null:
				continue
			if label.visible:
				labels_visible += 1
				if label.text == "":
					stale += 1
			elif label.text != "":
				stale += 1
		check(labels_visible == at_busiest,
			"%s: the render path shows exactly the names it says it does (%d labels, %d counted)" % [
				id, labels_visible, at_busiest])
		check(stale == 0, "%s: a label outside the pool keeps no name on a board (%d stale)" % [id, stale])
		print("      %s: demand peaks at %d boards in range, cap %d, %d shown at the busiest corner" % [
			id, most, ShopSigns.MAX_VISIBLE, at_busiest])

		var away := Vector2(size.x * 0.18, size.y * 0.82)
		for frame in SETTLE_FRAMES:
			streamer.update_for(away)
		var moved := view.signs.update_from(Vector3(away.x, 1.0, away.y), streamer.chunks)
		check(moved > 0, "%s: names are showing at the far corner too (%d)" % [id, moved])
		check(view.signs.refreshes > before, "%s: moving the player moves the names" % id)
		view.queue_free()

	print("== signs test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
