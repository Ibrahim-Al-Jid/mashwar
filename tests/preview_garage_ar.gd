extends SceneTree
## The garage and the day summary in Arabic, as pixels.
##   MASHWAR_PREVIEW=/downloads/ar2 xvfb-run -a godot --path . --script res://tests/preview_garage_ar.gd
var _frames := 0
var _base := ""
var _node: Node

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/ar2"
	Locale.shared().set_language("ar")
	var s := GameState.new()
	s.money = 5000.0
	_node = GarageScreen.open(root, s, UpgradeLevels.new(), ["motorcycle", "tuk_tuk", "microbus"])

func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 8:
		root.get_texture().get_image().save_png(_base + "_garage.png")
		_node.queue_free()
		var day := DaySummary.new()
		root.add_child(day)
		day.show_summary({"day": 2, "started_at": "07:00", "ended_at": "00:00", "game_hours": 17.0,
			"deliveries": 6, "distance_km": 21.4, "earned": 930.04, "spent": 168.72, "net": 761.32,
			"reputation_change": 3, "reputation_by_district": {"matariya": 3}}, {"next": "el_marg", "remaining": 4})
	if _frames == 16:
		root.get_texture().get_image().save_png(_base + "_summary.png")
		return true
	return false
