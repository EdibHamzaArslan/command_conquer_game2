class_name StructureType
extends Resource
## Stats for one Structure type (issue #10). Stats live here, not in scenes (ADR-0002). Every
## number is a placeholder until the balance numbers (issue #19).

@export var display_name := ""
## Footprint in 2 m Vision cells (x by z). Structures never rotate (issue #4).
@export var footprint := Vector2i(4, 4)
## Height of the drawn block, in m.
@export var height := 3.0
@export var max_hp := 1000.0
## How far the Structure sees, in m, from its centre.
@export var vision_range := 20.0
## Supply paid in full when building starts (issue #4).
@export var cost := 0
## Seconds in the Build menu. Fixed per type (issue #4).
@export var build_time := 10.0
## Whether it appears in the Build menu. The Command Post only starts on the map.
@export var buildable := true
## The Structure type the Side must currently own to build this one, or null (issue #10).
@export var prerequisite: StructureType
## Whether it is the Command Post: owning one is what keeps the Build menu open (issue #4).
@export var is_command_post := false
## Whether it is a Supply drop-off, the only place trucks unload (issue #3).
@export var is_depot := false
## The Unit types it produces, each from its own queue (issue #10). Empty for non-producers.
@export var produces: Array[UnitType] = []
## A Unit it brings out free when placed, or null: the Supply Depot's truck (issue #10).
@export var free_unit: UnitType
## Its one Weapon, or null for an unarmed Structure. Only the Defence Turret has one (issue #5).
@export var weapon: WeaponType
## Always Structure; here so the combat rules read every Entity's Armour class the same way.
@export var armour_class := Combat.ArmourClass.STRUCTURE
