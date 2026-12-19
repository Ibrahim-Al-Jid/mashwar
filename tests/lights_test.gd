extends SceneTree
## The night: street lights at 18:20, lit windows, lit shop signs and headlights, all in their
## own layers so lane A's chunk material is never touched.
##   godot --headless --path . --script res://tests/lights_test.gd

const NIGHT_TRIANGLE_BUDGET := 12000

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== lights test")
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.name = "Vehicle"
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	check(life.setup(city, target, "ain_shams"), "the city's day builds against a generated city")

	# Noon: nothing is lit and nothing is drawn for the night.
	life.clock.set_minutes(720.0)
	life.lights.tick(life.clock.minutes)
	check(not life.lights.night, "the lights are off at noon")
	check(life.lights.draw_calls() == 0, "the night layers cost no draw calls by day (%d)" % life.lights.draw_calls())
	check(life.lights.triangles() == 0, "the night layers cost no triangles by day (%d)" % life.lights.triangles())
	check(not life.lights.headlights_on(), "the headlights are off at noon")
	check(life.lights.lamp_lights() == 0, "no lamp carries a light by day (%d)" % life.lights.lamp_lights())

	# 18:20, the key time.
	life.clock.set_minutes(1100.0)
	life.lights.tick(life.clock.minutes)
	check(life.lights.night, "the lights are on at 18:20")
	check(life.lights.draw_calls() == 4, "the night is four draw calls: posts, heads, windows, signs (%d)" % life.lights.draw_calls())
	check(life.lights.lamp_count() > 8, "there are lamps along the streets (%d)" % life.lights.lamp_count())
	check(life.lights.lamp_count() <= CityLights.MAX_LAMP_HEADS, "the lamps stay inside their cap (%d)" % life.lights.lamp_count())
	check(life.lights.window_count() > 40, "the facades light their windows (%d)" % life.lights.window_count())
	check(life.lights.window_count() <= CityLights.MAX_WINDOWS, "the windows stay inside their cap (%d)" % life.lights.window_count())
	check(life.lights.headlights_on(), "the headlights are on at 18:20")
	# A bright head over a road nothing lights is a lamp that is not lit: the nearest posts have
	# to carry a real omni, and there has to be more than one of them.
	check(life.lights.lamp_lights() > 1, "the nearest posts carry light (%d)" % life.lights.lamp_lights())
	check(life.lights.lamp_lights() <= CityLights.MAX_LAMP_LIGHTS,
		"the lit posts stay inside their cap (%d)" % life.lights.lamp_lights())
	check(life.lights.triangles() <= NIGHT_TRIANGLE_BUDGET,
		"the whole night is inside its triangle budget (%d of %d)" % [life.lights.triangles(), NIGHT_TRIANGLE_BUDGET])
	print("      night: %d lamps, %d windows, %d signs, %d triangles, %d draw calls" % [
		life.lights.lamp_count(), life.lights.window_count(), life.lights.sign_count(),
		life.lights.triangles(), life.lights.draw_calls()])

	# Shop signs follow the shop hours: the evening has open shops, 03:00 has none.
	life.clock.set_minutes(1200.0)
	life.lights.tick(life.clock.minutes)
	check(life.lights.sign_count() > 0, "open shops have lit signs at 20:00 (%d)" % life.lights.sign_count())
	life.clock.set_minutes(180.0)
	life.lights.tick(life.clock.minutes)
	check(life.lights.sign_count() == 0, "no shop is open at 03:00, so no sign is lit (%d)" % life.lights.sign_count())

	# The ring is rebuilt when the player has moved, not every frame.
	var rebuilds := life.lights.rebuilds
	life.lights.tick(life.clock.minutes)
	check(life.lights.rebuilds == rebuilds, "standing still does not rebuild the ring (%d)" % life.lights.rebuilds)
	target.position = Vector3(140.0, 0.0, 90.0)
	life.lights.tick(life.clock.minutes)
	check(life.lights.rebuilds > rebuilds, "driving across the district rebuilds the ring (%d)" % life.lights.rebuilds)

	# Dawn: the lights go out at 05:40.
	life.clock.set_minutes(340.0)
	life.lights.tick(life.clock.minutes)
	check(not life.lights.night, "the lights are out at 05:40")
	check(not life.lights.headlights_on(), "the headlights are out at 05:40")

	# Every kind of building the world can raise has a window profile, and no row names a kind it
	# cannot raise. A kind with no row lights its windows as painted concrete, silently, which is how
	# a villa compound came to read like a concrete block at night.
	var life_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/time/city_life.json"))
	var rows: Dictionary = (life_data as Dictionary).get("windows", {})
	var missing: Array = []
	for id in BuildingArchetypes.TABLE.keys():
		if not rows.has(String(id)):
			missing.append(String(id))
	check(missing.is_empty(), "every archetype has a window row (missing %s)" % str(missing))
	var orphans: Array = []
	for id in rows.keys():
		if not BuildingArchetypes.TABLE.has(String(id)):
			orphans.append(String(id))
	check(orphans.is_empty(), "no window row names a kind the world cannot raise (%s)" % str(orphans))

	print("== lights test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
