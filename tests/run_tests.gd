extends SceneTree
## Headless test suite. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exits 0 when everything passes, 1 when anything fails.

const SPEC_PATH := "res://data/districts/ain_shams.json"
const SEED := 1234567

var _checks := 0
var _failures := 0


func _initialize() -> void:
	print("== mashwar tests")
	test_spec_loads()
	test_generation_is_deterministic()
	test_seed_changes_the_city()
	test_graph_is_connected()
	test_anchors_exist()
	test_station_and_garage()
	test_path_between_garage_and_shop()
	print("== %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _spec() -> Dictionary:
	return DistrictSpec.load_file(SPEC_PATH)


func test_spec_loads() -> void:
	var spec := _spec()
	check(not spec.is_empty(), "the Ain Shams district spec loads")
	check(String(spec.get("id", "")) == "ain_shams", "the spec names the district")


func test_generation_is_deterministic() -> void:
	var a: Dictionary = CityGenerator.generate(_spec(), SEED)
	var b: Dictionary = CityGenerator.generate(_spec(), SEED)
	var graph_a: CityGraph = a["graph"]
	var graph_b: CityGraph = b["graph"]
	check(graph_a.nodes.size() > 50, "the city has more than 50 nodes (%d)" % graph_a.nodes.size())
	check(graph_a.fingerprint() == graph_b.fingerprint(), "the same seed produces the same graph")
	check(a["blocks"].size() == b["blocks"].size(), "the same seed produces the same blocks")


func test_seed_changes_the_city() -> void:
	var a: Dictionary = CityGenerator.generate(_spec(), SEED)
	var b: Dictionary = CityGenerator.generate(_spec(), SEED + 1)
	check((a["graph"] as CityGraph).fingerprint() != (b["graph"] as CityGraph).fingerprint(), "a different seed produces a different city")


func test_graph_is_connected() -> void:
	var city: Dictionary = CityGenerator.generate(_spec(), SEED)
	var graph: CityGraph = city["graph"]
	var garage: int = city["garage"]["node"]
	var junctions := graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION)
	var reached := 0
	for junction in junctions:
		if not graph.path(garage, junction).is_empty():
			reached += 1
	var ratio := float(reached) / float(max(junctions.size(), 1))
	check(ratio >= 0.98, "98 percent of junctions are reachable from the garage (%.1f%%)" % (ratio * 100.0))


func test_anchors_exist() -> void:
	var city: Dictionary = CityGenerator.generate(_spec(), SEED)
	check(city["shops"].size() >= 10, "there are shops to collect from (%d)" % city["shops"].size())
	check(city["homes"].size() >= 10, "there are homes to deliver to (%d)" % city["homes"].size())


func test_station_and_garage() -> void:
	var city: Dictionary = CityGenerator.generate(_spec(), SEED)
	var graph: CityGraph = city["graph"]
	var station: int = city["station"]["node"]
	var garage: int = city["garage"]["node"]
	check(graph.node_kind(station) == CityGraph.NodeKind.STATION_ENTRANCE, "the station entrance node exists")
	check(graph.node_kind(garage) == CityGraph.NodeKind.GARAGE, "the garage node exists")
	check(not graph.path(station, garage).is_empty(), "the garage can be reached on foot from the station")
	check(city["station"]["block"] != city["garage"]["block"], "the station and the garage are on different blocks")


func test_path_between_garage_and_shop() -> void:
	var city: Dictionary = CityGenerator.generate(_spec(), SEED)
	var graph: CityGraph = city["graph"]
	var garage: int = city["garage"]["node"]
	var shop: int = city["shops"][0]
	var points := graph.path(garage, shop)
	check(points.size() >= 2, "a route exists from the garage to the first shop")
	check(graph.path_length(points) > 0.0, "the route has a length (%.0f m)" % graph.path_length(points))
