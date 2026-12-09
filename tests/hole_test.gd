extends SceneTree
## The gate's own claim about streaming: a district driven end to end at top speed never shows a
## hole. Asserted from what the streamer reports, frame by frame, not from a frame of video: the
## ring is read at every step of the drive, and a hole that stays open longer than the streamer is
## allowed to take is a failure.
##   godot --headless --path . --script res://tests/hole_test.gd

const FPS := 60.0
const DT := 1.0 / FPS
## How long a hole in the full ring may stay open while the player is moving: the streamer builds
## one chunk a frame and a new cell enters the ring every cell_width / speed seconds.
const MAX_HOLE_FRAMES := 24
## The gate asks for two minutes of driving; the drive is asserted against it below.
const GATE_DRIVE_S := 120.0
## The seven districts phase 3 is about, the same list budget_test and quality_test measure. The
## station districts the metro added are streamed the same way and are measured one at a time by
## chunk_test and budget_test; this drive is the seven the gate names.
const DISTRICTS := ["ain_shams", "nasr_city", "heliopolis", "matariya", "shubra", "downtown", "el_marg"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== hole test")
	var speed := _top_speed()
	check(speed > 0.0, "the fastest vehicle in the game runs at %.1f m a second" % speed)
	var driven_s := 0.0
	var worst_streak := 0
	var worst_where := ""
	var beyond_seen := 0
	var districts := 0
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			continue
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var streamer: ChunkManager = view.streamer
		if streamer == null:
			check(false, "%s: the view has a chunk streamer" % id)
			continue
		districts += 1
		var size: Vector2 = city["size"]
		var from := Vector2(size.x * 0.08, size.y * 0.08)
		var to := Vector2(size.x * 0.92, size.y * 0.92)
		var length := from.distance_to(to)
		var frames := int(ceil(length / speed * FPS))
		# The ring is given its settle frames before the drive starts, which is what a player
		# standing still while the world loads gets.
		for i in 90:
			streamer.update_for(from)
		var streak := 0
		var district_worst := 0
		for i in frames:
			var pos := from.lerp(to, float(i) / float(maxi(frames - 1, 1)))
			streamer.update_for(pos)
			var report := streamer.ring_report(pos)
			if int(report["full_missing"]) > 0:
				streak += 1
				district_worst = maxi(district_worst, streak)
			else:
				streak = 0
			if int(report["content_beyond"]) > 0:
				beyond_seen += 1
		driven_s += float(frames) * DT
		if district_worst > worst_streak:
			worst_streak = district_worst
			worst_where = id
		print("      %s: %.0f m at %.0f m/s, %d frames, worst hole %d frames" % [
			spec["name"], length, speed, frames, district_worst])
		streamer.chunks.clear()
		view.free()
	check(districts == DISTRICTS.size(), "the drive crosses the seven districts (%d)" % districts)
	check(worst_streak <= MAX_HOLE_FRAMES, "no hole stayed open longer than %d frames (worst %d in %s)" % [
		MAX_HOLE_FRAMES, worst_streak, worst_where])
	check(beyond_seen == 0, "nothing is built beyond the outer ring (%d frames with content there)" % beyond_seen)
	check(driven_s >= GATE_DRIVE_S, "the drive is %.0f s of driving at top speed, against the gate's %.0f" % [
		driven_s, GATE_DRIVE_S])
	print("== hole test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


## The fastest top speed any vehicle in the game data declares: the drive is at top speed, and the
## gate does not say which vehicle, so the hardest one is the one that has to hold.
func _top_speed() -> float:
	var fastest := 0.0
	for id in VehicleSpec.load_all():
		fastest = maxf(fastest, VehicleSpec.top_speed_mps(VehicleSpec.load_one(String(id))))
	return fastest
