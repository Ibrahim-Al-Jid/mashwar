class_name MetroFares
extends RefCounted
## What a metro ride costs and how long it takes, as pure functions, plus the comparison a
## two-leg job has to win.
##
## The fare is banded by station jumps (data/economy.json, metro.fare_bands) and every
## interchange adds a surcharge, because docs/METRO.md says the walk between platforms is part
## of the fare. The ride time comes from the timetable's own figures: the line's end to end
## run and its station count give the running time between two stations, and every stop adds
## the published dwell. Game minutes become real seconds at the clock's own rate (one game
## minute is two and a half real seconds, D-024), so a ride is measured on the same clock the
## job limit is measured on.

const PATH := "res://data/economy.json"


static func section(name: String) -> Dictionary:
	var found: Variant = Payout.data().get(name, {})
	return found if typeof(found) == TYPE_DICTIONARY else {}


static func metro() -> Dictionary:
	return section("metro")


static func band_for(jumps: int) -> Dictionary:
	var bands: Array = metro().get("fare_bands", [])
	var counted := maxi(jumps, 0)
	for entry in bands:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var top := int(row.get("jumps_max", 0))
		# A band of 0 is the open ended last band: everything above the one before it.
		if top <= 0 or counted <= top:
			return row
	return {}


## The fare for a journey: the band the jump count falls in, plus the platform walk at every
## interchange. A journey of no jumps costs nothing, because it is not a journey.
static func fare(jumps: int, interchanges: int = 0) -> float:
	if jumps <= 0:
		return 0.0
	var row := band_for(jumps)
	if row.is_empty():
		return 0.0
	var base := float(row.get("fare_egp", 0.0))
	var changes := maxi(interchanges, 0)
	return Payout.money(base + float(metro().get("interchange_surcharge_egp", 2.0)) * changes)


## Running time between two stations on one line, in game minutes: the line's run divided
## over its station gaps, plus the dwell at every stop the train makes on the way.
static func ride_game_minutes(hops: int, run_min: float, station_count: int, dwell_s: float) -> float:
	if hops <= 0:
		return 0.0
	var gaps := maxi(station_count - 1, 1)
	var per_hop := maxf(run_min, 0.0) / float(gaps)
	return float(hops) * (per_hop + maxf(dwell_s, 0.0) / 60.0)


## Half a headway: the average wait for the next train if the player arrives without looking.
static func wait_game_minutes(headway_min: float) -> float:
	return maxf(headway_min, 0.0) * 0.5


## Street to platform at each end, and the change of platforms at an interchange.
static func access_game_minutes(interchanges: int = 0) -> float:
	var entry := metro()
	var each_end := float(entry.get("access_walk_game_min", 1.5))
	var platform := float(entry.get("platform_walk_game_min", 1.0))
	return each_end * 2.0 + platform * float(maxi(interchanges, 0))


static func parking_cost() -> float:
	return Payout.money(float(metro().get("parking_egp", 3.0)))


static func game_minutes_to_real_seconds(minutes: float) -> float:
	return minutes / GameClock.MINUTES_PER_REAL_SECOND


## One ride, priced and timed. `run_min`, `station_count`, `dwell_s` and `headway_min` are the
## line's figures from the timetable; nothing about a line is written in here.
static func journey(jumps: int, interchanges: int, hops: int, headway_min: float, run_min: float,
		station_count: int, dwell_s: float) -> Dictionary:
	var ride := ride_game_minutes(hops, run_min, station_count, dwell_s)
	var wait := wait_game_minutes(headway_min)
	var walk := access_game_minutes(interchanges)
	var total_minutes := ride + wait + walk
	return {
		"jumps": maxi(jumps, 0),
		"interchanges": maxi(interchanges, 0),
		"hops": maxi(hops, 0),
		"fare": fare(jumps, interchanges),
		"parking": parking_cost(),
		"ride_game_min": ride,
		"wait_game_min": wait,
		"walk_game_min": walk,
		"total_game_min": total_minutes,
		"total_real_s": game_minutes_to_real_seconds(total_minutes),
	}


# --- the two-leg comparison -----------------------------------------------------------

## One job, two ways to do it. The same gross either way; what changes is the time taken, the
## fuel burned, the fare and the parking. Returns both routes with their elapsed time, their
## net pay and the net per hour, which is the number that decides whether a route is worth
## taking: a fare is only worth paying if it buys back more time than it costs.
##
## The fare is charged once. The gate takes it off the metro card when the player rides, so the
## payout's own quote is built with no fare in it and the fare comes off the route's net here,
## which is the same money in the same place. A quote that took it off the pay as well would
## charge the player twice for one ride.
##
## job:   {base_fee, distance_m, time_limit_s}
## drive: {distance_m, pace_mps}                       the whole job on the road
## metro: {drive_to_station_m, drive_from_station_m, jumps, interchanges, hops,
##         headway_min, run_min, station_count, dwell_s}
static func compare_two_leg(job: Dictionary, vehicle: Dictionary, drive: Dictionary, metro_leg: Dictionary) -> Dictionary:
	var base_fee := float(job.get("base_fee", 0.0))
	var distance_m := float(job.get("distance_m", 0.0))
	var limit := float(job.get("time_limit_s", 0.0))
	var overhead := float(section("clean_hour").get("leg_overhead_s", 6.0)) * 2.0 \
		+ float(section("clean_hour").get("load_hold_s", 1.5))
	var pace := maxf(float(drive.get("pace_mps", section("clean_hour").get("pace_mps", 6.5))), 0.5)

	var drive_distance := float(drive.get("distance_m", distance_m))
	var drive_elapsed := drive_distance / pace + overhead
	var drive_quote := Payout.quote(base_fee, distance_m, vehicle, drive_elapsed, limit)

	var ride := journey(
		int(metro_leg.get("jumps", 0)), int(metro_leg.get("interchanges", 0)),
		int(metro_leg.get("hops", 0)), float(metro_leg.get("headway_min", 0.0)),
		float(metro_leg.get("run_min", 0.0)), int(metro_leg.get("station_count", 0)),
		float(metro_leg.get("dwell_s", 0.0)))
	var driven := float(metro_leg.get("drive_to_station_m", 0.0)) + float(metro_leg.get("drive_from_station_m", 0.0))
	var metro_elapsed := driven / pace + overhead + float(ride["total_real_s"])
	var metro_quote := Payout.quote(base_fee, distance_m, vehicle, metro_elapsed, limit, 1.0, 0.0, driven)

	return {
		"gross": drive_quote["gross"],
		"drive": _route(drive_quote, drive_elapsed, drive_distance),
		"metro": _route(metro_quote, metro_elapsed, driven, float(ride["fare"]) + float(ride["parking"])),
		"fare": ride["fare"],
		"charged_to_card": ride["fare"],
		"parking": ride["parking"],
		"ride_game_min": ride["ride_game_min"],
		"ride_real_s": ride["total_real_s"],
		"jumps": ride["jumps"],
		"interchanges": ride["interchanges"],
	}


## `extra_cost` is what the route costs on top of the payout: the fare the card pays at the
## gate and the parking at the station. It is subtracted from the net here and not from the
## quote, so the payout screen shows one net and the player is charged once.
static func _route(quote: Dictionary, elapsed_s: float, distance_m: float, extra_cost: float = 0.0) -> Dictionary:
	var hours := maxf(elapsed_s, 0.001) / 3600.0
	var net := Payout.money(float(quote["net"]) - maxf(extra_cost, 0.0))
	return {
		"quote": quote,
		"elapsed_s": elapsed_s,
		"distance_m": distance_m,
		"net": net,
		"net_per_hour": net / hours,
		"on_time": bool(quote["on_time"]),
		"fuel": float(quote["fuel"]),
		"fare": float(quote["fare"]),
		"extra_cost": Payout.money(maxf(extra_cost, 0.0)),
	}
