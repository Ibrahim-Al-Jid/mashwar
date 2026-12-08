class_name GameState
extends RefCounted
## The player's numbers. Everything here ends up in the save file.

var money := 150.0
var reputation := 0
var deliveries := 0
var distance_driven_m := 0.0
var city_seed := 1234567
var district := "ain_shams"
var vehicle_id := "tuk_tuk"


func add_delivery(quote: Dictionary) -> void:
	money += float(quote.get("net", 0.0))
	deliveries += 1
	reputation += 1


func to_dict() -> Dictionary:
	return {
		"money": money,
		"reputation": reputation,
		"deliveries": deliveries,
		"distance_driven_m": distance_driven_m,
		"city_seed": city_seed,
		"district": district,
		"vehicle_id": vehicle_id,
	}


func from_dict(data: Dictionary) -> void:
	money = float(data.get("money", money))
	reputation = int(data.get("reputation", reputation))
	deliveries = int(data.get("deliveries", deliveries))
	distance_driven_m = float(data.get("distance_driven_m", distance_driven_m))
	city_seed = int(data.get("city_seed", city_seed))
	district = String(data.get("district", district))
	vehicle_id = String(data.get("vehicle_id", vehicle_id))
