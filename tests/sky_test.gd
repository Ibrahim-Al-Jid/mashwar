extends SceneTree
## The sun is placed from Cairo's latitude, and the light is keyed by the hour.
##   godot --headless --path . --script res://tests/sky_test.gd

const SKY_PATH := "res://data/time/sky.json"

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== sky test")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SKY_PATH))
	var latitude := float(data.get("latitude_deg", 30.04))
	check(is_equal_approx(latitude, 30.04), "the latitude is Cairo's (%.2f north)" % latitude)

	# Sunrise 06:00 and sunset 18:00 at the equinox, and a noon sun at 90 minus the latitude.
	var dawn := SkyLight.sun_elevation_deg(latitude, 360.0)
	var noon := SkyLight.sun_elevation_deg(latitude, 720.0)
	var dusk := SkyLight.sun_elevation_deg(latitude, 1080.0)
	check(absf(dawn) < 0.5, "the sun is on the horizon at 06:00 (%.2f degrees)" % dawn)
	check(absf(noon - (90.0 - latitude)) < 0.5, "the noon sun stands at 90 minus the latitude (%.2f degrees)" % noon)
	check(absf(dusk) < 0.5, "the sun is on the horizon again at 18:00 (%.2f degrees)" % dusk)
	check(SkyLight.sun_elevation_deg(latitude, 120.0) < -20.0, "the sun is well below the horizon at 02:00")

	var morning_azimuth := SkyLight.azimuth_deg(latitude, 360.0)
	var noon_azimuth := SkyLight.azimuth_deg(latitude, 720.0)
	var evening_azimuth := SkyLight.azimuth_deg(latitude, 1080.0)
	check(absf(morning_azimuth - 90.0) < 1.0, "the sun rises in the east (%.1f degrees)" % morning_azimuth)
	check(absf(noon_azimuth - 180.0) < 1.0, "the noon sun is due south (%.1f degrees)" % noon_azimuth)
	check(absf(evening_azimuth - 270.0) < 1.0, "the sun sets in the west (%.1f degrees)" % evening_azimuth)

	# The keys: an exact key time reads as that key, and the wrap from 22:00 to 00:00 is a real
	# interpolation rather than a snap.
	var keys: Array = data.get("keys", [])
	check(keys.size() == 11, "the sky table has 11 keys (%d)" % keys.size())
	var at_noon := SkyLight.sample_keys(keys, 720.0)
	check(at_noon["sky"] == Color(String(keys[5]["sky"])), "the noon sample is the noon key")
	var at_midnight := SkyLight.sample_keys(keys, 0.0)
	check(at_midnight["sky"] == Color(String(keys[0]["sky"])), "midnight reads as the 00:00 key")
	var between := SkyLight.sample_keys(keys, 690.0)
	check(between["sun_energy"] > 1.0 and between["sun_energy"] < 1.3,
		"half past eleven interpolates the sun energy (%.2f)" % float(between["sun_energy"]))
	var late := SkyLight.sample_keys(keys, 1380.0)
	var late_colour: Color = late["sky"]
	check(late_colour.v < 0.35, "23:00 is a dark sky (value %.2f)" % late_colour.v)

	# The light rig, driven by a clock.
	var clock := GameClock.new()
	clock.set_minutes(720.0)
	var sky := SkyLight.new()
	root.add_child(sky)
	sky.setup(data, clock)
	check(sky.sun != null and sky.moon != null, "the rig has a sun and a moon")
	check(sky.sun.light_energy > 1.0, "the noon sun is the strongest light (%.2f)" % sky.sun.light_energy)
	check(sky.world_environment.environment.fog_enabled, "fog is on")
	check(sky.world_environment.environment.fog_density < 0.001, "the noon haze is thin (%.5f)" % sky.world_environment.environment.fog_density)

	# Night: no sun, a moon, thick haze, and shadows off.
	clock.set_minutes(60.0)
	sky.tick(clock)
	check(sky.sun.light_energy < 0.05, "there is no sun at 01:00 (%.2f)" % sky.sun.light_energy)
	check(sky.moon.light_energy > 0.05, "the moon lights the night (%.2f)" % sky.moon.light_energy)
	check(not sky.sun.shadow_enabled, "the sun casts no shadow at night")
	check(sky.world_environment.environment.fog_density > 0.0014, "the night haze is thicker (%.4f)" % sky.world_environment.environment.fog_density)

	# Shadows exist while the sun does, which is 05:40 to 18:20 in the plan.
	clock.set_minutes(600.0)
	sky.tick(clock)
	check(sky.sun.shadow_enabled, "the sun casts shadows at 10:00")

	# The light refreshes a few times a game hour, not every frame: this is the battery line.
	var before := sky.updates
	var sweep := GameClock.new()
	sweep.set_minutes(420.0)
	for i in 9000:
		sweep.advance(1.0 / 60.0)
		sky.tick(sweep)
	var refreshes := sky.updates - before
	check(refreshes <= 6, "one game hour costs at most 6 light refreshes (%d)" % refreshes)
	check(refreshes >= 5, "and at least 5, so the light actually moves (%d)" % refreshes)

	# Street lights and headlights come on at 18:20 and go out at 05:40.
	check(not sky.lights_on(720.0), "the lights are off at noon")
	check(not sky.lights_on(1099.0), "the lights are still off at 18:19")
	check(sky.lights_on(1100.0), "the lights come on at 18:20")
	check(sky.lights_on(1380.0), "the lights are on at 23:00")
	check(sky.lights_on(200.0), "the lights are on at 03:20")
	check(not sky.lights_on(400.0), "the lights are out by 06:40")
	check(sky.is_daylight(720.0) and not sky.is_daylight(60.0), "daylight follows the sun")

	print("== sky test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
