extends SceneTree
## The half-hour curve: the rush is the budget, the quiet hours are a tenth of it.
##   godot --headless --path . --script res://tests/density_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== density test")
	var curve := DensityCurve.new()
	check(curve.load_file(), "the density table loads")
	check(curve.cars_at_peak == 30 and curve.people_at_peak == 60,
		"the peak is 30 cars and 60 people (%d, %d)" % [curve.cars_at_peak, curve.people_at_peak])
	check(curve.curve.size() == 13, "the curve has 13 half-hour rows (%d)" % curve.curve.size())

	var morning := curve.counts(480.0)
	check(int(morning["cars"]) == 30 and int(morning["people"]) == 60,
		"08:00 is the morning peak (%d cars, %d people)" % [int(morning["cars"]), int(morning["people"])])
	var evening := curve.counts(1080.0)
	check(int(evening["cars"]) == 30, "18:00 is the second peak (%d cars)" % int(evening["cars"]))
	var quiet := curve.counts(180.0)
	check(int(quiet["cars"]) == 3, "03:00 is a tenth of the traffic (%d cars)" % int(quiet["cars"]))
	check(float(quiet["cars"]) / float(curve.cars_at_peak) <= 0.1 + 0.001,
		"the quiet hours are at most a tenth of the rush (%.2f of peak)" % (float(quiet["cars"]) / float(curve.cars_at_peak)))
	check(curve.is_quiet(180.0), "03:00 is a quiet hour")
	check(not curve.is_quiet(480.0), "08:00 is not a quiet hour")

	var midday := curve.counts(720.0)
	check(int(midday["cars"]) < int(morning["cars"]), "the middle of the day is quieter than the rush (%d)" % int(midday["cars"]))

	# The rows meet at the boundaries: 09:29 is still the rush, 09:30 is not.
	check(is_equal_approx(curve.multiplier(569.0).x, 1.0), "09:29 is still the peak")
	check(is_equal_approx(curve.multiplier(570.0).x, 0.70), "09:30 starts the working day (%.2f)" % curve.multiplier(570.0).x)
	check(is_equal_approx(curve.multiplier(0.0).x, 0.10), "midnight is the quiet row")

	# The night economy: the last row runs to midnight and wraps to the first.
	check(is_equal_approx(curve.multiplier(1380.0).x, 0.28), "23:00 thins the traffic (%.2f)" % curve.multiplier(1380.0).x)
	check(is_equal_approx(curve.multiplier(1439.0).x, 0.28), "23:59 is still the last row")

	# A whole day of counts never exceeds the peak, which is the number the budget fits.
	var worst := 0
	for minute in range(0, 1440, 5):
		worst = maxi(worst, int(curve.counts(float(minute))["cars"]))
	check(worst <= curve.cars_at_peak, "no half hour asks for more cars than the peak (%d)" % worst)

	print("== density test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
