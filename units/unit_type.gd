class_name UnitType
extends Resource
## Stats for one Unit type. Stats live here, not in scenes (ADR-0002).

@export var display_name := ""
## Top speed in m/s.
@export var speed := 5.0
## Footprint radius in m, used for avoidance and selection.
@export var radius := 0.6
