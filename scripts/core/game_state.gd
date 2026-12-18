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
## What each vehicle is like when nobody is driving it: its tank and its body. A vehicle the
## player parks keeps what it has, so swapping to another one is not a free repair and coming
## back to it finds the dent where it was left.
var fleet: Dictionary = {}


## Before the game stops driving a vehicle, it is put away with its own tank and body.
func remember_vehicle(vehicle: Vehicle) -> void:
	if vehicle == null:
		return
	var id := String(vehicle.spec.get("id", ""))
	if id.is_empty():
		return
	fleet[id] = {"fuel_l": float(vehicle.fuel_l), "body_health": float(vehicle.body_health)}


## And when one is taken out again it comes back as it was put away. A vehicle this save has
## never seen keeps the full tank and straight body it was built with.
func restore_vehicle(vehicle: Vehicle) -> void:
	if vehicle == null:
		return
	var id := String(vehicle.spec.get("id", ""))
	var entry: Variant = fleet.get(id, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return
	var record: Dictionary = entry
	vehicle.fuel_l = clampf(float(record.get("fuel_l", vehicle.fuel_l)), 0.0, vehicle.fuel_capacity_l)
	vehicle.body_health = clampf(float(record.get("body_health", vehicle.body_health)), 0.0, 1.0)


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
		"fleet": fleet.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	money = float(data.get("money", money))
	reputation = int(data.get("reputation", reputation))
	deliveries = int(data.get("deliveries", deliveries))
	city_seed = int(data.get("city_seed", city_seed))
	district = String(data.get("district", district))
	vehicle_id = String(data.get("vehicle_id", vehicle_id))
	var garage: Variant = data.get("fleet", null)
	fleet.clear()
	if typeof(garage) == TYPE_DICTIONARY:
		for id in (garage as Dictionary).keys():
			var record: Variant = (garage as Dictionary)[id]
			if typeof(record) == TYPE_DICTIONARY:
				fleet[String(id)] = (record as Dictionary).duplicate(true)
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
