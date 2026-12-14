extends Node
## Entry point: sets up both bases (Command Post and starting Supply, issues #3, #4) and, until
## the AI exists, seeds each Side with a few Rifle Squads in front of its Command Post so there
## is something to fight.

const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")

@onready var _skirmish: Skirmish = $Skirmish


func _ready() -> void:
	_skirmish.set_up_bases()
	_seed(_skirmish.blue, Map.BLUE_BASE + Vector3(12, 0, 0))
	_seed(_skirmish.red, Map.RED_BASE - Vector3(18, 0, 0))
	($Skirmish/Camera as RtsCamera).focus = Map.BLUE_BASE + Vector3(12, 0, 0)


func _seed(side: Side, around: Vector3) -> void:
	for i in 6:
		_skirmish.spawn_unit(side, RIFLE_SQUAD, around + Vector3((i % 3) * 3.0, 0, (i / 3) * 3.0))
