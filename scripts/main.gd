extends Node3D
## Application root. Phase 1: generate the district, spawn the tuk-tuk at the garage, drive.

const VERSION := "0.1.0"
const SPEC_PATH := "res://data/districts/ain_shams.json"
const VEHICLE_ID := "tuk_tuk"
const DEFAULT_SEED := 1234567

var city: Dictionary = {}
var view: CityView
var vehicle: Vehicle
var camera: ChaseCamera

var _autodrive := OS.has_environment("MASHWAR_AUTODRIVE")
var _hud: Label
var _spawn_position := Vector3.ZERO
var _spawn_heading := 0.0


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
	_spawn_vehicle()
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


func _spawn_vehicle() -> void:
	var spec := VehicleSpec.load_one(VEHICLE_ID)
	if spec.is_empty():
		push_error("no vehicle spec")
		return
	vehicle = Vehicle.new()
	vehicle.name = "Vehicle"
	vehicle.setup(spec)
	add_child(vehicle)
	var spawn: Vector2 = city["spawn"]
	_spawn_position = Vector3(spawn.x, 0.05, spawn.y)
	_spawn_heading = 0.0
	vehicle.position = _spawn_position
	vehicle.collided.connect(_on_vehicle_collided)


func _build_camera() -> void:
	camera = ChaseCamera.new()
	camera.name = "ChaseCamera"
	camera.fov = 68.0
	camera.far = 900.0
	add_child(camera)
	camera.follow(vehicle)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	_hud = Label.new()
	_hud.name = "Info"
	_hud.position = Vector2(24, 18)
	_hud.add_theme_font_size_override("font_size", 22)
	layer.add_child(_hud)
	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "W or up to drive, S or down to reverse, A and D to steer, space to brake, R to reset"
	hint.position = Vector2(24, 52)
	hint.add_theme_color_override("font_color", Color(0.85, 0.83, 0.78))
	layer.add_child(hint)


func _physics_process(_delta: float) -> void:
	if vehicle == null:
		return
	var throttle := 0.0
	if _autodrive:
		throttle = 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 1.0
	var steer := 0.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer -= 1.0
	vehicle.set_input(throttle, steer, Input.is_key_pressed(KEY_SPACE))
	if Input.is_key_pressed(KEY_R):
		_reset_vehicle()
	if _hud != null:
		_hud.text = "%s  %d km/h" % [city["spec"]["name"], int(round(vehicle.speed_kmh()))]


func _reset_vehicle() -> void:
	vehicle.position = _spawn_position
	vehicle.rotation.y = _spawn_heading
	vehicle.speed = 0.0


func _on_vehicle_collided(impact_speed: float) -> void:
	print("[mashwar] impact at %.1f m/s" % impact_speed)
