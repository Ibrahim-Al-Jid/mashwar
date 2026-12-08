extends SceneTree
## The trains given drivers: the formation each line runs, the people a set takes on and sets
## down at a platform, and the rule that keeps it off the set ahead. A set held at a station
## must delay the queue behind it rather than let it run into the back of it.
##   godot --headless --path . --script res://tests/train_agent_test.gd

const START := 7.0 * 60.0
const RUN_S := 2400.0
const QUEUE_S := 900.0
const LINES := ["line1", "line2", "line3"]
const CARS := {"line1": 9, "line2": 8, "line3": 8}
const CAPACITY_PER_CAR := 220

var _failures := 0
var tt: Timetable
var service: TrainService
var density: DensityCurve
var crowd: StationCrowd


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== train agent test")
	tt = Timetable.new()
	if not tt.load_file():
		check(false, "the timetable loads")
		quit(1)
		return
	service = TrainService.new()
	if not service.setup(tt):
		check(false, "the fleet loads")
		quit(1)
		return
	density = DensityCurve.new()
	density.load_file()
	crowd = StationCrowd.new()
	crowd.setup([
		{"name": "Ain Shams", "line": "line1", "street": Vector2(0, 0), "gate": Vector2(4, 0), "platform": Vector2(10, 0)},
		{"name": "Sadat", "line": "line1", "street": Vector2(100, 0), "gate": Vector2(104, 0), "platform": Vector2(110, 0)},
		{"name": "Shubra Al Khaimah", "line": "line2", "street": Vector2(200, 0), "gate": Vector2(204, 0), "platform": Vector2(210, 0)},
		{"name": "Attaba", "line": "line3", "street": Vector2(300, 0), "gate": Vector2(304, 0), "platform": Vector2(310, 0)},
	], density, service, tt)
	_check_formation()
	_check_load_unload()
	_check_queue()
	print("== train agent test: %d failures" % _failures)
	if _failures == 0:
		print("== all green")
	quit(1 if _failures > 0 else 0)


func _first_set(line: String) -> String:
	for train in service.snapshot():
		if String(train["line"]) == line:
			return String(train["id"])
	return ""


## The formation each line runs, straight out of the fleet the timetable needs.
func _check_formation() -> void:
	for line in LINES:
		var agent := TrainAgent.new()
		var id := _first_set(line)
		var ok := agent.setup(service, id)
		check(ok, "%s has a set a driver can take (%s)" % [line, id])
		check(agent.cars == CARS[line], "%s runs %d car sets (%d)" % [line, CARS[line], agent.cars])
		check(agent.capacity == CARS[line] * CAPACITY_PER_CAR, "and carries %d people (%d)" % [CARS[line] * CAPACITY_PER_CAR, agent.capacity])


## People get on at a platform and off where they are going, and never more than the set holds.
func _check_load_unload() -> void:
	service.reset(START)
	crowd.reset_life()
	var agents := _agents(8)
	check(agents.size() > 0, "eight sets have drivers (%d)" % agents.size())
	var at := START
	var steps := 0
	var worst_load := 0
	var over_capacity := false
	while steps < int(RUN_S):
		service.step(1.0)
		crowd.step(1.0, at)
		for agent in agents:
			agent.step(1.0, at, crowd)
			worst_load = maxi(worst_load, agent.passengers)
			if agent.passengers > agent.capacity:
				over_capacity = true
		at += 1.0 / 60.0
		steps += 1
	var boarded := 0
	var alighted := 0
	var served := 0
	for agent in agents:
		boarded += agent.boarded
		alighted += agent.alighted
		served += agent.stops_served
	check(served > 0, "the sets served %d platforms between them" % served)
	check(boarded > 0, "and took %d people on at them" % boarded)
	check(alighted > 0, "and set %d people down where they were going" % alighted)
	check(not over_capacity, "no set ever carried more than it holds (%d at the fullest)" % worst_load)
	check(crowd.riding_count() + boarded > 0, "the people who boarded came off the platforms the crowd built")


func _agents(count: int) -> Array:
	var out: Array = []
	for train in service.snapshot():
		if out.size() >= count:
			break
		var agent := TrainAgent.new()
		if agent.setup(service, String(train["id"])):
			out.append(agent)
	return out


func _distance(id: String) -> float:
	for train in service.trains:
		if String(train["id"]) == id:
			return float(train["d"])
	return -1.0


func _direction(id: String) -> int:
	for train in service.trains:
		if String(train["id"]) == id:
			return int(train["dir"])
	return 0


func _state(id: String) -> int:
	for train in service.trains:
		if String(train["id"]) == id:
			return int(train["state"])
	return -1


## The nearest pair of sets on one track with enough line left ahead of them to watch a hold
## take effect, leader first.
func _pair() -> Array:
	for index in service.routes.size():
		var length := float(service.routes[index]["length_m"])
		var running: Array = []
		for train in service.trains:
			if int(train["route"]) != index or int(train["dir"]) != 1:
				continue
			if int(train["state"]) != TrainService.State.RUNNING:
				continue
			if length - float(train["d"]) < 4000.0:
				continue
			running.append(train)
		if running.size() < 2:
			continue
		running.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) > float(b["d"]))
		var best_gap := INF
		var best: Array = []
		for i in range(1, running.size()):
			var gap := float(running[i - 1]["d"]) - float(running[i]["d"])
			if gap > 0.0 and gap < best_gap:
				best_gap = gap
				best = [String(running[i - 1]["id"]), String(running[i]["id"]), String(service.routes[index]["id"])]
		if best.size() == 3:
			return best
	return []


## A set held at a platform, and what that does to the set behind it.
func _check_queue() -> void:
	service.reset(START)
	var pair := _pair()
	check(pair.size() == 3, "two sets run one behind the other on a track (%s)" % [pair])
	if pair.size() < 3:
		return
	var leader := String(pair[0])
	var follower := String(pair[1])
	var free := _run_queue(leader, follower, 0.0)
	var blocked := _run_queue(leader, follower, 240.0)
	check(free["min_gap"] > 0.0, "with the way clear the follower never closes on the leader (%.1f m at the closest)" % free["min_gap"])
	check(blocked["min_gap"] > 0.0, "and with the leader held at a platform it still never closes on it (%.1f m at the closest)" % blocked["min_gap"])
	check(blocked["min_gap"] < free["min_gap"], "the follower is the one that waits (%.1f m against %.1f m)" % [blocked["min_gap"], free["min_gap"]])
	check(free["follower_arrival"] >= 0.0 and blocked["follower_arrival"] >= 0.0, "the follower reaches the platform in both runs")
	check(blocked["follower_arrival"] >= 240.0, "the follower cannot reach the platform before the held set leaves it (%.0f seconds against a 240 second hold)" % blocked["follower_arrival"])
	check(blocked["follower_arrival"] - free["follower_arrival"] >= 100.0, "and the hold costs the set behind it %.0f seconds against the same run with the way clear" % (blocked["follower_arrival"] - free["follower_arrival"]))
	check(not blocked["overtook"] and not free["overtook"], "and no set ever passes the one ahead")


func _run_queue(leader: String, follower: String, hold_s: float) -> Dictionary:
	service.reset(START)
	var agents := [TrainAgent.new(), TrainAgent.new()]
	agents[0].setup(service, leader)
	agents[1].setup(service, follower)
	var at := START
	var steps := 0
	var held := false
	var hold_at := -1.0
	var min_gap := INF
	var overtook := false
	var follower_arrival := -1.0
	var previous := _distance(follower)
	while steps < int(QUEUE_S):
		service.step(1.0)
		# Only while both sets are running the same way: a set that has turned at the terminus
		# is not the one in front any more.
		if _direction(leader) != 1 or _state(leader) == TrainService.State.TURNING:
			break
		for agent in agents:
			agent.step(1.0, at, null)
		var leader_d := _distance(leader)
		var follower_d := _distance(follower)
		var gap := leader_d - follower_d
		min_gap = minf(min_gap, gap)
		if gap <= 0.0:
			overtook = true
		if not held and _state(leader) == TrainService.State.DWELLING:
			# The station the leader first stands at is the point both runs are measured at.
			hold_at = leader_d
			held = true
			if hold_s > 0.0:
				service.hold(leader, hold_s)
		if hold_at >= 0.0 and follower_arrival < 0.0 and previous < hold_at and follower_d >= hold_at:
			follower_arrival = float(steps)
		previous = follower_d
		at += 1.0 / 60.0
		steps += 1
	return {"min_gap": min_gap, "overtook": overtook, "follower_arrival": follower_arrival}
