class_name Skirmish
extends Node3D
## Owns all match state: Sides, Entities and the map (ADR-0002). No autoload holds match state.

const UNIT_SCENE := preload("res://units/unit.tscn")

var blue := Side.new("Blue", Color(0.2, 0.45, 0.95))
var red := Side.new("Red", Color(0.9, 0.2, 0.2))
## Every live Unit of every Side.
var units: Array[Unit] = []


func spawn_unit(side: Side, type: UnitType, at: Vector3) -> Unit:
	var unit: Unit = UNIT_SCENE.instantiate()
	unit.side = side
	unit.type = type
	unit.position = at
	add_child(unit)
	units.append(unit)
	unit.tree_exiting.connect(units.erase.bind(unit))
	return unit
