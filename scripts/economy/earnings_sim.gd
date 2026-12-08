class_name EarningsSim
extends RefCounted
## A scripted hour of clean driving, as arithmetic.
##
## The phase 5 gate asks for a scripted hour that lands inside the earnings band. This runs
## one: a list of jobs in the order the player would take them, each with the drive to the
## pickup, the drive to the drop, the hold at each end and the job's own time limit. The
## clock stops at one hour, and what the hour leaves behind is the money the player keeps:
## the net of every delivery, less the body wear the hour put on the vehicle and the day's
## garage rent.
##
## Nothing here is random and nothing reads the engine, so the same job list always produces
## the same hour. The caller supplies the jobs, which is what lets a test feed in the real
## distances of a real district instead of a made up average.

static func run(jobs: Array, vehicle: Dictionary, pace_mps: float = -1.0, seconds: float = 3600.0) -> Dictionary:
	var entry := Payout.section("clean_hour")
	var pace := pace_mps if pace_mps > 0.0 else float(entry.get("pace_mps", 6.5))
	pace = maxf(pace, 0.5)
	var overhead := float(entry.get("leg_overhead_s", 6.0)) * 2.0 + float(entry.get("load_hold_s", 1.5))

	var elapsed := 0.0
	var deliveries := 0
	var distance_m := 0.0
	var gross := 0.0
	var bonus := 0.0
	var fuel := 0.0
	var damage := 0.0
	var net := 0.0
	var bonuses := 0
	for job in jobs:
		var row: Dictionary = job
		var leg_in := maxf(float(row.get("pickup_leg_m", 0.0)), 0.0)
		var leg_out := maxf(float(row.get("distance_m", 0.0)), 0.0)
		var cycle := (leg_in + leg_out) / pace + overhead
		# The hour ends when the next job would not finish inside it. A half finished
		# delivery is not a delivery, and counting it would pay for driving nobody did.
		if elapsed + cycle > seconds:
			break
		elapsed += cycle
		# The fuel line is the fuel the run burned, which includes the empty drive to the
		# pickup: charging only the loaded leg would leave a third of the driving unpaid for.
		# The paid distance is the loaded leg only, because that is the load's journey.
		var quote := Payout.quote(float(row.get("base_fee", 0.0)), leg_out, vehicle, cycle,
			float(row.get("time_limit_s", 0.0)), 1.0, 0.0, leg_out, leg_in + leg_out)
		deliveries += 1
		distance_m += leg_in + leg_out
		gross += float(quote["gross"])
		bonus += float(quote["bonus"])
		fuel += float(quote["fuel"])
		damage += float(quote["damage"])
		net += float(quote["net"])
		if bool(quote["on_time"]):
			bonuses += 1

	var hours := elapsed / 3600.0
	var wear := Payout.wear_repair_cost(hours, vehicle)
	var rent := Payout.garage_rent()
	var kept := Payout.money(net - wear - rent)
	var per_hour := kept / maxf(hours, 0.0001)
	return {
		"seconds": elapsed,
		"deliveries": deliveries,
		"deliveries_per_hour": float(deliveries) / maxf(hours, 0.0001),
		"bonuses": bonuses,
		"distance_m": distance_m,
		"litres": Payout.litres_for(distance_m, vehicle),
		"gross": Payout.money(gross),
		"bonus": Payout.money(bonus),
		"fuel": Payout.money(fuel),
		"damage": Payout.money(damage),
		"net": Payout.money(net),
		"wear": wear,
		"rent": rent,
		"kept": kept,
		"kept_per_hour": per_hour,
		"band": Payout.band(),
		"in_band": Payout.in_band(per_hour),
		"vehicle_id": String(vehicle.get("id", "")),
	}


## What the hour has to pay for before it counts as progress: a full tank, the wear it put on
## the body and the day's rent. The phase gate's "a repair and a tank", in one number.
static func running_costs(vehicle: Dictionary) -> Dictionary:
	var tank := Payout.tank_cost(vehicle)
	var wear := Payout.wear_repair_cost(1.0, vehicle)
	var rent := Payout.garage_rent()
	return {
		"tank": tank,
		"wear": wear,
		"rent": rent,
		"total": Payout.money(tank + wear + rent),
	}
