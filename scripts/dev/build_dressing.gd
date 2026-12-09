extends SceneTree
## Builds the dressing the districts name and no model answered: an awning, a split-unit air
## conditioner, a roof water tank, a crate, a palm and a satellite dish. 3.8.
##
##   godot --headless --path . --script res://scripts/dev/build_dressing.gd
##
## The district profiles have named these kinds since the first district was authored, and every one
## of them has drawn as a block-out box because `PropLibrary` had no model for it. The six here are
## the ones the data asks for most: awning 28 districts, ac 28, satellite 26, crate 26, water_tank
## 25, palm 18. Each is built from primitives with flat colours, in this repo's own geometry, so the
## credit is MIT, and each sits well under the 2,000-triangle ceiling for a prop the player walks
## past.
##
## Conventions the gate measures, from `scripts/import/asset_rules.gd`: one unit is one metre, the
## lowest point sits on y = 0, and the footprint is centred on x and z. So an awning's lowest point
## is the bottom of its valance and the caller hangs it on the wall at the height it wants, and a
## palm's lowest point is the ground it stands in.

const OUT := "res://assets/models/props"

const CANVAS := Color(0.62, 0.31, 0.22)
## How many bands a striped awning's canvas is cut into, and how dark the alternate bands are.
## Both are multipliers on white, because the canvas takes its colour from the instance.
const AWNING_BANDS := 8
const AWNING_BAND_SHADE := 0.55
const CANVAS_PALE := Color(0.80, 0.72, 0.58)
const GALVANISED := Color(0.56, 0.57, 0.58)
const CASING := Color(0.78, 0.78, 0.73)
const GRILLE := Color(0.44, 0.45, 0.45)
const TANK_PLASTIC := Color(0.17, 0.19, 0.24)
const TANK_LID := Color(0.32, 0.34, 0.38)
const WOOD := Color(0.55, 0.40, 0.24)
const WOOD_DARK := Color(0.40, 0.29, 0.17)
const TRUNK := Color(0.42, 0.34, 0.24)
const FROND := Color(0.24, 0.40, 0.20)
const FROND_DRY := Color(0.38, 0.40, 0.20)
const DISH := Color(0.80, 0.80, 0.78)
const HOARDING := Color(0.86, 0.84, 0.76)
const HOARDING_INK := Color(0.30, 0.22, 0.20)
const TEAK := Color(0.34, 0.24, 0.18)
const CAFE_CLOTH := Color(0.72, 0.66, 0.52)
const STALL_CANVAS := Color(0.30, 0.44, 0.42)
const LEAF := Color(0.22, 0.38, 0.19)
const LEAF_PALE := Color(0.34, 0.46, 0.22)
const BRICK := Color(0.56, 0.28, 0.20)
const BRICK_PALE := Color(0.62, 0.34, 0.24)
const STEEL := Color(0.50, 0.52, 0.54)
const IRON_DARK := Color(0.20, 0.21, 0.22)
const BENCH_TOP := Color(0.44, 0.32, 0.20)
## The cart's own timber, paler than a bench top so the bed, the rails and the wheels read apart at
## the distance a player sees them from.
const CART_WOOD := Color(0.62, 0.46, 0.28)
const TOOL_STEEL := Color(0.42, 0.44, 0.46)
const SIGN_BOARD := Color(0.86, 0.83, 0.74)
const SIGN_EDGE := Color(0.28, 0.26, 0.24)
const LINEN := [Color(0.90, 0.90, 0.86), Color(0.72, 0.26, 0.28), Color(0.30, 0.44, 0.62)]
const SACK := Color(0.62, 0.56, 0.42)
## The one bright thing on a workshop's pavement: an abrasive wheel and a toolbox, pale enough to
## catch the sun from across the street.
const BRIGHT := Color(0.86, 0.84, 0.76)


func _initialize() -> void:
	_save("awning_01", _awning(false))
	_save("awning_02", _awning(true))
	_save("ac_unit_01", _ac_unit())
	_save("roof_tank_01", _roof_tank())
	_save("crate_01", _crate())
	_save("palm_01", _palm())
	_save("satellite_dish_01", _satellite())
	_save("billboard_01", _billboard())
	_save("cafe_furniture_01", _cafe())
	_save("market_stall_01", _stall())
	_save("hedge_01", _hedge())
	_save("tree_01", _tree())
	_save("brick_pile_01", _brick_pile())
	_save("hand_cart_01", _hand_cart())
	_save("workshop_01", _workshop())
	_save("shop_sign_01", _shop_sign())
	_save("laundry_01", _laundry())
	_save("donkey_cart_01", _donkey_cart())
	quit(0)


## 2.4 m along the frontage, 1.1 m out from the wall, dropping 0.45 m from the wall to the valance.
## The canvas slopes down and out, two arms carry it back to the wall, and the valance hangs from the
## front edge so the awning reads from below as well as from across the street.
func _awning(striped: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "awning_02" if striped else "awning_01"
	var along := 2.4
	var project := 1.1
	# The front edge of the canvas, measured up from the bottom of the valance: the model's lowest
	# point is y = 0, so the caller hangs the awning at the height of its valance's underside.
	var low_edge := 0.26
	# The canvas: its front edge sits low and its wall edge high, which is how it sheds rain.
	var slope := 0.40
	# The canvas is white and takes its colour from the instance: a street of awnings is not one
	# canvas, and a shop's colour is a property of the shop, not of the model. The striped variant
	# is the same canopy in bands, so a tint gives stripes in that shop's own colour rather than a
	# second set of materials.
	var bands := AWNING_BANDS if striped else 1
	var band := along / float(bands)
	var tilt := rad_to_deg(atan2(slope, project))
	for i in bands:
		var shade := 1.0 if (i % 2) == 0 else AWNING_BAND_SHADE
		var canvas := _box(Vector3(band, 0.035, project * 1.02),
			Color(shade, shade, shade), "canvas_%d" % i)
		canvas.position = Vector3(-along * 0.5 + band * (float(i) + 0.5), low_edge + slope * 0.5, 0.0)
		canvas.rotation_degrees = Vector3(tilt, 0.0, 0.0)
		root.add_child(canvas)
		# The valance: a straight drop off the front edge, which is the part a pedestrian sees.
		# The valance takes the canvas's own shade: a model may carry four materials, and a fifth
		# shade for the drop would spend one on a colour nobody can tell from its neighbour.
		_add(root, _box_mesh(Vector3(band, 0.26, 0.03), Color(shade, shade, shade)),
			Vector3(-along * 0.5 + band * (float(i) + 0.5), low_edge - 0.13, project * 0.5),
			"valance_%d" % i)
	# Two arms from the front corners back to the wall, so the canvas is not floating.
	for side in [-1.0, 1.0]:
		var arm := _box(Vector3(0.05, 0.05, project), GALVANISED,
			"arm_%s" % ("l" if side < 0 else "r"))
		arm.position = Vector3(along * 0.5 * side * 0.94, low_edge + slope * 0.5, 0.0)
		arm.rotation_degrees = Vector3(tilt, 0.0, 0.0)
		root.add_child(arm)
	return root


## A split unit's outdoor box on its wall bracket: 0.85 m wide, 0.60 m tall, 0.32 m deep, with the
## louvres on the front face and the bracket's feet on y = 0.
func _ac_unit() -> Node3D:
	var root := Node3D.new()
	root.name = "ac_unit_01"
	var width := 0.85
	var height := 0.60
	var depth := 0.32
	_add(root, _box_mesh(Vector3(width, height, depth), CASING),
		Vector3(0.0, 0.14 + height * 0.5, 0.0), "casing")
	# The fan grille: a shallow disc in the middle of the front face, where the eye looks for it.
	_cylinder(root, 0.20, 0.03, Vector3(-width * 0.16, 0.14 + height * 0.5, depth * 0.5), 12,
		GRILLE, "grille", Vector3(90, 0, 0))
	# Three louvre slats across the rest of the face.
	for i in 3:
		_add(root, _box_mesh(Vector3(width * 0.34, 0.05, 0.02), GRILLE),
			Vector3(width * 0.24, 0.14 + height * 0.32 + float(i) * 0.13, depth * 0.5 + 0.01),
			"louvre_%d" % i)
	# The bracket: two feet and a cross bar, the lowest point of the model.
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.05, 0.14, depth * 0.9), GALVANISED),
			Vector3(width * 0.34 * side, 0.07, 0.0), "foot_%s" % ("l" if side < 0 else "r"))
	return root


## A roof water tank as Cairo has them: a dark polyethylene cylinder on four legs, a lid and a pipe
## down from the bottom. 1.0 m across, 1.05 m tall on a 0.30 m stand.
func _roof_tank() -> Node3D:
	var root := Node3D.new()
	root.name = "roof_tank_01"
	var radius := 0.50
	var body := 1.05
	var stand := 0.30
	for side_x in [-1.0, 1.0]:
		for side_z in [-1.0, 1.0]:
			_add(root, _box_mesh(Vector3(0.06, stand, 0.06), GALVANISED),
				Vector3(radius * 0.62 * side_x, stand * 0.5, radius * 0.62 * side_z),
				"leg_%s%s" % ["l" if side_x < 0 else "r", "b" if side_z < 0 else "f"])
	_cylinder(root, radius, body, Vector3(0.0, stand + body * 0.5, 0.0), 14, TANK_PLASTIC, "body")
	_cylinder(root, radius * 0.55, 0.07, Vector3(0.0, stand + body + 0.035, 0.0), 14, TANK_LID, "lid")
	# The pipe down the side, and the stand's cross brace, so it is not a can on stilts.
	_cylinder(root, 0.035, stand + 0.25, Vector3(radius * 0.9, (stand + 0.25) * 0.5, 0.0), 8,
		GALVANISED, "pipe")
	return root


## A 0.62 m wooden crate: posts at the corners, two slats a side with a gap between them, and a
## solid floor. What a grocer stacks outside the shop.
func _crate() -> Node3D:
	var root := Node3D.new()
	root.name = "crate_01"
	var side := 0.62
	var post := 0.05
	var slat_h := 0.16
	_add(root, _box_mesh(Vector3(side, 0.03, side), WOOD_DARK), Vector3(0.0, 0.015, 0.0), "floor")
	for side_x in [-1.0, 1.0]:
		for side_z in [-1.0, 1.0]:
			_add(root, _box_mesh(Vector3(post, side, post), WOOD),
				Vector3((side * 0.5 - post * 0.5) * side_x, side * 0.5,
					(side * 0.5 - post * 0.5) * side_z),
				"post_%s%s" % ["l" if side_x < 0 else "r", "b" if side_z < 0 else "f"])
	for level in [0.20, 0.44]:
		for face in 4:
			var size := Vector3(side, slat_h, 0.025) if face < 2 else Vector3(0.025, slat_h, side)
			var at := Vector3(0.0, level, (side * 0.5 - 0.0125) * (-1.0 if face == 0 else 1.0)) \
				if face < 2 else \
				Vector3((side * 0.5 - 0.0125) * (-1.0 if face == 2 else 1.0), level, 0.0)
			_add(root, _box_mesh(size, WOOD), at, "slat_%d_%d" % [level * 100, face])
	return root


## A date palm: 4.2 m of tapered trunk and eight fronds, dry ones hanging and green ones arching.
## 5.8 m to the top of the crown, inside the 8 m prop band.
func _palm() -> Node3D:
	var root := Node3D.new()
	root.name = "palm_01"
	var trunk_h := 4.2
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.13
	trunk.bottom_radius = 0.20
	trunk.height = trunk_h
	trunk.radial_segments = 10
	trunk.rings = 1
	trunk.material = _mat(TRUNK)
	_add(root, trunk, Vector3(0.0, trunk_h * 0.5, 0.0), "trunk")
	# The crown: eight fronds, six arching green and two dry ones hanging, at the trunk's top.
	for i in 8:
		var dry := i >= 6
		var yaw := 45.0 * float(i)
		var frond := _box(Vector3(0.10, 0.03, 1.55), FROND_DRY if dry else FROND,
			"frond_%d" % i)
		var pitch := -38.0 if dry else -14.0
		frond.position = Vector3(0.0, trunk_h + 0.30, 0.0)
		frond.rotation_degrees = Vector3(pitch, yaw, 0.0)
		# Push the frond out from the crown so its root sits at the trunk's top rather than at its
		# own centre, which is what makes a palm read as a palm.
		frond.position += Vector3(sin(deg_to_rad(yaw)), 0.0, cos(deg_to_rad(yaw))) * 0.72
		root.add_child(frond)
	_add(root, _box_mesh(Vector3(0.34, 0.26, 0.34), TRUNK), Vector3(0.0, trunk_h + 0.06, 0.0),
		"crown")
	return root


## A satellite dish on its bracket: a 0.60 m dish tilted up, a short arm and a foot. The one piece
## of roof furniture almost every block in the city carries.
func _satellite() -> Node3D:
	var root := Node3D.new()
	root.name = "satellite_dish_01"
	_cylinder(root, 0.06, 0.42, Vector3(0.0, 0.21, 0.0), 8, GALVANISED, "mast")
	var dish := CylinderMesh.new()
	dish.top_radius = 0.30
	dish.bottom_radius = 0.05
	dish.height = 0.09
	dish.radial_segments = 12
	dish.rings = 1
	dish.material = _mat(DISH)
	var instance := MeshInstance3D.new()
	instance.name = "dish"
	instance.mesh = dish
	instance.position = Vector3(0.0, 0.44, 0.06)
	instance.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
	root.add_child(instance)
	_add(root, _box_mesh(Vector3(0.16, 0.03, 0.16), GALVANISED), Vector3(0.0, 0.015, 0.0), "foot")
	return root


## A hoarding on two posts: a 6.0 x 3.0 m panel whose lowest edge is above head height, so the
## pavement under it stays walkable. The panel is a plain face, because the poster on it is a
## texture the sign work adds rather than geometry this builder should invent.
func _billboard() -> Node3D:
	var root := Node3D.new()
	root.name = "billboard_01"
	var width := 6.0
	var panel_h := 3.0
	var post := 2.6
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.16, post, 0.16), STEEL),
			Vector3(width * 0.32 * side, post * 0.5, 0.0), "post_%s" % ("l" if side < 0 else "r"))
	_add(root, _box_mesh(Vector3(width, panel_h, 0.10), HOARDING),
		Vector3(0.0, post + panel_h * 0.5, 0.0), "panel")
	# The frame's own edge, so the panel reads as a board in a frame rather than a floating slab.
	for edge in [0.0, 1.0]:
		_add(root, _box_mesh(Vector3(width + 0.10, 0.08, 0.14), HOARDING_INK),
			Vector3(0.0, post + panel_h * edge, 0.0), "rail_%d" % int(edge))
	# A walkway's worth of clearance under the panel, and a strut back to each post.
	_add(root, _box_mesh(Vector3(width * 0.9, 0.06, 0.06), STEEL),
		Vector3(0.0, post + 0.1, -0.35), "brace")
	return root


## A pavement cafe's table and two chairs: a 0.70 m round top on a pedestal, a cloth over it and
## two bentwood chairs facing each other. 1.40 m square of pavement in all.
func _cafe() -> Node3D:
	var root := Node3D.new()
	root.name = "cafe_furniture_01"
	_cylinder(root, 0.35, 0.035, Vector3(0.0, 0.74, 0.0), 12, CAFE_CLOTH, "top")
	_cylinder(root, 0.05, 0.70, Vector3(0.0, 0.37, 0.0), 8, STEEL, "pedestal")
	_cylinder(root, 0.22, 0.03, Vector3(0.0, 0.015, 0.0), 10, STEEL, "foot")
	for side in [-1.0, 1.0]:
		var at := Vector3(0.0, 0.0, 0.52 * side)
		_add(root, _box_mesh(Vector3(0.42, 0.04, 0.42), TEAK), at + Vector3(0.0, 0.45, 0.0),
			"seat_%s" % ("n" if side < 0 else "s"))
		for leg_x in [-1.0, 1.0]:
			for leg_z in [-1.0, 1.0]:
				_add(root, _box_mesh(Vector3(0.035, 0.45, 0.035), TEAK),
					at + Vector3(0.17 * leg_x, 0.225, 0.17 * leg_z),
					"leg_%s%d%d" % ["n" if side < 0 else "s", int(leg_x), int(leg_z)])
		_add(root, _box_mesh(Vector3(0.42, 0.46, 0.04), TEAK),
			at + Vector3(0.0, 0.70, 0.20 * side), "back_%s" % ("n" if side < 0 else "s"))
	return root


## A market stall: a trestle 2.0 m long with a canvas over it on four poles, the lowest edge of the
## canvas above head height so people can stand under it, and a crate of stock on the trestle.
func _stall() -> Node3D:
	var root := Node3D.new()
	root.name = "market_stall_01"
	var length := 2.0
	var depth := 0.9
	var pole := 2.15
	for side_x in [-1.0, 1.0]:
		for side_z in [-1.0, 1.0]:
			_add(root, _box_mesh(Vector3(0.05, pole, 0.05), STEEL),
				Vector3(length * 0.46 * side_x, pole * 0.5, depth * 0.46 * side_z),
				"pole_%s%s" % ["l" if side_x < 0 else "r", "b" if side_z < 0 else "f"])
	var canvas := _box(Vector3(length + 0.3, 0.04, depth + 0.4), STALL_CANVAS, "canvas")
	canvas.position = Vector3(0.0, pole, 0.0)
	canvas.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
	root.add_child(canvas)
	_add(root, _box_mesh(Vector3(length, 0.06, depth), TEAK), Vector3(0.0, 0.80, 0.0), "trestle")
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.06, 0.80, 0.06), TEAK),
			Vector3(length * 0.42 * side, 0.40, 0.0), "leg_%s" % ("l" if side < 0 else "r"))
	_add(root, _box_mesh(Vector3(0.45, 0.22, 0.32), WOOD), Vector3(length * 0.22, 0.94, 0.0),
		"crate")
	return root


## A clipped hedge along a villa wall: 1.8 m long, 0.9 m tall, with a lumpy top rather than a box's
## straight edge, because a straight edge reads as a wall.
func _hedge() -> Node3D:
	var root := Node3D.new()
	root.name = "hedge_01"
	var length := 1.8
	_add(root, _box_mesh(Vector3(length, 0.80, 0.55), LEAF), Vector3(0.0, 0.40, 0.0), "body")
	for i in 5:
		var lump := SphereMesh.new()
		lump.radial_segments = 8
		lump.rings = 4
		lump.radius = 0.30
		lump.height = 0.42
		lump.material = _mat(LEAF_PALE if i % 2 == 0 else LEAF)
		var at := Vector3(-length * 0.4 + length * 0.2 * float(i), 0.82, 0.0)
		_add(root, lump, at, "lump_%d" % i)
	return root


## A street tree: 2.6 m of trunk under a canopy of three spheres, 4.4 m to the top and 2.6 m across.
func _tree() -> Node3D:
	var root := Node3D.new()
	root.name = "tree_01"
	var trunk_h := 2.6
	_cylinder(root, 0.13, trunk_h, Vector3(0.0, trunk_h * 0.5, 0.0), 8, TRUNK, "trunk")
	var canopy := [[0.0, 3.30, 0.0, 0.95], [-0.55, 2.95, 0.30, 0.62], [0.50, 3.05, -0.35, 0.58]]
	for i in canopy.size():
		var row: Array = canopy[i]
		var ball := SphereMesh.new()
		ball.radial_segments = 10
		ball.rings = 5
		ball.radius = float(row[3])
		ball.height = float(row[3]) * 2.0
		ball.material = _mat(LEAF if i == 0 else LEAF_PALE)
		_add(root, ball, Vector3(float(row[0]), float(row[1]), float(row[2])), "canopy_%d" % i)
	return root


## A stack of red bricks on the pavement beside a building site: six courses, two bricks short on
## the top one, which is what a stack looks like when somebody has been carrying them.
func _brick_pile() -> Node3D:
	var root := Node3D.new()
	root.name = "brick_pile_01"
	var brick := Vector3(0.24, 0.08, 0.11)
	var courses := 6
	for course in courses:
		var count := 5 if course < courses - 1 else 3
		for i in count:
			var colour := BRICK if (course + i) % 2 == 0 else BRICK_PALE
			_add(root, _box_mesh(brick, colour),
				Vector3(-0.50 + 0.26 * float(i), 0.04 + 0.08 * float(course), 0.0),
				"brick_%d_%d" % [course, i])
	return root


## A hand cart: two wheels, a flat bed and two handles, the cart a porter pulls along the pavement.
func _hand_cart() -> Node3D:
	var root := Node3D.new()
	root.name = "hand_cart_01"
	var bed := 1.0
	_add(root, _box_mesh(Vector3(bed, 0.05, 0.62), TEAK), Vector3(0.0, 0.42, 0.0), "bed")
	for side in [-1.0, 1.0]:
		_cylinder(root, 0.26, 0.06, Vector3(0.0, 0.26, 0.34 * side), 12, IRON_DARK,
			"wheel_%s" % ("n" if side < 0 else "s"), Vector3(90, 0, 0))
		_add(root, _box_mesh(Vector3(0.06, 0.06, 0.60), STEEL),
			Vector3(0.0, 0.28, 0.0), "axle")
	# The handles run out past the bed, which is the end a porter holds.
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.70, 0.05, 0.05), STEEL),
			Vector3(bed * 0.5 + 0.35, 0.44, 0.24 * side), "handle_%s" % ("n" if side < 0 else "s"))
	return root


## A street workshop's spill onto the pavement: a bench with a vice on its corner, a grinder on a
## stand beside it and a stack of timber leaning against the wall. The shop itself is the building's;
## this is what a carpenter or a metalworker keeps outside it.
func _workshop() -> Node3D:
	var root := Node3D.new()
	root.name = "workshop_01"
	# A workshop says itself with silhouette and clutter rather than with detail: something tall
	# standing against the wall, something stacked on the ground, and one bright thing catching the
	# light. The first build was a bench with planks, which read as a bench.
	var length := 1.90
	var height := 0.85
	var depth := 0.75
	_add(root, _box_mesh(Vector3(length, 0.09, depth), WOOD), Vector3(0.0, height, 0.0), "top")
	# A lower shelf, so the bench reads as a working bench from the side and not as a table.
	_add(root, _box_mesh(Vector3(length * 0.94, 0.05, depth * 0.8), WOOD),
		Vector3(0.0, 0.28, 0.0), "shelf")
	for side_x in [-1.0, 1.0]:
		for side_z in [-1.0, 1.0]:
			_add(root, _box_mesh(Vector3(0.08, height, 0.08), WOOD_DARK),
				Vector3(length * 0.44 * side_x, height * 0.5, depth * 0.42 * side_z),
				"leg_%s%s" % ["l" if side_x < 0 else "r", "b" if side_z < 0 else "f"])
	# The vice on the bench's end, with its jaws.
	_add(root, _box_mesh(Vector3(0.26, 0.20, 0.22), TOOL_STEEL),
		Vector3(length * 0.34, height + 0.14, 0.0), "vice")
	_add(root, _box_mesh(Vector3(0.32, 0.06, 0.07), TOOL_STEEL),
		Vector3(length * 0.34, height + 0.26, 0.0), "vice_jaw")
	# The grinder: a pedestal with the body and two pale abrasive wheels on a spindle, at chest
	# height, which is the bright thing on a workshop's pavement.
	_cylinder(root, 0.05, 0.95, Vector3(-length * 0.36, 0.475, 0.0), 8, TOOL_STEEL, "stand")
	_add(root, _box_mesh(Vector3(0.34, 0.26, 0.24), TOOL_STEEL),
		Vector3(-length * 0.36, 1.08, 0.0), "grinder")
	for side in [-1.0, 1.0]:
		_cylinder(root, 0.20, 0.06, Vector3(-length * 0.36 + 0.24 * side, 1.08, 0.0), 14, BRIGHT,
			"wheel_%s" % ("l" if side < 0 else "r"), Vector3(0, 0, 90))
	# A ladder leaning on the wall, which is the tallest thing on a workshop's pavement and the
	# silhouette that reads as "workshop" from across the street. The steel roll behind it is the
	# second thing.
	var ladder := Node3D.new()
	ladder.name = "ladder"
	# A hand's width up, so the leaning rail's foot does not dip below the pavement.
	ladder.position = Vector3(length * 0.34, 0.02, -depth * 0.42)
	ladder.rotation_degrees = Vector3(-13.0, 0.0, 0.0)
	root.add_child(ladder)
	for side in [-1.0, 1.0]:
		_add(ladder, _box_mesh(Vector3(0.06, 2.30, 0.06), WOOD_DARK),
			Vector3(0.23 * side, 1.15, 0.0), "rail_%s" % ("l" if side < 0 else "r"))
	for rung in 6:
		_add(ladder, _box_mesh(Vector3(0.46, 0.045, 0.05), WOOD),
			Vector3(0.0, 0.30 + 0.34 * float(rung), 0.0), "rung_%d" % rung)
	_cylinder(root, 0.32, 1.55, Vector3(length * 0.14, 0.775, -depth * 0.34), 14, TOOL_STEEL,
		"steel_roll")
	# A stack of tyres on the ground at the other end, and a toolbox on the bench.
	for i in 3:
		_cylinder(root, 0.30, 0.16, Vector3(-length * 0.10, 0.08 + 0.17 * float(i), depth * 0.30),
			12, WOOD_DARK, "tyre_%d" % i)
	_add(root, _box_mesh(Vector3(0.44, 0.20, 0.24), BRIGHT),
		Vector3(length * 0.06, height + 0.15, depth * 0.18), "toolbox")
	# Planks leaning on the bench's back edge, the thing the first build had on its own.
	for i in 3:
		var plank := _box(Vector3(0.15, 1.45, 0.05), WOOD, "plank_%d" % i)
		plank.position = Vector3(-length * 0.30 + 0.19 * float(i), 0.72, -depth * 0.44)
		plank.rotation_degrees = Vector3(11.0, 0.0, 0.0)
		root.add_child(plank)
	return root


func _shop_sign() -> Node3D:
	var root := Node3D.new()
	root.name = "shop_sign_01"
	var width := 2.40
	var height := 0.75
	_add(root, _box_mesh(Vector3(width, height, 0.06), SIGN_BOARD), Vector3(0.0, height * 0.5, 0.0),
		"face")
	for edge in [0.03, height - 0.03]:
		_add(root, _box_mesh(Vector3(width + 0.08, 0.06, 0.09), SIGN_EDGE),
			Vector3(0.0, edge, 0.0), "rail_%d" % int(edge * 100.0))
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.06, height, 0.09), SIGN_EDGE),
			Vector3((width * 0.5 + 0.01) * side, height * 0.5, 0.0),
			"stile_%s" % ("l" if side < 0 else "r"))
		# The brackets that hold it off the wall, behind the board.
		_add(root, _box_mesh(Vector3(0.05, 0.05, 0.34), SIGN_EDGE),
			Vector3(width * 0.35 * side, height * 0.75, -0.20), "bracket_%s" % ("l" if side < 0 else "r"))
	return root


## A washing line between two wall brackets with four garments on it, which is the other thing every
## Cairo balcony and window shows.
func _laundry() -> Node3D:
	var root := Node3D.new()
	root.name = "laundry_01"
	var span := 2.50
	# The line hangs at 0.54 m above the model's own origin, so the model's lowest point is the hem
	# of the cloths: the conventions put a model's lowest point on y = 0 and the caller places it at
	# the height the cloths should hang to.
	var high := 0.54
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.05, 0.05, 0.36), TOOL_STEEL),
			Vector3(span * 0.5 * side, high, -0.16), "bracket_%s" % ("l" if side < 0 else "r"))
	_add(root, _box_mesh(Vector3(span, 0.012, 0.012), TOOL_STEEL), Vector3(0.0, high, 0.0), "line")
	for i in 4:
		var cloth := _box(Vector3(0.42, 0.52, 0.015), LINEN[i % LINEN.size()], "cloth_%d" % i)
		cloth.position = Vector3(-span * 0.36 + span * 0.24 * float(i), high - 0.27, 0.0)
		cloth.rotation_degrees = Vector3(0.0, 0.0, -3.0 + 2.0 * float(i))
		root.add_child(cloth)
	return root


## A donkey cart, loaded: a two-wheeled wooden cart with a plank bed, side rails, eight-spoke wheels
## and the two shafts a donkey stands between, carrying a crate and a sack. This is the piece that
## says Cairo on a street, so it is built rather than blocked out.
##
## The animal is not in this file. A donkey is a rigged character and belongs with the people, not
## with the props: this is the cart, and the shafts are where the animal goes.
func _donkey_cart() -> Node3D:
	var root := Node3D.new()
	root.name = "donkey_cart_01"
	# Forward is -Z, Godot's own forward, so the shafts run out of the -Z end and a caller that
	# turns the cart down a street gets the shafts pointing where it is going.
	var bed_len := 1.90
	var bed_w := 0.95
	var bed_y := 0.62
	_add(root, _box_mesh(Vector3(bed_w, 0.06, bed_len), CART_WOOD), Vector3(0.0, bed_y, 0.0), "bed")
	# Side rails: two boards a side on short posts, so the load stays on the bed.
	for side in [-1.0, 1.0]:
		_add(root, _box_mesh(Vector3(0.05, 0.05, bed_len), WOOD_DARK),
			Vector3(bed_w * 0.48 * side, bed_y + 0.34, 0.0), "rail_top_%s" % ("l" if side < 0 else "r"))
		_add(root, _box_mesh(Vector3(0.05, 0.05, bed_len), WOOD_DARK),
			Vector3(bed_w * 0.48 * side, bed_y + 0.17, 0.0), "rail_mid_%s" % ("l" if side < 0 else "r"))
		for post in [-0.45, 0.0, 0.45]:
			_add(root, _box_mesh(Vector3(0.05, 0.36, 0.05), WOOD_DARK),
				Vector3(bed_w * 0.48 * side, bed_y + 0.18, bed_len * post),
				"post_%s_%d" % ["l" if side < 0 else "r", int(post * 100)])
	# The wheels: a rim, a hub and eight spokes, on the axle under the middle of the bed.
	for side in [-1.0, 1.0]:
		var hub_x: float = bed_w * 0.60 * side
		_cylinder(root, 0.45, 0.07, Vector3(hub_x, 0.45, 0.0), 16, WOOD_DARK,
			"rim_%s" % ("l" if side < 0 else "r"), Vector3(0, 0, 90))
		_cylinder(root, 0.07, 0.10, Vector3(hub_x, 0.45, 0.0), 8, IRON_DARK,
			"hub_%s" % ("l" if side < 0 else "r"), Vector3(0, 0, 90))
		for spoke in 8:
			var angle: float = TAU * float(spoke) / 8.0
			var piece := _box(Vector3(0.04, 0.80, 0.04), CART_WOOD,
				"spoke_%s_%d" % ["l" if side < 0 else "r", spoke])
			piece.position = Vector3(hub_x, 0.45, 0.0)
			piece.rotation_degrees = Vector3(0.0, 0.0, rad_to_deg(angle))
			root.add_child(piece)
	_add(root, _cylinder_mesh(0.04, bed_w * 1.3, IRON_DARK), Vector3(0.0, 0.45, 0.0), "axle",
		Vector3(0, 0, 90))
	# The shafts, running out of the front for a donkey to stand between.
	for side in [-1.0, 1.0]:
		var shaft := _box(Vector3(0.06, 0.06, 1.20), CART_WOOD,
			"shaft_%s" % ("l" if side < 0 else "r"))
		shaft.position = Vector3(bed_w * 0.30 * side, bed_y + 0.05, -(bed_len * 0.5 + 0.55))
		shaft.rotation_degrees = Vector3(-6.0 * side, 0.0, 0.0)
		root.add_child(shaft)
	# The load: a crate and a sack, so the cart reads as working rather than parked.
	_add(root, _box_mesh(Vector3(0.55, 0.50, 0.60), CART_WOOD),
		Vector3(0.0, bed_y + 0.28, 0.45), "load_crate")
	var sack := SphereMesh.new()
	sack.radial_segments = 10
	sack.rings = 5
	sack.radius = 0.30
	sack.height = 0.55
	sack.material = _mat(SACK)
	_add(root, sack, Vector3(0.0, bed_y + 0.30, -0.45), "load_sack")
	return root


func _cylinder_mesh(radius: float, height: float, colour: Color) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	mesh.material = _mat(colour)
	return mesh


func _box(size: Vector3, colour: Color, name: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = _box_mesh(size, colour)
	return instance


func _box_mesh(size: Vector3, colour: Color) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(colour)
	return mesh


func _cylinder(root: Node3D, radius: float, height: float, at: Vector3, segments: int,
		colour: Color, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = _mat(colour)
	_add(root, mesh, at, name, rotate_degrees)


func _add(root: Node3D, mesh: Mesh, at: Vector3, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.position = at
	instance.rotation_degrees = rotate_degrees
	root.add_child(instance)


## One material per colour, shared by every mesh that uses it: the conventions allow four materials a
## model, and a fresh material per mesh would spend one on each piece of the same colour.
var _materials := {}


func _mat(colour: Color) -> StandardMaterial3D:
	if _materials.has(colour):
		return _materials[colour]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.85
	_materials[colour] = mat
	return mat


## The footprint is centred on the origin before the export, measured from the pieces rather than
## assumed: a palm's fronds are not symmetric and a box of louvres sits off its casing's centre, so
## "the pieces were laid out symmetrically" is not a fact a builder can rely on.
func _centre_footprint(root: Node3D) -> void:
	var bounds := _bounds(root, Transform3D.IDENTITY)
	if not bounds.has("lo"):
		return
	var lo: Vector3 = bounds["lo"]
	var hi: Vector3 = bounds["hi"]
	var shift := Vector3(-(lo.x + hi.x) * 0.5, 0.0, -(lo.z + hi.z) * 0.5)
	for child in root.get_children():
		var node := child as Node3D
		if node != null:
			node.position += shift


## The bounds of every mesh under `node`, at any depth: a ladder is a node of its own and a walk
## that only looked at the root's children measured a workshop that had no ladder.
func _bounds(node: Node, parent: Transform3D) -> Dictionary:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var found := false
	var instance := node as MeshInstance3D
	if instance != null and instance.mesh != null:
		var aabb := instance.mesh.get_aabb()
		for corner in 8:
			var point: Vector3 = here * aabb.get_endpoint(corner)
			lo = Vector3(minf(lo.x, point.x), minf(lo.y, point.y), minf(lo.z, point.z))
			hi = Vector3(maxf(hi.x, point.x), maxf(hi.y, point.y), maxf(hi.z, point.z))
		found = true
	for child in node.get_children():
		var sub := _bounds(child, here)
		if sub.has("lo"):
			found = true
			var sub_lo: Vector3 = sub["lo"]
			var sub_hi: Vector3 = sub["hi"]
			lo = Vector3(minf(lo.x, sub_lo.x), minf(lo.y, sub_lo.y), minf(lo.z, sub_lo.z))
			hi = Vector3(maxf(hi.x, sub_hi.x), maxf(hi.y, sub_hi.y), maxf(hi.z, sub_hi.z))
	if not found:
		return {}
	return {"lo": lo, "hi": hi}


func _save(name: String, root: Node3D) -> void:
	_centre_footprint(root)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	var path := "%s/%s.glb" % [OUT, name]
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("[build] %s -> %s (%s)" % [name, path, "ok" if err == OK else "error %d" % err])
	root.free()
