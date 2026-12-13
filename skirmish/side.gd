class_name Side
extends RefCounted
## A participant in a Skirmish. Its order_* methods are the one gate through which
## both the human and the AI act (ADR-0002); issued Orders apply immediately.

var name: String
## Colour of this Side's Entities (placeholder until issue #18).
var color: Color
## What this Side sees. Every rule about seeing asks it (ADR-0003).
var vision := Vision.new()


func _init(p_name: String, p_color: Color) -> void:
	name = p_name
	color = p_color


## Orders `units` to move to `target` in a Formation. Returns false and changes nothing if the
## Order is invalid.
func order_move(units: Array, target: Vector3) -> bool:
	if not _owns_all(units) or not Map.contains(target):
		return false
	var slots := _formation(units, target)
	for i in units.size():
		units[i].move_to(slots[i])
	return true


## Orders `units` to attack-move to `target` in a Formation: engage every enemy met on the way,
## then carry on (issue #5). Returns false and changes nothing if the Order is invalid.
func order_attack_move(units: Array, target: Vector3) -> bool:
	if not _owns_all(units) or not Map.contains(target):
		return false
	var slots := _formation(units, target)
	for i in units.size():
		units[i].attack_move_to(slots[i])
	return true


## Orders `units` to attack `enemy` (issue #5). Valid only for a live enemy this Side sees now.
## Returns false and changes nothing if the Order is invalid.
func order_attack(units: Array, enemy: Variant) -> bool:
	if not _owns_all(units) or not (is_instance_valid(enemy) and enemy is Unit):
		return false
	if enemy.side == self or not Combat.keeps_target(enemy, vision):
		return false
	for unit: Unit in units:
		unit.attack(enemy)
	return true


func _formation(units: Array, target: Vector3) -> Array[Vector3]:
	var starts: Array[Vector3] = []
	var body_radius := 0.0
	for unit: Unit in units:
		starts.append(unit.global_position)
		body_radius = maxf(body_radius, unit.type.radius)
	return Formation.slots(starts, body_radius, target)


func _owns_all(units: Array) -> bool:
	return units.all(func(unit: Variant) -> bool: return is_instance_valid(unit) and unit is Unit and unit.side == self and unit.is_alive())
