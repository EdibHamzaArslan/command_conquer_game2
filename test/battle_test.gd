extends GdUnitTestSuite
## Units fighting in a running Skirmish (issue #5): Orders, idle engagement, return fire, shots, death.

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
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


## A Unit type for one test: `damage` per shot every `cooldown` s, or unarmed if `damage` is 0.
func _type(damage := 10.0, attack_range := 18.0, vision_range := 24.0, cooldown := 1.0, hp := 100.0) -> UnitType:
	var type := UnitType.new()
	type.display_name = "Test"
	type.vision_range = vision_range
	type.max_hp = hp
	if damage > 0.0:
		type.weapon = WeaponType.new()
		type.weapon.damage = damage
		type.weapon.attack_range = attack_range
		type.weapon.cooldown = cooldown
	return type


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func test_an_idle_unit_shoots_a_seen_enemy_in_range_until_it_dies() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0, 0.0, 24.0, 1.0, 30.0), Vector3(52, 0, 128))
	assert_bool(await _tick_until(func(): return red.hp < 30.0, 120)).is_true()
	assert_float(red.hp).is_equal(20.0)
	var gone: WeakRef = weakref(red)
	assert_bool(await _tick_until(func(): return gone.get_ref() == null, 300)).is_true()
	assert_bool(blue.is_alive()).is_true()


func test_a_unit_does_not_shoot_what_its_side_does_not_see() -> void:
	var blind := _type(10.0, 18.0, 4.0)
	skirmish.spawn_unit(skirmish.blue, blind, Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(50, 0, 128))
	await _ticks(120)
	assert_float(red.hp).is_equal(100.0)


func test_a_dead_unit_leaves_the_skirmish_at_once_and_stops_being_an_eye() -> void:
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0, 0.0, 24.0, 1.0, 10.0), Vector3(52, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.red.vision.sees(Vector3(52, 0, 128))).is_true()
	red.take_hit(10.0, null)
	assert_bool(red.is_alive()).is_false()
	assert_bool(red in skirmish.units).is_false()
	red.take_hit(10.0, null)  # a second shot landing on the same tick changes nothing
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.red.vision.sees(Vector3(52, 0, 128))).is_false()


func test_a_shot_lands_after_its_delay_and_is_wasted_if_the_target_died() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(10, 0, 10))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(200, 0, 200))
	skirmish.fire(blue, red)
	await _ticks(int(RIFLE_SQUAD.weapon.shot_delay * 60) - 2)
	assert_float(red.hp).is_equal(100.0)
	await _ticks(4)
	assert_float(red.hp).is_equal(90.0)
	skirmish.fire(blue, red)
	red.take_hit(1000.0, null)
	await _ticks(30)  # the shot in flight finds no target and must not error


func test_splash_hurts_every_enemy_in_its_radius_and_no_friend() -> void:
	var type := _type(20.0)
	type.weapon.damage_type = Combat.DamageType.HIGH_EXPLOSIVE
	type.weapon.splash_radius = 3.0
	var blue := skirmish.spawn_unit(skirmish.blue, type, Vector3(10, 0, 10))
	var friend := skirmish.spawn_unit(skirmish.blue, _type(0.0), Vector3(201, 0, 200))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(200, 0, 200))
	var near := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(200, 0, 202))
	var far := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(200, 0, 206))
	skirmish.fire(blue, red)
	await _ticks(30)
	assert_float(red.hp).is_equal(80.0)
	assert_float(near.hp).is_equal(80.0)
	assert_float(far.hp).is_equal(100.0)
	assert_float(friend.hp).is_equal(100.0)


func test_damage_goes_through_the_armour_matrix() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(10, 0, 10))
	var tank := _type(0.0)
	tank.armour_class = Combat.ArmourClass.HEAVY
	var red := skirmish.spawn_unit(skirmish.red, tank, Vector3(200, 0, 200))
	skirmish.fire(blue, red)
	await _ticks(30)
	assert_float(red.hp).is_equal(100.0 - Combat.damage(10.0, Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.HEAVY))


func test_a_unit_on_a_move_order_ignores_enemies() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(20, 0, 120))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(50, 0, 134))
	await _ticks(2)
	var point := Vector3(80, 0, 120)
	assert_bool(skirmish.blue.order_move([blue], point)).is_true()
	assert_bool(await _tick_until(func(): return _flat_distance(blue.global_position, point) < 1.0, 900)).is_true()
	assert_float(red.hp).is_equal(100.0)


func test_an_attack_order_pursues_a_seen_enemy_out_of_range_until_it_dies() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, _type(50.0), Vector3(40, 0, 128))
	var scout := skirmish.spawn_unit(skirmish.blue, _type(0.0, 0.0, 60.0), Vector3(40, 0, 130))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(85, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.blue.order_attack([blue], red)).is_true()
	var gone: WeakRef = weakref(red)
	assert_bool(await _tick_until(func(): return gone.get_ref() == null, 900)).is_true()
	assert_bool(is_instance_valid(scout)).is_true()
	assert_float(blue.global_position.x).is_greater(60.0)


func test_an_attack_order_needs_a_seen_enemy() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var friend := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(42, 0, 128))
	var unseen := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(150, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.blue.order_attack([blue], friend)).is_false()
	assert_bool(skirmish.blue.order_attack([blue], unseen)).is_false()
	assert_bool(skirmish.red.order_attack([blue], unseen)).is_false()


func test_an_idle_unit_chases_and_then_walks_back_to_its_post() -> void:
	var post := Vector3(40, 0, 128)
	var blue := skirmish.spawn_unit(skirmish.blue, _type(1.0, 6.0), post)
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(55, 0, 128))
	assert_bool(await _tick_until(func(): return blue.global_position.x > 45.0, 300)).is_true()
	red.take_hit(1000.0, null)
	assert_bool(await _tick_until(func(): return _flat_distance(blue.global_position, post) < 1.0, 600)).is_true()


func test_an_idle_unit_gives_up_a_chase_past_its_leash() -> void:
	var post := Vector3(40, 0, 128)
	var blue := skirmish.spawn_unit(skirmish.blue, _type(0.1, 6.0, 24.0), post)
	var fast := _type(0.0)
	fast.speed = 4.0
	var red := skirmish.spawn_unit(skirmish.red, fast, Vector3(52, 0, 128))
	var scout := skirmish.spawn_unit(skirmish.blue, _type(0.0, 0.0, 128.0), Vector3(40, 0, 132))
	await _ticks(UPDATE_TICKS + 1)
	skirmish.red.order_move([red], Vector3(140, 0, 128))
	var went_far := await _tick_until(func(): return blue.global_position.x > post.x + Combat.LEASH_DISTANCE - 2.0, 900)
	assert_bool(went_far).is_true()
	assert_bool(await _tick_until(func(): return _flat_distance(blue.global_position, post) < 1.0, 900)).is_true()
	assert_bool(is_instance_valid(scout)).is_true()


func test_a_hit_unit_returns_fire_on_an_armed_attacker_it_sees() -> void:
	# Blue's own eyes don't reach the attacker, so it can't pick it; its Side sees it through the scout.
	var blue := skirmish.spawn_unit(skirmish.blue, _type(10.0, 6.0, 10.0), Vector3(40, 0, 128))
	skirmish.spawn_unit(skirmish.blue, _type(0.0, 0.0, 30.0), Vector3(38, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, _type(1.0, 20.0), Vector3(58, 0, 128))
	assert_bool(await _tick_until(func(): return blue.hp < 100.0, 120)).is_true()
	assert_object(blue.target).is_same(red)
	assert_bool(await _tick_until(func(): return red.hp < 100.0, 600)).is_true()


func test_a_hit_unit_does_not_return_fire_on_an_attacker_its_side_does_not_see() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, _type(10.0, 6.0, 8.0), Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, _type(1.0, 20.0), Vector3(58, 0, 128))
	assert_bool(await _tick_until(func(): return blue.hp < 100.0, 120)).is_true()
	assert_object(blue.target).is_null()


func test_a_unit_shooting_an_unarmed_target_turns_on_an_armed_attacker() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, _type(1.0), Vector3(40, 0, 128))
	var truck := skirmish.spawn_unit(skirmish.red, _type(0.0, 0.0, 24.0, 1.0, 1000.0), Vector3(48, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.blue.order_attack([blue], truck)).is_true()
	await _ticks(2)
	var red := skirmish.spawn_unit(skirmish.red, _type(1.0, 18.0), Vector3(40, 0, 140))
	assert_bool(await _tick_until(func(): return blue.target == red, 180)).is_true()


func test_an_attack_move_engages_on_the_way_then_carries_on() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, _type(50.0), Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, _type(0.0), Vector3(70, 0, 132))
	await _ticks(2)
	var point := Vector3(110, 0, 128)
	assert_bool(skirmish.blue.order_attack_move([blue], point)).is_true()
	var gone: WeakRef = weakref(red)
	assert_bool(await _tick_until(func(): return gone.get_ref() == null, 900)).is_true()
	assert_bool(await _tick_until(func(): return _flat_distance(blue.global_position, point) < 1.0, 900)).is_true()


func test_an_attack_move_stops_to_fire_unless_its_weapon_fires_on_the_move() -> void:
	var stopper := skirmish.spawn_unit(skirmish.blue, _type(1.0), Vector3(40, 0, 110))
	var runner_type := _type(1.0)
	runner_type.weapon.fires_while_moving = true
	var mover := skirmish.spawn_unit(skirmish.blue, runner_type, Vector3(40, 0, 146))
	# Tough unarmed targets just off each path, in range from the start.
	skirmish.spawn_unit(skirmish.red, _type(0.0, 18.0, 24.0, 1.0, 1000.0), Vector3(50, 0, 104))
	skirmish.spawn_unit(skirmish.red, _type(0.0, 18.0, 24.0, 1.0, 1000.0), Vector3(50, 0, 152))
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.blue.order_attack_move([stopper], Vector3(80, 0, 110))).is_true()
	assert_bool(skirmish.blue.order_attack_move([mover], Vector3(80, 0, 146))).is_true()
	await _ticks(90)
	assert_object(stopper.target).is_not_null()
	assert_object(mover.target).is_not_null()
	assert_float(stopper.global_position.x).is_less(42.0)
	assert_float(mover.global_position.x).is_greater(46.0)


func test_unarmed_units_ignore_enemies() -> void:
	var truck := skirmish.spawn_unit(skirmish.blue, _type(0.0), Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, _type(1.0, 10.0, 24.0, 1.0, 1000.0), Vector3(48, 0, 128))
	assert_bool(await _tick_until(func(): return truck.hp < 100.0, 120)).is_true()
	await _ticks(30)
	assert_float(red.hp).is_equal(1000.0)
	assert_object(truck.target).is_null()
	assert_float(_flat_distance(truck.global_position, Vector3(40, 0, 128))).is_less(0.5)


func test_the_gate_refuses_orders_for_a_dead_unit() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	blue.take_hit(1000.0, null)
	assert_bool(skirmish.blue.order_move([blue], Vector3(50, 0, 128))).is_false()
	assert_bool(skirmish.blue.order_attack_move([blue], Vector3(50, 0, 128))).is_false()


func test_a_tracer_shows_a_shot_the_human_side_sees_fired() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(200, 0, 200))
	await _ticks(UPDATE_TICKS + 1)
	skirmish.fire(blue, red)
	skirmish.fire(red, blue)
	assert_int(skirmish.find_children("Tracer*", "", false, false).size()).is_equal(1)
	await _ticks(int(RIFLE_SQUAD.weapon.shot_delay * 60) + 2)
	assert_int(skirmish.find_children("Tracer*", "", false, false).size()).is_equal(0)
