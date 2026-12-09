extends SceneTree
## Two answers, from data: are the block lots in world coordinates, and does the road graph put a
## node inside a building footprint.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/lots_diag.gd

const WARMUP := 30


func _initialize() -> void:
	await process_frame
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var city: Dictionary = game.city
	var blocks: Array = city["blocks"]
	var graph: CityGraph = city["graph"]

	# Are the lots inside their block's own rectangle? True for every block means world coordinates;
	# true for none means block-local, which would put every lot at the same place.
	var inside := 0
	var total := 0
	for block in blocks:
		var rect: Rect2 = block["rect"]
		for value in block.get("lots", []):
			var lot: Rect2 = value
			total += 1
			if rect.grow(0.5).encloses(lot):
				inside += 1
	print("[lots] %d lots, %d of them inside their own block's rect (world coordinates if that is all of them)" % [inside, total])
	for block in blocks:
		var rect: Rect2 = block["rect"]
		var lots: Array = block.get("lots", [])
		if not lots.is_empty():
			print("[lots] example: block rect %s, first lot %s" % [rect, lots[0]])
			break

	# Does the graph put a node inside a building lot?
	var hits: Array[String] = []
	var nodes := 0
	for node in graph.nodes:
		var pos: Vector2 = node["pos"]
		nodes += 1
		for block in blocks:
			var found := false
			for value in block.get("lots", []):
				var lot: Rect2 = value
				if lot.has_point(pos):
					hits.append("%s in lot %s (block rect %s)" % [pos, lot, block["rect"]])
					found = true
					break
			if found:
				break
	print("[lots] %d road nodes, %d of them inside a building lot" % [nodes, hits.size()])
	for i in mini(hits.size(), 6):
		print("[lots]   %s" % hits[i])
	quit(0)
