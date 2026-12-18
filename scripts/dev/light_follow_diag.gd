extends SceneTree
## Does the station the player is standing in get its own lamps? Build the district, stand the
## streamer's target at a station, step a frame, and count the lights over that station's platform.

func _initialize() -> void:
	await process_frame
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var marker := Node3D.new()
	root.add_child(marker)
	view.streamer.target = marker
	var wanted := ""
	for report_value in view.station_reports:
		var report: Dictionary = report_value
		if String(report.get("name", "")) == "Sadat":
			var centre: Vector2 = report.get("centre", Vector2.ZERO)
			marker.global_position = Vector3(centre.x, 0.0, centre.y)
			wanted = "Sadat"
	print("[light] target at %s" % str(marker.global_position.round()))
	for i in 3:
		view._light_follow()
		await process_frame
	var total := 0
	var near := 0
	for node in view.find_children("*", "OmniLight3D", true, false):
		total += 1
		var lamp := node as OmniLight3D
		if lamp.global_position.distance_to(marker.global_position) < 40.0:
			near += 1
	print("[light] %d lamps in the district, %d within 40 m of the player at %s" % [total, near, wanted])
	quit(0)
