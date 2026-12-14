class_name Skirmish
extends Node3D
## Owns all match state: Sides, Entities and the map (ADR-0002). No autoload holds match state.

const UNIT_SCENE := preload("res://units/unit.tscn")
const STRUCTURE_SCENE := preload("res://structures/structure.tscn")
const COMMAND_POST := preload("res://structures/types/command_post.tres")
## Physics ticks between two Vision updates of one Side: 5 Hz at 60 Hz (issue #15).
const VISION_TICKS := 12
## Physics ticks between two target scans of one Unit: 10 Hz, staggered across Units (ADR-0002).
const SCAN_TICKS := 6
const TRACER_MATERIAL := preload("res://skirmish/tracer.tres")

var blue := Side.new("Blue", Color(0.2, 0.45, 0.95))
var red := Side.new("Red", Color(0.9, 0.2, 0.2))
## The Side the player commands. Only its Vision is drawn.
var human := blue
## Every live Unit of every Side.
var units: Array[Unit] = []
## Every live Structure of every Side.
var structures: Array[Structure] = []
## Every Supply cache still holding Supply (issue #3).
var caches: Array[SupplyCache] = []

var _tick := 0
## Shots in flight (issue #5). Each lands on its target after the Weapon's shot delay, or is
## wasted if the target died first.
var _shots: Array[Shot] = []
## The human Side's Vision as a texture: the `fog_tex` global shader uniform the ground reads.
## Read it; don't write it.
var fog := ImageTexture.create_from_image(human.vision.current)


@onready var map: Map = $Map


func _init() -> void:
	blue.skirmish = self
	red.skirmish = self


func _ready() -> void:
	RenderingServer.global_shader_parameter_set(&"fog_tex", fog)
	for i in Map.CACHES.size():
		var rich := i == Map.CACHES.size() - 1
		spawn_cache(Map.CACHES[i], Economy.RICH_CACHE_SUPPLY if rich else Economy.CACHE_SUPPLY)


## The starting kit (issues #3, #4): each Side's Command Post and starting Supply, no depot and no
## trucks. Not part of _ready, so a test can build a bare Skirmish.
func set_up_bases() -> void:
	spawn_structure(blue, COMMAND_POST, Map.BLUE_BASE)
	spawn_structure(red, COMMAND_POST, Map.RED_BASE)
	blue.supply = Economy.STARTING_SUPPLY
	red.supply = Economy.STARTING_SUPPLY


func spawn_cache(at: Vector3, supply: int) -> SupplyCache:
	var cache := SupplyCache.new()
	cache.supply = supply
	cache.position = at
	add_child(cache)
	caches.append(cache)
	# An emptied cache leaves at once, so no truck heads for it in between.
	cache.emptied.connect(caches.erase.bind(cache))
	cache.tree_exiting.connect(caches.erase.bind(cache))
	cache.show_seen(human.vision.state_at(at) != Vision.SHROUD)
	return cache


## Puts a Structure of `type` on the map at `at`, centred there, at full HP. No rules are checked:
## the Side's gate does that (Side.order_place).
func spawn_structure(side: Side, type: StructureType, at: Vector3) -> Structure:
	var structure: Structure = STRUCTURE_SCENE.instantiate()
	structure.side = side
	structure.type = type
	structure.position = at
	add_child(structure)
	structures.append(structure)
	structure.tree_exiting.connect(structures.erase.bind(structure))
	# A destroyed Structure leaves at once, like a dead Unit.
	structure.died.connect(_on_structure_destroyed.bind(structure))
	structure.produced.connect(func(unit_type: UnitType) -> void: _bring_out(structure, unit_type))
	structure.fired.connect(func(target: Node3D) -> void: fire(structure, target))
	if side != human:
		structure.show_seen(human.vision.sees_any(structure.rect()))
	map.set_holes(_footprints())
	return structure


## Places a Structure a Side's gate has checked: friendly Units standing on the footprint step
## out first (issue #4), and a Supply Depot brings out its free truck (issue #10), unless the Side
## is at its Unit cap (issue #3).
func place_structure(side: Side, type: StructureType, at: Vector3) -> Structure:
	var rect := Placement.footprint_rect(at, type.footprint)
	for unit in units:
		if unit.side == side:
			var out := Placement.way_out(rect, unit.global_position, unit.type.radius + 0.5)
			unit.nudge_to(_clear_spot(out, unit.type.radius, [rect]))
	var structure := spawn_structure(side, type, at)
	if type.free_unit and side.unit_count() < Economy.UNIT_CAP:
		_bring_out(structure, type.free_unit)
	return structure


## A Unit of `type` comes out of `structure`'s exit. A gatherer starts gathering at once.
func _bring_out(structure: Structure, type: UnitType) -> void:
	var unit := spawn_unit(structure.side, type, _clear_spot(structure.exit_point(), type.radius, _footprints()))
	if type.gathers:
		unit.gather(null)


## A destroyed Structure stops counting at once: as an eye, a target, a Prerequisite, a Command
## Post and a hole in the navmesh.
func _on_structure_destroyed(structure: Structure) -> void:
	structures.erase(structure)
	map.set_holes(_footprints())
	structure.side.recheck_build_menu()
	structure.side.recheck_production()


func _footprints() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for structure in structures:
		rects.append(structure.rect())
	return rects


## Where a body of `radius` near `at` can stand: on the map and clear of the obstacles and of
## `rects`. Stepping out of one may step into another, so it goes round a few times.
func _clear_spot(at: Vector3, radius: float, rects: Array[Rect2]) -> Vector3:
	var blockers: Array[Rect2] = rects + Map.OBSTACLES
	at = Map.clamp_to_bounds(at)
	for pass_number in 3:
		for rect in blockers:
			at = Map.clamp_to_bounds(Placement.way_out(rect, at, radius + 0.5))
	return at


## The live Supply Depots of `side`: where its trucks unload (issue #3).
func depots_of(side: Side) -> Array[Structure]:
	return structures.filter(func(structure: Structure) -> bool:
		return structure.side == side and structure.type.is_depot and structure.is_alive())


func spawn_unit(side: Side, type: UnitType, at: Vector3) -> Unit:
	var unit: Unit = UNIT_SCENE.instantiate()
	unit.side = side
	unit.type = type
	unit.skirmish = self
	unit.position = at
	add_child(unit)
	units.append(unit)
	unit.tree_exiting.connect(units.erase.bind(unit))
	# A dead Unit leaves at once, not when freed at frame end: it must not be picked as a
	# target or count as an eye in between.
	unit.died.connect(units.erase.bind(unit))
	unit.fired.connect(func(target: Node3D) -> void: fire(unit, target))
	if side != human:
		unit.show_seen(human.vision.sees(at))
	return unit


## Updates each Side's Vision every VISION_TICKS, the two Sides half a period apart so their
## costs never land on the same tick. Lands due shots, then lets a staggered share of the Units
## scan for targets.
func _physics_process(delta: float) -> void:
	if _tick % VISION_TICKS == 0:
		_update_vision(blue)
	if _tick % VISION_TICKS == VISION_TICKS / 2:
		_update_vision(red)
	blue.build_menu.advance(delta)
	red.build_menu.advance(delta)
	_land_shots(delta)
	_scan_targets()
	_tick += 1


## Fires `shooter`'s Weapon at `target`. The shot lands after the Weapon's shot delay. The
## shooter is an armed Unit or the Defence Turret.
func fire(shooter: Node3D, target: Node3D) -> void:
	var shot := Shot.new(shooter, target)
	if human.vision.sees(shooter.global_position):
		shot.tracer = _draw_tracer(shooter.global_position, target.global_position)
	_shots.append(shot)


## A line from `from` to `to` for as long as the shot flies. Cosmetic only (issue #5).
func _draw_tracer(from: Vector3, to: Vector3) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from + Vector3.UP)
	mesh.surface_add_vertex(to + Vector3.UP)
	mesh.surface_end()
	var tracer := MeshInstance3D.new()
	tracer.name = "Tracer"
	tracer.mesh = mesh
	tracer.material_override = TRACER_MATERIAL
	add_child(tracer, true)
	return tracer


func _land_shots(delta: float) -> void:
	var flying: Array[Shot] = []
	for shot in _shots:
		shot.time_left -= delta
		if shot.time_left > 0.0:
			flying.append(shot)
			continue
		if shot.tracer:
			shot.tracer.queue_free()
		if is_instance_valid(shot.target) and shot.target.is_alive():
			_hit(shot)
	_shots = flying


func _hit(shot: Shot) -> void:
	var victims: Array = [shot.target]
	if shot.weapon.splash_radius > 0.0:
		victims = Combat.splash_victims(shot.target.global_position, shot.weapon.splash_radius, enemies_of(shot.side))
	# The shooter may have died since it fired; then nobody gets return fire.
	var attacker := instance_from_id(shot.shooter_id) as Node3D
	if attacker and not attacker.is_alive():
		attacker = null
	for victim: Node3D in victims:
		var amount := Combat.damage(shot.weapon.damage, shot.weapon.damage_type, victim.type.armour_class)
		victim.take_hit(amount, attacker)


func _scan_targets() -> void:
	var enemies := {}
	for i in units.size():
		if (_tick + i) % SCAN_TICKS != 0:
			continue
		var unit := units[i]
		if unit.side not in enemies:
			enemies[unit.side] = enemies_of(unit.side)
		unit.scan(enemies[unit.side])
	for i in structures.size():
		var structure := structures[i]
		if not structure.is_armed() or (_tick + i) % SCAN_TICKS != 0:
			continue
		if structure.side not in enemies:
			enemies[structure.side] = enemies_of(structure.side)
		structure.scan(enemies[structure.side])


## Every live Unit and Structure not on `side`.
func enemies_of(side: Side) -> Array:
	var enemies := []
	enemies.append_array(units.filter(func(unit: Unit) -> bool: return unit.side != side))
	enemies.append_array(structures.filter(func(structure: Structure) -> bool: return structure.side != side))
	return enemies


## Draws an enemy Unit only while the human Side sees it. Runs every frame, after the physics
## steps have moved every Unit, so what is drawn always matches what the rules see (ADR-0003).
func _process(_delta: float) -> void:
	for unit in units:
		if unit.side != human:
			unit.show_seen(human.vision.sees(unit.global_position))
	for structure in structures:
		if structure.side != human:
			structure.show_seen(human.vision.sees_any(structure.rect()))
	for cache in caches:
		cache.show_seen(human.vision.state_at(cache.global_position) != Vision.SHROUD)


func _update_vision(side: Side) -> void:
	var centres := PackedVector3Array()
	var radii := PackedFloat32Array()
	for unit in units:
		if unit.side == side:
			centres.append(unit.global_position)
			radii.append(unit.type.vision_range)
	for structure in structures:
		if structure.side == side:
			centres.append(structure.global_position)
			radii.append(structure.type.vision_range)
	side.vision.update(centres, radii)
	if side == human:
		fog.update(human.vision.current)


## A shot in flight. It remembers what it needs from its shooter, so the shooter may die meanwhile.
class Shot:
	var target: Node3D
	var weapon: WeaponType
	var side: Side
	var shooter_id: int
	var time_left: float
	## The line drawn for the shot, if the human Side saw it fired.
	var tracer: MeshInstance3D

	func _init(shooter: Node3D, p_target: Node3D) -> void:
		target = p_target
		weapon = shooter.type.weapon
		side = shooter.side
		shooter_id = shooter.get_instance_id()
		time_left = weapon.shot_delay
