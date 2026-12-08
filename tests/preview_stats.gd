extends SceneTree
## Renders the lifetime stats screen once to a PNG so it can be looked at rather than assumed.
##	 MASHWAR_PREVIEW=/tmp/stats.png xvfb-run -a godot --path . --script res://tests/preview_stats.gd
## Not part of the suite: it writes a file and needs a display.

var _frames := 0
var _node: StatsScreen


func _initialize() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var rep := Reputation.new()
	var state := GameState.new()
	var life := Lifetime.new()
	var ticket := MetroTicket.new()
	for day in 4:
		var shift := Shift.new()
		shift.start(420.0, day)
		for i in (5 + day):
			var clean := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0)
			shift.record_delivery(clean, 1400.0, rep.delivered("ain_shams", 1.0, true))
			state.add_delivery(clean)
		var bought := ticket.buy(6)
		shift.record_ticket(float(bought["charged"]))
		shift.record_ticket_ride(float(ticket.ride(6)["fare"]))
		if day == 2:
			shift.record_repair(300.0)
		if day == 3:
			shift.record_purchase(1200.0)
		life.fold(shift.day_end_summary())

	root.size = Vector2i(1280, 720)
	var packed: PackedScene = load("res://scripts/progression/stats_screen.tscn")
	_node = packed.instantiate()
	root.add_child(_node)
	_node.show_stats(life, rep, state)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		var image := root.get_texture().get_image()
		var path := OS.get_environment("MASHWAR_PREVIEW")
		if path.is_empty():
			path = "user://stats_preview.png"
		var error := image.save_png(path)
		print("saved %dx%d, error %d" % [image.get_width(), image.get_height(), error])
		quit(0)
	return false
