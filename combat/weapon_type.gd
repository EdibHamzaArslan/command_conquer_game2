class_name WeaponType
extends Resource
## Stats for one Weapon. An armed Entity carries exactly one (issue #5). Stats live here, not in
## scenes (ADR-0002). Every default is a placeholder until the combat numbers (issue #20).

## Damage per shot before the Damage type x Armour class multiplier.
@export var damage := 10.0
@export var damage_type := Combat.DamageType.SMALL_ARMS
## How far the Weapon reaches, in m: to a Unit's centre, to the edge of a Structure's footprint.
## Never more than the carrier's vision range.
@export var attack_range := 18.0
## Seconds between two shots.
@export var cooldown := 1.0
## Seconds from firing until the shot lands. It always hits, unless the target died meanwhile.
@export var shot_delay := 0.2
## Radius in m of full damage to every enemy around the target. 0 means no splash.
@export var splash_radius := 0.0
## Whether the carrier may fire while it moves. Only such a Weapon lets an Attack-move carry on
## toward its point while shooting; any other stops its carrier to fire (issue #5).
@export var fires_while_moving := false
