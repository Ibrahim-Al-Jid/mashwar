extends Node3D
## Application root: generate the district, spawn the tuk-tuk, offer jobs, deliver them,
## and keep the money and the job in a save file that survives the app being killed.

const VERSION := "0.6.0"
const DISTRICT_DIR := "res://data/districts/"
const VEHICLE_ID := "tuk_tuk"
const DEFAULT_SEED := 1234567
const PICKUP_COLOUR := Color(0.95, 0.60, 0.12)
const DROP_COLOUR := Color(0.20, 0.70, 0.72)

var city: Dictionary = {}
var view: CityView
var vehicle: Vehicle
var camera: ChaseCamera
var state := GameState.new()
var jobs := JobSystem.new()
var pause_menu: PauseMenu
## Every screen the player can open is pushed here, so each one has a way back to where it came
## from and the pause menu returns when the last of them closes.
var screens: ScreenRouter
var touch: TouchControls
var hud: Hud
var garage: Garage
## The rich garage screen, mounted on G: the phase 5 garage rather than the picker. The picker
## stays behind MASHWAR_SHOW_GARAGE as a debug door.
var garage_screen: GarageScreen = null
## The first shift's six steps, attached to the job the game already runs.
var onboarding: Onboarding = null
## The levels the player has bought, per vehicle. It is the only place an upgrade is paid for, so
## it is created once for the session and handed to the screen that sells them.
var upgrade_levels := UpgradeLevels.new()
var life: CityLife
## The day the player is playing, the days behind it, and the address he rests at. One of each,
## held here: two shifts would fold the same day twice.
var shift: Shift = null
var lifetime: Lifetime = null
var home: Home = null
## The ladder the player has climbed. It is the save's own object, never a new one: a fresh
## Reputation has an empty ledger and would wipe what the save restored.
var reputation: Reputation = null
var _rest_refused_day := -2
var settings := Settings.new()
## The title screen, while it is up. It is a root rather than a stack screen: the player arrives on
## it with nothing explained, and leaving it is a choice (Continue, New game, Quit), not a back press.
var main_menu: MainMenu = null
## Where the settings page was opened from, so closing it returns to the page that asked for it.
var _settings_from := "pause"
## Where the open screen stack was opened from: the pause menu (it comes back when the last page
## closes) or the HUD (the player goes back to driving).
var _screens_from := "pause"
var settings_screen: SettingsScreen
var _settings_layer: CanvasLayer
var _markers: Node3D
var _pickup_marker: MeshInstance3D
var _drop_marker: MeshInstance3D
var _hold := 0.0
var _auto_path := PackedInt64Array()
var _auto_index := 0
var _auto_target := Vector2.INF
var _auto_replan := 0.0
var _unstuck := 0.0
var _autoplay := OS.has_environment("MASHWAR_AUTOPLAY")
var _backgrounded_at := 0
## A phone can be killed at any moment and there is no callback for that, so what the player is
## doing is written down every few seconds as well as at every state change.
const AUTOSAVE_SECONDS := 5.0
var _autosave := 0.0
var _autoplay_press := false
var _interact_was_down := false
## The passenger side of the station: the board, the ticket and the gate line, at the station the
## player is standing in.
var station_access = preload("res://scripts/metro/station_access.gd").new()
var _spawn_position := Vector3.ZERO
var _autodrive := OS.has_environment("MASHWAR_AUTODRIVE")
var _minimap_marker := Vector2.INF
## The player on foot. 4.9 wrote the walker and its test proves it, but nothing in the game ever
## built one, so the character could not get out of the vehicle at all. The walker's own state is
## the single answer to "is he driving or walking": the camera and the input both read it.
var walker: Walker = null
## The sets drawn around the player. It follows him on foot as well as in the vehicle, because the
## platform he stands on is where the train he is waiting for has to appear.
var metro_trains: Node3D = null
var _on_foot := false
## The people at each station, drawn. StationCrowd was written and tested in phase 4 and built by
## nothing in the game, so the crowd existed in the suite and never on the street; this is the
## call site that puts it in the running scene, one view per station, two draw calls each.
var station_crowd: StationCrowd = null
var station_crowd_views: Array[StationCrowdView] = []
var _crowd_refresh := 0.0
## The crowd moves at walking pace, so it is stepped and redrawn twice a second rather than every
## frame: forty people a station cost a third of a millisecond a refresh.
const CROWD_REFRESH_S := 0.5

## The sound of the game, all five parts built and tested by the audio lane and none of which was in
## the running game until phase 4: the engine and horn of the vehicle under the player, the
## district's bed and crowd, the trains near the line, the interface's own tones, and the radio.
## docs/PLAN.md section 10 is the mix this follows: five buses, the trims, and the ducking.
var vehicle_audio: VehicleAudio
var ambience: Ambience
var train_audio: TrainAudio
var ui_audio: UiAudio
var radio: Radio
## His own feet. The one audio part that is not the vehicle, the street or the station: he walks the
## city, and a city he walks silently is the gap this closes.
var footsteps: FootstepAudio
## Whether the horn is down, from the key or the on-screen button. VehicleAudio owns the rising edge,
## so this only reports the state: held is not pressed-again.
var _horn_held := false
var _fuel_cued := false
## The districts the player has been told about this session, so a blurb is read once rather than
## every time he crosses the same street.
var _district_seen := {}
var _horn_button: Button


func _ready() -> void:
	print("[mashwar] boot %s, Godot %s, %s" % [VERSION, Engine.get_version_info().string, OS.get_name()])
	# The buses before the first voice: AudioDirector builds them and nothing else does.
	AudioDirector.ensure()
	settings.read()
	var saved := SaveSystem.load_game()
	if not saved.is_empty():
		state.from_dict(saved.get("state", {}))
	else:
		state.city_seed = DEFAULT_SEED
	# A district is a data file. MASHWAR_DISTRICT picks one for the screenshot and test runs
	# without touching the save.
	if OS.has_environment("MASHWAR_DISTRICT"):
		state.district = OS.get_environment("MASHWAR_DISTRICT")
	var spec := DistrictSpec.load_file("%s%s.json" % [DISTRICT_DIR, state.district])
	if spec.is_empty():
		push_error("no district spec for %s; nothing to show" % state.district)
		return
	city = CityGenerator.generate(spec, state.city_seed)
	var graph: CityGraph = city["graph"]
	print("[mashwar] district %s: %d nodes, %d edges, %d blocks, %d shops, %d homes, fingerprint %s" % [
		spec["id"], graph.nodes.size(), graph.edges.size(), city["blocks"].size(),
		city["shops"].size(), city["homes"].size(), graph.fingerprint().substr(0, 16),
	])
	view = CityView.new()
	view.name = "City"
	add_child(view)
	view.build(city)
	_spawn_vehicle()
	_build_camera()
	_build_markers()
	hud = Hud.new()
	hud.name = "HUD"
	add_child(hud)
	# The corner window and the button that opens the map screen: the minimap reads the city once.
	hud.setup_minimap(city)
	hud.map_requested.connect(func() -> void: _open_map("hud"))
	# The day is built before the first offer: a job is only offered from a shop that is open,
	# and that rule needs a clock to exist first.
	_build_city_life(saved)
	# CityLife supplies its own WorldEnvironment and sun. The static setup is a fallback,
	# otherwise its daylight keeps lighting walls after the clock has turned the sun off.
	if life == null or life.sky == null:
		_build_environment()
	if life != null and life.metro != null:
		metro_trains = preload("res://scripts/metro/metro_trains.gd").new()
		metro_trains.name = "MetroTrains"
		metro_trains.setup(view.metro, life.metro, view.station_reports, vehicle)
		add_child(metro_trains)
	_build_station_crowds()
	# The ticket office and the gate line, reachable from the street: the furniture is drawn by
	# StationBuilder, this is what a press near it means.
	station_access.setup(view.station_reports, view.ticket_offices)
	# The metro strip is built from the alignment the city just built, so it draws the line the
	# player can actually reach.
	if view != null and view.metro != null:
		hud.setup_line_strip(view.metro)
	_build_session(saved)
	Locale.shared().set_language(settings.language)
	_apply_settings()
	_start_jobs(saved)
	_build_screens()
	_build_pause_menu()
	_build_garage()
	_build_audio()
	if saved.has("upgrades"):
		upgrade_levels.from_dict(saved.get("upgrades", {}))
	Controls.install()
	_build_onboarding()
	_build_touch_controls()
	# Text steps, night dim and the rest of 8.6 apply once, after the HUD and every screen exist.
	A11y.shared().restyle(self)
	_build_dim()
	if OS.has_environment("MASHWAR_SHOW_PAUSE"):
		pause_menu.open()
	if OS.has_environment("MASHWAR_SHOW_GARAGE"):
		garage.open(state.vehicle_id)
	if OS.has_environment("MASHWAR_SHOW_SETTINGS"):
		_open_settings()
	if saved.is_empty():
		jobs.offer()
	else:
		print("[mashwar] resumed save: EGP %d, %d deliveries, job %s" % [int(state.money), state.deliveries, jobs.state_name()])
	# The accessibility choices are applied here rather than only where they are changed, so the
	# first frame is already the screen the player left.
	A11y.shared().changed.connect(_apply_a11y)
	_apply_a11y()
	_open_front_door(saved.is_empty())


## The title screen: the one place a stranger arrives with nothing explained and has to be able to
## start, change how the game behaves, or leave. A fresh install opens it with no Continue, because
## a dead button teaches a player that the menu lies. Tests and the smoke run skip it with
## MASHWAR_SKIP_MENU, so the delivery probe still drives from the first frame.
func _open_front_door(fresh: bool) -> void:
	if _autoplay or OS.has_environment("MASHWAR_SKIP_MENU") or _scripted_run():
		if fresh:
			_save_now()
		return
	get_tree().paused = true
	main_menu = MainMenu.open(self, not fresh)
	main_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	main_menu.chosen.connect(_on_menu_chosen)


## Whether this run is driven by a script rather than by a person: the tests and the captures
## start the game itself, because a title screen nobody can press is a title screen that stalls
## them. The title screen is for the player arriving, and a script is not one.
func _scripted_run() -> bool:
	var loop: MainLoop = Engine.get_main_loop()
	return loop != null and loop.get_script() != null


func _on_menu_chosen(action: String) -> void:
	match action:
		"continue":
			_close_front_door()
		"new_game":
			_start_new_game()
		"settings":
			_open_settings("menu")
		"credits":
			_open_credits("menu")
		"quit":
			_on_save_and_quit()


## Continue: the world the game already built is the one he left, so the menu simply steps aside
## and the shift starts from the frame the game reached before the title came up.
func _close_front_door() -> void:
	if main_menu != null:
		main_menu.close()
		main_menu = null
	get_tree().paused = false
	_save_now()


## New game: the save goes, and the scene is built again from nothing so the district, the job, the
## guide and the day are all the ones a fresh install gets rather than the ones this run has been
## living in.
## The night dim: one layer over the world at the strength the player chose, taking no presses so a
## dimmed screen still plays. It is built once and its alpha follows the slider.
var _dim_layer: CanvasLayer = null
var _dim_rect: ColorRect = null


func _build_dim() -> void:
	_dim_layer = A11y.shared().dim_overlay()
	_dim_rect = _dim_layer.get_node_or_null("Dim") as ColorRect
	add_child(_dim_layer)


## Every accessibility choice in one place: the text sizes, the dim, and the pad's side. Called at
## boot and again whenever a choice changes, so a setting and the screen cannot drift apart.
func _apply_a11y() -> void:
	var a11y := A11y.shared()
	a11y.restyle(self)
	if _dim_rect != null:
		_dim_rect.color = Color(0.0, 0.0, 0.0, a11y.night_alpha())
	if touch != null:
		touch.place_for(get_viewport().get_visible_rect().size)


func _start_new_game() -> void:
	SaveSystem.clear()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _start_jobs(saved: Dictionary) -> void:
	jobs.name = "Jobs"
	add_child(jobs)
	jobs.setup(city, state.city_seed)
	if life != null:
		jobs.availability = life.gate
	jobs.set_vehicle(vehicle.spec)
	jobs.offered.connect(_on_job_offered)
	jobs.accepted.connect(_on_job_state_changed)
	jobs.loaded.connect(_on_job_state_changed)
	jobs.delivered.connect(_on_job_delivered)
	jobs.expired.connect(_on_job_expired)
	jobs.loaded.connect(_on_job_loaded)
	jobs.cargo_refused.connect(_on_cargo_refused)
	# A save belongs to the district it was written in: its vehicle position and its job
	# point at nodes of that district's graph, so loading them into another district puts
	# the vehicle inside a building and the job at a node that does not exist here.
	var saved_district := String(saved.get("state", {}).get("district", ""))
	var carries_this_district := saved_district == "" or saved_district == state.district
	if not saved.is_empty() and carries_this_district:
		jobs.restore(saved.get("job", {}), int(saved.get("job_state", 0)), float(saved.get("job_accepted_at", -1.0)), float(saved.get("clock", 0.0)))
		var vehicle_data: Dictionary = saved.get("vehicle", {})
		var pos: Array = vehicle_data.get("pos", [])
		if pos.size() == 3:
			# Height is not part of a flat city, and an old save can carry a bad one, so
			# only the ground-plane coordinates are trusted.
			vehicle.position = _road_position(Vector2(float(pos[0]), float(pos[2])))
			vehicle.rotation.y = float(vehicle_data.get("rot_y", 0.0))
		# The tank and the body are the player's, not the session's: a save that has them puts
		# them back, and one written before they were kept leaves the vehicle as it was built.
		if vehicle_data.has("fuel_l"):
			vehicle.fuel_l = clampf(float(vehicle_data["fuel_l"]), 0.0, vehicle.fuel_capacity_l)
		if vehicle_data.has("body_health"):
			vehicle.body_health = clampf(float(vehicle_data["body_health"]), 0.0, 1.0)
		# A job that was loaded when the app was killed comes back loaded, with its load in the
		# back and the damage that load has taken.
		if jobs.state == JobSystem.State.LOADED:
			var cargo_data: Dictionary = saved.get("loaded_cargo", {})
			if not cargo_data.is_empty():
				jobs.loaded_cargo = Cargo.from_dict(cargo_data)
				vehicle.carry(jobs.loaded_cargo)
	if jobs.current == null:
		jobs.offer()


## The city's day: the clock, the light, the street life and the metro service. It is one node,
## so everything lane B owns is reachable from here and nothing of it is spread through the
## rest of the root.
## One StationCrowd for the city and one StationCrowdView per station. The stations are the ones
## the metro alignment actually built, so a crowd stands where a station stands.
func _build_station_crowds() -> void:
	if view == null or view.metro == null or life == null or life.metro == null:
		return
	var stations: Array = []
	for report in view.station_reports:
		var station := view.metro.station_named(str(report["name"]))
		var lines: Array = station.get("lines", [])
		var frontage: Dictionary = report["frontage"]
		var platforms: Array = report.get("platforms", [])
		var door: Vector2 = report["door"]
		var platform: Vector3 = platforms[0] if not platforms.is_empty() else Vector3(door.x, 0.0, door.y)
		stations.append({
			"name": String(report["name"]),
			"line": String(lines[0]) if not lines.is_empty() else "",
			"street": frontage["street"], "frontage": frontage,
			"gate": door, "platform": Vector2(platform.x, platform.z),
		})
	if stations.is_empty():
		return
	var crowd := StationCrowd.new()
	if not crowd.setup(stations, life.density, life.metro, life.timetable):
		return
	station_crowd = crowd
	for station in stations:
		var crowd_view := StationCrowdView.new()
		crowd_view.name = "Crowd_%s" % String(station["name"])
		if not crowd_view.setup(crowd, String(station["name"])):
			crowd_view.free()
			continue
		crowd_view.pavement_height = float(station["frontage"]["kerb_height"])
		add_child(crowd_view)
		crowd_view.refresh()
		station_crowd_views.append(crowd_view)
	print("[mashwar] station crowds: %d stations, %d people at %s" % [
		station_crowd_views.size(), _crowd_shown(), life.clock.clock_text()])


## How many people the crowds are showing across every station.
func _crowd_shown() -> int:
	var shown := 0
	for crowd_view in station_crowd_views:
		shown += int(crowd_view.visible_people())
	return shown


func _build_city_life(saved: Dictionary) -> void:
	life = CityLife.new()
	life.name = "CityLife"
	add_child(life)
	var saved_clock: Dictionary = {}
	if not saved.is_empty():
		saved_clock = saved.get("day_clock", {})
	if not life.setup(city, vehicle, state.district, saved_clock):
		push_error("the city's day did not build; the game runs without a clock")
		life.queue_free()
		life = null
		return
	print("[mashwar] %s, %s, %s" % [life.clock.clock_text(), life.service_state(), life.clock.mode_name() + " clock"])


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
	var built := VehicleSpec.make(state.vehicle_id)
	if built == null:
		push_error("no vehicle spec for %s" % state.vehicle_id)
		return
	vehicle = built
	add_child(vehicle)
	# A vehicle the save has driven before comes back with its own tank and body.
	state.restore_vehicle(vehicle)
	var spawn: Vector2 = city["spawn"]
	_spawn_position = Vector3(spawn.x, 0.05, spawn.y)
	vehicle.position = _road_position(spawn)
	if view != null and view.streamer != null:
		view.streamer.target = vehicle
	vehicle.collided.connect(_on_vehicle_collided)
	_build_walker()


## Where the vehicle may stand: a road node that is not inside a building footprint. A resumed
## session used to come back wherever it was saved, and the save can hold a position inside a
## building (a body inside a box translates through it until it leaves), so the player began the
## game indoors and the walker had nowhere to step. The nearest road node outside every lot is used
## instead, and the move is logged so a bad save is visible rather than silent.
func _road_position(at: Vector2) -> Vector3:
	var graph: CityGraph = city["graph"]
	var best := Vector2.INF
	var best_distance := INF
	for node in graph.nodes:
		var pos: Vector2 = node["pos"]
		if _inside_a_lot(pos):
			continue
		var distance := pos.distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = pos
	if best == Vector2.INF:
		push_warning("no road node outside a building lot; %s is used as given" % at)
		return Vector3(at.x, Vehicle.ROAD_Y, at.y)
	if best.distance_to(at) > 0.01:
		push_warning("moved from %s, which is inside a building, to the road at %s (%.2f m)" % [
			at, best, best.distance_to(at)])
	return Vector3(best.x, Vehicle.ROAD_Y, best.y)


## Whether a ground position falls inside a building footprint. The lots are the rectangles the
## chunks build collision from, so this is the same test as standing in a wall.
func _inside_a_lot(at: Vector2) -> bool:
	for block in city["blocks"]:
		for value in block.get("lots", []):
			var lot: Rect2 = value
			if lot.grow(0.9).has_point(at):
				return true
	return false


func _build_camera() -> void:
	camera = ChaseCamera.new()
	camera.name = "ChaseCamera"
	camera.fov = 68.0
	camera.far = 900.0
	add_child(camera)
	camera.follow(vehicle)


## The player, built once with the vehicle he starts in. He starts inside it, so nothing has to put
## him there.
func _build_walker() -> void:
	walker = Walker.new()
	walker.name = "Walker"
	add_child(walker)
	walker.setup(vehicle)
	walker.entered_vehicle.connect(_on_entered_vehicle)
	walker.left_vehicle.connect(_on_left_vehicle)
	if footsteps != null:
		footsteps.setup(walker)


## He is out. The camera moves to his head anchor on the same chase rig the vehicle uses, so it
## keeps that rig's wall clearance instead of snapping to a second camera with different rules.
func _on_left_vehicle() -> void:
	_on_foot = true
	if vehicle_audio != null:
		vehicle_audio.door()
	if camera != null and walker != null:
		# The head anchor is inside his own capsule, so the rig has to know whose body to ignore.
		camera.exclude_target = walker
		# A person's boom starts at his chest and sits lower than a vehicle's: at 3.5 m it starts
		# inside the top of any building he stands next to, and the rig climbs over it every time.
		camera.boom_lift = 1.1
		camera.boom_height = 2.0
		camera.follow(walker.head_anchor)
	if metro_trains != null:
		metro_trains.focus = walker


func _on_entered_vehicle() -> void:
	_on_foot = false
	if vehicle_audio != null:
		vehicle_audio.door()
	if camera != null and vehicle != null:
		camera.exclude_target = null
		camera.boom_lift = ChaseCamera.LOOK_HEIGHT + 0.7
		camera.boom_height = ChaseCamera.HEIGHT
		camera.follow(vehicle)
	if metro_trains != null:
		metro_trains.focus = vehicle


## Out of the vehicle on the driver's side, or back in if he is standing at the door.
func toggle_on_foot() -> void:
	if walker == null:
		return
	if _on_foot:
		if walker.can_enter():
			walker.enter_vehicle()
	else:
		walker.exit_vehicle(walker.driver_door_point())


## On foot the same pad walks him: forward and back on the throttle and brake, sideways on the
## stick, and the rig yaw is the camera's, so a push walks him the way the picture faces.
func _walk_input() -> void:
	var pad := settings.controls()
	var forward: float = float(pad["throttle"]) - float(pad["brake"])
	var sideways: float = float(pad["steer"])
	if touch != null and touch.visible:
		forward += touch.throttle
		sideways += touch.steer
	var rig_yaw: float = camera.global_rotation.y if camera != null else 0.0
	walker.set_move_input(Vector2(clampf(sideways, -1.0, 1.0), clampf(forward, -1.0, 1.0)), false, rig_yaw)


func _build_markers() -> void:
	_markers = Node3D.new()
	_markers.name = "JobMarkers"
	add_child(_markers)
	_pickup_marker = _make_marker(PICKUP_COLOUR)
	_drop_marker = _make_marker(DROP_COLOUR)
	_pickup_marker.visible = false
	_drop_marker.visible = false


func _make_marker(colour: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.4, 22.0, 1.4)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = 0.6
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	instance.material_override = material
	_markers.add_child(instance)
	return instance


func _build_onboarding() -> void:
	# Lifetime carries days, not a delivery count, so a fresh save is a lifetime with no days in it.
	var first_shift := lifetime == null or lifetime.days == 0
	onboarding = Onboarding.attach(self, jobs, hud, vehicle, first_shift and settings.guide_on)
	hud.guide_skipped.connect(_on_guide_skipped)


## A player who knows how to drive says so once and is not told again, on this shift or the next.
func _on_guide_skipped() -> void:
	if onboarding != null:
		onboarding.skip()
	settings.set_guide_on(false)
	settings.write()


func _build_touch_controls() -> void:
	touch = TouchControls.new()
	touch.name = "TouchControls"
	add_child(touch)
	touch.visible = Controls.wants_touch_pad(settings.input_mode)
	if touch.visible:
		hud.set_hint(Locale.shared().t("hud.hint.drive"), 118.0)


func _build_garage() -> void:
	garage = Garage.new()
	garage.name = "Garage"
	add_child(garage)
	garage.chosen.connect(_on_vehicle_chosen)


## Mount the phase 5 garage. The screen owns the purchase and the upgrades; this only hands it the
## state, the levels and the vehicle ids, and listens for the same chosen() signal the picker emits.
## The five audio parts, added once and then read the game's own state: only the horn is called per
## frame, because it is the only one whose input the audio nodes cannot see for themselves.
func _build_audio() -> void:
	vehicle_audio = VehicleAudio.new()
	vehicle_audio.name = "VehicleAudio"
	add_child(vehicle_audio)
	vehicle_audio.load_table()
	if vehicle != null:
		vehicle_audio.setup(vehicle)

	ambience = Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.load_table()
	if life != null:
		ambience.setup(life, vehicle)

	train_audio = TrainAudio.new()
	train_audio.name = "TrainAudio"
	add_child(train_audio)
	train_audio.load_table()
	if life != null and life.metro != null:
		train_audio.setup(life.metro, vehicle, Callable(self, "_station_at"))

	footsteps = FootstepAudio.new()
	footsteps.name = "FootstepAudio"
	add_child(footsteps)
	footsteps.load_table()
	if walker != null:
		footsteps.setup(walker)

	ui_audio = UiAudio.new()
	ui_audio.name = "UiAudio"
	add_child(ui_audio)
	ui_audio.load_table()
	# The offer is the one interface event that had a sound in the table and nothing playing it.
	jobs.offered.connect(func(_job: Job) -> void: ui_audio.play("job_offer"))
	jobs.drop_reached.connect(func(_job: Job, _done: int) -> void: ui_audio.play("notice"))
	jobs.accepted.connect(func(_job: Job) -> void: ui_audio.play("accept"))
	jobs.loaded.connect(func(_job: Job) -> void: ui_audio.play("pickup"))
	jobs.delivered.connect(func(_job: Job, _quote: Dictionary) -> void: ui_audio.play("payout"))
	jobs.expired.connect(func(_job: Job) -> void: ui_audio.play("error"))
	jobs.cargo_refused.connect(func(_reason: String) -> void: ui_audio.play("error"))

	# The traffic owns when a car passes and when a driver loses patience; the ambience owns what
	# that sounds like. Two callables, so neither file has to know the other exists.
	if life != null and life.street != null:
		life.street.on_pass = func(at: Vector2) -> void:
			if ambience != null:
				ambience.pass_at(at)
		life.street.on_honk = func(at: Vector2) -> void:
			if ambience != null:
				ambience.honk_at(at)

	radio = Radio.new()
	radio.name = "Radio"
	add_child(radio)
	radio.load_stations()
	radio.adopt(settings)

	_build_horn_button()


## What a press at a station sounds like: the gate line taking a ticket, the machine opening its
## board or selling one, and a refusal. One function, because four call sites asking the same
## question four ways is how one of them ends up silent.
func _play_station(action: String, pos: Vector2) -> void:
	var at := Vector3(pos.x, vehicle.position.y if vehicle != null else 0.0, pos.y)
	match action:
		"enter", "exit":
			if train_audio != null:
				train_audio.gate_at(at)
			if ui_audio != null:
				ui_audio.play("toggle")
		"sold":
			if train_audio != null:
				train_audio.ticket_at(at)
			if ui_audio != null:
				ui_audio.play("purchase")
		"board":
			if ui_audio != null:
				ui_audio.play("menu_open")
		"choose":
			if ui_audio != null:
				ui_audio.play("toggle")
		"refused":
			if ui_audio != null:
				ui_audio.play("error")


## Where a station stands, for the train the player can hear. A name the city does not know returns
## null rather than a point at the origin, which would put a train inside the player's head.
func _station_at(name: String) -> Variant:
	if view == null or view.metro == null:
		return null
	var station: Dictionary = view.metro.station_named(name)
	if station.is_empty():
		return null
	# The alignment keeps a station as a point on the district's ground plane, so the third
	# coordinate is the height a train's sound comes from rather than a station's own y.
	var at: Vector2 = station.get("pos", Vector2.ZERO)
	return Vector3(at.x, 0.0, at.y)


## The horn's on-screen button. TouchControls is another lane's file, so the button lives here and
## sets the same flag the key does; the audio node does the rest.
func _build_horn_button() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HornLayer"
	add_child(layer)
	_horn_button = Button.new()
	_horn_button.name = "HornButton"
	_horn_button.text = "HORN"
	_horn_button.focus_mode = Control.FOCUS_NONE
	_horn_button.custom_minimum_size = Vector2(88, 88)
	_horn_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_horn_button.position = Vector2(-108, -208)
	_horn_button.button_down.connect(func() -> void: _horn_held = true)
	_horn_button.button_up.connect(func() -> void: _horn_held = false)
	_horn_button.visible = touch != null and touch.visible
	layer.add_child(_horn_button)


func _open_garage() -> void:
	if garage_screen != null:
		return
	garage_screen = GarageScreen.open(self, state, upgrade_levels, VehicleSpec.ids())
	if garage_screen == null:
		return
	garage_screen.chosen.connect(_on_vehicle_chosen)
	garage_screen.tree_exited.connect(func() -> void: garage_screen = null)


func _close_garage() -> void:
	if garage_screen != null:
		garage_screen.queue_free()
		garage_screen = null


## Swap the vehicle under the player without losing where they are or what the camera was
## following.
func _on_vehicle_chosen(vehicle_id: String) -> void:
	# A job in hand is one the player has accepted; an offer on screen is not, and changing
	# vehicles between jobs is what the garage is for. The offer is dropped and made again for
	# the vehicle being taken out, which may not fit the streets the old one did.
	if jobs.state == JobSystem.State.ACCEPTED or jobs.state == JobSystem.State.LOADED:
		print("[mashwar] garage refused: a job is in hand")
		return
	jobs.drop_offer()
	if vehicle_id == state.vehicle_id:
		return
	var pose := vehicle.position
	var yaw := vehicle.rotation.y
	var old := vehicle
	# The vehicle being parked keeps its own damage and fuel, and the one being taken out comes
	# back with what it had: swapping is not a free repair.
	state.remember_vehicle(old)
	vehicle = VehicleSpec.make(vehicle_id)
	if vehicle == null:
		vehicle = old
		return
	state.vehicle_id = vehicle_id
	add_child(vehicle)
	state.restore_vehicle(vehicle)
	vehicle.position = pose
	vehicle.rotation.y = yaw
	vehicle.collided.connect(_on_vehicle_collided)
	old.queue_free()
	camera.follow(vehicle)
	_close_garage()
	view.streamer.target = vehicle
	if life != null:
		life.lights.attach(vehicle)
		life.street.target = vehicle
	# The engine changes with the kind, and the beds and the trains listen from wherever the player
	# is, so all three follow the swap.
	if vehicle_audio != null:
		vehicle_audio.setup(vehicle)
	if ambience != null and life != null:
		ambience.setup(life, vehicle)
	if train_audio != null and life != null and life.metro != null:
		train_audio.setup(life.metro, vehicle, Callable(self, "_station_at"))
	jobs.set_vehicle(vehicle.spec)
	if jobs.current == null:
		jobs.offer()
	print("[mashwar] now driving the %s" % String(vehicle.spec.get("name", vehicle_id)))
	_save_now()


func _build_screens() -> void:
	screens = ScreenRouter.new()
	screens.name = "Screens"
	# A page is read, not driven: the router and the pages under it keep handling input and buttons
	# while the world behind them is paused, so B and Escape always close the top page.
	screens.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(screens)
	screens.emptied.connect(_on_screens_emptied)
	# The HUD is a CanvasLayer at layer 3 and a screen is a plain child of the root, so the HUD's
	# text draws over a screen's rows unless it steps aside. It comes back when the last closes.
	screens.stack_changed.connect(_on_screens_depth)


func _build_pause_menu() -> void:
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.save_and_quit.connect(_on_save_and_quit)
	pause_menu.settings_opened.connect(_open_settings)
	pause_menu.board_opened.connect(_open_board)
	pause_menu.map_opened.connect(_open_map)
	pause_menu.credits_opened.connect(func() -> void: _open_credits("pause"))


## The job board, opened from the pause menu. The two labels are the districts at each end of the
## run: a shop's painted name is not on the graph, and shop nodes carry only their block index.
func _open_board() -> void:
	var facts := JobBoard.facts_for(jobs.current, _district_of(jobs.pickup_position()),
		_district_of(jobs.drop_position()))
	_screens_from = "pause"
	var board := JobBoard.open(self, facts)
	board.route_requested.connect(func() -> void: _open_planner("pause"))
	screens.push(board)


## The map, drawn from the city the player is driving in.
## The credits, over whatever is open: the title screen, the pause menu, or the road. Closing it
## goes back to the page it was opened from rather than to the game.
## The three-line network: every station of the metro on one page, with a journey priced between
## two of them. It is the map's own button that opens it, so the network is reachable without a
## test standing in for the player.
func _open_network(from: String = "pause") -> void:
	_screens_from = from
	var minutes := 480.0
	if life != null:
		minutes = life.clock.minutes
	var page := MetroMap.open(self, minutes)
	if page != null:
		page.compare_requested.connect(func() -> void: _open_planner_for(page.from_station(), page.to_station()))
	screens.push(page)


## The journey planner, on the order in hand: the same run priced twice, once driven end to end and
## once with the metro in the middle. Every number on the page comes from the fare module and the
## line data, so the page cannot disagree with what the job pays.
func _open_planner(from: String = "pause") -> void:
	var plan := _planner_plan()
	if plan.is_empty():
		hud.cue(Locale.shared().t("journey.none"), "!")
		return
	_screens_from = from
	screens.push(JourneyPlanner.open(self, plan["compare"], plan["route"]))


## The comparison between two named stations: what the player would pay and earn riding, against
## what the same trip earns driven. Reached from the network page, where the two stations are the
## ones he chose.
func _open_planner_for(from_name: String, to_name: String) -> void:
	var plan := _compare_stations(from_name, to_name)
	if plan.is_empty():
		hud.cue(Locale.shared().t("journey.none"), "!")
		return
	_screens_from = "pause"
	screens.push(JourneyPlanner.open(self, plan["compare"], plan["route"]))


func _compare_stations(from_name: String, to_name: String) -> Dictionary:
	if vehicle == null or from_name == "" or to_name == "" or from_name == to_name:
		return {}
	var from_pos: Vector2 = Vector2.INF
	var to_pos: Vector2 = Vector2.INF
	for station in MetroAlignment.new().stations:
		if String(station.get("name", "")) == from_name:
			from_pos = station["pos"]
		elif String(station.get("name", "")) == to_name:
			to_pos = station["pos"]
	if from_pos == Vector2.INF or to_pos == Vector2.INF:
		return {}
	var road_m: float = from_pos.distance_to(to_pos) * 1.35
	# Platform to platform: there is no drive to a station the player is already standing in.
	return _compare(from_name, to_name, 0.0, 0.0, 40.0, road_m)


func _planner_plan() -> Dictionary:
	if jobs.current == null or jobs.graph == null or vehicle == null:
		return {}
	var job: Job = jobs.current
	var pickup_pos := jobs.graph.node_pos(job.pickup)
	var drop_pos := jobs.graph.node_pos(job.drop)
	var from_station: Dictionary = StationFinder.nearest_station(city, pickup_pos)
	var to_station: Dictionary = StationFinder.nearest_station(city, drop_pos)
	var from_name := String(from_station.get("name", ""))
	var to_name := String(to_station.get("name", ""))
	if from_name == "" or to_name == "" or from_name == to_name:
		return {}
	var road_factor := 1.35
	return _compare(from_name, to_name,
		pickup_pos.distance_to(from_station["pos"]) * road_factor,
		drop_pos.distance_to(to_station["pos"]) * road_factor,
		job.base_fee, job.distance_m)


## One comparison, from the two stations and the road distance the drive would cover. Every number
## on the page comes from here: the ride from MetroMap, the money from the fare module.
func _compare(from_name: String, to_name: String, drive_to_m: float, drive_from_m: float,
		base_fee: float, road_m: float) -> Dictionary:
	var minutes := 480.0
	if life != null:
		minutes = life.clock.minutes
	var planned: Dictionary = MetroMap.plan(from_name, to_name, minutes)
	if not bool(planned.get("ok", false)):
		return {}
	var legs: Array = planned.get("legs", [])
	var line_id := "1"
	if not legs.is_empty():
		line_id = String((legs[0] as Dictionary).get("line_id", "1"))
	# The two drives the ride does not replace: shop to platform, and platform to the door.
	var road_factor := 1.35
	var leg: Dictionary = MetroMap.metro_leg(from_name, to_name, minutes)
	if int(leg.get("hops", 0)) <= 0:
		return {}
	leg["drive_to_station_m"] = drive_to_m
	leg["drive_from_station_m"] = drive_from_m
	leg["jumps"] = int(leg.get("hops", 0))
	var quoted := {"base_fee": base_fee, "distance_m": road_m, "time_limit_s": maxf(road_m / 6.0 * 1.6, 120.0)}
	var drive := {"distance_m": road_m, "pace_mps": 6.0}
	var fares: Script = load("res://scripts/economy/fares.gd")
	var compare: Dictionary = fares.call("compare_two_leg", quoted, vehicle.spec, drive, leg)
	if compare.is_empty():
		return {}
	return {
		"compare": compare,
		"route": {
			"pickup": from_name,
			"drop": to_name,
			"line": "Line " + line_id,
			"station_in": from_name,
			"station_out": to_name,
			"stations": int(planned.get("stations", 0)),
			"interchanges": int(planned.get("interchanges", 0)),
		},
	}


func _open_credits(from: String = "pause") -> void:
	_screens_from = from
	screens.push(CreditsScreen.open(self))


func _open_map(from: String = "pause") -> void:
	_screens_from = from
	var screen := MapScreen.open(self, city)
	if life != null:
		screen.set_clock(life.clock.minute_of_day())
	# The map is opened to answer two questions - where am I and where am I going - so the page is
	# handed both: his place and heading, and the pickup and drop the job is asking him to reach.
	# Without them it drew a correct map of a city with nobody in it.
	var here := Vector2(vehicle.position.x, vehicle.position.z)
	screen.set_player(here, vehicle.rotation.y)
	var markers: Array = []
	if jobs.state == JobSystem.State.ACCEPTED:
		markers.append({"pos": jobs.pickup_position(), "colour": "#f0991f"})
	elif jobs.state == JobSystem.State.LOADED:
		markers.append({"pos": jobs.drop_position(), "colour": "#33b3b8"})
	screen.network_requested.connect(func() -> void: _open_network(_screens_from))
	screen.set_markers(markers)
	if not markers.is_empty():
		var graph: CityGraph = jobs.graph
		screen.route_to(graph.nearest_node(markers[0]["pos"]))
	screens.push(screen)


## A district's name for the card, in the language in force: the id the layout answers with is the
## data file's, and the name a player reads is the one in the table.
func _district_of(point: Vector2) -> String:
	var id := WorldLayout.shared().district_of(point)
	return Locale.shared().district(id, id.capitalize())


## A screen is up, so the HUD's own text and markers step out of its way.
func _on_screens_depth(depth: int) -> void:
	# The world stops while a page is up: the clock, the job timer and the traffic all wait, so
	# reading the map never costs a delivery. The router itself keeps running (PROCESS_MODE_ALWAYS).
	if depth > 0:
		get_tree().paused = true
	hud.visible = depth == 0
	# The pad goes with the HUD: a map or a garage page is read, not driven, and five buttons on
	# top of it are five buttons on top of the page he opened.
	if touch != null:
		touch.visible = depth == 0 and (DisplayServer.is_touchscreen_available()
			or OS.has_feature("mobile") or OS.has_environment("MASHWAR_FORCE_TOUCH"))


## The last screen closed, so the player is back where they opened it from.
func _on_screens_emptied() -> void:
	# Back to the page the player opened it from: the pause menu that sent him there, the title
	# screen still waiting underneath, or the road.
	match _screens_from:
		"pause":
			pause_menu.open()
		"menu":
			get_tree().paused = true
		_:
			get_tree().paused = false


## The player's settings meet the day's own state. The clock mode is part of the save (D-024), so
## the save wins at boot and the store is brought into step with it; the brightness lives only in
## the store and is put on the sky here.
func _apply_settings() -> void:
	if life == null:
		return
	settings.set_clock_mode(life.clock.mode)
	settings.write()
	if life.sky != null:
		life.sky.brightness = settings.brightness
		life.sky.refresh(true, life.clock.minute_of_day())


## The C key and the settings screen write one setting: the store, the clock and the save.
func _toggle_clock_mode() -> void:
	if life == null:
		return
	settings.set_clock_mode(GameClock.Mode.GAME if life.clock.mode == GameClock.Mode.DEVICE else GameClock.Mode.DEVICE)
	life.clock.set_mode(settings.clock_mode)
	settings.write()
	_save_now()


func _open_settings(from: String = "pause") -> void:
	if life == null or settings_screen != null:
		return
	_settings_from = from
	get_tree().paused = true
	if _settings_layer == null:
		_settings_layer = CanvasLayer.new()
		_settings_layer.name = "SettingsLayer"
		_settings_layer.layer = 12
		add_child(_settings_layer)
	settings_screen = SettingsScreen.open(_settings_layer, settings, life.clock, life.sky)
	settings_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	settings_screen.closed.connect(_on_settings_closed)


## Closing the page goes back to the pause menu it came from, and the clock mode the player may
## have changed there is in the save as well as in the store.
func _on_settings_closed() -> void:
	settings_screen = null
	_save_now()
	# Back to the page that opened it: the pause menu, or the title screen still waiting underneath.
	if _settings_from == "menu":
		return
	pause_menu.open()


func _physics_process(delta: float) -> void:
	if vehicle == null or jobs.graph == null:
		return
	if life != null and camera != null:
		# The 5x5 road ring fits inside the clear view; a midday khamsin clips the far ring.
		camera.far = 480.0 * life.visibility_scale()
		if life.sky != null:
			life.sky.set_view_distance(camera.far)
	if _autoplay:
		_autoplay_step()
	if Input.is_action_just_pressed("enter_exit"):
		toggle_on_foot()
	if _on_foot:
		_walk_input()
	else:
		_drive_input(delta)
	if vehicle_audio != null:
		# Held state, once a frame: the node sounds on the press and cuts on the release.
		vehicle_audio.set_horn_held(_horn_held or Input.is_action_pressed("horn"))
	jobs.tick(delta)
	if station_crowd != null:
		_crowd_refresh += delta
		if _crowd_refresh >= CROWD_REFRESH_S:
			station_crowd.step(_crowd_refresh, life.clock.minutes)
			_crowd_refresh = 0.0
			for crowd_view in station_crowd_views:
				crowd_view.refresh()
	_autosave += delta
	if _autosave >= AUTOSAVE_SECONDS:
		_autosave = 0.0
		_save_now()
	_interact(delta)
	_towed_if_stranded()
	_update_markers()
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	# The pause menu answers the same action on every device: Escape on a keyboard, B on a pad,
	# the back gesture on a phone. It is the one action the pad needs that is not a driving control,
	# and without it a pad could not stop the game at all.
	if event.is_action_pressed("ui_cancel") and (screens == null or screens.depth() == 0) \
			and garage_screen == null and not garage.visible:
		if pause_menu.visible:
			pause_menu.close()
		else:
			pause_menu.open()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if garage_screen != null:
				_close_garage()
			elif garage.visible:
				garage.close_garage()
			elif pause_menu.visible:
				pause_menu.close()
			else:
				pause_menu.open()
		if event.keycode == KEY_C and life != null:
			# The same toggle the settings screen has, so the key and the screen write one setting.
			_toggle_clock_mode()
			print("[mashwar] clock mode: %s, %s" % [life.clock.mode_name(), life.clock.clock_text()])
		if event.keycode == KEY_G:
			if garage_screen != null:
				_close_garage()
			elif garage.visible:
				garage.close_garage()
			elif not pause_menu.visible:
				_open_garage()


func _drive_input(delta: float) -> void:
	if _autodrive:
		_autodrive_input(delta)
		return
	# The pad and the keyboard are the same seven actions, so a controller plays the whole game.
	var pad := settings.controls()
	var throttle: float = float(pad["throttle"]) - float(pad["brake"])
	var steer: float = float(pad["steer"])
	var braking: bool = bool(pad["braking"])
	if touch != null and touch.visible:
		throttle += touch.throttle
		steer += touch.steer
		braking = braking or touch.braking
	vehicle.set_input(clampf(throttle, -1.0, 1.0), clampf(steer, -1.0, 1.0), braking)
	if bool(pad["reset"]):
		_reset_vehicle()


## A test-only driver: it follows the city graph to the job marker so the smoke run
## exercises a whole delivery without a person at the controls.
func _autodrive_input(delta: float) -> void:
	var pos := Vector2(vehicle.position.x, vehicle.position.z)
	if _unstuck > 0.0:
		_unstuck -= delta
		vehicle.set_input(-1.0, 0.7, false)
		return
	var target := Vector2.INF
	if jobs.state == JobSystem.State.ACCEPTED:
		target = jobs.pickup_position()
	elif jobs.state == JobSystem.State.LOADED:
		target = jobs.drop_position()
	if target == Vector2.INF:
		vehicle.set_input(0.0, 0.0, true)
		return
	var graph: CityGraph = jobs.graph
	_auto_replan -= delta
	if _auto_replan <= 0.0 or _auto_path.is_empty() or target != _auto_target:
		_auto_target = target
		_auto_replan = 1.5
		var from_id := graph.nearest_node(pos)
		var to_id := graph.nearest_node(target)
		_auto_path = graph.path(from_id, to_id)
		_auto_index = 1 if _auto_path.size() > 1 else 0
	while _auto_index < _auto_path.size() - 1:
		var waypoint: Vector2 = graph.node_pos(int(_auto_path[_auto_index]))
		if pos.distance_to(waypoint) < 9.0:
			_auto_index += 1
		else:
			break
	var aim := target
	if _auto_index < _auto_path.size():
		aim = graph.node_pos(int(_auto_path[_auto_index]))
	if pos.distance_to(target) < 14.0:
		aim = target
	var to_target := aim - pos
	var desired_yaw := atan2(-to_target.x, -to_target.y)
	var diff := wrapf(desired_yaw - vehicle.rotation.y, -PI, PI)
	var steer := clampf(-diff * 2.2, -1.0, 1.0)
	var throttle := 0.4 if absf(diff) > 0.5 else 1.0
	if pos.distance_to(target) < 5.0:
		throttle = 0.0
	vehicle.set_input(throttle, steer, false)
	if Input.is_key_pressed(KEY_R):
		_reset_vehicle()


## A test-only walkthrough of one delivery on the real scene: accept, park on the pickup
## marker, hold the key, park on the drop marker, hold again. It proves the scene wiring
## (ranges, hold timer, payment, save) without a person at the controls.
func _autoplay_step() -> void:
	if jobs.state == JobSystem.State.OFFERED:
		jobs.accept()
		_autoplay_press = false
		return
	if jobs.state == JobSystem.State.ACCEPTED:
		var target := jobs.pickup_position()
		if Vector2(vehicle.position.x, vehicle.position.z).distance_to(target) > 2.0:
			vehicle.position = Vector3(target.x, 0.05, target.y)
			_autoplay_press = false
		else:
			_autoplay_press = true
		return
	if jobs.state == JobSystem.State.LOADED:
		var target := jobs.drop_position()
		if Vector2(vehicle.position.x, vehicle.position.z).distance_to(target) > 2.0:
			vehicle.position = Vector3(target.x, 0.05, target.y)
			_autoplay_press = false
		else:
			_autoplay_press = true


func _interact(delta: float) -> void:
	var down: bool = bool(settings.controls()["interact"]) or _autodrive or _autoplay_press \
		or (touch != null and touch.visible and touch.interact)
	# A player who cannot hold a button for a second and a half taps instead, and the tap counts as
	# the whole hold: one setting, applied at the one place every hold in the game goes through.
	var hold_needed: float = JobSystem.HOLD_SECONDS if A11y.shared().hold_to_interact else 0.0
	var pos := Vector2(vehicle.position.x, vehicle.position.z)

	if down and not _interact_was_down:
		# The station comes first: a press at a machine opens its board, a press at the gate line
		# reads the ticket in hand, and only when neither is in reach does the press fall through
		# to the job on offer.
		var pressed: Dictionary = station_access.press(Vector3(pos.x, vehicle.position.y, pos.y))
		var press_action := String(pressed.get("action", "nothing"))
		if press_action != "nothing":
			_interact_was_down = true
			hud.toast(String(pressed.get("sentence", "")))
			_play_station(press_action, pos)
			return
	if down and not _interact_was_down and jobs.state == JobSystem.State.OFFERED:
		jobs.accept()
	_interact_was_down = down

	if down and _in_petrol_range(pos) and vehicle.fuel_l < vehicle.fuel_capacity_l - 0.01:
		_hold += delta
		if _hold >= hold_needed:
			_hold = 0.0
			vehicle.refuel()
			hud.toast(Locale.shared().t("game.tank_full"))
			if ui_audio != null:
				ui_audio.play("purchase")
		return

	if down and _in_home_range(pos):
		_hold += delta
		if _hold >= hold_needed:
			_hold = 0.0
			_rest()
		return

	if down and _in_garage_range(pos) and vehicle.body_health < 0.999:
		_hold += delta
		if _hold >= hold_needed:
			_hold = 0.0
			var bill := VehicleCondition.repair(vehicle, state)
			if bool(bill.get("repaired", false)):
				if ui_audio != null:
					ui_audio.play("purchase")
				var left := int(round(float(bill["health"]) * 100.0))
				if bool(bill.get("short", false)):
					hud.toast(Locale.shared().tf("game.repair.short", [int(round(float(bill["cost"]))), left]))
				else:
					hud.toast(Locale.shared().tf("game.repair.done", [int(round(float(bill["cost"])))]))
		return

	# A hold at a station machine buys the destination the cursor is on: the same hold the game uses
	# for a refuel or a repair, so one control does the whole board on a phone.
	if down and station_access.nearest(Vector3(pos.x, vehicle.position.y, pos.y)).get("kind", "") in ["machine", "window"]:
		_hold += delta
		if _hold >= hold_needed:
			_hold = 0.0
			var bought: Dictionary = station_access.sell(Vector3(pos.x, vehicle.position.y, pos.y))
			if String(bought.get("action", "nothing")) != "nothing":
				hud.toast(String(bought.get("sentence", "")))
				_play_station(String(bought.get("action", "nothing")), pos)
				return

	var holding := false
	if down:
		if jobs.state == JobSystem.State.ACCEPTED and jobs.in_pickup_range(pos):
			holding = true
		elif jobs.state == JobSystem.State.LOADED and jobs.in_drop_range(pos):
			holding = true
	if holding:
		_hold += delta
		if _hold >= hold_needed:
			_hold = 0.0
			if jobs.state == JobSystem.State.ACCEPTED:
				jobs.load_cargo(pos)
			elif jobs.state == JobSystem.State.LOADED:
				jobs.deliver(pos, vehicle.spec)
	else:
		_hold = 0.0


func _in_petrol_range(pos: Vector2) -> bool:
	if not city.has("petrol"):
		return false
	var graph: CityGraph = jobs.graph
	return pos.distance_to(graph.node_pos(int(city["petrol"]["node"]))) <= JobSystem.INTERACT_RANGE_M + 4.0


## The garage the workshop stands in, the same shape as the petrol check above it.
## The day, the lifetime and the address, read out of the save by the same reader the phase 5
## files use, so a save written before any of them existed still loads. A player with no address
## is given the first home the district placed, because a game that starts with nowhere to sleep
## has no first night in it.
func _build_session(saved: Dictionary) -> void:
	var session := SaveV2.read(saved if not saved.is_empty() else {})
	shift = session[SaveV2.KEY_SHIFT]
	lifetime = session[SaveV2.KEY_LIFETIME]
	home = session[SaveV2.KEY_HOME]
	reputation = session[SaveV2.KEY_REPUTATION]
	if home.has_address() or (city["homes"] as Array).is_empty():
		return
	var node := int((city["homes"] as Array)[0])
	var door: Vector2 = view.home_doors.get(node, (city["graph"] as CityGraph).node_pos(node))
	home.move_in(state.district, node, door)


## The address's door, which is the only place a day can be ended.
func _in_home_range(pos: Vector2) -> bool:
	if home == null or not home.has_address():
		return false
	return pos.distance_to(home.door_position()) <= JobSystem.INTERACT_RANGE_M + 4.0


## The night at the door. The shift folds the day into the lifetime once and the rent comes off
## the wallet inside that one call, and nothing else folds a day, so what the first rest reports
## and what the second reports add up to the change in the wallet.
func _rest() -> void:
	if shift == null or home == null:
		return
	var clock_minutes: float = float(life.clock.minute_of_day()) if life != null else float(shift.started_minutes)
	var night := home.rest(state, shift, lifetime, clock_minutes, shift.day)
	if not bool(night.get("ended", false)):
		var why := String(night.get("message", Locale.shared().t("game.rest.none")))
		if _rest_refused_day != shift.day:
			_rest_refused_day = shift.day
			hud.toast(why)
		return
	_rest_refused_day = -2
	# The day ends: a soft note, not a fanfare. The summary that follows is the reward.
	if ui_audio != null:
		ui_audio.play("notice")
	if life != null:
		life.clock.set_minutes(float(night["wake_minutes"]))
		life.clock.day = int(night["wake_day"])
	# The day is over: the summary is the screen the player reads it on, filled from the dict the
	# rest just took. The toast above is the refusal path and nothing else.
	DaySummary.open(self, night.get("summary", {}), reputation.progress() if reputation != null else {})
	_save_now()


func _in_garage_range(pos: Vector2) -> bool:
	if not city.has("garage"):
		return false
	var graph: CityGraph = jobs.graph
	return pos.distance_to(graph.node_pos(int(city["garage"]["node"]))) <= JobSystem.INTERACT_RANGE_M + 4.0


## A dry tank or a body that cannot be driven goes to the nearest place that can put it right, and
## the fee comes off the wallet. Standing at the place that fixes it means no tow at all.
func _towed_if_stranded() -> void:
	var trouble := VehicleCondition.trouble(vehicle)
	if trouble == VehicleCondition.Trouble.NONE:
		return
	var pos := Vector2(vehicle.position.x, vehicle.position.z)
	if trouble == VehicleCondition.Trouble.DRY and _in_petrol_range(pos):
		return
	if trouble == VehicleCondition.Trouble.WRECKED and _in_garage_range(pos):
		return
	var kind := CityGraph.NodeKind.PETROL if trouble == VehicleCondition.Trouble.DRY else CityGraph.NodeKind.GARAGE
	var graph: CityGraph = jobs.graph
	var best := Vector2.INF
	var best_distance := INF
	for id in graph.nodes_of_kind(kind):
		var spot := graph.node_pos(int(id))
		var distance := pos.distance_to(spot)
		if distance < best_distance:
			best_distance = distance
			best = spot
	if best == Vector2.INF:
		return
	var result := VehicleCondition.tow(vehicle, state, best, life.clock if life != null else null)
	if bool(result.get("towed", false)):
		var where := Locale.shared().t("game.tow.station" if trouble == VehicleCondition.Trouble.DRY else "game.tow.workshop")
		hud.toast(Locale.shared().tf("game.tow", [where, int(round(float(result["fee"])))]))


func _update_markers() -> void:
	var show_pickup := jobs.state == JobSystem.State.ACCEPTED
	var show_drop := jobs.state == JobSystem.State.LOADED
	_pickup_marker.visible = show_pickup
	_drop_marker.visible = show_drop
	if show_pickup:
		var p := jobs.pickup_position()
		_pickup_marker.position = Vector3(p.x, 11.0, p.y)
	if show_drop:
		var d := jobs.drop_position()
		_drop_marker.position = Vector3(d.x, 11.0, d.y)


func _update_hud() -> void:
	hud.set_info(Locale.shared().district(str(city["spec"]["id"])), int(round(vehicle.speed_kmh())), int(round(state.money)), state.deliveries)
	# A repair quote at full health reads as a bill for nothing, so it only appears once the
	# body has taken a hit.
	var repair := ""
	if vehicle.body_health < 0.999:
		repair = Locale.shared().tf("game.status.repair", [int(Balance.repair_cost(vehicle.body_health, vehicle.spec))])
	hud.set_status(Locale.shared().tf("game.status", [
		life.clock.clock_text() if life != null else "--:--",
		Locale.shared().t("vehicle." + str(vehicle.spec.get("id", VEHICLE_ID))),
		vehicle.fuel_l / maxf(vehicle.fuel_capacity_l, 0.1) * 100.0,
		vehicle.body_health * 100.0,
		"" if jobs.loaded_cargo == null else Locale.shared().tf("game.status.cargo", [jobs.loaded_cargo.condition * 100.0]),
		repair,
	]))
	# The tank is the one thing that ends a shift early, so it says so once when it gets low rather
	# than waiting for the driver to read a number under the job.
	var fuel_share: float = vehicle.fuel_l / maxf(vehicle.fuel_capacity_l, 0.1)
	if fuel_share < 0.12 and not _fuel_cued:
		_fuel_cued = true
		hud.cue(Locale.shared().t("cue.fuel_low"), "!")
	elif fuel_share > 0.2:
		_fuel_cued = false
	# The district he has just driven into says what it is: one line, once a session, from the
	# content file rather than from a label the map has to carry.
	var district_id := WorldLayout.shared().district_of(Vector2(vehicle.position.x, vehicle.position.z))
	if not _district_seen.has(district_id):
		_district_seen[district_id] = true
		var blurb := Content.shared().blurb_for(district_id)
		if blurb != "":
			hud.cue(blurb, "", 4.5)
	var pos := Vector2(vehicle.position.x, vehicle.position.z)
	hud.set_minimap_player(pos, vehicle.rotation.y)
	var forward := -vehicle.global_transform.basis.z
	hud.set_line_player(pos, Vector2(forward.x, forward.z))
	var pickup_at := jobs.pickup_position() if jobs.state == JobSystem.State.ACCEPTED else Vector2.INF
	var drop_at := jobs.drop_position() if jobs.state == JobSystem.State.LOADED else Vector2.INF
	hud.set_minimap_markers(pickup_at, drop_at)
	var marker := pickup_at if pickup_at != Vector2.INF else drop_at
	if marker != _minimap_marker:
		_minimap_marker = marker
		if marker == Vector2.INF:
			hud.set_minimap_route(PackedVector2Array())
		else:
			var minimap_graph: CityGraph = jobs.graph
			hud.set_minimap_route(MapScreen.route_line(minimap_graph, minimap_graph.nearest_node(pos), minimap_graph.nearest_node(marker)))
	match jobs.state:
		JobSystem.State.OFFERED:
			var job := jobs.current
			hud.set_job(Locale.shared().tf("game.job.offer", [job.cargo_name(), int(job.distance_m), int(Balance.quote(job.base_fee, job.distance_m, vehicle.spec, 0.0, 0.0)["net"])]))
		JobSystem.State.ACCEPTED:
			hud.set_job(Locale.shared().tf("game.job.collect", [jobs.current.cargo_name(), int(pos.distance_to(jobs.pickup_position())), _clock_text()]))
		JobSystem.State.LOADED:
			hud.set_job(Locale.shared().tf("game.job.deliver", [int(pos.distance_to(jobs.drop_position())), _clock_text()]))
		_:
			hud.set_job(Locale.shared().t("game.job.none"))


func _clock_text() -> String:
	var left := jobs.time_left()
	if left < 0.0:
		return ""
	return Locale.shared().tf("game.time_left", [int(left) / 60, int(left) % 60])


func _reset_vehicle() -> void:
	vehicle.position = _spawn_position
	vehicle.rotation.y = 0.0
	vehicle.speed = 0.0


func _save_now() -> void:
	if vehicle == null:
		return
	# The vehicle in hand is put away with its own tank and body before anything is written, so
	# the save and the fleet always agree about the machine the player is sitting in.
	state.remember_vehicle(vehicle)
	var payload := {
		"day_clock": life.clock.to_dict() if life != null else {},
		"state": state.to_dict(),
		"clock": jobs.clock,
		"job": jobs.current.to_dict() if jobs.current != null else {},
		"job_state": int(jobs.state),
		"job_accepted_at": jobs.current.accepted_at if jobs.current != null else -1.0,
		"vehicle": {
			"pos": [vehicle.position.x, Vehicle.ROAD_Y, vehicle.position.z],
			"rot_y": vehicle.rotation.y,
			"fuel_l": vehicle.fuel_l,
			"body_health": vehicle.body_health,
		},
		# What is in the back, with the condition it has taken so far: a damaged load has to come
		# back damaged, or a crash is a way to make a fragile delivery pay full price.
		"loaded_cargo": jobs.loaded_cargo.to_dict() if jobs.loaded_cargo != null else {},
		"upgrades": upgrade_levels.to_dict(),
	}
	# The sections this file owns, under the keys the phase 5 reader looks for. The reputation
	# and the ticket belong to the files that keep them and are not written from here.
	if shift != null:
		payload["shift"] = shift.to_dict()
	if lifetime != null:
		payload["lifetime"] = lifetime.to_dict()
	if home != null:
		payload["home"] = home.to_dict()
	if reputation != null:
		payload["reputation"] = reputation.to_dict()
	SaveSystem.save_game(payload)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			# The job clock is frozen while the app is not being played: the tree stops
			# processing, so the clock cannot advance, and the save stores it where it
			# stood. Coming back to a job with the same time left is the kind reading;
			# the alternative would expire a job while the phone was in a pocket.
			_backgrounded_at = int(Time.get_unix_time_from_system())
			# The day stops with the app. A backgrounded game must not integrate a clock
			# nobody is watching, and the job clock already freezes the same way (D-017).
			if life != null:
				life.set_paused(true)
			_save_now()
		NOTIFICATION_APPLICATION_RESUMED:
			if _backgrounded_at > 0:
				var away := int(Time.get_unix_time_from_system()) - _backgrounded_at
				print("[mashwar] resumed after %d s away; the job clock did not advance" % away)
				_backgrounded_at = 0
			if life != null:
				life.set_paused(false)


func _on_save_and_quit() -> void:
	_save_now()
	get_tree().quit()


func _on_job_state_changed(_job: Job) -> void:
	_save_now()


func _on_job_offered(job: Job) -> void:
	print("[mashwar] job offered: %s, %.0f m, limit %.0f s" % [job.cargo_name(), job.distance_m, job.time_limit_s])


func _on_job_delivered(job: Job, quote: Dictionary) -> void:
	state.add_delivery(quote)
	# The drop-off district is the one whose customer it was, so the standing moves there, and the
	# shift remembers which district it moved in.
	if reputation != null and shift != null and vehicle != null:
		var drop_pos := Vector2(vehicle.position.x, vehicle.position.z)
		var district := WorldLayout.shared().district_of(drop_pos)
		var rep_change := reputation.delivered(district, float(quote.get("condition", 1.0)), bool(quote.get("on_time", false)))
		shift.record_delivery(quote, float(quote.get("driven_distance_m", 0.0)), rep_change)
		print("[mashwar] %s rep %d, now %d" % [district, int(rep_change["delta"]), int(rep_change["after"])])
	vehicle.carry(null)
	hud.toast(Locale.shared().tf("game.delivered", [int(round(float(quote["net"])))]))
	hud.cue(Locale.shared().tf("cue.paid", [int(round(float(quote["net"])))]), "+")
	print("[mashwar] delivered %s: net EGP %.0f (base %.0f, bonus %.0f, fuel %.0f)" % [
		job.cargo_name(), float(quote["net"]), float(quote["base"]), float(quote["bonus"]), float(quote["fuel"])])
	_save_now()
	jobs.offer()


func _on_job_expired(job: Job) -> void:
	# The shop that was waiting is in the pickup district, so the cost lands there.
	if reputation != null and shift != null and jobs.graph != null:
		var district := WorldLayout.shared().district_of(jobs.graph.node_pos(job.pickup))
		var rep_change := reputation.expired(district)
		shift.record_expiry(rep_change)
		print("[mashwar] %s rep %d, now %d" % [district, int(rep_change["delta"]), int(rep_change["after"])])
	print("[mashwar] job expired: %s" % job.cargo_name())
	_save_now()
	jobs.offer()


func _on_job_loaded(_job: Job) -> void:
	# The load in the back is the cargo object itself: its weight sets how heavy the vehicle
	# feels on the brakes and it is drawn on the vehicle until it is handed over.
	vehicle.carry(jobs.loaded_cargo)
	_save_now()


func _on_cargo_refused(reason: String) -> void:
	hud.toast(reason)


func _on_vehicle_collided(impact_speed: float) -> void:
	var body_loss := vehicle.take_impact(impact_speed)
	var cargo_loss := 0.0
	if jobs.loaded_cargo != null:
		cargo_loss = jobs.loaded_cargo.take_impact(impact_speed, float(vehicle.spec.get("fragile_multiplier", 1.0)), float(vehicle.spec.get("body_strength", 80.0)))
	# The hit is heard (phase 7's mix), seen as a shake of the view, and read as a line for a player
	# with the sound off. Three answers to one collision, none of them repeating the other's work.
	var hit := {}
	if vehicle_audio != null:
		hit = vehicle_audio.impact(impact_speed, jobs.loaded_cargo != null)
	print("[mashwar] impact at %.1f m/s: body -%.2f, cargo -%.2f, heard %.0f dB%s" % [
		impact_speed, body_loss, cargo_loss, float(hit.get("db", -80.0)),
		", load shifting" if bool(hit.get("cargo", false)) else ""])
	if camera != null:
		camera.kick(clampf(impact_speed / 12.0, 0.0, 1.0))
	if cargo_loss > 0.0 and jobs.loaded_cargo != null:
		hud.cue(Locale.shared().tf("cue.cargo_hit", [int(round(jobs.loaded_cargo.condition * 100.0))]), "!")
	elif body_loss > 0.0:
		hud.cue(Locale.shared().tf("cue.body_hit", [int(round(vehicle.body_health * 100.0))]), "!")
	# Damage is the thing a player would mind losing to a kill, so it is written down now
	# rather than at the next autosave.
	_save_now()
	if _autodrive:
		_unstuck = 1.2
		_auto_replan = 0.0
