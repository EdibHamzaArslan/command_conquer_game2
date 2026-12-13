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
	var map := units[0].get_world_3d().navigation_map
	await tick_until(func(): return NavigationServer3D.map_get_closest_point_owner(map, Vector3(52, 0, 128)).is_valid(), 60)
	for unit in units:
		unit.move_to(Vector3(52, 0, 128))  # bypasses the gate, so no Formation spreads them out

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


func test_a_shared_move_ends_in_a_formation_around_the_target() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var units: Array[Unit] = []
	for i in 9:
		units.append(skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40 + (i % 3) * 2, 0, 128 + (i / 3) * 2)))
	var target := Vector3(42, 0, 100)
	await tick_until(func(): return false, 2)

	var starts: Array[Vector3] = []
	for unit in units:
		starts.append(unit.global_position)
	var slots := Formation.slots(starts, RIFLE_SQUAD.radius, target)

	assert_bool(skirmish.blue.order_move(units, target)).is_true()
	await tick_until(func(): return false, 480)  # 8 s: ~28 m at 5 m/s, then settle

	# Every Unit came to rest on its own slot of the grid, none crowding another.
	for i in units.size():
		assert_float(_flat_distance(units[i].global_position, slots[i])).is_less(0.6)
		assert_float(units[i].velocity.length()).is_less(0.1)
	for i in units.size():
		for j in range(i + 1, units.size()):
			assert_float(_flat_distance(units[i].global_position, units[j].global_position)).is_greater(1.4)


func test_a_move_target_snaps_to_the_navmesh() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var agent: NavigationAgent3D = unit.get_node("NavigationAgent3D")
	var map := agent.get_navigation_map()
	await tick_until(func(): return NavigationServer3D.map_get_closest_point_owner(map, unit.global_position).is_valid(), 60)

	# The map's edge lies outside the navmesh, which keeps a body's radius clear of it.
	assert_bool(skirmish.blue.order_move([unit], Vector3(0, 0, 128))).is_true()

	assert_float(agent.target_position.x).is_greater_equal(0.7)
	assert_float(agent.target_position.z).is_equal_approx(128.0, 0.5)
