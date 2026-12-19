extends SceneTree
## Which two sets close on each other, and where. The spacing check reports a zero gap and an
## overtake; this names the route, the direction, the state of both sets and the minute.

func _initialize() -> void:
	var service := TrainService.new()
	var tt := Timetable.new()
	if not tt.load_file():
		print("timetable failed")
		quit(1)
		return
	if not service.setup(tt):
		print("setup failed")
		quit(1)
		return
	service.reset(7.0 * 60.0)
	var minute := 7.0 * 60.0
	var reported := 0
	while minute < 8.0 * 60.0 and reported < 12:
		service.step(1.0)
		minute += 1.0 / 60.0
		for index in service.routes.size():
			var route: Dictionary = service.routes[index]
			for dir in [1, -1]:
				var moving: Array = []
				for train in service.trains:
					if int(train["route"]) != index or int(train["dir"]) != dir:
						continue
					var st := int(train["state"])
					if st != TrainService.State.RUNNING and st != TrainService.State.DWELLING \
							and st != TrainService.State.TURNING:
						continue
					moving.append(train)
				moving.sort_custom(func(a, b): return float(a["d"]) > float(b["d"]))
				for i in range(1, moving.size()):
					var gap: float = float(moving[i - 1]["d"]) - float(moving[i]["d"])
					if gap < TrainService.MIN_GAP_M:
						print("min %.1f %s dir %d gap %.1f  A %s state %d d %.1f  B %s state %d d %.1f  len %.1f" % [
							minute, String(route["id"]), dir, gap,
							String(moving[i - 1]["id"]), int(moving[i - 1]["state"]), float(moving[i - 1]["d"]),
							String(moving[i]["id"]), int(moving[i]["state"]), float(moving[i]["d"]),
							float(route["length_m"])])
						reported += 1
	quit(0)
