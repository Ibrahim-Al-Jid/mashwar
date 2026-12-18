extends SceneTree
## Deterministic aerial capture. This boots the actual game district and replaces the normal
## camera and timetable viewpoint with a staged, time-compressed run on the same local track.
## Run with XDG_DATA_HOME pointing to a temporary save directory.
const Visual = preload("res://scripts/metro/metro_train_visual.gd")
const Trains = preload("res://scripts/metro/metro_trains.gd")
const TITLE_FONT = preload("res://assets/fonts/Cairo.ttf")
const FPS := 15
const FRAME_COUNT := FPS * 10
const SIZE := Vector2i(1024, 576)
const EZBET := "Ezbet El-Nakhl"
const AIN := "Ain Shams"

var flight: Camera3D
var labels := {}
var line_status: Label
var world_positions := {}

var lead: Node3D
var returning: Node3D
var track: PackedVector2Array
var span := 0.0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = SIZE
	var params := OS.get_cmdline_user_args()
	var out := params[0] if not params.is_empty() else "/tmp/mashwar-flyover"
	var preview := params[1].split(",", false) if params.size() >= 2 and params[1] != "-1" else PackedStringArray()
	var resume_frame := clampi(int(params[2]), 0, FRAME_COUNT) if params.size() >= 3 else 0
	DirAccess.make_dir_recursive_absolute(out)
	if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):
		push_error("Use an isolated XDG_DATA_HOME under /tmp for the capture save")
		quit(1)
		return
	SaveSystem.save_game({"state": {"district": "ain_shams", "city_seed": 555000111}})
	var game: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	if game.get("view") == null or game.get("life") == null:
		quit(1)
		return
	var city_view: CityView = game.get("view")
	for segment in city_view.metro.segments:
		if segment["line"] == "line1" and segment["from"] == EZBET and segment["to"] == AIN:
			track = Visual.display_path(segment["points"])
			break
	if track.size() < 2:
		push_error("The local Ezbet to Ain Shams segment did not build")
		quit(1)
		return
	span = Visual.path_length(track)
	var midpoint := Visual.at_distance(track, span * 0.5)
	var vehicle: Node3D = game.get("vehicle")
	city_view.streamer.target = null
	for cell in city_view.streamer.chunks:
		var offset: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * ChunkManager.SIZE_M - midpoint
		if absf(offset.x) < 181.0 and absf(offset.y) < 210.0:
			city_view.streamer._build(city_view.streamer.chunks[cell], true)
	vehicle.visible = false
	for node in game.get_children():
		if node is CanvasLayer:
			node.visible = false
	var auto_trains := game.get_node_or_null("MetroTrains")
	if auto_trains != null:
		auto_trains.hide()
	var life: CityLife = game.get("life")
	life.clock.set_minutes(9.5 * 60.0)
	life.sky.tick(life.clock)
	life.sky.sun.shadow_enabled = true
	life.sky.sun.directional_shadow_max_distance = 340.0
	life.sky.sun.light_energy = 0.89
	life.sky.world_environment.environment.ambient_light_energy = 0.45
	life.sky.world_environment.environment.fog_enabled = false
	(game.get_node("Sun") as DirectionalLight3D).hide()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	flight = Camera3D.new()
	root.add_child(flight)
	flight.current = true
	flight.fov = 45.0
	flight.near = 1.0
	flight.far = 1100.0
	lead = Visual.new()
	returning = Visual.new()
	root.add_child(lead)
	root.add_child(returning)
	lead.setup("5000 Series", 3)
	returning.setup("1000 Series", 3)
	for report in city_view.station_reports:
		if report["name"] in [EZBET, AIN]:
			var mid: Vector2 = report["centre"]
			world_positions[report["name"]] = Vector3(mid.x, 9.0, mid.y)
	_overlay()
	for i in 6:
		await process_frame
	var frames := range(resume_frame, FRAME_COUNT)
	if not preview.is_empty():
		frames.clear()
		for item in preview:
			frames.append(clampi(int(item), 0, FRAME_COUNT - 1))
	for frame in frames:
		_composite(frame)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var err := image.save_png("%s/frame_%04d.png" % [out, frame])
		if err != OK:
			push_error("Capture failed at %d: %s" % [frame, error_string(err)])
			quit(1)
			return
	print("[flyover] %d frames, local rail segment %.1f game metres" % [frames.size(), span])
	quit()


func _composite(frame: int) -> void:
	var seconds := float(frame) / float(FPS)
	var u := smoothstep(1.22, 6.78, seconds)
	var v := smoothstep(1.6, 7.70, seconds)
	var deck := Trains.wheel_y(MetroAlignment.DEPTH_AT_GRADE)
	var dwell := (1.0 - smoothstep(0.42, 1.19, seconds)) if seconds < 1.22 else smoothstep(6.86, 7.44, seconds)
	lead.pose(track, span * u, 1, Visual.TRACK_LANE_M, deck, dwell)
	returning.pose(track, span * (1.0 - v), -1, -Visual.TRACK_LANE_M, deck, 0.0)
	var wide := seconds >= 7.86
	if wide:
		var p := Visual.at_distance(track, span * 0.51)
		var focus := Vector3(p.x, 3.0, p.y)
		flight.fov = 46.0
		flight.look_at_from_position(focus + Vector3(-84.0, 144.0, 54.0), focus)
	else:
		var p := Visual.at_distance(track, span * u)
		var pull := smoothstep(0.65, 2.5, seconds)
		var focus := Vector3(p.x - 2.2, 1.55, p.y - lerpf(5.0, 13.0, pull))
		var offset := Vector3(lerpf(9.0, -24.0, pull), lerpf(12.0, 41.0, pull), lerpf(11.0, 28.0, pull))
		flight.fov = lerpf(48.0, 53.0, pull)
		flight.look_at_from_position(focus + offset, focus)
	for name in labels:
		var label: PanelContainer = labels[name]
		label.visible = wide
		if wide:
			var screen := flight.unproject_position(world_positions[name])
			label.position = Vector2(screen.x - label.size.x * 0.5, screen.y - label.size.y - 12.0)
	line_status.text = "توقف في عزبة النخل" if seconds < 1.22 else ("توقف في عين شمس" if seconds > 6.78 else "القطار في الطريق")


func _overlay() -> void:
	var overlay := CanvasLayer.new()
	overlay.layer = 25
	root.add_child(overlay)
	var title := _panel(overlay, Vector2(761, 24), Color("172830"), Color("eab56a"))
	var stack := VBoxContainer.new()
	title.add_child(stack)
	stack.add_child(_label("مشوار  /  الخط الأول", 30, Color("fff3df")))
	stack.add_child(_label("لقطة جوية • عرض مُسرّع", 17, Color("e6b979")))
	var caption := _panel(overlay, Vector2(26, 462), Color("172830"), Color("eab56a"))
	var footer := VBoxContainer.new()
	caption.add_child(footer)
	var route_caption := _label("من عزبة النخل إلى عين شمس", 22, Color("fff3df"))
	footer.add_child(route_caption)
	line_status = _label("القطار في الطريق", 17, Color("e6b979"))
	footer.add_child(line_status)
	footer.add_child(_label("طول المقطع داخل اللعبة: %d متر" % roundi(span), 17, Color("e6b979")))
	for name in [EZBET, AIN]:
		var panel := _panel(overlay, Vector2.ZERO, Color("eac184"), Color("64482c"))
		panel.add_child(_label(MetroAlignment.arabic_name(name), 27, Color("20292c")))
		labels[name] = panel


func _panel(parent: Node, where: Vector2, fill: Color, outline: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 5
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	panel.layout_direction = Control.LAYOUT_DIRECTION_LTR
	panel.position = where
	parent.add_child(panel)
	return panel


func _label(value: String, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", TITLE_FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
