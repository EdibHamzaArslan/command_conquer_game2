class_name Skirmish
extends Node3D
## Owns all match state: Sides, Entities and the map (ADR-0002). No autoload holds match state.

const UNIT_SCENE := preload("res://units/unit.tscn")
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

var _tick := 0
## Shots in flight (issue #5). Each lands on its target after the Weapon's shot delay, or is
## wasted if the target died first.
var _shots: Array[Shot] = []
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
	_land_shots(delta)
	_scan_targets()
	_tick += 1


## Fires `shooter`'s Weapon at `target`. The shot lands after the Weapon's shot delay.
func fire(shooter: Unit, target: Node3D) -> void:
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
	var attacker := instance_from_id(shot.shooter_id) as Unit
	if attacker and not attacker.is_alive():
		attacker = null
	for victim: Unit in victims:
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


## Every live Unit not on `side`.
func enemies_of(side: Side) -> Array[Unit]:
	return units.filter(func(unit: Unit) -> bool: return unit.side != side)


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


## A shot in flight. It remembers what it needs from its shooter, so the shooter may die meanwhile.
class Shot:
	var target: Node3D
	var weapon: WeaponType
	var side: Side
	var shooter_id: int
	var time_left: float
	## The line drawn for the shot, if the human Side saw it fired.
	var tracer: MeshInstance3D

	func _init(shooter: Unit, p_target: Node3D) -> void:
		target = p_target
		weapon = shooter.type.weapon
		side = shooter.side
		shooter_id = shooter.get_instance_id()
		time_left = weapon.shot_delay
