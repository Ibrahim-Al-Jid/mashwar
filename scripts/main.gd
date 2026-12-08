extends Node3D
## Application root. Phase 1.2: generate the district from its seed and show it.

const VERSION := "0.1.0"
const SPEC_PATH := "res://data/districts/ain_shams.json"
const DEFAULT_SEED := 1234567

var city: Dictionary = {}
var view: CityView
var camera: Camera3D

var _fly_speed := 60.0


func _ready() -> void:
	print("[mashwar] boot %s, Godot %s, %s" % [VERSION, Engine.get_version_info().string, OS.get_name()])
	var spec := DistrictSpec.load_file(SPEC_PATH)
	if spec.is_empty():
		push_error("no district spec; nothing to show")
		return
	city = CityGenerator.generate(spec, DEFAULT_SEED)
	var graph: CityGraph = city["graph"]
	print("[mashwar] district %s: %d nodes, %d edges, %d blocks, %d shops, %d homes, fingerprint %s" % [
		spec["id"], graph.nodes.size(), graph.edges.size(), city["blocks"].size(),
		city["shops"].size(), city["homes"].size(), graph.fingerprint().substr(0, 16),
	])
	_build_environment()
	view = CityView.new()
	view.name = "City"
	add_child(view)
	view.build(city)
	_build_camera()
	_build_hud()


func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.05
	sun.light_color = Color(1.0, 0.94, 0.84)
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.62, 0.70, 0.78)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.58, 0.62)
	environment.ambient_light_energy = 0.9
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	var size: Vector2 = city["size"]
	var station: Vector2 = (city["graph"] as CityGraph).node_pos(city["station"]["node"])
	camera.far = 1200.0
	camera.fov = 62.0
	add_child(camera)
	camera.position = Vector3(station.x - 90.0, 95.0, station.y + 110.0)
	camera.look_at(Vector3(station.x, 0.0, station.y), Vector3.UP)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.name = "Info"
	label.text = "Ain Shams, seed %d" % DEFAULT_SEED
	label.position = Vector2(24, 20)
	layer.add_child(label)


func _process(delta: float) -> void:
	# Free camera for inspecting the block-out. Replaced by the chase camera in 1.3.
	if camera == null:
		return
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move -= camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_S):
		move += camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_A):
		move -= camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_D):
		move += camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_Q):
		move -= Vector3.UP
	if Input.is_key_pressed(KEY_E):
		move += Vector3.UP
	if move != Vector3.ZERO:
		camera.position += move.normalized() * _fly_speed * delta
