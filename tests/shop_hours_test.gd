extends SceneTree
## When the shops are open, including the ones that shut after midnight.
##   godot --headless --path . --script res://tests/shop_hours_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== shop hours test")
	var hours := ShopHours.new()
	check(hours.load_file(), "the shop hours table loads")
	check(hours.type_names().size() >= 14, "the table carries the shop types (%d)" % hours.type_names().size())

	check(hours.is_open("bakery", 6.0 * 60.0), "a bakery is open at 06:00")
	check(not hours.is_open("bakery", 4.0 * 60.0), "a bakery is shut at 04:00")
	check(not hours.is_open("bakery", 22.0 * 60.0), "a bakery is shut at 22:00")
	check(hours.is_open("workshop", 9.0 * 60.0), "a workshop is open at 09:00")
	check(not hours.is_open("workshop", 19.0 * 60.0), "a workshop is shut at 19:00")

	# A cafe shuts at 02:00, so its window wraps midnight.
	check(hours.is_open("cafe", 23.0 * 60.0), "a cafe is open at 23:00")
	check(hours.is_open("cafe", 1.0 * 60.0 + 30.0), "a cafe is open at 01:30")
	check(not hours.is_open("cafe", 2.0 * 60.0), "a cafe is shut at 02:00")
	check(not hours.is_open("cafe", 6.0 * 60.0), "a cafe is shut at 06:00")

	# A kiosk shuts at 01:00 and opens at 07:00.
	check(hours.is_open("kiosk", 0.0), "a kiosk is open at midnight")
	check(not hours.is_open("kiosk", 1.0 * 60.0), "a kiosk is shut at 01:00")
	check(not hours.is_open("kiosk", 3.0 * 60.0), "a kiosk is shut at 03:00")

	# A petrol station and a mosque are open all day, which is the 00:00 to 24:00 row.
	for hour in [0, 3, 7, 12, 18, 23]:
		check(hours.is_open("petrol_station", float(hour) * 60.0), "a petrol station is open at %02d:00" % hour)
	check(hours.is_open("mosque", 4.0 * 60.0), "a mosque is open before dawn")

	# The one late pharmacy a district can name stays open through the night.
	check(not hours.is_open("pharmacy", 3.0 * 60.0), "a pharmacy is shut at 03:00 by the table")
	check(hours.is_open("pharmacy", 3.0 * 60.0, true), "the named late pharmacy is open at 03:00")

	# The next change is what a scheduler needs instead of polling every frame.
	var next := hours.next_change("bakery", 20.0 * 60.0)
	check(absf(next - 60.0) < 0.01, "the bakery changes state in an hour at 20:00 (%.1f)" % next)
	check(absf(hours.next_change("bakery", 1.0 * 60.0) - 4.0 * 60.0) < 0.01, "the bakery opens four hours after 01:00")

	# A kind the table does not name runs the fallback row: an ordinary shop day, shut at night. It
	# used to count as open around the clock, which lit and sounded a shop at three in the morning.
	check(hours.is_open("mystery_stall", 12.0 * 60.0), "a kind the table does not name is open at noon")
	check(not hours.is_open("mystery_stall", 3.0 * 60.0), "and shut at three in the morning")
	check(not hours.is_open("mystery_stall", 23.5 * 60.0), "and shut after eleven at night")
	check("mystery_stall" in hours.unlisted_kinds, "and it is named in unlisted_kinds (%s)" % str(hours.unlisted_kinds))
	check(hours.row_for("bakery") == hours.types["bakery"], "a named kind still runs its own row")

	# Every trade the street paints has hours of its own, and they are not one default for all of
	# them: the street is a different place at six in the morning and at one.
	var painted: Array = []
	var file := FileAccess.open("res://data/shop_names.json", FileAccess.READ)
	if file != null:
		var names: Variant = JSON.parse_string(file.get_as_text())
		if typeof(names) == TYPE_DICTIONARY:
			painted = (names as Dictionary).get("trades", [])
	var missing: Array = []
	for trade in painted:
		if not hours.has_type(String(trade)):
			missing.append(trade)
	check(painted.size() == 23, "the street paints twenty-three trades (%d)" % painted.size())
	check(missing.is_empty(), "and every one of them has hours: %s" % ("none missing" if missing.is_empty() else str(missing)))
	check(hours.is_open("koshary", 23.0 * 60.0), "a koshary shop is open at eleven at night")
	check(not hours.is_open("koshary", 6.0 * 60.0), "and shut at six in the morning")
	check(hours.is_open("foul", 5.5 * 60.0), "a foul shop is open before six")
	check(not hours.is_open("foul", 20.0 * 60.0), "and shut in the evening")
	check(hours.is_open("juice", 0.5 * 60.0), "a juice press is open after midnight")
	check(hours.is_open("optician", 11.0 * 60.0) and not hours.is_open("optician", 22.0 * 60.0), "an optician keeps shop hours")
	var distinct := {}
	for trade in painted:
		distinct["%s-%s" % [hours.types[String(trade)]["open"], hours.types[String(trade)]["close"]]] = true
	check(distinct.size() >= 12, "the hours are authored trade by trade, not one default (%d different windows)" % distinct.size())

	print("== shop hours test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
