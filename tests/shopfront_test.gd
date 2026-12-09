extends SceneTree
## A shopfront opening is a room behind the pavement, not a panel painted on the wall. Every
## frontage is built the same way, so this walks every opening dressed in two districts rather
## than the ones that look worst, and it fails on any opening that is missing a floor, a ceiling,
## a back, a counter, a shelf or a lamp, or that is built from too few pieces to read as depth at all.
##   godot --headless --path . --script res://tests/shopfront_test.gd

const DISTRICTS := ["downtown", "ain_shams"]
const REQUIRED := ["floor", "ceiling", "back", "counter", "shelf", "lamp"]
const MIN_PIECES := 9
const MIN_DEPTH := 0.3

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== shopfront test")
	var total := 0
	for id in DISTRICTS:
		var spec := DistrictSpec.load_id(id)
		if spec.is_empty():
			check(false, "%s loads" % id)
			continue
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		# Every chunk at full detail, so this walks every frontage in the district rather than the
		# ring a player happens to stand in.
		var streamer: ChunkManager = view.streamer
		streamer.build_all_full()
		var openings: Array = Facade.openings.duplicate()
		total += openings.size()
		var thin: Array = []
		var flat: Array = []
		var shallow: Array = []
		for entry in openings:
			var o: Dictionary = entry
			var kinds: Array = o.get("kinds", [])
			for required in REQUIRED:
				if not kinds.has(required):
					thin.append("%s has no %s" % [String(o.get("name", "?")), String(required)])
			if kinds.size() < MIN_PIECES:
				flat.append("%s is %d pieces" % [String(o.get("name", "?")), kinds.size()])
			if float(o.get("depth", 0.0)) < MIN_DEPTH:
				shallow.append("%s is %.2f m deep" % [String(o.get("name", "?")), float(o.get("depth", 0.0))])
		check(openings.size() > 0, "%s dresses shopfronts at all (%d)" % [id, openings.size()])
		check(thin.is_empty(), "%s: every opening has a floor, a ceiling, a back, a counter and a shelf (%s)" % [id, str(thin.slice(0, 3))])
		check(flat.is_empty(), "%s: no opening is a flat panel (%s)" % [id, str(flat.slice(0, 3))])
		check(shallow.is_empty(), "%s: every opening is at least %.1f m deep (%s)" % [id, MIN_DEPTH, str(shallow.slice(0, 3))])
		view.queue_free()
	check(total > 0, "the two districts dress %d shopfront openings between them" % total)
	print("== shopfront test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
