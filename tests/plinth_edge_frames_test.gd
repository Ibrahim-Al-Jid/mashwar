extends SceneTree
## 3.11: the plinth's top edge reads as a line, not a staircase. The frame is the one the box
## names, built by `scripts/dev/plinth_edge.gd`'s own `build_frame`, so the probe a person runs by
## hand and this test cannot drift apart: the camera on the pavement looking along the band, and
## the same measurement taken square on to it from the street.
##
## The done-when is a tonal one, on the rendered frame at 4x: no run of the edge wider than two
## pixels may step by more than two levels from the column beside it. That is what is asserted.
## The straightness of the trace is printed as well, because a person judging the frame wants to
## know whether the trace stayed on one edge, but the box's bar is the tonal one and the test does
## not invent a stricter one: the trace follows the darkest pixel near the previous column, and in
## a frame with a window or a floor junction beside the band it can step onto one for a column or
## two without the rendered edge having moved at all.
##   xvfb-run -a godot --path . --script res://tests/plinth_edge_frames_test.gd

const Probe := preload("res://scripts/dev/plinth_edge.gd")
const DISTRICTS := ["ain_shams", "el_marg"]
const MODES := ["along", "square"]
## The box's frame is rendered at 4x: 2560x1440 over the 640x360 the game is designed at.
const SHOT_SIZE := Vector2i(2560, 1440)
## Two levels of 255, which is the box's tonal bar, and two columns, which is its width bar.
const MAX_RUN := 2
const MIN_COLUMNS := 30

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
	print("== plinth edge frames test")
	root.size = SHOT_SIZE
	for id in DISTRICTS:
		for mode in MODES:
			await _one(id, mode)
	print("== plinth edge frames test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _one(id: String, mode: String) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var built: Dictionary = Probe.build_frame(holder, id, mode)
	if built.is_empty():
		check(false, "%s %s: a corner band to measure was found" % [id, mode])
		holder.queue_free()
		return
	for i in 20:
		await process_frame
	var image := root.get_texture().get_image()
	print("[debug] %s %s image %dx%d mean %.3f" % [id, mode, image.get_width(), image.get_height(), _mean(image)])
	var measured: Dictionary = Probe.measure(image)
	if measured.is_empty():
		check(false, "%s %s: the band's top edge was found in the frame" % [id, mode])
		holder.queue_free()
		return
	var columns := int(measured["columns"])
	var longest := int(measured["longest_run"])
	var worst_step := float(measured["worst_step"]) * 255.0
	var off_line := int(measured["off_line"])
	var rms := float(measured["rms"])
	check(columns >= MIN_COLUMNS, "%s %s: the edge is traced across the frame (%d columns)" % [id, mode, columns])
	check(longest <= MAX_RUN,
		"%s %s: no run wider than %d columns steps more than two levels (longest run %d, worst step %.0f of 255)" % [
			id, mode, MAX_RUN, longest, worst_step])
	# Reported, not asserted: the box's bar is the tonal run above. The trace follows the darkest
	# pixel near the previous column, and in a frame with a window or a floor junction beside the
	# band it can step onto one for a column or two; docs/PHASES.md records that as the limit of
	# this measurement rather than turning it into a bar the box never asked for.
	print("      %s %s: %d columns off the fitted line, RMS %.2f px" % [id, mode, off_line, rms])
	# The frame is kept for a person to look at when a run fails: the numbers cannot say whether
	# the edge being measured is the hairline or the floor junction beside it.
	if OS.has_environment("MASHWAR_SHOTS"):
		image.save_png("/tmp/plinth_%s_%s.png" % [id, mode])
	holder.queue_free()
	await process_frame


func _mean(image: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			total += image.get_pixel(x, y).v
			count += 1
	return total / maxf(float(count), 1.0)
