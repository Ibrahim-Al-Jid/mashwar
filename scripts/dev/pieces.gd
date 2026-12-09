extends SceneTree
## What a frame is actually made of. Two questions:
##   1. every piece near a named shop's frontage, so a slab nobody can name is identified;
##   2. every pair of boxes whose faces share a plane and are exposed, which is what shimmers in
##      motion. A face is exposed when no third box crosses its plane over the same ground.
##   godot --headless --path . --script res://scripts/dev/pieces.gd

const SHOP := "البركة"


func _initialize() -> void:
	Chunk.record_all = true
	Chunk.recorded.clear()
	Facade.boards.clear()
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()
	var boxes: Array = Chunk.recorded
	print("pieces recorded: %d" % boxes.size())
	var board := {}
	var names: Array = []
	for value in Facade.boards:
		var b: Dictionary = value
		names.append(String(b["name"]))
		if String(b["name"]).contains(SHOP):
			board = b
	print("boards: %d, first: %s" % [Facade.boards.size(), str(names.slice(0, 6))])
	if not board.is_empty():
		var side := int(board["side"])
		var frontage := float(board["frontage"])
		var at := float(board["at"])
		var line := float(String(board["line"]).split("|")[1])
		print("shop %s: side %d frontage %.2f at %.2f wall %.2f" % [String(board["name"]), side, frontage, at, line])
		for end in [at - frontage * 0.5, at + frontage * 0.5]:
			print("-- frontage end at %.2f" % float(end))
			for value in boxes:
				var b: Dictionary = value
				var pos: Vector3 = b["pos"]
				var along := pos.z if side < 2 else pos.x
				var across := pos.x if side < 2 else pos.z
				if absf(along - float(end)) > 2.5 or absf(across - line) > 3.0 or pos.y < 0.2:
					continue
				print("   %s %s at %s colour %s" % [String(b["layer"]), str(b["size"]), str(pos), str(b["colour"])])
	# The lot the sign hangs on and what is beyond each of its sides: gap, whether the rule calls
	# it a street side, and the neighbour's own rectangle.
	if not board.is_empty():
		var lot_key := String(board["lot"])
		for block in city["blocks"]:
			var lots: Array = block.get("lots", [])
			var analysis := Facade.block_analysis(lots)
			for i in lots.size():
				var lot: Rect2 = lots[i]
				if "%0.1f,%0.1f" % [lot.get_center().x, lot.get_center().y] != lot_key:
					continue
				print("-- lot %s of block %s" % [str(lot), str(block["rect"])])
				var row: Array = analysis["sides"][i]
				for side in 4:
					var e: Dictionary = row[side]
					var beyond := Facade._nearest_beyond(lot, lots, side)
					var other := str(lots[beyond]) if beyond >= 0 else "none"
					print("   side %d gap %.2f street %s beyond %s" % [side, float(e["gap"]),
						str(bool(e["street"])), other])
	# The dressing that ran on the walls either side of the slot beside the sign: what the rule decided
	# and what it actually built, so a blank panel can be answered with numbers.
	if not board.is_empty():
		print("-- dressing on the walls beside the slot")
		for value in Facade.facades:
			var f: Dictionary = value
			var lot_here := String(f["lot"])
			if lot_here != String(board["lot"]) and lot_here != "544.6,516.4":
				continue
			print("   lot %s side %d %s pieces %d windows %d ledges %d frontage %.2f height %.2f" % [
				lot_here, int(f["side"]), String(f["kind"]), int(f["pieces"]),
				int(f.get("windows", 0)), int(f.get("sills", 0)), float(f["frontage"]), float(f["height"])])
	# What occupies the patch in front of the greengrocer's right end: every piece whose extent
	# reaches that patch, whatever its centre is, so a building box is not missed for being large.
	if not board.is_empty():
		print("-- pieces reaching the patch in front of the right end")
		for value in boxes:
			var b: Dictionary = value
			var pos: Vector3 = b["pos"]
			var size: Vector3 = b["size"]
			if absf(pos.x - 537.4) > size.x * 0.5 + 1.0 or absf(pos.z - 527.9) > size.z * 0.5 + 1.0:
				continue
			if pos.y - size.y * 0.5 > 4.0 or pos.y + size.y * 0.5 < 0.5:
				continue
			print("   %s %s at %s colour %s" % [String(b["layer"]), str(size), str(pos), str(b["colour"])])
	var cell := 2.0
	var grid := {}
	for i in boxes.size():
		var b: Dictionary = boxes[i]
		var size: Vector3 = b["size"]
		var pos: Vector3 = b["pos"]
		var lo := Vector3i(floori((pos.x - size.x * 0.5) / cell), floori((pos.y - size.y * 0.5) / cell), floori((pos.z - size.z * 0.5) / cell))
		var hi := Vector3i(floori((pos.x + size.x * 0.5) / cell), floori((pos.y + size.y * 0.5) / cell), floori((pos.z + size.z * 0.5) / cell))
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				for cz in range(lo.z, hi.z + 1):
					var key := "%d|%d|%d" % [cx, cy, cz]
					if not grid.has(key):
						grid[key] = []
					grid[key].append(i)
	var planes := {}
	for i in boxes.size():
		var b: Dictionary = boxes[i]
		var size: Vector3 = b["size"]
		var pos: Vector3 = b["pos"]
		if pos.y < 1.0:
			continue
		for axis in 3:
			for dir in [-1.0, 1.0]:
				var plane := snappedf(float(pos[axis]) + dir * float(size[axis]) * 0.5, 0.001)
				var key := "%d|%.3f" % [axis, plane]
				if not planes.has(key):
					planes[key] = []
				planes[key].append({"i": i, "pos": pos, "size": size, "layer": String(b["layer"])})
	var pairs := 0
	var exposed := 0
	for key in planes:
		var group: Array = planes[key]
		if group.size() < 2 or group.size() > 6:
			continue
		var parts: PackedStringArray = String(key).split("|")
		var axis := int(String(parts[0]))
		var plane := float(parts[1])
		var a1 := (axis + 1) % 3
		var a2 := (axis + 2) % 3
		for x in group.size():
			for y in range(x + 1, group.size()):
				var p: Dictionary = group[x]
				var q: Dictionary = group[y]
				var pa: Vector3 = p["pos"]
				var pb: Vector3 = q["pos"]
				var sa: Vector3 = p["size"]
				var sb: Vector3 = q["size"]
				var ov1 := minf(pa[a1] + sa[a1] * 0.5, pb[a1] + sb[a1] * 0.5) - maxf(pa[a1] - sa[a1] * 0.5, pb[a1] - sb[a1] * 0.5)
				var ov2 := minf(pa[a2] + sa[a2] * 0.5, pb[a2] + sb[a2] * 0.5) - maxf(pa[a2] - sa[a2] * 0.5, pb[a2] - sb[a2] * 0.5)
				if ov1 < 0.05 or ov2 < 0.05:
					continue
				pairs += 1
				var centre := Vector3.ZERO
				centre[axis] = plane
				centre[a1] = (maxf(pa[a1] - sa[a1] * 0.5, pb[a1] - sb[a1] * 0.5) + minf(pa[a1] + sa[a1] * 0.5, pb[a1] + sb[a1] * 0.5)) * 0.5
				centre[a2] = (maxf(pa[a2] - sa[a2] * 0.5, pb[a2] - sb[a2] * 0.5) + minf(pa[a2] + sa[a2] * 0.5, pb[a2] + sb[a2] * 0.5)) * 0.5
				var covered := false
				var cell_key := "%d|%d|%d" % [floori(centre.x / cell), floori(centre.y / cell), floori(centre.z / cell)]
				if grid.has(cell_key):
					for index in grid[cell_key]:
						if index == int(p["i"]) or index == int(q["i"]):
							continue
						var third: Dictionary = boxes[index]
						var t_size: Vector3 = third["size"]
						var t_pos: Vector3 = third["pos"]
						if float(t_pos[axis]) - float(t_size[axis]) * 0.5 >= plane - 0.002 \
								or float(t_pos[axis]) + float(t_size[axis]) * 0.5 <= plane + 0.002:
							continue
						if absf(centre.x - t_pos.x) < t_size.x * 0.5 and absf(centre.y - t_pos.y) < t_size.y * 0.5 \
								and absf(centre.z - t_pos.z) < t_size.z * 0.5:
							covered = true
							break
				if covered:
					continue
				exposed += 1
				if exposed <= 14:
					print("EXPOSED axis %d at %.3f: %s %s at %s  vs  %s %s at %s" % [axis, plane,
						String(p["layer"]), str(sa), str(pa), String(q["layer"]), str(sb), str(pb)])
	print("coplanar pairs: %d, exposed: %d" % [pairs, exposed])
	quit(0)
