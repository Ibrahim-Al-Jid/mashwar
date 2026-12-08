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

	# An unknown type never blocks the game: a shop the table does not know is treated as open.
	check(hours.is_open("mystery_stall", 3.0 * 60.0), "an unknown shop type does not close the city")

	print("== shop hours test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
