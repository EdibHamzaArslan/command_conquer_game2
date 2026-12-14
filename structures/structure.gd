class_name Structure
extends StaticBody3D
## A Structure: a static Entity on a grid footprint (issues #4, #10). It blocks Units on its own
## physics layer and cuts a hole in the navmesh while it stands (the Map rebakes on placement and
## destruction). A producer makes Units from its own queue. An armed one (the Defence Turret)
## can't move: it shoots only what is in its Weapon's range and its Side sees (issue #5).

## Emitted once, when the Structure's HP runs out. The Structure is freed right after.
signal died
## Emitted when the Structure's queue finishes a Unit of `type`. The Skirmish brings it out.
signal produced(type: UnitType)
## Emitted when an armed Structure's Weapon fires at `target`. The Skirmish lands the shot.
signal fired(target: Node3D)

var side: Side
var type: StructureType
var hp: float
## Its Unit queue, or null if it produces nothing.
var queue: ProductionQueue = null
## The enemy an armed Structure is shooting, or null.
var target: Node3D = null:
	set(value):
		target = value
		_engaged = value != null

var _alive := true
## Whether it has a target, even one freed since (a freed Object reads as null).
var _engaged := false
var _cooldown_left := 0.0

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
	if not _alive:
		return
	if is_armed():
		_fight(delta)
	if queue == null:
		return
	var done := queue.advance(delta)
	if done:
		produced.emit(done)


## One tick of an armed Structure: drop a target it can no longer keep, shoot the one it has.
func _fight(delta: float) -> void:
	_cooldown_left -= delta
	if _engaged and not _keeps(target):
		target = null
	if _engaged and Combat.can_fire(type.weapon, Combat.range_to(global_position, target), _cooldown_left, false):
		_cooldown_left = type.weapon.cooldown
		fired.emit(target)


## Whether an armed Structure holds on to `enemy`: alive, seen by its Side and within its
## Weapon's range, since it can't chase. Untyped: `enemy` may have been freed.
func _keeps(enemy: Variant) -> bool:
	return Combat.keeps_target(enemy, side.vision) and in_reach(enemy)


## Whether `enemy` is within this Structure's Weapon range. False for an unarmed Structure.
func in_reach(enemy: Object) -> bool:
	return is_armed() and Combat.range_to(global_position, enemy) <= type.weapon.attack_range


## Shoots `enemy` until it dies, leaves vision or leaves range (issue #5). Called by the owning
## Side's gate only (Side.order_structure_attack).
func attack(enemy: Node3D) -> void:
	target = enemy


## Offers an armed Structure the enemies around it. With no target it takes the best its Side
## sees within its Weapon's range (issue #5). Called by the Skirmish on a staggered scan.
func scan(enemies: Array) -> void:
	if not _alive or not is_armed() or _engaged:
		return
	target = Combat.pick_target(global_position, type.weapon.attack_range, enemies, side.vision)


## Takes `amount` damage, already through the armour matrix. `attacker` is the armed Entity that
## fired, or null. An armed Structure may turn on an attacker in its range (issue #5).
func take_hit(amount: float, attacker: Node3D) -> void:
	if not _alive:
		return
	hp -= amount
	if hp <= 0.0:
		_die()
		return
	if is_armed() and Combat.returns_fire(target, attacker, side.vision) and in_reach(attacker):
		target = attacker


## Destroyed: its queue is refunded in full (nothing paid for is lost to a cancel), and it leaves.
func _die() -> void:
	_alive = false
	if queue:
		queue.refund_all(side)
	died.emit()
	queue_free()


func is_alive() -> bool:
	return _alive


## Whether it carries a Weapon: only the Defence Turret does (issue #5).
func is_armed() -> bool:
	return type.weapon != null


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
