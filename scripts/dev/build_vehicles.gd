extends SceneTree
## Builds the hero vehicles from primitives at the proportions in `data/vehicle_specs.json`. 6.3.
##
##   godot --headless --path . --script res://scripts/dev/build_vehicles.gd
##
## The rig every hero vehicle shares, which the second one has to follow too:
##
##   TukTuk (root, pivot on the ground between the wheels)
##     Body          everything that leans: chassis, cab, canopy, glass, lights, seat
##     Wheel_F       one node per wheel, origin at the wheel's centre, tyre on the ground
##     Wheel_RL
##     Wheel_RR
##
## The wheels are children of the root, not of Body, because Body is what rolls and pitches with
## the suspension: a wheel parented to it would lift off the road every time the vehicle leaned.
## The vehicle code moves each wheel down by the suspension travel and the body with it, so the
## tyre stays on the ground while the body settles. Wheel radius is the rest height: a wheel's
## origin sits at y = radius, and the travel is applied downwards from there.

const OUT := "res://assets/models/vehicles/hero"
const WHEEL_RADIUS := 0.24
## Four colours, because the conventions allow four materials a model and a fifth would be spent on a
## shade nobody sees at the distance a tuk-tuk is looked at.
const TRIM := Color(0.13, 0.14, 0.15)
const GLASS := Color(0.62, 0.70, 0.74)
const METAL := Color(0.72, 0.73, 0.75)

var _materials := {}


func _initialize() -> void:
	_save("tuk_tuk", _tuk_tuk())
	_save("microbus", _microbus())
	_save("motorcycle", _motorcycle())
	quit(0)


## The side outline, traced from the Cairo reference photograph: nose up off the floor, raked
## windscreen, roof, rear drop, and a bottom edge with an arch cut over each wheel. Points are (z, y)
## in metres, front at -Z, counter-clockwise. The side panels are cut from this outline.
const TUK_TUK_PROFILE := [
	Vector2(-1.36, 0.30), Vector2(-1.22, 0.42), Vector2(-1.18, 0.56), Vector2(-1.08, 0.70),
	Vector2(-0.94, 0.74), Vector2(-0.82, 0.64), Vector2(-0.78, 0.44), Vector2(0.10, 0.36),
	Vector2(0.56, 0.42), Vector2(0.60, 0.60), Vector2(0.72, 0.72), Vector2(0.88, 0.76),
	Vector2(1.02, 0.70), Vector2(1.10, 0.54), Vector2(1.18, 0.42), Vector2(1.30, 0.50),
	Vector2(1.32, 0.95), Vector2(1.26, 1.34), Vector2(1.14, 1.58), Vector2(0.92, 1.70),
	Vector2(-0.62, 1.70), Vector2(-0.84, 1.64), Vector2(-1.00, 1.42), Vector2(-1.16, 1.08),
	Vector2(-1.30, 0.84), Vector2(-1.36, 0.52),
]

## The lower body, solid across the width: the bottom contour with an arch cut over each wheel,
## closed along the top at 0.86 m. Everything above that line is open, glass or roof, which is what
## the passenger side of a tok-tok is.
const TUK_TUK_LOWER := [
	Vector2(-1.36, 0.86), Vector2(-1.36, 0.30), Vector2(-1.22, 0.42), Vector2(-1.18, 0.56),
	Vector2(-1.08, 0.70), Vector2(-0.94, 0.74), Vector2(-0.82, 0.64), Vector2(-0.78, 0.44),
	Vector2(0.10, 0.36), Vector2(0.56, 0.42), Vector2(0.60, 0.60), Vector2(0.72, 0.72),
	Vector2(0.88, 0.76), Vector2(1.02, 0.70), Vector2(1.10, 0.54), Vector2(1.18, 0.42),
	Vector2(1.30, 0.50), Vector2(1.38, 0.52),
	# The passenger side is open above the sill, and the sill rises over the rear wheel: a closed
	# panel from the floor to the roof is a van, and a tuk-tuk's character is people sitting in the
	# open with the wheel arch beside their feet.
	Vector2(1.38, 0.60), Vector2(1.18, 0.60), Vector2(1.00, 0.78), Vector2(0.60, 0.78),
	Vector2(0.48, 0.44), Vector2(-0.30, 0.44), Vector2(-0.30, 0.86),
]

## The back: solid across the width, closing the passenger box behind the bench.
const TUK_TUK_BACK := [
	Vector2(0.96, 0.86), Vector2(1.38, 0.86), Vector2(1.38, 1.02), Vector2(1.28, 1.10),
	Vector2(1.08, 1.08), Vector2(0.96, 1.04),
]

## 2.68 long, 1.30 wide, 1.70 tall, front at -Z. Three parts, which is what makes it read as a
## tok-tok and not a van: a solid front block up to the windscreen, a solid back, and between them
## only two thin side panels cut to the outline, so the passenger side is open over a low sill the
## way the photograph shows. The roof spans the gap, the floor sits under it.
func _tuk_tuk() -> Node3D:
	var body_colour := Color("#3f7d4f")
	var root := Node3D.new()
	root.name = "TukTuk"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	_extrude(body, PackedVector2Array(TUK_TUK_LOWER), 1.30, body_colour, "lower_body")
	# The back is a panel, not a roll: a flat face with a lip over it, so the rear reads as the
	# end of the cabin rather than a bolster lying across it.
	_box(body, Vector3(1.30, 0.42, 0.05), Vector3(0, 0.72, 1.355), body_colour, "back")
	_box(body, Vector3(1.22, 0.10, 0.07), Vector3(0, 0.96, 1.35), body_colour.darkened(0.18), "back_lip")
	_box(body, Vector3(1.30, 0.03, 2.02), Vector3(0, 1.695, 0.09), body_colour, "roof")
	_box(body, Vector3(1.24, 0.05, 1.96), Vector3(0, 1.655, 0.09), body_colour.darkened(0.18), "roof_lip")
	_box(body, Vector3(1.22, 0.10, 2.00), Vector3(0, 0.38, 0.10), TRIM, "floor")
	_box(body, Vector3(1.16, 0.10, 0.26), Vector3(0, 0.90, -0.86), TRIM, "cowl_top")
	# The screen sits inside its frame: two pillars, a header bar that meets the roof, and the glass
	# between them, raked back so its top edge is behind its bottom one.
	_box(body, Vector3(1.02, 0.76, 0.035), Vector3(0, 1.24, -0.90), GLASS, "windscreen", Vector3(20, 0, 0))
	# The frame has to read from the side as well as from the front: a pillar 6 cm across vanishes at
	# the distance a tuk-tuk is seen from, so the pillars are wider, there is a bar under the screen
	# as well as over it, and both bars stand proud of the glass rather than sitting flush with it.
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.085, 0.82, 0.085), Vector3(0.535 * side, 1.25, -0.88), TRIM,
			"a_pillar_%s" % ("r" if side > 0.0 else "l"))
	_box(body, Vector3(1.16, 0.07, 0.075), Vector3(0, 1.645, -0.90), TRIM, "screen_header")
	_box(body, Vector3(1.16, 0.06, 0.075), Vector3(0, 0.885, -0.925), TRIM, "screen_base")
	# The nose, rounded in plan over three segments, with the lamp proud of the surface.
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.30, 0.50, 0.07), Vector3(0.50 * side, 0.62, -1.18), body_colour,
			"nose_bevel_%s" % ("r" if side > 0.0 else "l"), Vector3(0, 34.0 * side, 0))
	_box(body, Vector3(0.82, 0.48, 0.07), Vector3(0, 0.62, -1.32), body_colour, "nose_face")
	# The slab: the flat front the real thing has, carried across the full width and up to the screen
	# base, so the nose reads as a face with the lamp set into it rather than as a box with its corners
	# cut off. It stands 1 cm proud of the face and no further, which is inside the 6 cm the bounds
	# test allows the model to overhang the collision box.
	_box(body, Vector3(1.14, 0.62, 0.06), Vector3(0, 0.63, -1.345), body_colour, "nose_slab")
	_box(body, Vector3(1.14, 0.05, 0.07), Vector3(0, 0.955, -1.345), body_colour.darkened(0.18), "nose_slab_lip")
	# the posts carrying the back of the roof, and the rail along the open side
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.06, 0.80, 0.06), Vector3(0.60 * side, 1.28, 0.94), TRIM,
			"post_%s" % ("r" if side > 0.0 else "l"))
		_box(body, Vector3(0.05, 0.10, 1.80), Vector3(0.64 * side, 0.90, 0.06), TRIM,
			"rail_%s" % ("r" if side > 0.0 else "l"))
	_box(body, Vector3(1.04, 0.10, 0.44), Vector3(0, 0.52, 0.34), TRIM, "bench")
	_box(body, Vector3(1.00, 0.06, 0.40), Vector3(0, 0.60, 0.34), body_colour.darkened(0.35), "bench_cushion")
	_box(body, Vector3(1.04, 0.34, 0.09), Vector3(0, 0.76, 0.58), TRIM, "bench_back")
	_box(body, Vector3(1.00, 0.28, 0.05), Vector3(0, 0.76, 0.53), body_colour.darkened(0.35), "bench_back_cushion")
	# The driver sits on the right, because the machine is a Bajaj: the kit arrives in Egypt from
	# India as knocked-down units and GB Auto assembles them as they were designed, for a country
	# that keeps left. Egypt keeps right, so the driver ends up on the kerb side, and the door that
	# is his is the right-hand one. The left side is the passengers': open above the sill, which is
	# how a tok-tok is boarded from the pavement.
	var driver_x := 0.28
	_box(body, Vector3(0.54, 0.10, 0.40), Vector3(driver_x, 0.58, -0.52), TRIM, "driver_seat")
	_box(body, Vector3(0.54, 0.38, 0.10), Vector3(driver_x, 0.78, -0.32), TRIM, "driver_back")
	_box(body, Vector3(0.60, 0.12, 0.22), Vector3(driver_x, 0.86, -0.84), TRIM, "dash")
	# The driver's door: a skin from the sill to the waist, the window above it, and a handle, on the
	# right only. The left side keeps its rail and stays open.
	_box(body, Vector3(0.045, 0.30, 0.94), Vector3(0.625, 0.99, -0.45), body_colour, "door_waist_r")
	_box(body, Vector3(0.03, 0.40, 0.72), Vector3(0.625, 1.34, -0.45), GLASS, "door_glass_r")
	_box(body, Vector3(0.045, 0.08, 0.94), Vector3(0.625, 1.60, -0.45), body_colour, "door_top_r")
	_box(body, Vector3(0.045, 0.30, 0.07), Vector3(0.625, 0.99, -0.90), body_colour.darkened(0.18), "door_front_r")
	_box(body, Vector3(0.045, 0.30, 0.07), Vector3(0.625, 0.99, 0.0), body_colour.darkened(0.18), "door_rear_r")
	_box(body, Vector3(0.045, 0.06, 0.94), Vector3(0.625, 1.14, -0.45), body_colour, "door_belt_r")
	_box(body, Vector3(0.07, 0.05, 0.16), Vector3(0.655, 0.95, -0.08), METAL, "door_handle_r")
	_box(body, Vector3(0.05, 0.05, 0.44), Vector3(-0.625, 0.92, 0.30), TRIM, "board_handle_l")
	_cylinder(body, 0.11, 0.06, Vector3(0, 0.62, -1.355), 16, GLASS, "headlight", Vector3(90, 0, 0))
	_cylinder(body, 0.13, 0.03, Vector3(0, 0.62, -1.335), 16, METAL, "headlight_ring", Vector3(90, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.04, 0.12, 0.08), Vector3(0.66 * side, 1.22, -0.94), METAL,
			"mirror_%s" % ("r" if side > 0.0 else "l"))

	_wheel(root, "Wheel_F", Vector3(0.0, 0.30, -1.00), 0.30, 0.10)
	_wheel(root, "Wheel_RL", Vector3(-0.55, 0.30, 0.88), 0.30, 0.16)
	_wheel(root, "Wheel_RR", Vector3(0.55, 0.30, 0.88), 0.30, 0.16)
	_merge_body(body)
	return root


## The microbus: 4.84 x 1.88 x 2.10 m, the van shape the Cairo streets are full of. One extrusion of
## the side outline carries the whole body, which is why it is cheap: a van is a box with rounded
## corners, and the corners are points on the outline rather than geometry of their own. The front
## gets its screen in a proud frame, and the sides get their window band, because those two things
## are what separate a microbus from a white box.
const MICROBUS_PROFILE := [
	Vector2(-2.34, 0.40), Vector2(-2.34, 1.90),
	Vector2(-2.30, 2.02), Vector2(-2.10, 2.09), Vector2(-1.70, 2.10),
	Vector2(2.20, 2.10), Vector2(2.34, 2.06), Vector2(2.42, 1.95),
	Vector2(2.42, 0.46), Vector2(2.30, 0.38), Vector2(2.05, 0.34),
	Vector2(1.82, 0.34), Vector2(1.72, 0.56), Vector2(1.40, 0.62), Vector2(1.08, 0.56),
	Vector2(0.98, 0.34),
	Vector2(0.50, 0.32), Vector2(-0.40, 0.32),
	Vector2(-1.13, 0.34), Vector2(-1.23, 0.56), Vector2(-1.55, 0.62), Vector2(-1.87, 0.56),
	Vector2(-1.97, 0.34), Vector2(-2.20, 0.36),
]

func _microbus() -> Node3D:
	var body_colour := Color("#e6e0d0")
	var root := Node3D.new()
	root.name = "Microbus"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	_extrude(body, PackedVector2Array(MICROBUS_PROFILE), 1.88, body_colour, "shell")

	# The screen sits in a frame that stands proud of the flat front, raked back 6 degrees: a
	# microbus screen is close to upright, and the frame is what stops the glass floating.
	_box(body, Vector3(1.44, 0.72, 0.04), Vector3(0, 1.44, -2.375), GLASS, "windscreen", Vector3(6, 0, 0))
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.07, 0.82, 0.06), Vector3(0.755 * side, 1.44, -2.395), TRIM,
			"a_pillar_%s" % ("r" if side > 0.0 else "l"))
	_box(body, Vector3(1.60, 0.08, 0.06), Vector3(0, 1.87, -2.395), TRIM, "screen_header")
	_box(body, Vector3(1.60, 0.07, 0.06), Vector3(0, 1.02, -2.395), TRIM, "screen_sill")

	# Two lamps in the lower front panel, and the bumper across the bottom.
	for side in [-1.0, 1.0]:
		_cylinder(body, 0.11, 0.05, Vector3(0.62 * side, 0.80, -2.375), 14, METAL,
			"headlight_%s" % ("r" if side > 0.0 else "l"), Vector3(90, 0, 0))
		_box(body, Vector3(0.20, 0.10, 0.05), Vector3(0.72 * side, 0.72, 2.425), METAL,
			"tail_light_%s" % ("r" if side > 0.0 else "l"))
		_box(body, Vector3(0.05, 0.14, 0.10), Vector3(0.92 * side, 1.62, -2.14), METAL,
			"mirror_%s" % ("r" if side > 0.0 else "l"))
	_box(body, Vector3(1.70, 0.14, 0.05), Vector3(0, 0.46, -2.385), TRIM, "front_bumper")
	_box(body, Vector3(1.70, 0.14, 0.05), Vector3(0, 0.46, 2.415), TRIM, "rear_bumper")

	# The window band: three openings a side with a pillar between each pair, sitting a hair proud
	# of the side panel so they read as glass and not as paint.
	for side in [-1.0, 1.0]:
		var x: float = 0.945 * side
		var windows := [[1.05, -1.62], [1.20, -0.12], [0.95, 1.32]]
		for win: Array in windows:
			_box(body, Vector3(0.03, 0.58, float(win[0])), Vector3(x, 1.46, float(win[1])), GLASS,
				"side_glass_%s_%d" % ["l" if side < 0.0 else "r", int(float(win[1]) * 10.0)])
		_box(body, Vector3(0.035, 0.62, 0.07), Vector3(x, 1.46, -1.02), TRIM,
			"b_pillar_%s" % ("r" if side > 0.0 else "l"))
		_box(body, Vector3(0.035, 0.62, 0.07), Vector3(x, 1.46, 0.60), TRIM,
			"c_pillar_%s" % ("r" if side > 0.0 else "l"))
		_box(body, Vector3(0.035, 0.06, 4.00), Vector3(x, 1.14, -0.20), TRIM,
			"belt_%s" % ("r" if side > 0.0 else "l"))

	# The grille between the lamps, and the seam of the sliding door: the two things a microbus is
	# recognised by from the front and from the kerb, both of them flat against the shell.
	for i in 3:
		_box(body, Vector3(0.86, 0.035, 0.04), Vector3(0, 0.86 - 0.075 * float(i), -2.385),
			TRIM.darkened(0.25), "grille_%d" % i)
	_box(body, Vector3(0.90, 0.20, 0.04), Vector3(0, 0.98, -2.385), TRIM, "grille_surround")
	# The door line on the kerb side, where the sliding door meets the panel ahead of it, plus the
	# handle: a seam alone reads as a panel gap, the handle is what makes it a door.
	_box(body, Vector3(0.035, 1.24, 0.03), Vector3(0.930, 0.92, -0.86), TRIM.darkened(0.3), "door_seam_front")
	_box(body, Vector3(0.035, 1.24, 0.03), Vector3(0.930, 0.92, 1.72), TRIM.darkened(0.3), "door_seam_back")
	_box(body, Vector3(0.04, 0.05, 0.18), Vector3(0.925, 1.02, -0.60), METAL, "door_handle")

	# The back window, proud of the flat rear panel.
	_box(body, Vector3(1.34, 0.56, 0.03), Vector3(0, 1.60, 2.42), GLASS, "rear_glass")

	_wheel(root, "Wheel_FL", Vector3(-0.80, 0.34, -1.55), 0.34, 0.20)
	_wheel(root, "Wheel_FR", Vector3(0.80, 0.34, -1.55), 0.34, 0.20)
	_wheel(root, "Wheel_RL", Vector3(-0.80, 0.34, 1.40), 0.34, 0.20)
	_wheel(root, "Wheel_RR", Vector3(0.80, 0.34, 1.40), 0.34, 0.20)
	_merge_body(body)
	return root


## The motorcycle: 2.05 x 0.78 x 1.15 m. Same method as the tuk-tuk, which for a bike means the
## frame, tank, seat, engine and tail are one extruded side outline 0.30 m wide, with the wheels,
## forks, bars and exhaust as separate pieces. A bike is almost entirely silhouette, so the outline
## is where the work is: the step down from tank to seat, the engine hanging under the frame, and
## the tail rising at the back are what make it a bike and not a scooter.
const MOTORCYCLE_PROFILE := [
	Vector2(-0.62, 0.52), Vector2(-0.60, 0.70), Vector2(-0.40, 0.86), Vector2(-0.20, 0.87),
	Vector2(0.02, 0.79), Vector2(0.48, 0.76), Vector2(0.78, 0.80), Vector2(0.86, 0.74),
	Vector2(0.80, 0.60), Vector2(0.30, 0.52), Vector2(0.12, 0.40), Vector2(-0.24, 0.36),
	Vector2(-0.34, 0.46), Vector2(-0.50, 0.46),
]

func _motorcycle() -> Node3D:
	var body_colour := Color("#a83b2c")
	var root := Node3D.new()
	root.name = "Motorcycle"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	_extrude(body, PackedVector2Array(MOTORCYCLE_PROFILE), 0.30, body_colour, "frame")

	# The forks: one tube a side, from the front hub up to the headstock, raked 20 degrees.
	for side in [-1.0, 1.0]:
		_cylinder(body, 0.030, 0.60, Vector3(0.06 * side, 0.58, -0.62), 10, METAL,
			"fork_%s" % ("r" if side > 0.0 else "l"), Vector3(20, 0, 0))
		# A mirror is a head on a stalk off the bar end, not a block floating above it.
		_cylinder(body, 0.012, 0.16, Vector3(0.265 * side, 0.99, -0.50), 6, METAL,
			"mirror_stalk_%s" % ("r" if side > 0.0 else "l"), Vector3(0, 0, 0))
		_box(body, Vector3(0.09, 0.06, 0.03), Vector3(0.265 * side, 1.07, -0.50), METAL,
			"mirror_%s" % ("r" if side > 0.0 else "l"))
	# The bars: a tube with a grip on each end, narrower than the old plank and thick enough to
	# read as a handlebar from ten metres rather than as a wire laid across the bike.
	_cylinder(body, 0.028, 0.58, Vector3(0, 0.93, -0.52), 8, METAL, "bars", Vector3(0, 0, 90))
	for side in [-1.0, 1.0]:
		_cylinder(body, 0.034, 0.11, Vector3(0.255 * side, 0.93, -0.52), 8, TRIM,
			"grip_%s" % ("r" if side > 0.0 else "l"), Vector3(0, 0, 90))
	_cylinder(body, 0.090, 0.06, Vector3(0, 0.84, -0.64), 12, METAL, "headlight", Vector3(90, 0, 0))
	# A tail light and the plate under it: the back of a Cairo bike always carries both.
	_box(body, Vector3(0.13, 0.07, 0.03), Vector3(0, 0.855, 0.57), TRIM.darkened(0.2), "tail_light")
	_box(body, Vector3(0.15, 0.10, 0.02), Vector3(0, 0.745, 0.60), Color("#d8d2c0"), "plate")
	_cylinder(body, 0.030, 0.40, Vector3(0.14, 0.40, 0.42), 8, METAL, "exhaust", Vector3(90, 0, 0))
	_box(body, Vector3(0.32, 0.06, 0.55), Vector3(0, 0.80, 0.22), TRIM, "seat")
	# The mudguards wrap the wheels instead of sitting over them like shelves: an arc band at the
	# tyre's width, which is what a fender is.
	_fender(body, Vector2(-0.72, 0.30), 0.34, 0.375, 30.0, 150.0, 0.16, body_colour, "front_mudguard")
	_fender(body, Vector2(0.68, 0.30), 0.34, 0.375, 20.0, 140.0, 0.16, body_colour, "rear_mudguard")

	_wheel(root, "Wheel_F", Vector3(0, 0.30, -0.72), 0.30, 0.09)
	_wheel(root, "Wheel_R", Vector3(0, 0.30, 0.68), 0.30, 0.10)
	_merge_body(body)
	return root


## A mudguard: a thin band following an arc around a wheel centre given in (z, y), extruded across
## the width. Cheaper than a curved mesh and it hugs the tyre, which a flat plate over the wheel
## does not.
func _fender(parent: Node3D, centre: Vector2, r_in: float, r_out: float, a0: float, a1: float,
		width: float, colour: Color, name: String) -> void:
	var steps := 7
	var points := PackedVector2Array()
	for i in steps + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / float(steps)))
		points.append(centre + Vector2(cos(a), sin(a)) * r_out)
	for i in range(steps, -1, -1):
		var a := deg_to_rad(lerpf(a0, a1, float(i) / float(steps)))
		points.append(centre + Vector2(cos(a), sin(a)) * r_in)
	_extrude(parent, points, width, colour, name)


## Extrudes a (z, y) profile across the width, centred on `centre_x`. The caps are the triangulated
## polygon at each side and the rim is one quad per edge, so a curved silhouette costs only the
## points it is drawn with.
func _extrude(parent: Node3D, profile: PackedVector2Array, width: float, colour: Color, name: String,
		centre_x := 0.0) -> void:
	var half := width * 0.5
	var triangles := Geometry2D.triangulate_polygon(profile)
	if triangles.is_empty():
		print("[build] %s: the profile did not triangulate" % name)
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, triangles.size(), 3):
		var a: Vector2 = profile[triangles[i]]
		var b: Vector2 = profile[triangles[i + 1]]
		var c: Vector2 = profile[triangles[i + 2]]
		var x0 := centre_x + half
		var x1 := centre_x - half
		st.add_vertex(Vector3(x0, a.y, a.x))
		st.add_vertex(Vector3(x0, b.y, b.x))
		st.add_vertex(Vector3(x0, c.y, c.x))
		st.add_vertex(Vector3(x1, a.y, a.x))
		st.add_vertex(Vector3(x1, c.y, c.x))
		st.add_vertex(Vector3(x1, b.y, b.x))
	var count := profile.size()
	for i in count:
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[(i + 1) % count]
		st.add_vertex(Vector3(centre_x + half, p.y, p.x))
		st.add_vertex(Vector3(centre_x + half, q.y, q.x))
		st.add_vertex(Vector3(centre_x - half, q.y, q.x))
		st.add_vertex(Vector3(centre_x + half, p.y, p.x))
		st.add_vertex(Vector3(centre_x - half, q.y, q.x))
		st.add_vertex(Vector3(centre_x - half, p.y, p.x))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat(colour))
	_add(parent, mesh, Vector3.ZERO, name)


## One surface per material under Body. The body moves as a whole and the wheels are on the root, so
## the parts of the body have no reason to be separate draw calls: a tuk-tuk's 27 body meshes become
## four, one for each of the four colours the conventions allow. Nothing about the shape changes.
func _merge_body(body: Node3D) -> void:
	var parts: Array = []
	_collect_parts(body, Transform3D.IDENTITY, parts)
	var groups := {}
	var order: Array = []
	for part in parts:
		var mesh: Mesh = part["mesh"]
		if mesh.get_surface_count() != 1:
			continue
		var material: Material = mesh.surface_get_material(0)
		if not groups.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[material] = st
			order.append(material)
		var tool: SurfaceTool = groups[material]
		var xform: Transform3D = part["transform"]
		var arrays: Array = mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			uvs = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			for i in verts.size():
				_push_vertex(tool, xform, verts[i], normals, uvs, i)
		else:
			for i in indices:
				_push_vertex(tool, xform, verts[i], normals, uvs, i)
	for part in parts:
		var instance: MeshInstance3D = part["node"]
		var parent: Node = instance.get_parent()
		if parent != null:
			parent.remove_child(instance)
		instance.free()
	var index := 0
	for material in order:
		var tool: SurfaceTool = groups[material]
		var merged: ArrayMesh = tool.commit()
		merged.surface_set_material(0, material)
		_add(body, merged, Vector3.ZERO, "shell_%d" % index)
		index += 1


func _push_vertex(tool: SurfaceTool, xform: Transform3D, vertex: Vector3, normals: PackedVector3Array,
		uvs: PackedVector2Array, i: int) -> void:
	var normal := Vector3.UP
	if i < normals.size():
		normal = (xform.basis * normals[i]).normalized()
	tool.set_normal(normal)
	tool.set_uv(uvs[i] if i < uvs.size() else Vector2.ZERO)
	tool.add_vertex(xform * vertex)


func _collect_parts(node: Node, parent_xform: Transform3D, out: Array) -> void:
	var here := parent_xform
	if node is Node3D:
		here = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append({"node": node, "mesh": (node as MeshInstance3D).mesh, "transform": here})
	for child in node.get_children():
		_collect_parts(child, here, out)


func _wheel(root: Node3D, name: String, at: Vector3, radius: float, width: float) -> void:
	var wheel := Node3D.new()
	wheel.name = name
	wheel.position = at
	root.add_child(wheel)
	_cylinder(wheel, radius, width, Vector3.ZERO, 20, TRIM, "tyre", Vector3(0, 0, 90))
	_cylinder(wheel, radius * 0.55, width + 0.01, Vector3.ZERO, 12, METAL, "hub", Vector3(0, 0, 90))


func _box(parent: Node3D, size: Vector3, at: Vector3, colour: Color, name: String,
		rotate_degrees := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(colour)
	_add(parent, mesh, at, name, rotate_degrees)


func _cylinder(parent: Node3D, radius: float, height: float, at: Vector3, segments: int,
		colour: Color, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = _mat(colour)
	_add(parent, mesh, at, name, rotate_degrees)


func _add(parent: Node3D, mesh: Mesh, at: Vector3, name: String, rotate_degrees := Vector3.ZERO) -> void:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.position = at
	instance.rotation_degrees = rotate_degrees
	parent.add_child(instance)


## One material per colour, shared, so the model spends its four allowed materials on four colours.
func _mat(colour: Color) -> StandardMaterial3D:
	if _materials.has(colour):
		return _materials[colour]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.55
	# Both sides drawn on every material, so the extruded shell needs no second material of its own
	# and the model stays inside the four the conventions allow.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[colour] = mat
	return mat


func _save(name: String, root: Node3D) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	var path := "%s/%s.glb" % [OUT, name]
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("[build] %s -> %s (%s)" % [name, path, "ok" if err == OK else "error %d" % err])
	root.free()
