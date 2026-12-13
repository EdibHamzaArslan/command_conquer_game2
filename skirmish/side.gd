class_name Side
extends RefCounted
## A participant in a Skirmish. Its order_* methods are the one gate through which
## both the human and the AI act (ADR-0002); issued Orders apply immediately.

var name: String
## Colour of this Side's Entities (placeholder until issue #18).
var color: Color


func _init(p_name: String, p_color: Color) -> void:
	name = p_name
	color = p_color


## Orders `units` to move to `target`. Returns false and changes nothing if the Order is invalid.
func order_move(units: Array, target: Vector3) -> bool:
	if not _owns_all(units) or not Map.contains(target):
		return false
	for unit: Unit in units:
		unit.move_to(target)
	return true


func _owns_all(units: Array) -> bool:
	return units.all(func(unit: Variant) -> bool: return is_instance_valid(unit) and unit is Unit and unit.side == self)
