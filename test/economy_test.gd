extends GdUnitTestSuite
## Economy and build rules (issues #3, #4, #10), headless and without a scene.

const DEPOT := preload("res://structures/types/supply_depot.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")


## Stands in for a Supply cache.
class Cache:
	extends RefCounted
	var global_position: Vector3
	var supply: int

	func _init(at: Vector3, p_supply := 100) -> void:
		global_position = at
		supply = p_supply

	func is_empty() -> bool:
		return supply <= 0


func _side(supply: int) -> Side:
	var side := Side.new("Test", Color.WHITE)
	side.supply = supply
	return side


## A Vision that sees a 40 m disc around (40, 128).
func _vision() -> Vision:
	var vision := Vision.new()
	vision.update(PackedVector3Array([Vector3(40, 0, 128)]), PackedFloat32Array([40.0]))
	return vision


# --- Build menu -------------------------------------------------------------------------------

func test_starting_a_structure_pays_its_full_cost_upfront() -> void:
	var side := _side(1000)
	var menu := BuildMenu.new()

	assert_bool(menu.start(DEPOT, side)).is_true()

	assert_int(side.supply).is_equal(1000 - DEPOT.cost)
	assert_int(menu.state).is_equal(BuildMenu.State.BUILDING)


func test_a_structure_the_side_cannot_afford_is_refused() -> void:
	var side := _side(DEPOT.cost - 1)
	var menu := BuildMenu.new()

	assert_bool(menu.start(DEPOT, side)).is_false()

	assert_int(side.supply).is_equal(DEPOT.cost - 1)
	assert_int(menu.state).is_equal(BuildMenu.State.IDLE)


func test_only_one_structure_builds_at_a_time() -> void:
	var side := _side(10000)
	var menu := BuildMenu.new()
	menu.start(DEPOT, side)

	assert_bool(menu.start(BARRACKS, side)).is_false()

	assert_int(side.supply).is_equal(10000 - DEPOT.cost)


func test_a_structure_is_ready_after_its_build_time_and_waits_there() -> void:
	var side := _side(10000)
	var menu := BuildMenu.new()
	menu.start(DEPOT, side)

	menu.advance(DEPOT.build_time - 0.1)
	assert_int(menu.state).is_equal(BuildMenu.State.BUILDING)
	menu.advance(0.2)
	assert_int(menu.state).is_equal(BuildMenu.State.READY)
	menu.advance(1000.0)
	assert_int(menu.state).is_equal(BuildMenu.State.READY)
	assert_bool(menu.start(BARRACKS, side)).is_false()


func test_cancelling_refunds_in_full_once() -> void:
	var side := _side(1000)
	var menu := BuildMenu.new()
	menu.start(DEPOT, side)
	menu.advance(DEPOT.build_time)

	menu.cancel(side)
	menu.cancel(side)

	assert_int(side.supply).is_equal(1000)
	assert_int(menu.state).is_equal(BuildMenu.State.IDLE)


func test_taking_a_ready_structure_frees_the_menu() -> void:
	var side := _side(10000)
	var menu := BuildMenu.new()
	menu.start(DEPOT, side)
	assert_object(menu.take()).is_null()  # still building
	menu.advance(DEPOT.build_time)

	assert_object(menu.take()).is_same(DEPOT)

	assert_int(menu.state).is_equal(BuildMenu.State.IDLE)
	assert_bool(menu.start(BARRACKS, side)).is_true()
	assert_int(side.supply).is_equal(10000 - DEPOT.cost - BARRACKS.cost)


# --- Production queue -------------------------------------------------------------------------

func test_queueing_a_unit_pays_upfront_and_refuses_what_the_side_cannot_afford() -> void:
	var side := _side(RIFLE_SQUAD.cost + 1)
	var queue := ProductionQueue.new()

	assert_bool(queue.enqueue(RIFLE_SQUAD, side)).is_true()
	assert_bool(queue.enqueue(RIFLE_SQUAD, side)).is_false()

	assert_int(side.supply).is_equal(1)
	assert_int(queue.size()).is_equal(1)


func test_a_queue_holds_at_most_its_depth() -> void:
	var side := _side(100000)
	var queue := ProductionQueue.new()
	for i in Economy.QUEUE_DEPTH:
		assert_bool(queue.enqueue(RIFLE_SQUAD, side)).is_true()

	assert_bool(queue.enqueue(RIFLE_SQUAD, side)).is_false()


func test_the_queue_finishes_one_unit_at_a_time_in_order() -> void:
	var side := _side(100000)
	var queue := ProductionQueue.new()
	queue.enqueue(RIFLE_SQUAD, side)
	queue.enqueue(RIFLE_SQUAD, side)

	assert_object(queue.advance(RIFLE_SQUAD.build_time - 0.1)).is_null()
	assert_object(queue.advance(0.2)).is_same(RIFLE_SQUAD)
	assert_int(queue.size()).is_equal(1)
	assert_object(queue.advance(RIFLE_SQUAD.build_time - 0.2)).is_null()
	assert_object(queue.advance(0.2)).is_same(RIFLE_SQUAD)
	assert_int(queue.size()).is_equal(0)
	assert_object(queue.advance(100.0)).is_null()


func test_cancelling_the_last_queued_unit_refunds_it() -> void:
	var side := _side(RIFLE_SQUAD.cost * 2)
	var queue := ProductionQueue.new()
	queue.enqueue(RIFLE_SQUAD, side)
	queue.enqueue(RIFLE_SQUAD, side)

	assert_bool(queue.cancel_last(side)).is_true()
	assert_bool(queue.cancel_last(side)).is_true()
	assert_bool(queue.cancel_last(side)).is_false()

	assert_int(side.supply).is_equal(RIFLE_SQUAD.cost * 2)


func test_refunding_everything_empties_the_queue() -> void:
	var side := _side(RIFLE_SQUAD.cost * 3)
	var queue := ProductionQueue.new()
	for i in 3:
		queue.enqueue(RIFLE_SQUAD, side)

	queue.refund_all(side)
	queue.refund_all(side)

	assert_int(side.supply).is_equal(RIFLE_SQUAD.cost * 3)
	assert_int(queue.size()).is_equal(0)


func test_cancelling_by_type_refunds_every_match_and_keeps_the_rest_in_order() -> void:
	var tank := UnitType.new()
	tank.cost = 50
	tank.build_time = 10.0
	var side := _side(RIFLE_SQUAD.cost * 2 + tank.cost * 2)
	var queue := ProductionQueue.new()
	for type: UnitType in [RIFLE_SQUAD, tank, RIFLE_SQUAD, tank]:
		queue.enqueue(type, side)
	queue.advance(1.0)

	assert_int(queue.cancel_where(func(type: UnitType) -> bool: return type == tank, side)).is_equal(2)

	assert_int(side.supply).is_equal(tank.cost * 2)
	assert_array(queue.types()).contains_exactly([RIFLE_SQUAD, RIFLE_SQUAD])
	assert_float(queue.progress).is_equal(1.0)  # the Unit in production carried on


func test_cancelling_the_unit_in_production_by_type_restarts_the_next() -> void:
	var tank := UnitType.new()
	tank.cost = 0
	tank.build_time = 10.0
	var side := _side(RIFLE_SQUAD.cost)
	var queue := ProductionQueue.new()
	queue.enqueue(tank, side)
	queue.enqueue(RIFLE_SQUAD, side)
	queue.advance(3.0)

	queue.cancel_where(func(type: UnitType) -> bool: return type == tank, side)

	assert_array(queue.types()).contains_exactly([RIFLE_SQUAD])
	assert_float(queue.progress).is_equal(0.0)
	assert_float(queue.fraction()).is_equal(0.0)


func test_the_queue_reports_how_far_its_front_unit_is() -> void:
	var side := _side(RIFLE_SQUAD.cost)
	var queue := ProductionQueue.new()
	assert_float(queue.fraction()).is_equal(0.0)
	queue.enqueue(RIFLE_SQUAD, side)

	queue.advance(RIFLE_SQUAD.build_time / 4.0)

	assert_float(queue.fraction()).is_equal_approx(0.25, 0.001)


# --- Placement --------------------------------------------------------------------------------

func test_a_footprint_snaps_to_the_vision_grid() -> void:
	var even := Placement.footprint_rect(Placement.snap(Vector3(41.3, 0, 128.9), Vector2i(4, 4)), Vector2i(4, 4))
	var odd := Placement.footprint_rect(Placement.snap(Vector3(41.3, 0, 128.9), Vector2i(5, 5)), Vector2i(5, 5))

	assert_object(even).is_equal(Rect2(38, 124, 8, 8))
	assert_object(odd).is_equal(Rect2(36, 124, 10, 10))


func test_a_seen_open_spot_within_the_build_radius_is_valid() -> void:
	var rect := Rect2(44, 124, 8, 8)

	assert_bool(Placement.is_valid(rect, [Vector3(40, 0, 128)], [], [], _vision(), [])).is_true()


func test_the_whole_footprint_must_lie_within_the_build_radius_of_an_own_structure() -> void:
	var own: Array[Vector3] = [Vector3(40, 0, 128)]
	# The far corner (78, 132) is 38.2 m from (40, 128) ...
	var inside := Rect2(70, 124, 8, 8)
	# ... and one cell further, (80, 132) is 40.2 m away.
	var outside := Rect2(72, 124, 8, 8)
	var vision := Vision.new()
	vision.update(PackedVector3Array([Vector3(70, 0, 128)]), PackedFloat32Array([30.0]))

	assert_float(Economy.BUILD_RADIUS).is_equal(40.0)
	assert_bool(Placement.is_valid(inside, own, [], [], vision, [])).is_true()
	assert_bool(Placement.is_valid(outside, own, [], [], vision, [])).is_false()
	assert_bool(Placement.is_valid(inside, [], [], [], vision, [])).is_false()


func test_a_footprint_may_not_overlap_a_structure_but_may_touch_one() -> void:
	var own: Array[Vector3] = [Vector3(40, 0, 128)]
	var structure := Rect2(36, 124, 8, 8)

	assert_bool(Placement.is_valid(Rect2(42, 124, 8, 8), own, [structure], [], _vision(), [])).is_false()
	assert_bool(Placement.is_valid(Rect2(44, 124, 8, 8), own, [structure], [], _vision(), [])).is_true()


func test_a_footprint_keeps_a_one_cell_gap_around_every_supply_cache() -> void:
	var own: Array[Vector3] = [Vector3(40, 0, 128)]
	var cache := Rect2(52, 124, 4, 4)

	assert_bool(Placement.is_valid(Rect2(44, 124, 8, 8), own, [], [cache], _vision(), [])).is_false()
	assert_bool(Placement.is_valid(Rect2(42, 124, 8, 8), own, [], [cache], _vision(), [])).is_true()


func test_every_cell_of_the_footprint_must_be_visible() -> void:
	var own: Array[Vector3] = [Vector3(70, 0, 128)]
	# The Vision disc ends at x 80; this footprint reaches x 82.
	assert_bool(Placement.is_valid(Rect2(74, 124, 8, 8), own, [], [], _vision(), [])).is_false()
	assert_bool(Placement.is_valid(Rect2(70, 124, 8, 8), own, [], [], _vision(), [])).is_true()


func test_an_enemy_unit_in_the_footprint_makes_it_invalid() -> void:
	var own: Array[Vector3] = [Vector3(40, 0, 128)]
	var rect := Rect2(44, 124, 8, 8)

	assert_bool(Placement.is_valid(rect, own, [], [], _vision(), [Vector3(48, 0, 128)])).is_false()
	assert_bool(Placement.is_valid(rect, own, [], [], _vision(), [Vector3(60, 0, 128)])).is_true()


func test_a_footprint_must_lie_on_the_map() -> void:
	var vision := Vision.new()
	vision.update(PackedVector3Array([Vector3(4, 0, 128)]), PackedFloat32Array([30.0]))

	assert_bool(Placement.is_valid(Rect2(-2, 124, 8, 8), [Vector3(10, 0, 128)], [], [], vision, [])).is_false()


func test_the_way_out_of_a_footprint_is_past_its_nearest_edge() -> void:
	var rect := Rect2(40, 120, 10, 10)

	assert_object(Placement.way_out(rect, Vector3(42, 0, 126), 1.0)).is_equal(Vector3(39, 0, 126))
	assert_object(Placement.way_out(rect, Vector3(45, 0, 128.5), 1.0)).is_equal(Vector3(45, 0, 131))


# --- Gathering --------------------------------------------------------------------------------

func test_the_next_cache_is_the_nearest_explored_non_empty_one_in_range() -> void:
	var near_empty := Cache.new(Vector3(42, 0, 128), 0)
	var far := Cache.new(Vector3(70, 0, 128))
	var near := Cache.new(Vector3(50, 0, 128))
	var unexplored := Cache.new(Vector3(30, 0, 200))

	assert_object(Economy.next_cache(Vector3(40, 0, 128), [near_empty, far, near, unexplored], _vision())).is_same(near)
	assert_object(Economy.next_cache(Vector3(40, 0, 128), [near_empty, far, unexplored], _vision())).is_same(far)
	assert_object(Economy.next_cache(Vector3(40, 0, 128), [near_empty, unexplored], _vision())).is_null()


func test_the_next_cache_must_be_within_the_retarget_range() -> void:
	var vision := Vision.new()
	vision.update(PackedVector3Array([Vector3(128, 0, 128)]), PackedFloat32Array([200.0]))
	var beyond := Cache.new(Vector3(40 + Economy.CACHE_RETARGET_RANGE + 1, 0, 128))

	assert_object(Economy.next_cache(Vector3(40, 0, 128), [beyond], vision)).is_null()


func test_the_nearest_point_of_a_footprint_is_on_its_edge_facing_the_caller() -> void:
	var rect := Rect2(36, 124, 8, 8)

	assert_object(Economy.nearest_point(rect, Vector3(50, 0, 126))).is_equal(Vector3(44, 0, 126))
	assert_object(Economy.nearest_point(rect, Vector3(30, 0, 120))).is_equal(Vector3(36, 0, 124))
