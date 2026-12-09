class_name Coplanar
extends RefCounted
## Pairs of boxes that share a face plane and are exposed: two faces in the same plane with nothing
## between them shimmer in motion, and no amount of eye-checking a still frame finds them. A face is
## exposed when no third box crosses its plane over the same ground.

const CELL := 2.0


## Counts every coplanar pair and the exposed ones among them. `verbose` prints the first fourteen
## exposed pairs, which is how a blank panel or a slab gets named.
static func count(boxes: Array, verbose: bool = false) -> Dictionary:
	var grid := {}
	for i in boxes.size():
		var b: Dictionary = boxes[i]
		var size: Vector3 = b["size"]
		var pos: Vector3 = b["pos"]
		var lo := Vector3i(floori((pos.x - size.x * 0.5) / CELL), floori((pos.y - size.y * 0.5) / CELL), floori((pos.z - size.z * 0.5) / CELL))
		var hi := Vector3i(floori((pos.x + size.x * 0.5) / CELL), floori((pos.y + size.y * 0.5) / CELL), floori((pos.z + size.z * 0.5) / CELL))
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
				var cell_key := "%d|%d|%d" % [floori(centre.x / CELL), floori(centre.y / CELL), floori(centre.z / CELL)]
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
				if verbose and exposed <= 14:
					print("EXPOSED axis %d at %.3f: %s %s at %s  vs  %s %s at %s" % [axis, plane,
						String(p["layer"]), str(sa), str(pa), String(q["layer"]), str(sb), str(pb)])
	return {"pairs": pairs, "exposed": exposed}
