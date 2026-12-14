class_name Unit
extends CharacterBody3D
## A mobile Entity. Moves on the navmesh with a NavigationAgent3D and RVO avoidance (issue #6),
## and fights by the combat rules (issue #5, `Combat`).

## Emitted when the Unit's Weapon fires at `target`. The Skirmish lands the shot after its delay.
signal fired(target: Node3D)
## Emitted once, when the Unit's HP runs out. The Unit is freed right after.
signal died

## A moving Unit this close to its goal...
const JAM_NEAR_GOAL := 6.0
## ...and slower than this fraction of its top speed...
const JAM_SPEED_FRACTION := 0.25
## ...for this long gives up its move (issue #11), so a crowd sent to one point comes to rest.
const JAM_GIVE_UP_SECONDS := 0.6
## A pursuer re-paths once its target has moved this far from where it was last headed.
const REPATH_DISTANCE := 1.0

## The Order the Unit carries out. IDLE engages what it sees and walks back to its post.
## GATHER shuttles Supply between caches and depots (gatherers only, issue #3).
enum Order { IDLE, MOVE, ATTACK, ATTACK_MOVE, GATHER }
## Where a gatherer is in its shuttle.
enum Trip { TO_CACHE, LOADING, TO_DEPOT }

var side: Side
var type: UnitType
## The match it fights in: where a gatherer looks up caches and depots.
var skirmish: Skirmish
var hp: float
var order := Order.IDLE
## The enemy the Unit is shooting or pursuing, or null.
var target: Node3D = null:
	set(value):
		target = value
		_engaged = value != null

var _alive := true
## Whether the Unit has a target, even one freed since: a freed Object reads as null, so `target`
## alone can't tell "never had one" from "it just died".
var _engaged := false
var _cooldown_left := 0.0
## Where an idle Unit stands guard: it walks back here when a chase ends (the leash).
var _post: Vector3
## Where a MOVE or ATTACK_MOVE Order ends.
var _destination: Vector3
## The point last passed to _go, before navmesh snapping.
var _heading: Vector3
## An idle Unit walking back to its post picks no new target until it arrives.
var _returning := false
var _jammed_seconds := 0.0
## Supply a gatherer carries. Lost if it is destroyed (issue #3).
var cargo := 0
var _trip := Trip.TO_CACHE
## The cache a gatherer loads from, or null to pick the nearest explored one.
var _cache: SupplyCache = null
var _loading_left := 0.0
## The depot a gatherer is heading for, to notice when the nearest one changes.
var _depot: Structure = null

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _view: MeshInstance3D = $View


func _ready() -> void:
	_apply_body_size()
	var material := StandardMaterial3D.new()
	material.albedo_color = side.color
	_view.material_override = material
	_agent.max_speed = type.speed
	_agent.radius = type.radius
	_agent.target_position = global_position
	_agent.velocity_computed.connect(_on_velocity_computed)
	hp = type.max_hp
	_post = global_position


## Sizes the collision shape and drawn body from the UnitType (ADR-0002: stats live in the type).
func _apply_body_size() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = type.radius
	shape.height = type.height
	$Shape.shape = shape
	$Shape.position.y = type.height / 2.0
	var body := CapsuleMesh.new()
	body.radius = type.radius
	body.height = type.height
	_view.mesh = body
	_view.position.y = type.height / 2.0
	$View/SelectionRing.position.y = 0.05 - type.height / 2.0


## Moves to `point`, ignoring enemies, then stands guard there (issue #11). Called by the
## owning Side's gate only.
func move_to(point: Vector3) -> void:
	_set_order(Order.MOVE, point)
	_go(point)


## Pursues `enemy` and shoots it until it dies or the Side stops seeing it (issue #5). An unarmed
## Unit just walks to where the enemy stands. Called by the owning Side's gate only.
func attack(enemy: Node3D) -> void:
	if not is_armed():
		move_to(enemy.global_position)
		return
	_set_order(Order.ATTACK, global_position)
	target = enemy
	_go(enemy.global_position)


## Moves to `point`, engaging every enemy met on the way, then stands guard there (issue #5).
## Called by the owning Side's gate only.
func attack_move_to(point: Vector3) -> void:
	_set_order(Order.ATTACK_MOVE, point)
	_go(point)


## Shuttles Supply from `cache` (or with null, the nearest explored one) to the nearest friendly
## depot until no cache is left in range (issue #3). Called by the owning Side's gate only.
func gather(cache: SupplyCache) -> void:
	_set_order(Order.GATHER, global_position)
	_cache = cache
	_trip = Trip.TO_DEPOT if cargo >= Economy.TRUCK_LOAD else Trip.TO_CACHE


## Puts the Unit at `point` at once, stopping it there: to step off a footprint about to be
## built on (issue #4). It keeps its Order.
func nudge_to(point: Vector3) -> void:
	global_position = point
	_post = point if order == Order.IDLE else _post
	if _agent.is_navigation_finished():
		_stop()


func _set_order(p_order: Order, destination: Vector3) -> void:
	order = p_order
	target = null
	_destination = destination
	_returning = false


## Starts moving toward the navmesh point nearest `point`.
func _go(point: Vector3) -> void:
	_heading = point
	_jammed_seconds = 0.0
	var map := _agent.get_navigation_map()
	# Until the map has synced a navmesh there is nothing to snap to, and the query answers ZERO.
	if NavigationServer3D.map_get_closest_point_owner(map, point).is_valid():
		var on_mesh := NavigationServer3D.map_get_closest_point(map, point)
		# Keep the ground height: the navmesh floats above the ground, and a target up there
		# stays further than target_desired_distance from a body standing on the ground.
		point = Vector3(on_mesh.x, point.y, on_mesh.z)
	_agent.target_position = point


func _stop() -> void:
	_agent.target_position = global_position


func _physics_process(delta: float) -> void:
	if not _alive:
		return
	_cooldown_left -= delta
	if order == Order.GATHER:
		_gather(delta)
	else:
		_fight()
	var desired := Vector3.ZERO
	if not _agent.is_navigation_finished():
		_give_up_if_jammed(delta)
	if not _agent.is_navigation_finished():
		desired = global_position.direction_to(_agent.get_next_path_position())
		desired.y = 0.0
		desired = desired.normalized() * type.speed
	_agent.velocity = desired


## One tick of the Order: drop a lost target, chase or shoot the current one, and finish the
## Order when there is nothing left to do.
func _fight() -> void:
	if _engaged and not _keeps(target):
		_lose_target()
	if _engaged:
		var distance := Combat.range_to(global_position, target)
		if distance <= type.weapon.attack_range:
			# An Attack-move whose Weapon fires on the move carries on toward its point.
			var moving := order == Order.ATTACK_MOVE and type.weapon.fires_while_moving
			if not moving:
				_stop()
			elif _heading != _destination:
				_go(_destination)
			if Combat.can_fire(type.weapon, distance, _cooldown_left, moving):
				_cooldown_left = type.weapon.cooldown
				fired.emit(target)
		elif _agent.is_navigation_finished() or _flat_distance(_heading, target.global_position) > REPATH_DISTANCE:
			_go(target.global_position)
	elif _agent.is_navigation_finished():
		_returning = false
		if order != Order.IDLE:
			order = Order.IDLE
			_post = global_position


## One tick of a gather Order: head for the cache, load, carry the load to the nearest depot,
## unload, repeat. Out of caches in range, it unloads what it carries and goes idle (issue #3).
func _gather(delta: float) -> void:
	match _trip:
		Trip.TO_CACHE:
			if not (is_instance_valid(_cache) and not _cache.is_empty()):
				_cache = Economy.next_cache(global_position, skirmish.caches, side.vision) as SupplyCache
			if _cache == null:
				if cargo > 0:
					_trip = Trip.TO_DEPOT
				else:
					_stop_gathering()
				return
			if Combat.range_to(global_position, _cache) <= Economy.DOCK_REACH:
				_stop()
				_trip = Trip.LOADING
				_loading_left = Economy.LOAD_SECONDS
			elif _agent.is_navigation_finished() or _heading != _cache.global_position:
				_go(_cache.global_position)
		Trip.LOADING:
			if not is_instance_valid(_cache) or _cache.is_empty():
				_trip = Trip.TO_CACHE  # another truck took the last of it
				return
			_loading_left -= delta
			if _loading_left <= 0.0:
				cargo += _cache.take(Economy.TRUCK_LOAD - cargo)
				_trip = Trip.TO_DEPOT if cargo >= Economy.TRUCK_LOAD else Trip.TO_CACHE
		Trip.TO_DEPOT:
			# The nearest depot, every tick: a destroyed one is passed over for the next (issue #3).
			var depot := Economy.nearest(global_position, skirmish.depots_of(side)) as Structure
			if depot == null:
				_stop()  # wait, load and all, until there is a depot again
				return
			if Combat.range_to(global_position, depot) <= Economy.DOCK_REACH:
				side.supply += cargo
				cargo = 0
				_trip = Trip.TO_CACHE
			elif _agent.is_navigation_finished() or not is_instance_valid(_depot) or _depot != depot:
				# To the nearest point of its edge, not its centre: the centre is a hole in the
				# navmesh, which could snap to the far side.
				_depot = depot
				_go(Economy.nearest_point(depot.rect(), global_position))


## Ends a gather Order: the truck stands idle where it is.
func _stop_gathering() -> void:
	order = Order.IDLE
	_post = global_position
	_cache = null
	_stop()


## Whether the Unit holds on to `enemy`: alive and seen, and for an idle Unit, not dragging it
## past its leash.
func _keeps(enemy: Variant) -> bool:
	if not Combat.keeps_target(enemy, side.vision):
		return false
	return order != Order.IDLE or _flat_distance(global_position, _post) <= Combat.LEASH_DISTANCE


func _lose_target() -> void:
	target = null
	match order:
		Order.IDLE:
			_returning = true
			_go(_post)
		Order.ATTACK:
			order = Order.IDLE
			_post = global_position
			_stop()
		Order.ATTACK_MOVE:
			_go(_destination)


## Offers the Unit the enemies around it. If it has no target and its Order lets it pick one,
## it takes the best its Side sees within its own vision range (issue #5). Called by the Skirmish
## on a staggered scan, not every tick.
func scan(enemies: Array) -> void:
	if not _alive or not is_armed() or _engaged or _returning:
		return
	if order != Order.IDLE and order != Order.ATTACK_MOVE:
		return
	target = Combat.pick_target(global_position, type.vision_range, enemies, side.vision)


## Takes `amount` damage, already through the armour matrix. `attacker` is the armed Entity that
## fired, or null. An armed Unit that isn't on a move Order may turn on its attacker (issue #5).
func take_hit(amount: float, attacker: Node3D) -> void:
	if not _alive:
		return
	hp -= amount
	if hp <= 0.0:
		_die()
		return
	if is_armed() and order != Order.MOVE and Combat.returns_fire(target, attacker, side.vision):
		target = attacker
		_returning = false


func _die() -> void:
	_alive = false
	target = null
	cargo = 0
	died.emit()
	queue_free()


func is_alive() -> bool:
	return _alive


func is_armed() -> bool:
	return type.weapon != null


func is_structure() -> bool:
	return false


## A Unit has no footprint: ranges are measured to its centre.
func footprint_half_extents() -> Vector2:
	return Vector2.ZERO


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _give_up_if_jammed(delta: float) -> void:
	var near_goal := global_position.distance_to(_agent.target_position) < JAM_NEAR_GOAL
	var slow := velocity.length() < type.speed * JAM_SPEED_FRACTION
	_jammed_seconds = _jammed_seconds + delta if near_goal and slow else 0.0
	if _jammed_seconds > JAM_GIVE_UP_SECONDS:
		_agent.target_position = global_position


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	velocity = safe_velocity
	move_and_slide()


## Draws or hides the whole Unit. The human Side doesn't see an enemy Unit outside its Vision
## (issue #15). Visual only; no rule reads it.
func show_seen(on: bool) -> void:
	_view.visible = on


## Shows or hides the selection ring. Visual only; no rule reads it.
func show_selected(on: bool) -> void:
	$View/SelectionRing.visible = on
