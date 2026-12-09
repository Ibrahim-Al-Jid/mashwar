extends SceneTree
## A street of signs reads as a street when the signs differ and none of them is in the way. This
## walks every sign built in two districts and fails on: a trade with no shape, a board that takes
## more frontage than it has, a board whose lowest edge hangs below head height, a board carrying a
## trade that is not its own name's, and a long parade where every sign is the same shape.
##   godot --headless --path . --script res://tests/shop_sign_test.gd

const DISTRICTS := ["downtown", "ain_shams"]
const PARADE := 4

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== shop sign test")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_names.json"))
	var trades := {}
	var trade_of := {}
	for shop_value in data.get("shops", []):
		var shop: Dictionary = shop_value
		trades[String(shop.get("trade", ""))] = true
		trade_of[String(shop.get("ar", ""))] = String(shop.get("trade", ""))
	check(not trades.is_empty(), "the shop data names its trades (%d)" % trades.size())
	var unknown: Array = []
	for trade in trades:
		if not SignShapes.SHAPES.has(trade):
			unknown.append(trade)
	check(unknown.is_empty(), "every trade in the data has a sign shape (%s)" % str(unknown))
	check(SignShapes.SHAPES.size() > 1, "the shapes are not one shape repeated (%d kinds)" % SignShapes.SHAPES.size())

	for id in DISTRICTS:
		Facade.boards.clear()
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		view.streamer.build_all_full()
		var boards: Array = Facade.boards.duplicate()
		check(boards.size() > 0, "%s: frontages carry signs (%d)" % [id, boards.size()])
		var shapes := {}
		var low: Array = []
		var over: Array = []
		var foreign: Array = []
		var far: Array = []
		for value in boards:
			var b: Dictionary = value
			shapes[String(b["shape"])] = true
			if float(b["underside"]) < SignShapes.HEAD_CLEAR:
				low.append("%s %s hangs to %.2f m" % [String(b["name"]), String(b["shape"]), float(b["underside"])])
			var frontage := float(b["frontage"])
			if float(b["along"]) > frontage - 0.3:
				over.append("%s takes %.2f of %.2f m" % [String(b["name"]), float(b["along"]), frontage])
			if float(b["project"]) > SignShapes.MAX_PROJECT:
				far.append("%s stands %.2f m out" % [String(b["name"]), float(b["project"])])
			if String(b["shape"]) != SignShapes.shape_for(String(b["trade"])):
				foreign.append("%s" % String(b["name"]))
			if String(trade_of.get(String(b["name"]), "")) != String(b["trade"]):
				foreign.append("%s carries trade %s" % [String(b["name"]), String(b["trade"])])
		check(shapes.size() >= 3, "%s: a district shows more than two sign shapes (%d: %s)" % [
			id, shapes.size(), str(shapes.keys())])
		check(low.is_empty(), "%s: every sign clears head height (%s)" % [id, str(low.slice(0, 3))])
		check(over.is_empty(), "%s: no board takes more frontage than it has (%s)" % [id, str(over.slice(0, 3))])
		check(far.is_empty(), "%s: no sign stands out past the pavement (%s)" % [id, str(far.slice(0, 3))])
		check(foreign.is_empty(), "%s: every board's shape is its own trade's (%s)" % [id, str(foreign.slice(0, 3))])
		# A parade is the shops that are next to each other on one frontage, so the run is built
		# from the wall each board hangs on and the boards' own places along it, and it breaks
		# where two boards are not touching.
		# Every trade the shop data names has a board form of its own. A trade that falls through to
		# a default is the silent-default fault, and it shows up as a street of identical signs.
		var shop_rows: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/shop_names.json"))
		var uncovered: Array = []
		if typeof(shop_rows) == TYPE_ARRAY:
			for row in shop_rows:
				var trade := String((row as Dictionary).get("trade", ""))
				if trade != "" and not SignShapes.has_shape(trade):
					uncovered.append(trade)
		check(uncovered.is_empty(), "%s: every trade in the shop data has a board form (%s)" % [
			id, str(uncovered.slice(0, 3))])
		# Grouped by the side of the building the shop is on and then by whether the boards touch:
		# two frontages that are a few centimetres apart are still one street, and two shops with a
		# street or a car park between them are not a parade however exactly their walls line up.
		var lines := {}
		for value in boards:
			var b: Dictionary = value
			var key := "side %d" % int(b["side"])
			if not lines.has(key):
				lines[key] = []
			lines[key].append(b)
		var long_parades := 0
		var flat: Array = []
		for key in lines:
			var along: Array = lines[key]
			along.sort_custom(func(a, b): return float(a["at"]) < float(b["at"]))
			var run: Array = []
			var reach := -INF
			for value in along:
				var b: Dictionary = value
				var start := float(b["at"]) - float(b["frontage"]) * 0.5
				if not run.is_empty() and start - reach > 0.3:
					if run.size() >= PARADE:
						long_parades += 1
						var seen := {}
						for item in run:
							seen[String((item as Dictionary)["shape"])] = true
						if seen.size() < 2:
							flat.append("%s has %d shops and one shape" % [key, run.size()])
					run = []
					reach = -INF
				run.append(b)
				reach = maxf(reach, float(b["at"]) + float(b["frontage"]) * 0.5)
			if run.size() >= PARADE:
				long_parades += 1
				var seen_last := {}
				for item in run:
					seen_last[String((item as Dictionary)["shape"])] = true
				if seen_last.size() < 2:
					flat.append("%s has %d shops and one shape" % [key, run.size()])
		check(long_parades > 0, "%s: there are parades long enough to judge (%d)" % [id, long_parades])
		check(flat.is_empty(), "%s: every long parade shows more than one shape (%s)" % [id, str(flat.slice(0, 3))])
		view.queue_free()
	print("== shop sign test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
