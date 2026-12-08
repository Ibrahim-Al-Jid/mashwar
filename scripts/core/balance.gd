class_name Balance
extends RefCounted
## The payout formula, in one place, so a number in the HUD can be traced to a line here.

const PER_KM := 6.0
const FUEL_PRICE := 13.0
const TIME_BONUS_SHARE := 0.25
const TIME_BONUS_THRESHOLD := 0.6


static func quote(base_fee: float, distance_m: float, vehicle: Dictionary, elapsed_s: float, time_limit_s: float) -> Dictionary:
	var km := distance_m / 1000.0
	var multiplier := float(vehicle.get("vehicle_multiplier", 1.0))
	var gross := base_fee + PER_KM * km * multiplier
	var bonus := 0.0
	if time_limit_s > 0.0 and elapsed_s <= time_limit_s * TIME_BONUS_THRESHOLD:
		bonus = gross * TIME_BONUS_SHARE
	var fuel := float(vehicle.get("fuel_per_100km", 5.5)) / 100.0 * km * FUEL_PRICE
	var net := gross + bonus - fuel
	return {
		"base": base_fee,
		"distance_m": distance_m,
		"gross": gross,
		"bonus": bonus,
		"fuel": fuel,
		"net": net,
		"on_time": bonus > 0.0,
	}
