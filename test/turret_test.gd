extends GdUnitTestSuite
## The Defence Turret, the Unit cap and Unit Prerequisites in a running Skirmish (issues #3, #5,
## #10): the turret shoots only what its Side sees within its reach, and takes attack Orders.

const SKIRMISH := "res://skirmish/skirmish.tscn"
const COMMAND_POST := preload("res://structures/types/command_post.tres")
const DEPOT := preload("res://structures/types/supply_depot.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
const VEHICLE_FACTORY := preload("res://structures/types/vehicle_factory.tres")
const DEFENCE_TURRET := preload("res://structures/types/defence_turret.tres")
const TECH_CENTRE := preload("res://structures/types/tech_centre.tres")
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
const ROCKET_ARTILLERY := preload("res://units/types/rocket_artillery.tres")
## One Vision update per Side every 12 physics ticks.
const UPDATE_TICKS := 12

var runner: GdUnitSceneRunner
var skirmish: Skirmish


func before_test() -> void:
	runner = scene_runner(SKIRMISH)
	skirmish = runner.scene()


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _tick_until(done: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## An unarmed Unit type with `hp` and Heavy armour, `vision_range` m of sight.
func _target(hp := 1000.0, vision_range := 4.0) -> UnitType:
	var type := UnitType.new()
	type.display_name = "Target"
	type.max_hp = hp
	type.vision_range = vision_range
	type.armour_class = Combat.ArmourClass.HEAVY
	return type


## A Blue turret at (40, 128), alone at the west edge's middle.
func _turret() -> Structure:
	return skirmish.spawn_structure(skirmish.blue, DEFENCE_TURRET, Vector3(40, 0, 128))


func test_the_turret_shoots_a_seen_enemy_in_its_reach() -> void:
	var turret := _turret()
	var red := skirmish.spawn_unit(skirmish.red, _target(), Vector3(56, 0, 128))

	assert_bool(await _tick_until(func(): return red.hp < 1000.0, 120)).is_true()

	var weapon := DEFENCE_TURRET.weapon
	assert_float(red.hp).is_equal(1000.0 - Combat.damage(weapon.damage, weapon.damage_type, Combat.ArmourClass.HEAVY))
	assert_object(turret.target).is_same(red)


func test_the_turret_ignores_a_seen_enemy_beyond_its_reach() -> void:
	_turret()
	# Seen by the turret (26 m of sight) but beyond its Weapon's 24 m.
	var red := skirmish.spawn_unit(skirmish.red, _target(), Vector3(65, 0, 128))
	await _ticks(60)

	assert_bool(skirmish.blue.vision.sees(red.global_position)).is_true()
	assert_float(red.hp).is_equal(1000.0)


func test_the_turret_neither_keeps_nor_picks_what_its_side_does_not_see() -> void:
	var turret := _turret()
	var red := skirmish.spawn_unit(skirmish.red, _target(), Vector3(56, 0, 128))
	assert_bool(await _tick_until(func(): return turret.target == red, 60)).is_true()

	skirmish.blue.vision.update(PackedVector3Array(), PackedFloat32Array())  # blinded until its next update
	await _ticks(1)

	assert_object(turret.target).is_null()
	turret.scan([red])
	assert_object(turret.target).is_null()


func test_the_turret_drops_a_target_that_leaves_its_reach() -> void:
	var turret := _turret()
	var red := skirmish.spawn_unit(skirmish.red, _target(), Vector3(56, 0, 128))
	assert_bool(await _tick_until(func(): return turret.target == red, 60)).is_true()

	red.global_position = Vector3(90, 0, 128)
	await _ticks(2)

	assert_object(turret.target).is_null()


func test_the_turret_lets_go_of_a_target_that_dies() -> void:
	var turret := _turret()
	var red := skirmish.spawn_unit(skirmish.red, _target(1.0), Vector3(56, 0, 128))
	var gone: WeakRef = weakref(red)

	assert_bool(await _tick_until(func(): return gone.get_ref() == null, 120)).is_true()
	await _ticks(2)

	assert_object(turret.target).is_null()


func test_the_turret_takes_an_attack_order_on_a_seen_enemy_in_reach() -> void:
	var turret := _turret()
	var near := skirmish.spawn_unit(skirmish.red, _target(), Vector3(50, 0, 128))
	var farther := skirmish.spawn_unit(skirmish.red, _target(), Vector3(58, 0, 128))
	assert_bool(await _tick_until(func(): return turret.target == near, 60)).is_true()

	assert_bool(skirmish.blue.order_structure_attack(turret, farther)).is_true()

	assert_object(turret.target).is_same(farther)


func test_the_turret_refuses_an_attack_order_it_cannot_carry_out() -> void:
	var turret := _turret()
	var out_of_reach := skirmish.spawn_unit(skirmish.red, _target(), Vector3(80, 0, 128))
	var own := skirmish.spawn_unit(skirmish.blue, _target(), Vector3(50, 0, 128))
	var depot := skirmish.spawn_structure(skirmish.blue, DEPOT, Vector3(40, 0, 150))
	var unseen := skirmish.spawn_unit(skirmish.red, _target(), Vector3(200, 0, 128))
	await _ticks(2)

	assert_bool(skirmish.blue.order_structure_attack(turret, out_of_reach)).is_false()
	assert_bool(skirmish.blue.order_structure_attack(turret, own)).is_false()
	assert_bool(skirmish.blue.order_structure_attack(turret, unseen)).is_false()
	assert_bool(skirmish.blue.order_structure_attack(depot, out_of_reach)).is_false()  # unarmed
	assert_bool(skirmish.red.order_structure_attack(turret, own)).is_false()  # not Red's turret


func test_the_turret_turns_from_an_unarmed_target_on_an_armed_attacker_in_its_reach() -> void:
	var turret := _turret()
	var unarmed := skirmish.spawn_unit(skirmish.red, _target(), Vector3(50, 0, 128))
	var armed_type := _target()
	armed_type.weapon = WeaponType.new()
	armed_type.vision_range = 24.0
	var armed := skirmish.spawn_unit(skirmish.red, armed_type, Vector3(40, 0, 146))
	var beyond := skirmish.spawn_unit(skirmish.red, armed_type, Vector3(40, 0, 160))
	await _ticks(UPDATE_TICKS + 1)
	turret.attack(unarmed)

	turret.take_hit(1.0, beyond)
	assert_object(turret.target).is_same(unarmed)  # it neither sees nor reaches that one
	turret.take_hit(1.0, armed)

	assert_object(turret.target).is_same(armed)


func test_an_enemy_unit_can_destroy_the_turret() -> void:
	var turret := _turret()
	var gone: WeakRef = weakref(turret)

	turret.take_hit(DEFENCE_TURRET.max_hp, null)

	assert_bool(turret.is_alive()).is_false()
	await _ticks(2)
	assert_object(gone.get_ref()).is_null()


# --- Unit cap and Unit Prerequisites --------------------------------------------------------------

func test_a_side_at_its_unit_cap_cannot_queue_more_and_a_death_frees_a_slot() -> void:
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	var barracks := skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(52, 0, 128))
	skirmish.blue.supply = 100000
	var units: Array[Unit] = []
	for i in Economy.UNIT_CAP - 1:
		units.append(skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(10 + (i % 10) * 3, 0, 20 + (i / 10) * 3)))
	assert_bool(skirmish.blue.order_produce(barracks, RIFLE_SQUAD)).is_true()  # the last slot, held while queued

	assert_int(skirmish.blue.unit_count()).is_equal(Economy.UNIT_CAP)
	assert_bool(skirmish.blue.can_produce(barracks, RIFLE_SQUAD)).is_false()
	assert_bool(skirmish.blue.order_produce(barracks, RIFLE_SQUAD)).is_false()

	units[0].take_hit(1000.0, null)

	assert_bool(skirmish.blue.order_produce(barracks, RIFLE_SQUAD)).is_true()


func test_cancelling_a_queued_unit_frees_its_slot() -> void:
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	var barracks := skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(52, 0, 128))
	skirmish.blue.supply = 1000
	skirmish.blue.order_produce(barracks, RIFLE_SQUAD)
	assert_int(skirmish.blue.unit_count()).is_equal(1)

	assert_bool(skirmish.blue.order_cancel_production(barracks)).is_true()

	assert_int(skirmish.blue.unit_count()).is_equal(0)


func test_a_depot_placed_at_the_cap_brings_out_no_free_truck() -> void:
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	for i in Economy.UNIT_CAP:
		skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(10 + (i % 10) * 3, 0, 20 + (i / 10) * 3))
	skirmish.blue.supply = DEPOT.cost
	skirmish.blue.order_build(DEPOT)
	skirmish.blue.build_menu.advance(DEPOT.build_time)
	await _ticks(13)  # Blue's first Vision update, so the spot is seen

	assert_object(skirmish.blue.order_place(Vector3(56, 0, 128))).is_not_null()

	assert_int(skirmish.units.size()).is_equal(Economy.UNIT_CAP)


func test_rocket_artillery_needs_a_tech_centre_and_losing_it_refunds_the_queue() -> void:
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	var factory := skirmish.spawn_structure(skirmish.blue, VEHICLE_FACTORY, Vector3(56, 0, 128))
	skirmish.blue.supply = ROCKET_ARTILLERY.cost * 2
	assert_bool(skirmish.blue.can_produce(factory, ROCKET_ARTILLERY)).is_false()

	var tech := skirmish.spawn_structure(skirmish.blue, TECH_CENTRE, Vector3(56, 0, 150))
	assert_bool(skirmish.blue.order_produce(factory, ROCKET_ARTILLERY)).is_true()
	assert_bool(skirmish.blue.order_produce(factory, ROCKET_ARTILLERY)).is_true()
	assert_int(skirmish.blue.supply).is_equal(0)

	tech.take_hit(TECH_CENTRE.max_hp, null)

	assert_int(skirmish.blue.supply).is_equal(ROCKET_ARTILLERY.cost * 2)
	assert_int(factory.queue.size()).is_equal(0)
	assert_bool(skirmish.blue.can_produce(factory, ROCKET_ARTILLERY)).is_false()
