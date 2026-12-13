extends GdUnitTestSuite

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")


## Runs physics ticks until `done` returns true or `max_ticks` pass.
func tick_until(done: Callable, max_ticks: int) -> void:
	for i in max_ticks:
		if done.call():
			return
		await get_tree().physics_frame


func test_side_moves_its_unit_with_a_move_order() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var target := Vector3(50, 0, 128)

	assert_bool(skirmish.blue.order_move([unit], target)).is_true()
	await tick_until(func(): return _flat_distance(unit.global_position, target) < 1.0, 240)

	assert_float(_flat_distance(unit.global_position, target)).is_less(1.0)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func test_side_cannot_order_another_sides_unit() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var start := Vector3(40, 0, 128)
	var blue_unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, start)
	var red_unit := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(40, 0, 140))

	assert_bool(skirmish.red.order_move([red_unit, blue_unit], Vector3(50, 0, 128))).is_false()
	await tick_until(func(): return false, 60)

	assert_float(_flat_distance(blue_unit.global_position, start)).is_less(0.1)
	assert_float(_flat_distance(red_unit.global_position, Vector3(40, 0, 140))).is_less(0.1)


func test_units_sent_to_one_point_give_up_once_jammed_near_it() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var units: Array[Unit] = []
	for i in 8:
		units.append(skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40 + (i % 4) * 2, 0, 128 + (i / 4) * 2)))
	skirmish.blue.order_move(units, Vector3(52, 0, 128))

	await tick_until(func(): return false, 360)  # 6 s: travel ~3 s, then jam
	var before := units.map(func(u: Unit) -> Vector3: return u.global_position)
	await tick_until(func(): return false, 30)

	for i in units.size():
		assert_float(_flat_distance(units[i].global_position, before[i])).is_less(0.05)


func test_side_cannot_order_a_move_off_the_map() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))

	assert_bool(skirmish.blue.order_move([unit], Vector3(-10, 0, 128))).is_false()
