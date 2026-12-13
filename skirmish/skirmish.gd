class_name Skirmish
extends Node3D
## Owns all match state: Sides, Entities and the map (ADR-0002). No autoload holds match state.

const UNIT_SCENE := preload("res://units/unit.tscn")
## Physics ticks between two Vision updates of one Side: 5 Hz at 60 Hz (issue #15).
const VISION_TICKS := 12

var blue := Side.new("Blue", Color(0.2, 0.45, 0.95))
var red := Side.new("Red", Color(0.9, 0.2, 0.2))
## The Side the player commands. Only its Vision is drawn.
var human := blue
## Every live Unit of every Side.
var units: Array[Unit] = []

var _tick := 0
## The human Side's Vision as a texture: the `fog_tex` global shader uniform the ground reads.
## Read it; don't write it.
var fog := ImageTexture.create_from_image(human.vision.current)


func _ready() -> void:
	RenderingServer.global_shader_parameter_set(&"fog_tex", fog)


func spawn_unit(side: Side, type: UnitType, at: Vector3) -> Unit:
	var unit: Unit = UNIT_SCENE.instantiate()
	unit.side = side
	unit.type = type
	unit.position = at
	add_child(unit)
	units.append(unit)
	unit.tree_exiting.connect(units.erase.bind(unit))
	if side != human:
		unit.show_seen(human.vision.sees(at))
	return unit


## Updates each Side's Vision every VISION_TICKS, the two Sides half a period apart so their
## costs never land on the same tick.
func _physics_process(_delta: float) -> void:
	if _tick % VISION_TICKS == 0:
		_update_vision(blue)
	if _tick % VISION_TICKS == VISION_TICKS / 2:
		_update_vision(red)
	_tick += 1


## Draws an enemy Unit only while the human Side sees it. Runs every frame, after the physics
## steps have moved every Unit, so what is drawn always matches what the rules see (ADR-0003).
func _process(_delta: float) -> void:
	for unit in units:
		if unit.side != human:
			unit.show_seen(human.vision.sees(unit.global_position))


func _update_vision(side: Side) -> void:
	var centres := PackedVector3Array()
	var radii := PackedFloat32Array()
	for unit in units:
		if unit.side == side:
			centres.append(unit.global_position)
			radii.append(unit.type.vision_range)
	side.vision.update(centres, radii)
	if side == human:
		fog.update(human.vision.current)
