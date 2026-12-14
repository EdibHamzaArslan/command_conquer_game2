extends GdUnitTestSuite
## Structures in a running Skirmish (issues #4, #10): eyes, targets, death, and the navmesh holes
## they cut (issue #7).

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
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


## Waits until the Map's navmesh has been rebaked and synced after the last Structure change.
func _baked() -> void:
	var done := [false]
	skirmish.map.baked.connect(func(): done[0] = true, CONNECT_ONE_SHOT)
	assert_bool(await _tick_until(func(): return done[0], 300)).is_true()


func _tick_until(done: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## An unarmed, blind Unit type, to stand somewhere without seeing or shooting.
func _dummy_type(hp := 100.0) -> UnitType:
	var type := UnitType.new()
	type.vision_range = 1.0
	type.max_hp = hp
	return type


## A Structure type with `hp`, seeing `vision_range` m.
func _structure_type(hp := 100.0, vision_range := 20.0) -> StructureType:
	var type := StructureType.new()
	type.display_name = "Test"
	type.footprint = Vector2i(4, 4)
	type.max_hp = hp
	type.vision_range = vision_range
	return type


func test_a_structure_is_an_eye_for_its_side() -> void:
	skirmish.spawn_structure(skirmish.blue, _structure_type(100.0, 20.0), Vector3(40, 0, 128))

	await _ticks(UPDATE_TICKS + 1)

	assert_bool(skirmish.blue.vision.sees(Vector3(56, 0, 128))).is_true()
	assert_bool(skirmish.blue.vision.sees(Vector3(64, 0, 128))).is_false()


func test_a_unit_attacks_an_enemy_structure_until_it_is_destroyed() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var depot := skirmish.spawn_structure(skirmish.red, _structure_type(20.0), Vector3(60, 0, 128))
	await _ticks(UPDATE_TICKS + 1)

	assert_bool(skirmish.blue.order_attack([blue], depot)).is_true()
	var gone: WeakRef = weakref(depot)
	assert_bool(await _tick_until(func(): return gone.get_ref() == null, 900)).is_true()
	assert_array(skirmish.structures).is_empty()


func test_small_arms_hit_a_structure_through_the_armour_matrix() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(10, 0, 10))
	var red := skirmish.spawn_structure(skirmish.red, _structure_type(100.0), Vector3(200, 0, 200))

	skirmish.fire(blue, red)
	await _ticks(30)

	assert_float(red.hp).is_equal(100.0 - Combat.damage(10.0, Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.STRUCTURE))


func test_an_idle_unit_shoots_armed_units_before_a_nearer_structure() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var structure := skirmish.spawn_structure(skirmish.red, _structure_type(1000.0), Vector3(48, 0, 128))
	var rifles := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(40, 0, 142))
	assert_bool(await _tick_until(func(): return blue.target != null, 120)).is_true()
	assert_object(blue.target).is_same(rifles)
	rifles.take_hit(1000.0, null)
	assert_bool(await _tick_until(func(): return blue.target == structure, 120)).is_true()


func test_a_large_structure_can_be_attacked_while_only_its_edge_is_seen() -> void:
	var type := _dummy_type()
	type.vision_range = 10.0
	var eye := skirmish.spawn_unit(skirmish.blue, type, Vector3(40, 0, 128))
	var shooter := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(10, 0, 250))
	# Footprint x 48..56: only its west column lies inside the eye's 10 m disc.
	var structure := skirmish.spawn_structure(skirmish.red, _structure_type(), Vector3(52, 0, 128))
	await _ticks(UPDATE_TICKS + 1)

	assert_bool(skirmish.blue.vision.sees(structure.global_position)).is_false()
	assert_bool(skirmish.blue.order_attack([shooter], structure)).is_true()
	assert_bool(is_instance_valid(eye)).is_true()


func test_a_destroyed_structure_leaves_at_once_and_stops_being_an_eye() -> void:
	var red := skirmish.spawn_structure(skirmish.red, _structure_type(10.0), Vector3(200, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	assert_bool(skirmish.red.vision.sees(Vector3(200, 0, 128))).is_true()

	red.take_hit(10.0, null)
	assert_bool(red.is_alive()).is_false()
	assert_bool(red in skirmish.structures).is_false()
	red.take_hit(10.0, null)  # a second shot landing on the same tick changes nothing
	await _ticks(UPDATE_TICKS + 1)

	assert_bool(skirmish.red.vision.sees(Vector3(200, 0, 128))).is_false()


func test_an_enemy_structure_is_drawn_only_while_the_human_side_sees_it() -> void:
	skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var near := skirmish.spawn_structure(skirmish.red, _structure_type(), Vector3(60, 0, 128))
	var far := skirmish.spawn_structure(skirmish.red, _structure_type(), Vector3(200, 0, 128))

	await _ticks(UPDATE_TICKS * 2)

	assert_bool(near.get_node("View").visible).is_true()
	assert_bool(far.get_node("View").visible).is_false()


func test_a_structure_cuts_a_hole_in_the_navmesh_until_it_is_destroyed() -> void:
	var nav := skirmish.map.get_navigation_map()
	var centre := Vector3(100, 0, 100)
	var structure := skirmish.spawn_structure(skirmish.blue, _structure_type(10.0), centre)
	await _baked()

	var outside := NavigationServer3D.map_get_closest_point(nav, centre)
	assert_float(maxf(absf(outside.x - centre.x), absf(outside.z - centre.z))).is_greater(4.0)

	structure.take_hit(10.0, null)
	await _baked()

	var inside := NavigationServer3D.map_get_closest_point(nav, centre)
	assert_float(Vector2(inside.x, inside.z).distance_to(Vector2(centre.x, centre.z))).is_less(0.5)


func test_units_walk_around_a_structure_instead_of_into_it() -> void:
	skirmish.spawn_structure(skirmish.blue, _structure_type(), Vector3(60, 0, 128))
	await _baked()
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	await _ticks(2)
	var point := Vector3(76, 0, 128)

	assert_bool(skirmish.blue.order_move([blue], point)).is_true()

	var ok := await _tick_until(func(): return Vector2(blue.global_position.x, blue.global_position.z).distance_to(Vector2(point.x, point.z)) < 1.0, 900)
	assert_bool(ok).is_true()
