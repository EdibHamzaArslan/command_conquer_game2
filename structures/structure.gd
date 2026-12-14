class_name Structure
extends StaticBody3D
## A Structure: a static Entity on a grid footprint (issues #4, #10). It blocks Units on its own
## physics layer and cuts a hole in the navmesh while it stands (the Map rebakes on placement and
## destruction). A producer makes Units from its own queue.

## Emitted once, when the Structure's HP runs out. The Structure is freed right after.
signal died
## Emitted when the Structure's queue finishes a Unit of `type`. The Skirmish brings it out.
signal produced(type: UnitType)

var side: Side
var type: StructureType
var hp: float
## Its Unit queue, or null if it produces nothing.
var queue: ProductionQueue = null

var _alive := true

@onready var _view: MeshInstance3D = $View


func _ready() -> void:
	var size := Vector3(type.footprint.x * Vision.CELL, type.height, type.footprint.y * Vision.CELL)
	var shape := BoxShape3D.new()
	shape.size = size
	$Shape.shape = shape
	$Shape.position.y = size.y / 2.0
	var body := BoxMesh.new()
	body.size = size
	_view.mesh = body
	_view.position.y = size.y / 2.0
	var material := StandardMaterial3D.new()
	material.albedo_color = side.color.darkened(0.25)
	_view.material_override = material
	hp = type.max_hp
	if not type.produces.is_empty():
		queue = ProductionQueue.new()


func _physics_process(delta: float) -> void:
	if not _alive or queue == null:
		return
	var done := queue.advance(delta)
	if done:
		produced.emit(done)


## Takes `amount` damage, already through the armour matrix. An unarmed Structure doesn't fight
## back; `attacker` is accepted so every Entity takes hits the same way.
func take_hit(amount: float, _attacker: Node3D) -> void:
	if not _alive:
		return
	hp -= amount
	if hp <= 0.0:
		_die()


## Destroyed: its queue is refunded in full (nothing paid for is lost to a cancel), and it leaves.
func _die() -> void:
	_alive = false
	if queue:
		queue.refund_all(side)
	died.emit()
	queue_free()


func is_alive() -> bool:
	return _alive


## No Structure is armed until the Defence Turret arrives.
func is_armed() -> bool:
	return false


func is_structure() -> bool:
	return true


## Half the footprint's size in m: ranges are measured to its edge (issue #5).
func footprint_half_extents() -> Vector2:
	return Vector2(type.footprint) * Vision.CELL / 2.0


## The ground footprint (x, z).
func rect() -> Rect2:
	return Placement.footprint_rect(global_position, type.footprint)


## Where its Units come out: just south of the middle of its south edge (issue #10).
func exit_point() -> Vector3:
	return global_position + Vector3(0.0, 0.0, footprint_half_extents().y + 2.0)


## Draws or hides the whole Structure. Visual only; no rule reads it.
func show_seen(on: bool) -> void:
	_view.visible = on
