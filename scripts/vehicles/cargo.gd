class_name Cargo
extends RefCounted
## What is in the back: how much space it takes, how heavy it is, how fragile, and how much
## of it survived the trip.

var id := ""
var name := "Cargo"
var slots := 1
var weight_kg := 50.0
var fragile := false
var condition := 1.0  # 1.0 is untouched, 0.0 is ruined


static func from_data(data: Dictionary) -> Cargo:
	var cargo := Cargo.new()
	cargo.id = String(data.get("id", ""))
	cargo.name = String(data.get("name", "Cargo"))
	cargo.slots = int(data.get("slots", 1))
	cargo.weight_kg = float(data.get("weight_kg", 50.0))
	cargo.fragile = bool(data.get("fragile", false))
	return cargo


## A hard hit takes value off the load. Fragile cargo loses more for the same impact, and a
## vehicle with a soft body loses more again.
func take_impact(impact_speed: float, fragile_multiplier: float, body_strength: float) -> float:
	if impact_speed <= 0.0:
		return 0.0
	var softness: float = clampf(120.0 / maxf(body_strength, 1.0), 0.4, 2.0)
	var loss: float = impact_speed * 0.012 * (fragile_multiplier if fragile else 1.0) * softness
	condition = clampf(condition - loss, 0.0, 1.0)
	return loss


func to_dict() -> Dictionary:
	return {"id": id, "name": name, "slots": slots, "weight_kg": weight_kg, "fragile": fragile, "condition": condition}


static func from_dict(data: Dictionary) -> Cargo:
	var cargo := Cargo.from_data(data)
	cargo.condition = float(data.get("condition", 1.0))
	return cargo
