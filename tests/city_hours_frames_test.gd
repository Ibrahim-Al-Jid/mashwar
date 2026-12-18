extends SceneTree
## 4.1: noon, sunset and 22:00 have to look like three different hours of the same street. The
## clock and the sky are asserted from their numbers in `sky_test` and `clock_test`; this is the
## frame, from the real game, at one camera and three hours.
##
## A person judging the light is the owner's to do and is recorded as his beside the box in
## docs/PHASES.md. What a test can hold is that the three frames are actually different pictures of
## the same street rather than the same picture three times: a coarse colour histogram of each, and
## the night measurably darker than the noon.
##   xvfb-run -a godot --path . --script res://tests/city_hours_frames_test.gd

const HOURS := [720.0, 1080.0, 1320.0]  # 12:00, 18:00, 22:00
const NAMES := ["noon", "sunset", "night"]
const SHOT_SIZE := Vector2i(640, 360)
## How far apart two hours have to be, as a fraction of the frame. The light of one hour against
## another is a bigger change than two districts seen from the same height (district_frames_test
## separates its closest pair at 0.0237), so the bar sits above that.
const MIN_DISTANCE := 0.04

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== city hours frames test")
	root.size = SHOT_SIZE
	SaveSystem.clear()
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 20:
		await process_frame

	var frames: Array = []
	for i in HOURS.size():
		game.life.clock.set_minutes(float(HOURS[i]))
		# The sky and the lamps follow the clock in the game's own step, so a few frames of it is
		# what puts the light where the hour says it is.
		for f in 12:
			await process_frame
		var image := root.get_texture().get_image()
		if OS.has_environment("MASHWAR_SHOTS"):
			image.save_png("/tmp/city_%s.png" % NAMES[i])
		frames.append(image)
		print("      %s: mean %.3f" % [NAMES[i], _mean(image)])

	# Every hour against every other: the same street, and a different picture.
	for a in frames.size():
		for b in range(a + 1, frames.size()):
			var distance := _histogram_distance(frames[a], frames[b])
			check(distance >= MIN_DISTANCE, "%s and %s are different pictures of the street (%.4f apart)" % [
				NAMES[a], NAMES[b], distance])

	check(_mean(frames[2]) < _mean(frames[0]) - 0.03,
		"the night is darker than noon (%.3f against %.3f)" % [_mean(frames[2]), _mean(frames[0])])

	SaveSystem.clear()
	print("== city hours frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _mean(image: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			total += image.get_pixel(x, y).v
			count += 1
	return total / maxf(float(count), 1.0)


## A coarse colour histogram, 4 levels a channel, compared as the fraction of the frame that sits
## in a different bucket. The same measure `district_frames_test` uses to tell two districts apart.
func _histogram_distance(one: Image, two: Image) -> float:
	var a := _histogram(one)
	var b := _histogram(two)
	var distance := 0.0
	for key in a.keys():
		distance += absf(float(a[key]) - float(b.get(key, 0.0)))
	for key in b.keys():
		if not a.has(key):
			distance += float(b[key])
	return distance * 0.5


func _histogram(image: Image) -> Dictionary:
	var bins := {}
	var total := 0.0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var colour := image.get_pixel(x, y)
			var key := "%d_%d_%d" % [int(colour.r * 3.999), int(colour.g * 3.999), int(colour.b * 3.999)]
			bins[key] = float(bins.get(key, 0.0)) + 1.0
			total += 1.0
	for key in bins.keys():
		bins[key] = float(bins[key]) / maxf(total, 1.0)
	return bins
