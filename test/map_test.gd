extends GdUnitTestSuite
## The map's three Lanes (issue #13, Layout A): its walls, edge bumps and rocks block placing,
## walking and the navmesh, and the gaps between them match the layout.

const SKIRMISH := "res://skirmish/skirmish.tscn"
const COMMAND_POST := preload("res://structures/types/command_post.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
const CENTRE := Vector2(128, 128)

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


## Waits until the navigation map holds the Map's navmesh.
func _synced() -> RID:
	var nav := skirmish.map.get_navigation_map()
	var ready := func() -> bool: return NavigationServer3D.map_get_closest_point_owner(nav, Vector3(40, 0, 128)).is_valid()
	assert_bool(await _tick_until(ready, 60)).is_true()
	return nav


static func _rotated(rect: Rect2) -> Rect2:
	return Rect2(Vector2(Map.SIZE, Map.SIZE) - rect.end, rect.size)


## Whether any obstacle covers the ground point (x, z).
static func _in_obstacle(point: Vector2) -> bool:
	return Map.OBSTACLES.any(func(rect: Rect2) -> bool: return rect.has_point(point))


func test_the_layout_is_point_symmetric_about_the_centre() -> void:
	for rect in Map.OBSTACLES:
		assert_bool(_rotated(rect) in Map.OBSTACLES).override_failure_message(str(rect)).is_true()


func test_the_walls_leave_three_lanes_of_the_set_widths() -> void:
	# Walk north to south down x = 100 (beside the plaza) and x = 128 (through it), measuring the gaps.
	assert_array(_gaps_along(100.0)).contains_exactly([69.0, 22.0, 69.0])
	# Through the plaza: the flank lanes pinch at the edge bumps, the plaza opens 19-20 m either side.
	assert_array(_gaps_along(128.0)).contains_exactly([51.0, 62.0, 51.0])


## The open stretches of the line x = `x`, north to south, in whole metres.
static func _gaps_along(x: float) -> Array:
	var gaps := []
	var run := 0
	for z in range(0, int(Map.SIZE)):
		if _in_obstacle(Vector2(x, z + 0.5)):
			if run > 0:
				gaps.append(float(run))
			run = 0
		else:
			run += 1
	if run > 0:
		gaps.append(float(run))
	return gaps


func test_bases_and_caches_stand_on_open_ground() -> void:
	for at in [Map.BLUE_BASE, Map.RED_BASE] + Map.CACHES:
		assert_bool(Map.blocked(Rect2(at.x - 6, at.z - 6, 12, 12))).override_failure_message(str(at)).is_false()


func test_no_structure_may_be_placed_on_an_obstacle() -> void:
	var vision := Vision.new()
	vision.update(PackedVector3Array([Vector3(51, 0, 41)]), PackedFloat32Array([40.0]))
	var own: Array[Vector3] = [Vector3(51, 0, 60)]

	assert_bool(Placement.is_valid(Rect2(48, 36, 8, 8), own, [], [], vision, [])).is_false()  # on the rocks
	assert_bool(Placement.is_valid(Rect2(56, 36, 8, 8), own, [], [], vision, [])).is_true()  # beside them


func test_obstacles_are_cut_out_of_the_navmesh() -> void:
	var nav := await _synced()
	for rect in Map.OBSTACLES:
		var centre := rect.get_center()
		var nearest := NavigationServer3D.map_get_closest_point(nav, Vector3(centre.x, 0, centre.y))
		assert_bool(rect.grow(-0.5).has_point(Vector2(nearest.x, nearest.z))).override_failure_message(str(rect)).is_false()
		assert_bool(rect.grow(2.0).has_point(Vector2(nearest.x, nearest.z))).override_failure_message(str(rect)).is_true()


func test_a_path_down_a_flank_lane_goes_round_the_walls() -> void:
	var nav := await _synced()
	var path := NavigationServer3D.map_get_path(nav, Vector3(40, 0, 128), Vector3(128, 0, 38), true)
	assert_int(path.size()).is_greater(1)
	assert_float(Vector2(path[-1].x, path[-1].z).distance_to(Vector2(128, 38))).is_less(1.0)
	for i in path.size() - 1:
		for step in 10:
			var at := path[i].lerp(path[i + 1], step / 10.0)
			assert_bool(_in_obstacle(Vector2(at.x, at.z))).override_failure_message(str(at)).is_false()


func test_a_unit_walks_round_a_wall_to_a_point_behind_it() -> void:
	var fast := UnitType.new()
	fast.speed = 12.0
	var blue := skirmish.spawn_unit(skirmish.blue, fast, Vector3(66, 0, 93))
	await _synced()
	var point := Vector3(120, 0, 108)  # in the plaza's north notch, behind the west wall

	assert_bool(skirmish.blue.order_move([blue], point)).is_true()

	var arrived := func() -> bool: return Vector2(blue.global_position.x, blue.global_position.z).distance_to(Vector2(point.x, point.z)) < 1.0
	assert_bool(await _tick_until(arrived, 1200)).is_true()


func test_a_unit_never_spawns_inside_an_obstacle_at_a_producer_exit() -> void:
	# A Barracks whose exit, just south of it, falls inside the north wall.
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	skirmish.blue.supply = 5000
	var barracks := skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(90, 0, 63))
	var fast := UnitType.new()
	fast.build_time = 0.1
	BARRACKS.produces.append(fast)
	assert_bool(skirmish.blue.order_produce(barracks, fast)).is_true()
	BARRACKS.produces.erase(fast)

	assert_bool(await _tick_until(func(): return skirmish.units.size() == 1, 60)).is_true()
	var unit: Unit = skirmish.units[0]
	assert_bool(_in_obstacle(Vector2(unit.global_position.x, unit.global_position.z))).is_false()


func test_obstacles_stay_cut_out_after_a_structure_rebake() -> void:
	await _synced()
	var done := [false]
	skirmish.map.baked.connect(func(): done[0] = true, CONNECT_ONE_SHOT)
	skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(40, 0, 128))
	assert_bool(await _tick_until(func(): return done[0], 300)).is_true()
	await _ticks(2)

	var nav := skirmish.map.get_navigation_map()
	for rect in Map.OBSTACLES:
		var centre := rect.get_center()
		var nearest := NavigationServer3D.map_get_closest_point(nav, Vector3(centre.x, 0, centre.y))
		assert_bool(rect.grow(-0.5).has_point(Vector2(nearest.x, nearest.z))).override_failure_message(str(rect)).is_false()
