class_name UnitType
extends Resource
## Stats for one Unit type. Stats live here, not in scenes (ADR-0002).

@export var display_name := ""
## Top speed in m/s.
@export var speed := 5.0
## Body radius in m: collision, avoidance and the drawn body.
@export var radius := 0.6
## Body height in m: collision, the drawn body and click-picking.
@export var height := 1.8
## How far the Unit sees, in m. Placeholder until the combat numbers (issue #20).
@export var vision_range := 24.0
## Hit points when undamaged. Placeholder until the combat numbers (issue #20).
@export var max_hp := 100.0
@export var armour_class := Combat.ArmourClass.LIGHT
## The one Weapon the Unit carries, or null if it is unarmed (issue #5).
@export var weapon: WeaponType
