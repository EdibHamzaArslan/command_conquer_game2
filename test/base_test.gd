extends GdUnitTestSuite
## Building, placing, producing and gathering in a running Skirmish (issues #3, #4, #10).

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
const COMMAND_POST := preload("res://structures/types/command_post.tres")
const DEPOT := preload("res://structures/types/supply_depot.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
const VEHICLE_FACTORY := preload("res://structures/types/vehicle_factory.tres")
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


## A fast truck, so a test trip takes a second or two.
func _truck() -> UnitType:
	var type := UnitType.new()
	type.display_name = "Test truck"
	type.speed = 12.0
	type.radius = 0.7
	type.vision_range = 16.0
	type.gathers = true
	return type


## A depot that builds in a moment and brings out a fast truck.
func _depot() -> StructureType:
	var type := StructureType.new()
	type.display_name = "Test depot"
	type.footprint = Vector2i(4, 4)
	type.cost = 600
	type.build_time = 0.1
	type.is_depot = true
	type.free_unit = _truck()
	return type


## Blue's Command Post at (40, 128) and `supply` in hand, with its Vision up.
func _blue_base(supply := 5000) -> Structure:
	var post := skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	skirmish.blue.supply = supply
	await _ticks(UPDATE_TICKS + 1)
	return post


func _build_ready(type: StructureType) -> void:
	assert_bool(skirmish.blue.order_build(type)).is_true()
	assert_bool(await _tick_until(func(): return skirmish.blue.build_menu.state == BuildMenu.State.READY, int(type.build_time * 60) + 10)).is_true()


func _trucks() -> Array:
	return skirmish.units.filter(func(unit: Unit) -> bool: return unit.type.gathers)


func test_the_starting_kit_is_a_command_post_and_supply_per_side() -> void:
	skirmish.set_up_bases()

	assert_int(skirmish.structures.size()).is_equal(2)
	assert_int(skirmish.blue.supply).is_equal(Economy.STARTING_SUPPLY)
	assert_int(skirmish.red.supply).is_equal(Economy.STARTING_SUPPLY)
	assert_array(skirmish.units).is_empty()
	assert_int(skirmish.caches.size()).is_equal(Map.CACHES.size())


func test_a_side_builds_then_places_a_depot_which_brings_out_a_free_truck() -> void:
	await _blue_base(1000)
	var depot := _depot()
	await _build_ready(depot)
	assert_int(skirmish.blue.supply).is_equal(1000 - depot.cost)

	var placed := skirmish.blue.order_place(Vector3(52, 0, 128))

	assert_object(placed).is_not_null()
	assert_int(skirmish.structures.size()).is_equal(2)
	assert_int(skirmish.blue.build_menu.state).is_equal(BuildMenu.State.IDLE)
	assert_int(_trucks().size()).is_equal(1)
	assert_int(skirmish.blue.supply).is_equal(1000 - depot.cost)


func test_placing_on_a_bad_spot_is_refused_and_keeps_the_structure_ready() -> void:
	await _blue_base()
	await _build_ready(_depot())

	assert_object(skirmish.blue.order_place(Vector3(40, 0, 128))).is_null()  # on the Command Post
	assert_object(skirmish.blue.order_place(Vector3(76, 0, 128))).is_null()  # beyond the Build radius
	assert_object(skirmish.blue.order_place(Vector3(40, 0, 100))).is_null()  # not all seen
	assert_int(skirmish.blue.build_menu.state).is_equal(BuildMenu.State.READY)
	assert_int(skirmish.structures.size()).is_equal(1)


func test_nothing_can_be_built_without_a_command_post() -> void:
	skirmish.blue.supply = 5000

	assert_bool(skirmish.blue.order_build(_depot())).is_false()
	assert_int(skirmish.blue.supply).is_equal(5000)


func test_losing_the_command_post_refunds_and_locks_the_build_menu() -> void:
	var post := await _blue_base(1000)
	assert_bool(skirmish.blue.order_build(DEPOT)).is_true()

	post.take_hit(1e9, null)

	assert_int(skirmish.blue.supply).is_equal(1000)
	assert_int(skirmish.blue.build_menu.state).is_equal(BuildMenu.State.IDLE)
	assert_bool(skirmish.blue.order_build(DEPOT)).is_false()


func test_a_structure_needs_its_prerequisite() -> void:
	await _blue_base()
	assert_bool(skirmish.blue.order_build(VEHICLE_FACTORY)).is_false()

	skirmish.spawn_structure(skirmish.blue, DEPOT, Vector3(52, 0, 128))

	assert_bool(skirmish.blue.order_build(VEHICLE_FACTORY)).is_true()


func test_a_friendly_unit_on_the_footprint_steps_off_it_when_placed() -> void:
	await _blue_base()
	var depot := _depot()
	depot.free_unit = null
	var rifle := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(52, 0, 128))
	await _build_ready(depot)

	var placed := skirmish.blue.order_place(Vector3(52, 0, 128))

	assert_object(placed).is_not_null()
	assert_bool(placed.rect().has_point(Vector2(rifle.global_position.x, rifle.global_position.z))).is_false()


func test_an_enemy_unit_on_the_footprint_blocks_placing() -> void:
	await _blue_base()
	skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(52, 0, 128))
	await _build_ready(_depot())

	assert_object(skirmish.blue.order_place(Vector3(52, 0, 128))).is_null()


func test_a_truck_shuttles_supply_from_a_cache_to_the_depot() -> void:
	await _blue_base(1000)
	skirmish.spawn_cache(Vector3(52, 0, 142), 1000)
	await _build_ready(_depot())
	skirmish.blue.order_place(Vector3(52, 0, 128))
	var before := skirmish.blue.supply

	assert_bool(await _tick_until(func(): return skirmish.blue.supply == before + Economy.TRUCK_LOAD, 600)).is_true()
	assert_bool(await _tick_until(func(): return skirmish.blue.supply == before + 2 * Economy.TRUCK_LOAD, 600)).is_true()


func test_a_cache_runs_dry_is_removed_and_the_truck_moves_on_to_the_next() -> void:
	await _blue_base(1000)
	var small := skirmish.spawn_cache(Vector3(52, 0, 142), Economy.TRUCK_LOAD / 2)
	var next := skirmish.spawn_cache(Vector3(64, 0, 142), 1000)
	await _build_ready(_depot())
	skirmish.blue.order_place(Vector3(52, 0, 128))
	var before := skirmish.blue.supply

	var dry: WeakRef = weakref(small)
	assert_bool(await _tick_until(func(): return dry.get_ref() == null, 600)).is_true()
	assert_int(skirmish.caches.size()).is_equal(Map.CACHES.size() + 1)
	# The half load from the dry cache is topped up at the next before the trip home.
	assert_bool(await _tick_until(func(): return skirmish.blue.supply == before + Economy.TRUCK_LOAD, 900)).is_true()
	assert_int(next.supply).is_equal(1000 - Economy.TRUCK_LOAD / 2)


func test_a_truck_with_no_cache_in_range_goes_idle() -> void:
	await _blue_base(1000)
	await _build_ready(_depot())
	skirmish.blue.order_place(Vector3(52, 0, 128))

	var truck: Unit = _trucks()[0]
	assert_bool(await _tick_until(func(): return truck.order == Unit.Order.IDLE, 30)).is_true()


func test_a_cache_under_shroud_cannot_be_gathered() -> void:
	await _blue_base(1000)
	var hidden := skirmish.spawn_cache(Vector3(200, 0, 40), 1000)
	var seen := skirmish.spawn_cache(Vector3(52, 0, 142), 1000)
	var truck := skirmish.spawn_unit(skirmish.blue, _truck(), Vector3(44, 0, 140))
	await _ticks(UPDATE_TICKS + 1)

	assert_bool(skirmish.blue.order_gather([truck], hidden)).is_false()
	assert_bool(skirmish.blue.order_gather([truck], seen)).is_true()
	assert_bool(skirmish.blue.order_gather([skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 136))], seen)).is_false()


func test_a_truck_carries_its_load_to_the_next_depot_when_its_own_is_destroyed() -> void:
	await _blue_base(5000)
	var cache := skirmish.spawn_cache(Vector3(52, 0, 142), 1000)
	var near := skirmish.spawn_structure(skirmish.blue, DEPOT, Vector3(52, 0, 128))
	skirmish.spawn_structure(skirmish.blue, DEPOT, Vector3(40, 0, 152))
	var truck := skirmish.spawn_unit(skirmish.blue, _truck(), Vector3(56, 0, 140))
	await _ticks(2)
	assert_bool(skirmish.blue.order_gather([truck], cache)).is_true()
	assert_bool(await _tick_until(func(): return truck.cargo == Economy.TRUCK_LOAD, 600)).is_true()
	var before := skirmish.blue.supply

	near.take_hit(1e9, null)

	var ok := await _tick_until(func(): return skirmish.blue.supply == before + Economy.TRUCK_LOAD, 600)
	assert_bool(ok).is_true()


func test_a_destroyed_truck_loses_its_load() -> void:
	await _blue_base(1000)
	var cache := skirmish.spawn_cache(Vector3(52, 0, 142), 1000)
	var truck := skirmish.spawn_unit(skirmish.blue, _truck(), Vector3(56, 0, 140))
	await _ticks(2)
	skirmish.blue.order_gather([truck], cache)
	assert_bool(await _tick_until(func(): return truck.cargo == Economy.TRUCK_LOAD, 600)).is_true()

	truck.take_hit(1e9, null)
	await _ticks(2)

	assert_int(skirmish.blue.supply).is_equal(1000)


func test_a_producer_brings_out_the_units_it_was_paid_for() -> void:
	await _blue_base(1000)
	var fast := UnitType.new()
	fast.cost = 100
	fast.build_time = 0.2
	var producer_type := StructureType.new()
	producer_type.produces = [fast]
	var producer := skirmish.spawn_structure(skirmish.blue, producer_type, Vector3(52, 0, 128))

	assert_bool(skirmish.blue.order_produce(producer, fast)).is_true()
	assert_bool(skirmish.blue.order_produce(producer, RIFLE_SQUAD)).is_false()  # not its Unit
	assert_int(skirmish.blue.supply).is_equal(900)

	assert_bool(await _tick_until(func(): return skirmish.units.size() == 1, 60)).is_true()
	var unit: Unit = skirmish.units[0]
	assert_object(unit.type).is_same(fast)
	assert_bool(producer.rect().has_point(Vector2(unit.global_position.x, unit.global_position.z))).is_false()


func test_a_destroyed_producer_refunds_its_queue() -> void:
	await _blue_base(1000)
	var barracks := skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(52, 0, 128))
	skirmish.blue.order_produce(barracks, RIFLE_SQUAD)
	skirmish.blue.order_produce(barracks, RIFLE_SQUAD)
	assert_int(skirmish.blue.supply).is_equal(1000 - 2 * RIFLE_SQUAD.cost)

	barracks.take_hit(1e9, null)

	assert_int(skirmish.blue.supply).is_equal(1000)
	assert_bool(skirmish.blue.order_produce(barracks, RIFLE_SQUAD)).is_false()
