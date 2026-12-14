extends GdUnitTestSuite
## The human's hands on Structures (issues #4, #5, #10): placement mode, right-clicks on enemy
## Structures and on caches, and selecting an own Structure for its queue or turret Orders.

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
const TRUCK := preload("res://units/types/supply_truck.tres")
const COMMAND_POST := preload("res://structures/types/command_post.tres")
const DEPOT := preload("res://structures/types/supply_depot.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
const DEFENCE_TURRET := preload("res://structures/types/defence_turret.tres")
## One Vision update per Side every 12 physics ticks.
const UPDATE_TICKS := 12

var runner: GdUnitSceneRunner
var skirmish: Skirmish
var camera: RtsCamera
var human: HumanInput


func before_test() -> void:
	get_tree().root.size = Vector2i(1280, 720)  # headless windows default to 64 x 64
	runner = scene_runner(SKIRMISH)
	skirmish = runner.scene()
	camera = runner.find_child("Camera")
	camera.edge_pan_enabled = false  # the headless mouse sits at a window corner
	camera.focus = Vector3(50, 0, 128)
	human = runner.find_child("HumanInput")


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	runner.simulate_mouse_move(at)
	runner.simulate_mouse_button_press(button)
	runner.simulate_mouse_button_release(button)
	await runner.await_input_processed()


## A Blue Command Post at (40, 128) with a Supply Depot Ready in the Build menu.
func _depot_ready() -> void:
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	skirmish.blue.supply = 5000
	assert_bool(skirmish.blue.order_build(DEPOT)).is_true()
	skirmish.blue.build_menu.advance(DEPOT.build_time)
	await _ticks(UPDATE_TICKS + 1)


func test_a_left_click_in_placement_mode_places_the_ready_structure() -> void:
	await _depot_ready()
	human.begin_placement()

	await click(camera.unproject_position(Vector3(56, 0, 128)))

	assert_bool(human.placing).is_false()
	assert_int(skirmish.blue.build_menu.state).is_equal(BuildMenu.State.IDLE)
	assert_int(skirmish.structures.filter(func(s: Structure) -> bool: return s.type == DEPOT).size()).is_equal(1)


func test_a_click_on_an_invalid_spot_places_nothing_and_stays_in_placement_mode() -> void:
	await _depot_ready()
	human.begin_placement()

	await click(camera.unproject_position(Vector3(40, 0, 128)))  # on the Command Post

	assert_bool(human.placing).is_true()
	assert_int(skirmish.blue.build_menu.state).is_equal(BuildMenu.State.READY)


func test_right_click_leaves_placement_mode_and_the_structure_stays_ready() -> void:
	await _depot_ready()
	human.begin_placement()

	await click(camera.unproject_position(Vector3(56, 0, 128)), MOUSE_BUTTON_RIGHT)

	assert_bool(human.placing).is_false()
	assert_int(skirmish.blue.build_menu.state).is_equal(BuildMenu.State.READY)


func test_right_click_on_a_seen_enemy_structure_attacks_it() -> void:
	var blue := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	var red := skirmish.spawn_structure(skirmish.red, DEPOT, Vector3(58, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	await click(camera.unproject_position(blue.global_position))

	await click(camera.unproject_position(Vector3(58, 0, 126)), MOUSE_BUTTON_RIGHT)

	assert_int(blue.order).is_equal(Unit.Order.ATTACK)
	assert_object(blue.target).is_same(red)


func test_right_click_with_trucks_on_a_cache_gathers_from_it() -> void:
	var cache := skirmish.spawn_cache(Vector3(56, 0, 128), 500)
	var truck := skirmish.spawn_unit(skirmish.blue, TRUCK, Vector3(46, 0, 128))
	await _ticks(UPDATE_TICKS + 1)
	await click(camera.unproject_position(truck.global_position))

	await click(camera.unproject_position(cache.global_position), MOUSE_BUTTON_RIGHT)

	assert_int(truck.order).is_equal(Unit.Order.GATHER)


func test_a_left_click_on_an_own_producer_shows_its_queue_and_cancel_refunds_the_last_unit() -> void:
	skirmish.spawn_structure(skirmish.blue, COMMAND_POST, Vector3(40, 0, 128))
	var barracks := skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(56, 0, 128))
	skirmish.blue.supply = RIFLE_SQUAD.cost * 2
	skirmish.blue.order_produce(barracks, RIFLE_SQUAD)
	skirmish.blue.order_produce(barracks, RIFLE_SQUAD)
	await _ticks(2)

	await click(camera.unproject_position(barracks.global_position))
	await _ticks(1)

	assert_object(human.selected_structure).is_same(barracks)
	assert_str(human.panel.selected_label.text).contains("Barracks").contains("Rifle Squad")
	human.panel.cancel_unit.pressed.emit()
	assert_int(barracks.queue.size()).is_equal(1)
	assert_int(skirmish.blue.supply).is_equal(RIFLE_SQUAD.cost)


func test_selecting_a_unit_clears_the_selected_structure() -> void:
	var barracks := skirmish.spawn_structure(skirmish.blue, BARRACKS, Vector3(56, 0, 128))
	var squad := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(46, 0, 140))
	await _ticks(2)
	await click(camera.unproject_position(barracks.global_position))
	assert_object(human.selected_structure).is_same(barracks)

	await click(camera.unproject_position(squad.global_position))

	assert_object(human.selected_structure).is_null()
	assert_array(human.selection).contains_exactly([squad])


func test_a_right_click_on_a_seen_enemy_with_the_turret_selected_orders_it_to_attack() -> void:
	var turret := skirmish.spawn_structure(skirmish.blue, DEFENCE_TURRET, Vector3(44, 0, 128))
	var target := UnitType.new()
	target.max_hp = 1000.0
	target.vision_range = 1.0
	var near := skirmish.spawn_unit(skirmish.red, target, Vector3(52, 0, 128))
	var farther := skirmish.spawn_unit(skirmish.red, target, Vector3(60, 0, 132))
	await _ticks(UPDATE_TICKS + 1)
	await click(camera.unproject_position(turret.global_position))
	assert_object(human.selected_structure).is_same(turret)

	await click(camera.unproject_position(farther.global_position), MOUSE_BUTTON_RIGHT)

	assert_object(turret.target).is_same(farther)  # left alone, it would have picked the nearer
	assert_bool(near.is_alive()).is_true()
