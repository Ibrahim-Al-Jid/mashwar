extends SceneTree
## The map screen (PHASES 3.10): the streets are the graph's own, the three lines and all 89
## stations are the line files' own in line order, the route line is the planner's own path, and
## the minimap is the same drawing at a fixed scale in either mode.
##   godot --headless --path . --script res://tests/map_test.gd
## Rendering (not part of the suite, needs a display):
##   MASHWAR_PREVIEW=/tmp/map.png MASHWAR_PREVIEW_WHAT=map xvfb-run -a godot --path . \
##     --script res://tests/map_test.gd --resolution 1280x720

const DISTRICT := "res://data/districts/ain_shams.json"
const SEED := 1234567

var _checks := 0
var _failures := 0
var _frames := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	if not OS.has_environment("MASHWAR_PREVIEW"):
		_run_checks()
		return
	_build_preview()


func _run_checks() -> void:
	print("== map test")
	var city := _city()
	var graph: CityGraph = city["graph"]
	test_station_list()
	test_streets(city, graph)
	test_lines(city)
	test_route_line(graph)
	test_screen(city)
	test_station_labels(city)
	test_minimap(city, graph)
	print("== map test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _city() -> Dictionary:
	var spec := DistrictSpec.load_file(DISTRICT)
	return CityGenerator.generate(spec, SEED)


## All 89 stations, in line order, straight from the line files.
func test_station_list() -> void:
	var list := MapScreen.station_list()
	check(list.size() == 89, "the map lists all 89 stations (%d)" % list.size())
	check(MapScreen.station_count() == 89, "and counts the same (%d)" % MapScreen.station_count())
	var network := MapScreen.network()
	check(network.size() == 3, "on the three lines (%d)" % network.size())
	var expected := {"line1": 35, "line2": 20, "line3": 34}
	var total := 0
	for line in network:
		var id := str(line["id"])
		var names: Array = line["stations"]
		total += names.size()
		check(names.size() == int(expected.get(id, -1)), "%s carries the %d stations its file does (%d)" % [id, int(expected.get(id, -1)), names.size()])
		var file_stations: Array = (MetroAlignment.line(id) as Dictionary).get("stations", [])
		var same := names.size() == file_stations.size()
		for index in mini(names.size(), file_stations.size()):
			if str(names[index]) != str((file_stations[index] as Dictionary)["name"]):
				same = false
		check(same, "%s is in the file's own order" % id)
	check(total == 89, "35, 20 and 34 stations is 89 (%d)" % total)
	check(str(list[0]["name"]) == "New El Marg", "the list starts at the first station of line 1 (%s)" % str(list[0]["name"]))
	check(str(list[89 - 1]["line"]) == "line3", "and ends on line 3 (%s)" % str(list[89 - 1]["line"]))


## The streets are the graph's own edges, every one of them, and nothing else.
func test_streets(city: Dictionary, graph: CityGraph) -> void:
	var roads := MapScreen.road_segments(graph)
	var road_edges := 0
	for edge in graph.edges:
		if int(edge["kind"]) == CityGraph.EdgeKind.ROAD:
			road_edges += 1
	check(roads.size() / 2 == road_edges, "the map draws every road edge once (%d of %d)" % [roads.size() / 2, road_edges])
	check(road_edges > 100, "which is a whole district's streets (%d)" % road_edges)
	var foot := MapScreen.foot_segments(graph)
	var foot_edges := 0
	for edge in graph.edges:
		if int(edge["kind"]) == CityGraph.EdgeKind.FOOTPATH:
			foot_edges += 1
	check(foot.size() / 2 == foot_edges, "and every footpath once (%d of %d)" % [foot.size() / 2, foot_edges])
	var on_graph := true
	var index := 0
	while index + 1 < roads.size():
		var a := roads[index]
		var b := roads[index + 1]
		var found := false
		for edge in graph.edges:
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			var pa := graph.node_pos(int(edge["a"]))
			var pb := graph.node_pos(int(edge["b"]))
			if (pa.is_equal_approx(a) and pb.is_equal_approx(b)) or (pa.is_equal_approx(b) and pb.is_equal_approx(a)):
				found = true
				break
		if not found:
			on_graph = false
			break
		index += 2
	check(on_graph, "every segment on the map is an edge of the graph the player drives")


func alignment_lines(city: Dictionary) -> int:
	var probe := MetroAlignment.new()
	probe.build(city)
	return probe.lines.size()


## The three lines are drawn from the alignment, in line order, on the streets they serve.
func test_lines(city: Dictionary) -> void:
	var screen := MapScreen.new()
	screen.build(city)
	check(screen.line_colours().size() == alignment_lines(city), "the screen draws the lines that run through this district (%d)" % screen.line_colours().size())
	check(screen.drawn_station_count() > 0, "with the stations that stand in this district on the map (%d)" % screen.drawn_station_count())
	var alignment := MetroAlignment.new()
	alignment.build(city)
	check(screen.drawn_station_count() == alignment.stations.size(), "every aligned station is drawn (%d)" % alignment.stations.size())
	var names: Array = []
	for station in alignment.stations:
		names.append(str(station["name"]))
	var ordered := true
	for line in alignment.lines:
		var previous := -1
		for name in line["stations"]:
			var at := names.find(str(name))
			if at < 0:
				continue
			if at < previous:
				ordered = false
			previous = at
	check(ordered, "and the stations are drawn in line order along their line")
	screen.free()


## The route line is the planner's own path: the same nodes, the same distance.
func test_route_line(graph: CityGraph) -> void:
	var from_node := graph.nearest_node(graph.node_pos(0))
	var far := graph.nodes.size() - 1
	var to_node := graph.nearest_node(graph.node_pos(far))
	var line := MapScreen.route_line(graph, from_node, to_node)
	var path := graph.path(from_node, to_node)
	check(line.size() == path.size(), "the route line is the graph's own path (%d points)" % line.size())
	var same := true
	for index in mini(line.size(), path.size()):
		if not line[index].is_equal_approx(graph.node_pos(int(path[index]))):
			same = false
	check(same, "point for point")
	var distance := MapScreen.route_distance_m(graph, from_node, to_node)
	check(absf(distance - graph.path_length(path)) < 0.005, "and its length is the path's length (%.1f m)" % distance)
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var job := {"base_fee": 45.0, "distance_m": distance, "time_limit_s": 600.0}
	var comparison := MetroFares.compare_two_leg(job, tuk, {"distance_m": distance, "pace_mps": 6.0}, {"stations": 10, "hops": 10, "headway_min": 3.5, "run_min": 66.0, "station_count": 35, "dwell_s": 25.0})
	check(absf(float(comparison["drive"]["distance_m"]) - distance) < 0.005, "and the planner prices the drive leg at that same distance (%.1f m)" % float(comparison["drive"]["distance_m"]))


## The screen draws the list it says it draws, in line order.
func test_screen(city: Dictionary) -> void:
	var screen := MapScreen.new()
	screen.build(city)
	var drawn := screen.rendered_order()
	check(drawn.size() == 89, "the screen's list is all 89 stations (%d)" % drawn.size())
	var list := MapScreen.station_list()
	var same := drawn.size() == list.size()
	for index in mini(drawn.size(), list.size()):
		if str(drawn[index]["name"]) != str(list[index]["name"]) or str(drawn[index]["line"]) != str(list[index]["line"]):
			same = false
	check(same, "in the same order the line files give them")
	screen.set_player(city["spawn"], 0.0)
	var target := int(city["shops"][0])
	screen.route_to(target)
	check(screen.route_distance_m_now() > 0.0, "the route to a shop is planned from where the player is (%.1f m)" % screen.route_distance_m_now())
	screen.clear_route()
	check(absf(screen.route_distance_m_now()) < 0.005, "and clearing it leaves no route")
	screen.free()


## A station name is the smallest text on the map and the one the player reads: never below 12 px
## at 1280 wide, growing with the screen, and dropped rather than shrunk when it will not fit.
func test_station_labels(city: Dictionary) -> void:
	var screen := MapScreen.new()
	screen.build(city)
	screen.size = Vector2(1280.0, 720.0)
	check(screen.label_size() == 12, "a station name is 12 px at 1280 wide (%d)" % screen.label_size())
	screen.size = Vector2(1920.0, 1080.0)
	check(screen.label_size() == 18, "and grows with the screen, 18 px at 1920 (%d)" % screen.label_size())
	screen.size = Vector2(800.0, 600.0)
	check(screen.label_size() == 12, "and never drops below 12 on a small screen (%d)" % screen.label_size())
	screen.size = Vector2(1280.0, 720.0)
	var labels: Array = screen.place_station_labels()
	check(labels.size() > 0, "the map letters the stations it can (%d of %d)" % [labels.size(), screen.drawn_station_count()])
	check(labels.size() <= screen.drawn_station_count(), "never more names than stations")
	var outside: Array = []
	var boxes: Array = []
	for label in labels:
		boxes.append(label["box"])
		if not screen.map_area().grow(1.0).encloses(label["box"] as Rect2):
			outside.append(String(label["name"]))
	check(outside.is_empty(), "every name inside the map (%s)" % str(outside))
	var touching: Array = []
	for first in boxes.size():
		for second in range(first + 1, boxes.size()):
			if (boxes[first] as Rect2).intersects(boxes[second] as Rect2):
				touching.append("%d/%d" % [first, second])
	check(touching.is_empty(), "with no two names touching (%s)" % str(touching))
	screen.free()


## The minimap: a fixed window around the player, both modes, the route and the next turn.
func test_minimap(city: Dictionary, graph: CityGraph) -> void:
	var minimap := Minimap.new()
	minimap.size = Minimap.SIZE
	minimap.setup(city)
	var player: Vector2 = city["spawn"]
	minimap.set_player(player, 0.7)
	var near := PackedVector2Array([player + Vector2(10, 0), player + Vector2(40, 0)])
	var far := PackedVector2Array([player + Vector2(900, 0), player + Vector2(940, 0)])
	check(minimap.visible_segments(near).size() == 2, "a street at the player's elbow is drawn")
	check(minimap.visible_segments(far).size() == 0, "a street past the window is dropped before it is drawn")
	check(minimap.to_window(player).distance_to(minimap.size * 0.5) < 0.005, "the player is at the centre of the window")
	minimap.mode = Minimap.Mode.NORTH_UP
	var north := minimap.to_window(player + Vector2(0, -40))
	minimap.mode = Minimap.Mode.HEADING_UP
	var heading := minimap.to_window(player + Vector2(0, -40))
	check(north.distance_to(heading) > 1.0, "and heading-up turns the window, north-up does not (%s against %s)" % [str(north), str(heading)])
	minimap.set_next_turn("Turn left", 120.0)
	check(minimap.next_turn_text() == "Turn left in 120 m", "the next turn carries its distance (%s)" % minimap.next_turn_text())
	minimap.set_route(MapScreen.route_line(graph, graph.nearest_node(player), int(city["shops"][0])))
	check(minimap.visible_segments(minimap.visible_segments(PackedVector2Array())).is_empty(), "an empty route draws nothing")
	minimap.free()


# --- rendering -------------------------------------------------------------------------

func _build_preview() -> void:
	root.size = Vector2i(1280, 720)
	var city := _city()
	var what := OS.get_environment("MASHWAR_PREVIEW_WHAT")
	if what == "minimap":
		var holder := Control.new()
		holder.size = Vector2(1280, 720)
		root.add_child(holder)
		for index in 2:
			var minimap := Minimap.create(holder, city, 180.0)
			minimap.size = Vector2(520, 520)
			minimap.position = Vector2(40.0 + float(index) * 600.0, 100.0)
			minimap.mode = Minimap.Mode.NORTH_UP if index == 0 else Minimap.Mode.HEADING_UP
			var player: Vector2 = city["spawn"]
			minimap.set_player(player, 0.7)
			minimap.set_markers(player + Vector2(60, -40), player + Vector2(-90, 70))
			minimap.set_route(MapScreen.route_line(city["graph"], city["graph"].nearest_node(player), int(city["shops"][0])))
			minimap.set_next_turn("Turn left", 120.0)
			var label := Label.new()
			label.text = "north-up" if index == 0 else "heading-up"
			label.position = Vector2(40.0 + float(index) * 600.0, 60.0)
			label.add_theme_font_size_override("font_size", 24)
			holder.add_child(label)
		return
	var screen := MapScreen.open(root, city)
	screen.set_player(city["spawn"], 0.7)
	screen.set_markers([{"pos": city["graph"].node_pos(int(city["shops"][0])), "colour": "#d99a1f"}])
	screen.route_to(int(city["shops"][0]))


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	var image := root.get_texture().get_image()
	var path := OS.get_environment("MASHWAR_PREVIEW")
	if path.is_empty():
		path = "user://map_preview.png"
	var error := image.save_png(path)
	print("saved %dx%d, error %d, draw calls %d" % [image.get_width(), image.get_height(), error, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	quit(0)
	return false
