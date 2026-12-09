class_name GameState
extends RefCounted
## The player's numbers. Everything here ends up in the save file.

var money := 150.0
var reputation := 0
var deliveries := 0
var city_seed := 1234567
var district := "ain_shams"
var vehicle_id := "tuk_tuk"
## The vehicles the player owns. The starter is owned from the first frame; everything else is
## bought at the garage, and the yard is what a purchase adds to.
var owned: Array[String] = ["tuk_tuk"]


func add_delivery(quote: Dictionary) -> void:
	money += float(quote.get("net", 0.0))
	deliveries += 1
	reputation += 1


func to_dict() -> Dictionary:
	return {
		"money": money,
		"reputation": reputation,
		"deliveries": deliveries,
		"city_seed": city_seed,
		"district": district,
		"vehicle_id": vehicle_id,
		"owned": owned.duplicate(),
	}


func from_dict(data: Dictionary) -> void:
	money = float(data.get("money", money))
	reputation = int(data.get("reputation", reputation))
	deliveries = int(data.get("deliveries", deliveries))
	city_seed = int(data.get("city_seed", city_seed))
	district = String(data.get("district", district))
	vehicle_id = String(data.get("vehicle_id", vehicle_id))
	var yard: Variant = data.get("owned", null)
	owned.clear()
	if typeof(yard) == TYPE_ARRAY:
		for entry in yard:
			owned.append(String(entry))
	# A version 1 save has no yard: it had one vehicle, and that one is the player's.
	if owned.is_empty():
		owned.append(vehicle_id)
	if not owned.has(vehicle_id):
		owned.append(vehicle_id)
