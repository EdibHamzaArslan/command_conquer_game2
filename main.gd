extends Node
## Entry point. Until Command Posts and production exist, it seeds each Side with a few
## Rifle Squads near its Command Post position (issue #13) so the Skirmish is playable.

const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")

@onready var _skirmish: Skirmish = $Skirmish


func _ready() -> void:
	_seed(_skirmish.blue, Vector3(40, 0, 128))
	_seed(_skirmish.red, Vector3(216, 0, 128))
	($Skirmish/Camera as RtsCamera).focus = Vector3(48, 0, 128)


func _seed(side: Side, around: Vector3) -> void:
	for i in 6:
		_skirmish.spawn_unit(side, RIFLE_SQUAD, around + Vector3((i % 3) * 3.0, 0, (i / 3) * 3.0))
