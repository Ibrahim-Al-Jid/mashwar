extends SceneTree
## Which streets each vehicle will agree to drive down. The rule is data: the narrowest
## street a vehicle accepts is `min_street_width_m` in its spec.
##   godot --headless --path . --script res://tests/alley_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== alley test")

	var graph := CityGraph.new()
	var shop := graph.add_node(CityGraph.NodeKind.SHOP, Vector2.ZERO)
	var home := graph.add_node(CityGraph.NodeKind.HOME, Vector2(0, 420))
	graph.add_edge(shop, home, CityGraph.EdgeKind.ROAD, 3.5)

	var city := {"graph": graph, "shops": [shop], "homes": [home]}

	var tuk := JobSystem.new()
	root.add_child(tuk)
	tuk.setup(city, 1)
	tuk.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	check(tuk.offer() != null, "the tuk-tuk takes a 3.5 m alley")

	var bus := JobSystem.new()
	root.add_child(bus)
	bus.setup(city, 1)
	bus.set_vehicle(VehicleSpec.load_one("microbus"))
	check(bus.offer() == null, "the microbus refuses a 3.5 m alley")

	var bike := JobSystem.new()
	root.add_child(bike)
	bike.setup(city, 1)
	bike.set_vehicle(VehicleSpec.load_one("motorcycle"))
	check(bike.offer() != null, "the motorcycle takes a 3.5 m alley")

	# The box's own case: a gap of exactly 3 m is the motorcycle's and not the tuk-tuk's. At
	# the boundary the two have to separate, or "the motorcycle threads a gap the tuk-tuk
	# cannot" is not true anywhere.
	var gap := CityGraph.new()
	var gs := gap.add_node(CityGraph.NodeKind.SHOP, Vector2.ZERO)
	var gh := gap.add_node(CityGraph.NodeKind.HOME, Vector2(0, 420))
	gap.add_edge(gs, gh, CityGraph.EdgeKind.ROAD, 3.0)
	var gap_city := {"graph": gap, "shops": [gs], "homes": [gh]}

	var gap_bike := JobSystem.new()
	root.add_child(gap_bike)
	gap_bike.setup(gap_city, 4)
	gap_bike.set_vehicle(VehicleSpec.load_one("motorcycle"))
	check(gap_bike.offer() != null, "the motorcycle fits a 3 m gap")

	var gap_tuk := JobSystem.new()
	root.add_child(gap_tuk)
	gap_tuk.setup(gap_city, 4)
	gap_tuk.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	check(gap_tuk.offer() == null, "the tuk-tuk cannot use the same 3 m gap")

	# A tighter alley: only the motorcycle.
	var tight := CityGraph.new()
	var s2 := tight.add_node(CityGraph.NodeKind.SHOP, Vector2.ZERO)
	var h2 := tight.add_node(CityGraph.NodeKind.HOME, Vector2(0, 420))
	tight.add_edge(s2, h2, CityGraph.EdgeKind.ROAD, 2.6)
	var tight_city := {"graph": tight, "shops": [s2], "homes": [h2]}

	var tight_bike := JobSystem.new()
	root.add_child(tight_bike)
	tight_bike.setup(tight_city, 2)
	tight_bike.set_vehicle(VehicleSpec.load_one("motorcycle"))
	check(tight_bike.offer() != null, "the motorcycle takes a 2.6 m alley")

	var tight_tuk := JobSystem.new()
	root.add_child(tight_tuk)
	tight_tuk.setup(tight_city, 2)
	tight_tuk.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	check(tight_tuk.offer() == null, "the tuk-tuk refuses a 2.6 m alley")

	# Swapping to a wider vehicle drops an offer the new vehicle cannot drive.
	var swap := JobSystem.new()
	root.add_child(swap)
	swap.setup(city, 3)
	swap.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	check(swap.offer() != null, "a job is offered to the tuk-tuk")
	swap.set_vehicle(VehicleSpec.load_one("microbus"))
	check(swap.state == JobSystem.State.NONE, "swapping to the microbus drops an offer it cannot drive")

	print("== alley test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
