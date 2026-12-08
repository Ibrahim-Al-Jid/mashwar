extends SceneTree
## The weather: four states as data, the day picked from the seed, the haze thickening into the
## afternoon, the khamsin yellow and half blind, no rain at all, and nothing added to the frame.
##   godot --headless --path . --script res://tests/weather_test.gd

const SEED := 1234567

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== weather test")
	var weather := Weather.new()
	check(weather.load_file(), "the weather table loads")
	check(weather.ids().size() == 4, "four weathers (%d)" % weather.ids().size())
	check(not weather.has_state("rain"), "there is no rain, as PLAN 10.3 says")
	check(weather.total_weight == 100, "the weights are a percentage (%d)" % weather.total_weight)
	check(weather is RefCounted, "the weather is data, not a node, so it costs the frame nothing")

	var first := str(weather.state_for(SEED, "el_marg", 12).get("id", ""))
	var again := Weather.new()
	again.load_file()
	check(first == str(again.state_for(SEED, "el_marg", 12).get("id", "")),
		"the same seed, district and day give the same weather (%s)" % first)

	var counts := {"clear": 0, "haze": 0, "dust": 0, "khamsin": 0}
	for day in 730:
		var id := str(weather.state_for(SEED, "el_marg", day).get("id", ""))
		counts[id] = int(counts.get(id, 0)) + 1
	var clear_share := float(counts["clear"]) / 730.0
	var khamsin_share := float(counts["khamsin"]) / 730.0
	check(absf(clear_share - 0.68) < 0.06, "clear days come at about the table's 68 per cent (%.0f)" % (clear_share * 100.0))
	check(khamsin_share > 0.0 and khamsin_share < 0.08, "the khamsin is occasional, not rare to the point of never (%.1f per cent)" % (khamsin_share * 100.0))
	check(counts["haze"] > counts["dust"] and counts["dust"] > counts["khamsin"], "haze is commoner than dust and dust commoner than the khamsin (%d, %d, %d)" % [counts["haze"], counts["dust"], counts["khamsin"]])

	var haze: Dictionary = weather.by_id["haze"]
	var morning := weather.sample(haze, 480.0)
	var afternoon := weather.sample(haze, 990.0)
	var evening := weather.sample(haze, 1200.0)
	check(float(afternoon["fog_scale"]) > float(morning["fog_scale"]),
		"the haze thickens into the afternoon (%.2f at 08:00 against %.2f at 16:30)" % [float(morning["fog_scale"]), float(afternoon["fog_scale"])])
	check(float(evening["fog_scale"]) < float(afternoon["fog_scale"]), "and thins again by evening (%.2f)" % float(evening["fog_scale"]))

	var khamsin: Dictionary = weather.by_id["khamsin"]
	var peak := weather.sample(khamsin, 840.0)
	var clear := weather.sample(weather.by_id["clear"], 840.0)
	check(float(peak["visibility_scale"]) <= 0.45, "a khamsin leaves a third of the visibility (%.2f)" % float(peak["visibility_scale"]))
	var peak_yellow: float = (peak["fog_tint"] as Color).r - (peak["fog_tint"] as Color).b
	var clear_yellow: float = (clear["fog_tint"] as Color).r - (clear["fog_tint"] as Color).b
	check(peak_yellow > clear_yellow + 0.1, "the khamsin's air is yellow (%.2f against %.2f)" % [peak_yellow, clear_yellow])
	check(float(peak["sun_scale"]) < float(clear["sun_scale"]), "and the sun is weaker in it (%.2f against %.2f)" % [float(peak["sun_scale"]), float(clear["sun_scale"])])

	var worst := 0.0
	for state in weather.states:
		worst = maxf(worst, float(state.get("fog_scale", 1.0)))
	check(worst <= 5.0, "no weather asks for more than five times the table's fog (%.1f)" % worst)

	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/time/sky.json"))
	var sky := SkyLight.new()
	root.add_child(sky)
	var clock := GameClock.new()
	clock.set_minutes(840.0)
	sky.setup(data, clock)
	var thin := sky.world_environment.environment.fog_density
	check(is_equal_approx(sky.weather_fog_scale, 1.0), "a sky with no weather handed in is a clear day")
	sky.apply_weather(peak)
	var thick := sky.world_environment.environment.fog_density
	check(thick > thin * 3.0, "a khamsin thickens the air (%.5f against %.5f)" % [thick, thin])
	check(is_equal_approx(sky.weather_visibility, float(peak["visibility_scale"])), "the sky carries the visibility the weather leaves")
	sky.apply_weather(clear)
	check(is_equal_approx(sky.world_environment.environment.fog_density, thin), "and a clear day gives the table's own fog back")

	var lights := CityLights.new()
	check(is_equal_approx(lights.ring_radius(), CityLights.RING_RADIUS_M), "a clear day lights the whole ring (%.0f m)" % lights.ring_radius())
	lights.set_visibility(float(peak["visibility_scale"]))
	check(lights.ring_radius() < CityLights.RING_RADIUS_M * 0.5, "a khamsin lights less of it (%.0f m)" % lights.ring_radius())
	lights.set_visibility(0.01)
	check(lights.ring_radius() >= CityLights.RING_RADIUS_M * 0.2 - 0.01, "and never shrinks past its own floor (%.0f m)" % lights.ring_radius())
	lights.free()
	sky.free()

	print("== weather test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
