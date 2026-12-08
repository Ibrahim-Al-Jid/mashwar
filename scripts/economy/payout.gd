class_name Payout
extends RefCounted
## The payout formula from PLAN 8, and every price around it, as pure functions.
##
## Nothing here reads the game state, the clock or the engine: the same arguments always give
## the same money. The rates are read once from data/economy.json, so moving a number is a
## data edit and every screen that shows money goes through this file.
##
## The formula, verbatim from the plan:
##   gross  = base_fee(cargo) + per_km * distance_km * vehicle_class_multiplier
##   bonus  = gross * 0.25 if delivered under 60 percent of the time limit
##   damage = gross * cargo_damage_fraction
##   fuel   = distance_km * litres_per_100km / 100 * fuel_price
##   net    = gross + bonus - damage - fuel        (less the metro fare, when there is one)

const PATH := "res://data/economy.json"

static var _data: Dictionary = {}
static var _loaded := false


## The whole file, read once. Returned by reference: callers treat it as read-only.
static func data() -> Dictionary:
	if _loaded:
		return _data
	_loaded = true
	if not FileAccess.file_exists(PATH):
		push_error("Payout: missing %s" % PATH)
		return _data
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Payout: %s is not a JSON object" % PATH)
		return _data
	_data = parsed
	return _data


static func section(name: String) -> Dictionary:
	var found: Variant = data().get(name, {})
	return found if typeof(found) == TYPE_DICTIONARY else {}


static func rate(key: String, fallback: float) -> float:
	var payout := section("payout")
	return float(payout.get(key, fallback))


## Rounded to the money precision in the data, so a payout screen's lines add up to its total.
static func money(value: float) -> float:
	var places := int(rate("money_decimals", 2.0))
	var factor := pow(10.0, places)
	return roundf(value * factor) / factor


# --- the rates the formula needs -------------------------------------------------------

## The plan's vehicle class multiplier, keyed by the vehicle id. A spec that carries its own
## `vehicle_multiplier` is only a fallback: data/vehicle_specs.json still holds the phase 2
## numbers, and the plan's are the ones the balance pass is measured against.
static func multiplier_for(vehicle: Dictionary) -> float:
	var payout := section("payout")
	var table: Dictionary = payout.get("vehicle_class_multiplier", {})
	var id := String(vehicle.get("id", ""))
	if table.has(id):
		return float(table[id])
	return float(vehicle.get("vehicle_multiplier", 1.0))


## The cargo's flat fee. A job carries its own base_fee from data/cargo.json; this is the
## plan's table, for a cargo the job does not price and for the balance pass to check against.
static func cargo_fee(cargo_id: String) -> float:
	var table := section("cargo_base_fee_egp")
	if table.has(cargo_id):
		return float(table[cargo_id])
	return float(data().get("default_base_fee_egp", 40.0))


static func fuel_price() -> float:
	return rate("fuel_price_egp_per_l", 13.0)


# --- the formula ----------------------------------------------------------------------

## The money for the distance. `distance_m` here is the distance the player drove, never the
## distance the load travelled: a kilometre spent on a train is not a kilometre driven, and the
## per-kilometre rate pays for the road.
static func gross(base_fee: float, distance_m: float, vehicle: Dictionary) -> float:
	return money(base_fee + rate("per_km_egp", 6.0) * (distance_m / 1000.0) * multiplier_for(vehicle))


## A quarter of the gross for a delivery that used less than 60 percent of its time. A job
## with no limit (time_limit_s <= 0) never earns it, which is what keeps a test or a preview
## from paying a bonus for a clock that is not running.
static func time_bonus(gross_amount: float, elapsed_s: float, time_limit_s: float) -> float:
	var share := rate("time_bonus_share", 0.25)
	var threshold := rate("time_bonus_threshold", 0.6)
	if time_limit_s <= 0.0 or share <= 0.0 or elapsed_s < 0.0:
		return 0.0
	if elapsed_s > time_limit_s * threshold:
		return 0.0
	return money(gross_amount * share)


static func damage_cost(gross_amount: float, cargo_condition: float) -> float:
	return money(gross_amount * clampf(1.0 - cargo_condition, 0.0, 1.0))


static func litres_for(distance_m: float, vehicle: Dictionary) -> float:
	return distance_m / 1000.0 * float(vehicle.get("fuel_per_100km", 5.5)) / 100.0


static func fuel_cost(distance_m: float, vehicle: Dictionary) -> float:
	return money(litres_for(distance_m, vehicle) * fuel_price())


## Everything the payout screen shows and the money the player actually gets.
## `fare` is the metro fare on a two-leg job and is deducted like any other cost.
##
## `distance_m` is how far the load travelled. `driven_distance_m` is how far the player drove
## the load, which is what the per-kilometre rate pays for: on a two-leg job the ride is not
## driving, so the caller passes the driven legs only. A negative value means the whole job
## distance was driven, which is every single-leg job. The two are separate because paying
## driving money for kilometres spent on a train is money for nothing, and it made the metro the
## only route worth taking.
##
## `fuel_distance_m` is every kilometre the vehicle turned a wheel, which is not the same thing:
## the empty run to a pickup burns fuel and earns nothing. It defaults to the paid distance.
static func quote(base_fee: float, distance_m: float, vehicle: Dictionary, elapsed_s: float,
		time_limit_s: float, cargo_condition: float = 1.0, fare: float = 0.0,
		driven_distance_m: float = -1.0, fuel_distance_m: float = -1.0) -> Dictionary:
	var travelled := maxf(distance_m, 0.0)
	var driven := travelled if driven_distance_m < 0.0 else clampf(driven_distance_m, 0.0, travelled)
	var ridden := maxf(travelled - driven, 0.0)
	var burned := driven if fuel_distance_m < 0.0 else maxf(fuel_distance_m, 0.0)
	var gross_amount := gross(base_fee, driven, vehicle)
	var bonus := time_bonus(gross_amount, elapsed_s, time_limit_s)
	var damage := damage_cost(gross_amount, cargo_condition)
	var fuel := fuel_cost(burned, vehicle)
	var net := money(gross_amount + bonus - damage - fuel - fare)
	return {
		"base": money(base_fee),
		"distance_m": distance_m,
		"driven_distance_m": driven,
		"ridden_distance_m": ridden,
		"fuel_distance_m": burned,
		"driven_km": driven / 1000.0,
		"ridden_km": ridden / 1000.0,
		"gross": gross_amount,
		"bonus": bonus,
		"damage": damage,
		"fuel": fuel,
		"fare": money(fare),
		"net": net,
		"on_time": bonus > 0.0,
		"condition": clampf(cargo_condition, 0.0, 1.0),
		"vehicle_multiplier": multiplier_for(vehicle),
	}


# --- the sinks ------------------------------------------------------------------------

## What a panel shop charges. Above 40 percent health it is the missing share of a rebuild;
## below it the bill climbs, so a wrecked body costs more than the panel it lost.
static func repair_cost(body_health: float, vehicle: Dictionary) -> float:
	var rep := section("repair")
	var full := float(vehicle.get("repair_full_egp", 6000.0))
	var health := clampf(body_health, 0.0, 1.0)
	var threshold := float(rep.get("low_health_threshold", 0.4))
	var extra := float(rep.get("low_health_extra_share", 0.35))
	var factor := 1.0
	if health < threshold and threshold > 0.0:
		factor = 1.0 + (threshold - health) / threshold * extra
	return money(full * (1.0 - health) * factor)


## What a clean hour of driving costs in body wear, before anyone hits anything.
static func wear_repair_cost(hours: float, vehicle: Dictionary) -> float:
	var rep := section("repair")
	var full := float(vehicle.get("repair_full_egp", 6000.0))
	return money(maxf(hours, 0.0) * float(rep.get("wear_per_clean_hour", 0.03)) * full)


## A full tank, which is what "pays for a tank" means in the phase gate.
static func tank_cost(vehicle: Dictionary) -> float:
	return money(float(vehicle.get("fuel_capacity_l", 8.0)) * fuel_price())


static func garage_rent() -> float:
	return money(float(data().get("garage_rent_egp_per_day", 15.0)))


static func tow() -> Dictionary:
	var entry := section("tow")
	return {
		"fee": money(float(entry.get("fee_egp", 30.0))),
		"game_minutes": float(entry.get("game_minutes", 15.0)),
	}


# --- the balance target ---------------------------------------------------------------

static func band() -> Dictionary:
	var entry := section("earnings_band_egp_per_hour")
	return {
		"low": float(entry.get("low", 750.0)),
		"high": float(entry.get("high", 1100.0)),
		"target": float(entry.get("target", 900.0)),
	}


static func in_band(net_per_hour: float) -> bool:
	var limits := band()
	return net_per_hour >= float(limits["low"]) and net_per_hour <= float(limits["high"])
