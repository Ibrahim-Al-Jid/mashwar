extends SceneTree
## 4.10: the crowd has to be in the game, not only in the suite. `StationCrowdView` was written
## and tested in phase 4 and built by nothing, so the people at a station existed in a test and
## never in a session. This boots the real scene and checks the crowd is there, that there is one
## view per station the alignment built, and that it follows the hour the game's clock is at.
##   godot --headless --path . --script res://tests/station_crowd_wired_test.gd

var _failures := 0


## The clock's own demand at an hour, before any station's cap: the density curve's multiplier.
func _demand(game: Node3D, at_minutes: float) -> float:
	return float(game.station_crowd.density.multiplier(at_minutes).y)


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== station crowd wired test")
	SaveSystem.clear()
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 20:
		await process_frame

	var stations: int = game.view.metro.stations.size()
	check(game.station_crowd != null, "the running game builds a station crowd")
	check(game.station_crowd_views.size() == stations,
		"one view per station the alignment built (%d views for %d stations)" % [game.station_crowd_views.size(), stations])
	check(stations > 0, "the district has stations in it (%d)" % stations)

	# The morning rush: the crowd is at the hour's number, which is the cap at the peak.
	game.life.clock.set_minutes(480.0)
	for i in 60:
		await physics_frame
	var rush: int = game._crowd_shown()
	check(rush > 0, "the crowd is on the street at the rush (%d people)" % rush)
	# The box's budget clause: one draw call per shirt colour - three for a station, since the crowd
	# is drawn from the pavement's own baked people rather than two grey boxes - and no bodies but
	# the player's.
	var calls := 0
	for crowd_view in game.station_crowd_views:
		calls += int(crowd_view.draw_calls())
	check(calls == game.station_crowd_views.size() * StationCrowdView.SHIRTS,
		"three draw calls a station and no bodies (%d calls for %d stations)" % [calls, game.station_crowd_views.size()])

	# Midday is a lighter hour, and the crowd follows the game's clock rather than a number of
	# its own: the same views, fewer people.
	game.life.clock.set_minutes(780.0)
	for i in 60:
		await physics_frame
	var midday: int = game._crowd_shown()
	check(midday > 0, "the crowd is still there at midday (%d people)" % midday)
	# Two things, and they are not the same thing. What the clock asks for is a curve with no cap on
	# it, so the rush has to be strictly busier than midday there. What the street shows is capped at
	# CAP a station, and at the peak hours it sits at that cap, so the most the picture can say is
	# that the rush shows no fewer people than midday. Asking a capped count for a strict ordering
	# is a coin flip at the peak: both hours read the cap and the test loses.
	var rush_demand := _demand(game, 480.0)
	var midday_demand := _demand(game, 780.0)
	check(rush_demand > midday_demand,
		"the clock asks for a bigger crowd at the rush than at midday (%.3f against %.3f)" % [
			rush_demand, midday_demand])
	check(rush >= midday,
		"the street shows no fewer people at the rush than at midday (%d against %d, %d a station at most)" % [
			rush, midday, StationCrowd.CAP])

	# Before the first train the line is not running and the station empties: nobody walks in and
	# the people already there go home, so the crowd drains over a few minutes of game time.
	game.life.clock.set_minutes(180.0)
	for minute in 240:
		game.station_crowd.step(1.0, game.life.clock.minutes)
		game.life.clock.set_minutes(180.0 + float(minute) / 60.0)
	for crowd_view in game.station_crowd_views:
		crowd_view.refresh()
	var night: int = game._crowd_shown()
	check(night == 0, "the stations are empty in the shutdown (%d people at 03:00)" % night)

	SaveSystem.clear()
	print("== station crowd wired test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
