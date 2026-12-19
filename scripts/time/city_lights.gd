class_name CityLights
extends Node3D
## Everything that lights up when the street lights come on: lamp posts, lit windows, lit shop
## signs and the player's headlights.
##
## Lane A's chunk is one MultiMesh with one shared material, so none of this goes into it. Each
## layer here is its own MultiMesh with its own unshaded material: a whole city's worth of lit
## windows is one draw call, which is what keeps the night inside the frame budget.
##
## The ring is rebuilt when the player has moved far enough to matter or the hour has changed,
## not per frame, so a parked player costs nothing.

const MAX_LAMP_HEADS := 72
## How many of the nearest posts carry a real light. The compatibility renderer lights a mesh from
## a handful of omnis, so the ones behind the player would only cost the pool in front of him.
const MAX_LAMP_LIGHTS := 8
const MAX_WINDOWS := 1400
const MAX_SIGNS := 48
const RING_RADIUS_M := 170.0
const REBUILD_DISTANCE_M := 24.0

var city: Dictionary = {}
var clock: GameClock
var sky: SkyLight
var hours: ShopHours
var data: Dictionary = {}
var target: Node3D
var shop_type_of: Callable

var night := false
var rebuilds := 0

var _posts: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _windows: MultiMeshInstance3D
var _signs: MultiMeshInstance3D
var _headlight_lights: Array[SpotLight3D] = []
var _lamp_lights: Array[OmniLight3D] = []
var _ring_centre := Vector2(INF, INF)
var _last_half_hour := -1
var _last_visibility := 1.0
## How far the weather lets the player see, which is how far the lamps and windows are worth
## lighting: a khamsin drops the far ring out of sight, so lighting it would be work nobody sees.
var visibility_scale := 1.0


func setup(city_data: Dictionary, clock_data: GameClock, sky_data: SkyLight, hours_data: ShopHours,
		life_data: Dictionary, ring_target: Node3D, type_of: Callable) -> void:
	city = city_data
	clock = clock_data
	sky = sky_data
	hours = hours_data
	data = life_data
	target = ring_target
	shop_type_of = type_of

	_posts = _make_layer("LampPosts", _box_mesh(), MAX_LAMP_HEADS, false)
	_heads = _make_layer("LampHeads", _box_mesh(), MAX_LAMP_HEADS, true)
	_windows = _make_layer("LitWindows", _quad_mesh(), MAX_WINDOWS, true)
	_signs = _make_layer("ShopSigns", _box_mesh(), MAX_SIGNS, true)
	_build_headlights()
	_apply_night()
	rebuild(true)


func _box_mesh() -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	return mesh


func _quad_mesh() -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	return mesh


func _make_layer(layer_name: String, mesh: Mesh, capacity: int, unshaded: bool) -> MultiMeshInstance3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.roughness = 1.0
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	var instance := MultiMeshInstance3D.new()
	instance.name = layer_name
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _build_headlights() -> void:
	if target == null:
		return
	for side in [-0.45, 0.45]:
		var light := SpotLight3D.new()
		light.name = "Headlight%s" % ("L" if side < 0.0 else "R")
		light.position = Vector3(side, 0.75, -1.4)
		light.spot_range = 42.0
		light.spot_angle = 34.0
		light.light_energy = 9.0
		# Aimed a little at the road: level beams leave a one-metre-high light grazing the tarmac,
		# and a grazing beam on a flat road is the dimmest thing in the frame at night.
		light.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
		light.light_color = Color(1.0, 0.95, 0.85)
		light.shadow_enabled = false
		target.add_child(light)
		_headlight_lights.append(light)


## Move the headlights onto a different vehicle, which is what the garage does when the player
## swaps. The lamp and window layers do not care: they are the street's, not the vehicle's.
func attach(new_target: Node3D) -> void:
	for light in _headlight_lights:
		if is_instance_valid(light):
			light.queue_free()
	_headlight_lights.clear()
	target = new_target
	_build_headlights()
	_apply_night()


func tick(at_minutes: float) -> void:
	var want_night := sky != null and sky.lights_on(at_minutes)
	if want_night != night:
		night = want_night
		_apply_night()
	var half := int(floor(at_minutes / 30.0))
	if _ring_centre.x == INF or half != _last_half_hour or _moved_far() \
			or not is_equal_approx(visibility_scale, _last_visibility):
		rebuild()


func _moved_far() -> bool:
	if target == null:
		return false
	return Vector2(target.position.x, target.position.z).distance_to(_ring_centre) > REBUILD_DISTANCE_M


func rebuild(force: bool = false) -> void:
	if city.is_empty():
		return
	var centre := Vector2.ZERO
	if target != null:
		centre = Vector2(target.position.x, target.position.z)
	else:
		var spawn: Vector2 = city.get("spawn", Vector2.ZERO)
		centre = spawn
	_ring_centre = centre
	_last_half_hour = int(floor(clock.minutes / 30.0)) if clock != null else 0
	_last_visibility = visibility_scale
	rebuilds += 1
	_build_lamps(centre)
	_build_windows(centre)
	_build_signs(centre)
	_apply_night()


func _apply_night() -> void:
	for layer in [_posts, _heads, _windows, _signs]:
		if layer != null:
			(layer as MultiMeshInstance3D).visible = night
	for light in _headlight_lights:
		light.visible = night
	for light in _lamp_lights:
		light.visible = night


func _build_lamps(centre: Vector2) -> void:
	var graph: CityGraph = city.get("graph")
	var count := 0
	var feet: Array = []
	if graph != null:
		# Place the lit layer beside an actual graph edge. An angle picked around a junction
		# can put a night-only pole in the player's lane or directly through the chase camera.
		for edge in graph.edges:
			if count >= MAX_LAMP_HEADS:
				break
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			var from := graph.node_pos(int(edge["a"]))
			var to := graph.node_pos(int(edge["b"]))
			if from.distance_to(to) < 14.0:
				continue
			var width := float(edge["width"])
			var parts := StreetSection.of(width)
			var sidewalk: float = parts["sidewalk"]
			if sidewalk < 0.45:
				continue
			var normal := from.direction_to(to).orthogonal()
			var side := -1.0 if int(edge["a"]) % 2 else 1.0
			# A lamp per edge leaves a 50 m street with two posts and a black middle. Posts stand
			# every 20-25 m, so a long edge carries several and the pools along it overlap.
			var span := from.distance_to(to)
			var stops: Array = [0.5]
			if span > 60.0:
				stops = [0.2, 0.4, 0.6, 0.8]
			elif span > 30.0:
				stops = [0.3, 0.7]
			for stop: float in stops:
				if count >= MAX_LAMP_HEADS:
					break
				var foot := from.lerp(to, stop) + normal * side * (width * 0.5 - sidewalk * 0.40)
				if foot.distance_to(centre) > ring_radius():
					continue
				var basis := Basis(Vector3.RIGHT * 0.16, Vector3.UP * 4.4, Vector3.BACK * 0.16)
				_posts.multimesh.set_instance_transform(count, Transform3D(basis, Vector3(foot.x, 2.2, foot.y)))
				_posts.multimesh.set_instance_color(count, Color(0.22, 0.23, 0.25))
				var head := Basis(Vector3.RIGHT * 0.62, Vector3.UP * 0.2, Vector3.BACK * 0.34)
				_heads.multimesh.set_instance_transform(count, Transform3D(head, Vector3(foot.x, 4.5, foot.y)))
				_heads.multimesh.set_instance_color(count, Color(1.0, 0.86, 0.62))
				feet.append(Vector3(foot.x, 4.1, foot.y))
				count += 1
	_posts.multimesh.visible_instance_count = count
	_heads.multimesh.visible_instance_count = count
	_place_lamp_lights(feet, centre)


## The heads are unshaded paint: a bright rectangle with no light under it. A street of those over
## a road nothing lights is grey soup with lamps on it, so the nearest posts to the player carry a
## real omni as well. Shadows stay off: the pool is what reads, and a shadowed omni is the one
## thing on this street a phone cannot afford.
func _place_lamp_lights(feet: Array, centre: Vector2) -> void:
	for light in _lamp_lights:
		if is_instance_valid(light):
			light.queue_free()
	_lamp_lights.clear()
	var ordered := feet.duplicate()
	ordered.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x, a.z).distance_squared_to(centre) < Vector2(b.x, b.z).distance_squared_to(centre))
	for i in mini(ordered.size(), MAX_LAMP_LIGHTS):
		var foot: Vector3 = ordered[i]
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(foot.x, foot.y, foot.z)
		lamp.light_color = Color(1.0, 0.86, 0.62)
		lamp.light_energy = 6.0
		lamp.omni_range = 24.0
		lamp.omni_attenuation = 1.0
		lamp.shadow_enabled = false
		lamp.name = "StreetLamp"
		add_child(lamp)
		_lamp_lights.append(lamp)


## How many posts are actually lighting the street. The nodes are built once per rebuild and
## switched with the rest of the night, so by day this is zero and nothing is paid for them.
func lamp_lights() -> int:
	var on := 0
	for light in _lamp_lights:
		if is_instance_valid(light) and light.visible:
			on += 1
	return on


func _build_windows(centre: Vector2) -> void:
	var profiles: Dictionary = data.get("windows", {})
	var geometry: Dictionary = data.get("window_geometry", {})
	var width := float(geometry.get("width_m", 0.9))
	var height := float(geometry.get("height_m", 1.3))
	var ground := float(geometry.get("ground_floor_m", 3.6))
	var inset := float(geometry.get("inset_m", 0.08))
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var placed := 0
	for block in city.get("blocks", []):
		var lots: Array = block.get("lots", [])
		var kinds: Array = block.get("kinds", [])
		var heights: Array = block.get("heights", [])
		for i in lots.size():
			if placed >= MAX_WINDOWS:
				break
			var lot: Rect2 = lots[i]
			if lot.get_center().distance_to(centre) > ring_radius():
				continue
			var kind := String(kinds[i]) if i < kinds.size() else "painted_concrete"
			var profile: Dictionary = profiles.get(kind, profiles.get("painted_concrete", {}))
			if profile.is_empty():
				continue
			var storey_m := float(profile.get("storey_m", 3.0))
			var storeys := clampi(int(float(heights[i]) / storey_m) if i < heights.size() else 2, 1, 7)
			var columns := int(profile.get("columns", 3))
			var lit_fraction := float(profile.get("lit_night", 0.4))
			var colour := Color(String(profile.get("colour", "#ffcf94")))
			var along_x := lot.size.x >= lot.size.y
			var face_length := lot.size.x if along_x else lot.size.y
			var spacing := face_length / float(columns + 1)
			for row in storeys:
				for column in columns:
					if placed >= MAX_WINDOWS:
						break
					if rng.randf() > lit_fraction:
						continue
					var along := spacing * float(column + 1)
					var y := ground + float(row) * storey_m + height * 0.5
					for side in [1.0, -1.0]:
						if placed >= MAX_WINDOWS:
							break
						var pos := Vector3.ZERO
						var normal := Vector3.ZERO
						if along_x:
							pos = Vector3(lot.position.x + along, y, lot.get_center().y + side * (lot.size.y * 0.5 + inset))
							normal = Vector3(0.0, 0.0, side)
						else:
							pos = Vector3(lot.get_center().x + side * (lot.size.x * 0.5 + inset), y, lot.position.y + along)
							normal = Vector3(side, 0.0, 0.0)
						var shade := rng.randf_range(0.6, 1.0)
						_windows.multimesh.set_instance_transform(placed, quad_transform(pos, normal, width, height))
						_windows.multimesh.set_instance_color(placed, Color(colour.r * shade, colour.g * shade, colour.b * shade, 1.0))
						placed += 1
	_windows.multimesh.visible_instance_count = placed


func _build_signs(centre: Vector2) -> void:
	var graph: CityGraph = city.get("graph")
	var placed := 0
	if graph == null or hours == null or clock == null:
		_signs.multimesh.visible_instance_count = 0
		return
	for node_id in graph.nodes_of_kind(CityGraph.NodeKind.SHOP):
		if placed >= MAX_SIGNS:
			break
		var pos: Vector2 = graph.node_pos(node_id)
		if pos.distance_to(centre) > ring_radius():
			continue
		var shop_type := String(shop_type_of.call(node_id)) if shop_type_of.is_valid() else "shopfront"
		if not hours.is_open(shop_type, clock.minutes):
			continue
		var nearest := _nearest_neighbour(graph, node_id)
		var toward := (nearest - pos).normalized() if nearest != pos else Vector2.RIGHT
		var at := pos + toward * 2.4
		var hue := fposmod(float(shop_type.hash() % 1000) / 1000.0, 1.0)
		var colour := Color.from_hsv(hue, 0.45, 1.0)
		var basis := Basis(Vector3.RIGHT * 2.2, Vector3.UP * 1.1, Vector3.BACK * 0.18)
		_signs.multimesh.set_instance_transform(placed, Transform3D(basis, Vector3(at.x, 3.4, at.y)))
		_signs.multimesh.set_instance_color(placed, colour)
		placed += 1
	_signs.multimesh.visible_instance_count = placed


func _nearest_neighbour(graph: CityGraph, node_id: int) -> Vector2:
	var here := graph.node_pos(node_id)
	var best := here
	var best_distance := INF
	for other in graph.neighbours(node_id):
		var distance := here.distance_squared_to(graph.node_pos(other))
		if distance < best_distance:
			best_distance = distance
			best = graph.node_pos(other)
	return best


static func quad_transform(center: Vector3, normal: Vector3, width: float, height: float) -> Transform3D:
	var z := normal.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x * width, y * height, z), center)


## The radius the lamps and the lit windows are worth building out to.
func ring_radius() -> float:
	return RING_RADIUS_M * clampf(visibility_scale, 0.2, 1.0)


## Hand in the weather's visibility, so a khamsin stops lighting a ring nobody can see.
func set_visibility(scale: float) -> void:
	visibility_scale = clampf(scale, 0.2, 1.0)


func lamp_count() -> int:
	return _heads.multimesh.visible_instance_count if _heads != null else 0


func window_count() -> int:
	return _windows.multimesh.visible_instance_count if _windows != null else 0


func sign_count() -> int:
	return _signs.multimesh.visible_instance_count if _signs != null else 0


func headlights_on() -> bool:
	for light in _headlight_lights:
		if light.visible:
			return true
	return false


## What the night costs the frame: four layers, so four draw calls, whatever the hour.
func draw_calls() -> int:
	var count := 0
	for layer in [_posts, _heads, _windows, _signs]:
		if layer != null and (layer as MultiMeshInstance3D).visible and (layer as MultiMeshInstance3D).multimesh.visible_instance_count > 0:
			count += 1
	return count


func triangles() -> int:
	if not night:
		return 0
	var tris := 0
	tris += lamp_count() * 24  # a post and a head, twelve triangles each
	tris += window_count() * 2
	tris += sign_count() * 12
	return tris
