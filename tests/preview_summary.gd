extends SceneTree
## Renders the day summary once to a PNG so it can be looked at rather than assumed.
##   MASHWAR_PREVIEW=/tmp/summary.png xvfb-run -a godot --path . --script res://tests/preview_summary.gd
## Not part of the suite: it writes a file and needs a display.

var _frames := 0
var _node: DaySummary


func _initialize() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var shift := Shift.new()
	shift.start(420.0, 0)
	var rep := Reputation.new()
	for i in 11:
		shift.record_delivery(Payout.quote(45.0, 900.0, tuk, 60.0, 300.0), 1400.0, rep.delivered("ain_shams", 1.0, true))
	shift.record_delivery(Payout.quote(45.0, 900.0, tuk, 60.0, 300.0, 0.6), 1400.0, rep.delivered("matariya", 0.6, true))
	shift.record_repair(300.0)
	var ticket := MetroTicket.new()
	var bought := ticket.buy(6)
	var ride := ticket.ride(6)
	shift.record_ticket(float(bought["charged"]))
	shift.record_ticket_ride(float(ride["fare"]))
	var summary := shift.day_end_summary()

	root.size = Vector2i(1280, 720)
	var packed: PackedScene = load("res://scripts/progression/day_summary.tscn")
	_node = packed.instantiate()
	root.add_child(_node)
	_node.show_summary(summary, rep.progress())


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		var image := root.get_texture().get_image()
		var path := OS.get_environment("MASHWAR_PREVIEW")
		if path.is_empty():
			path = "user://day_summary_preview.png"
		var error := image.save_png(path)
		print("saved %dx%d, error %d" % [image.get_width(), image.get_height(), error])
		quit(0)
	return false
