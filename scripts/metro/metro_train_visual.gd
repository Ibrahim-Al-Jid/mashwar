extends Node3D
## Draws a consist in three batches: cab and trailer bodies, and a door layer that can move
## without duplicating each car. Not a second timetable: the caller supplies distance and dwell.
const Stock = preload("res://scripts/metro/metro_stock.gd")
const GAUGE_M := 1.435
const TRACK_LANE_M := 2.25
const RAIL_HEIGHT_M := 0.12
const COUPLER_GAP_M := 0.24

var stock_name := ""
var car_count := 0
var pitch_m := 0.0
var _cab_bodies: MultiMesh
var _trailer_bodies: MultiMesh
var _doors: MultiMesh
var _interior: MultiMesh
## A real node standing in the leading carriage. Anything that has to be inside a car - a camera
## recording a take, most of all - can be parented to it instead of recomputing where the car is.
var ride_car: Node3D
var _door_phase := -1
var _batch_nodes: Array[MultiMeshInstance3D] = []


func setup(stock: String, cars: int) -> void:
	if not Stock.PROFILES.has(stock) or _invalid_formation(cars):
		return
	stock_name = stock
	car_count = cars
	pitch_m = (Stock.PROFILES[stock]["size"] as Vector3).z + COUPLER_GAP_M
	_cab_bodies = _batch("Cabs", Stock.body(stock, true), 2)
	_trailer_bodies = _batch("Trailers", Stock.body(stock, false), car_count - 2)
	_doors = _batch("SlidingDoors", Stock.doors(stock, 0.0), car_count)
	_interior = _batch("Interior", Stock.interior(Stock.PROFILES[stock]), car_count)
	ride_car = Node3D.new()
	ride_car.name = "RideCar"
	add_child(ride_car)


func _invalid_formation(cars: int) -> bool:
	return cars < 2 or cars > 12


func pose(points: PackedVector2Array, centre_m: float, direction: int, lane_m: float,
		deck_y: float, opening: float, ride_index: int = 0) -> void:
	if _cab_bodies == null or points.size() < 2:
		return
	var phase := clampi(roundi(opening * 5.0), 0, 5)
	if phase != _door_phase:
		_doors.mesh = Stock.doors(stock_name, opening)
		_door_phase = phase
	for i in car_count:
		var xf := car_frame(points, centre_m, direction, lane_m, deck_y, i)
		if i in [0, car_count - 1]:
			_cab_bodies.set_instance_transform(0 if i == 0 else 1, xf)
		else:
			_trailer_bodies.set_instance_transform(i - 1, xf)
		_doors.set_instance_transform(i, xf)
		_interior.set_instance_transform(i, xf)
		# The carriage a passenger rides in is the one he stepped into, not the leading one: the
		# lead car of a nine-car set stands nearly ninety metres up the platform from the door he
		# boards at, so riding in it puts the camera off the end of the platform the take is about.
		if i == clampi(ride_index, 0, car_count - 1) and ride_car != null:
			ride_car.transform = xf
	_refresh_bounds()


## Godot culls a MultiMesh by its AABB and never recomputes it when instance transforms move, so a
## posed set keeps the bounds of wherever it was first built and vanishes as soon as it leaves them.
## Rebuild the box from the instances' real places every pose, and keep a margin so a carriage on
## the edge of the view never pops out.
func _refresh_bounds() -> void:
	for batch in [_cab_bodies, _trailer_bodies, _doors, _interior]:
		var mm: MultiMesh = batch
		if mm == null or mm.mesh == null or mm.instance_count == 0:
			continue
		var mesh_box: AABB = mm.mesh.get_aabb()
		var box := AABB()
		for i in mm.instance_count:
			var here: AABB = mm.get_instance_transform(i) * mesh_box
			box = here if i == 0 else box.merge(here)
		mm.custom_aabb = box.grow(2.0)
		# The instance node culls by its own box, which it takes from the MultiMesh; it has to be
		# told as well or the batch is dropped before the MultiMesh's box is ever consulted.
		for node in _batch_nodes:
			if node.multimesh == mm:
				node.custom_aabb = box.grow(2.0)


## Where one carriage of the set stands. The passenger riding in it is pinned to this frame, so the
## carriage he is in and the carriage drawn around him can never drift apart.
func car_frame(points: PackedVector2Array, centre_m: float, direction: int, lane_m: float,
		deck_y: float, index: int) -> Transform3D:
	var along := centre_m + (float(car_count - 1) * 0.5 - float(index)) * pitch_m * float(direction)
	var a := at_distance(points, along - pitch_m * 0.33)
	var b := at_distance(points, along + pitch_m * 0.33)
	var p := a.lerp(b, 0.5)
	var tangent := a.direction_to(b)
	p += Vector2(tangent.y, -tangent.x) * lane_m
	var heading := tangent * float(direction)
	var xf := Transform3D(Basis.looking_at(Vector3(heading.x, 0.0, heading.y)), Vector3(p.x, deck_y, p.y))
	if index == car_count - 1:
		xf.basis = xf.basis.rotated(Vector3.UP, PI)
	return xf


func _batch(label: String, mesh: Mesh, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	add_child(view)
	_batch_nodes.append(view)
	return batch


static func path_length(points: PackedVector2Array) -> float:
	var metres := 0.0
	for i in range(1, points.size()):
		metres += points[i - 1].distance_to(points[i])
	return metres


## Extrapolate at ends so each carriage still has its own place when the lead arrives.
static func at_distance(points: PackedVector2Array, metres: float) -> Vector2:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var run := a.distance_to(b)
		if run < 0.01:
			continue
		if metres <= run or i == points.size() - 1:
			return a.lerp(b, metres / run)
		metres -= run
	return points[points.size() - 1]


## In the current local rail graph a station chooses the nearest junction. On a straight track
## that sometimes puts the last junction past the stop. Do not render that reversal as a loop.
static func display_path(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() <= 2:
		return points
	var a := points[0]
	var b := points[points.size() - 1]
	var axis := a.direction_to(b)
	if axis.length_squared() < 0.5:
		return points
	for point in points:
		if absf((point - a).cross(axis)) > 0.25:
			return points
	return PackedVector2Array([a, b])
