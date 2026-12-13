extends GdUnitTestSuite

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")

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
	camera.focus = Vector3(40, 0, 128)
	human = runner.find_child("HumanInput")


## Where `unit` appears on screen.
func screen_of(unit: Unit) -> Vector2:
	return camera.unproject_position(unit.global_position)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	runner.simulate_mouse_move(at)
	runner.simulate_mouse_button_press(button)
	runner.simulate_mouse_button_release(button)
	await runner.await_input_processed()


func test_clicking_a_unit_selects_it() -> void:
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var other := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(46, 0, 128))
	await runner.simulate_frames(2)

	await click(screen_of(unit))

	assert_array(human.selection).contains_exactly([unit])


func drag(from: Vector2, to: Vector2) -> void:
	runner.simulate_mouse_move(from)
	runner.simulate_mouse_button_press(MOUSE_BUTTON_LEFT)
	runner.simulate_mouse_move(to)
	runner.simulate_mouse_button_release(MOUSE_BUTTON_LEFT)
	await runner.await_input_processed()


func test_box_drag_selects_the_units_inside_the_box() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(42, 0, 128))
	var outside := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(52, 0, 128))
	await runner.simulate_frames(2)

	await drag(screen_of(a) - Vector2(20, 20), screen_of(b) + Vector2(20, 20))

	assert_array(human.selection).contains_exactly_in_any_order([a, b])


func test_right_click_on_the_ground_moves_the_selection_there() -> void:
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var target := Vector3(44, 0, 122)
	await runner.simulate_frames(2)
	await click(screen_of(unit))

	await click(camera.unproject_position(target), MOUSE_BUTTON_RIGHT)
	for i in 120:
		await get_tree().physics_frame

	var arrived := Vector2(unit.global_position.x, unit.global_position.z)
	assert_float(arrived.distance_to(Vector2(target.x, target.z))).is_less(1.0)


func test_shift_click_toggles_a_unit_in_and_out_of_the_selection() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(42, 0, 128))
	await runner.simulate_frames(2)
	await click(screen_of(a))

	runner.simulate_key_press(KEY_SHIFT)
	await click(screen_of(b))
	assert_array(human.selection).contains_exactly_in_any_order([a, b])

	await click(screen_of(a))
	assert_array(human.selection).contains_exactly([b])


func test_shift_drag_adds_to_the_selection() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(48, 0, 128))
	await runner.simulate_frames(2)
	await click(screen_of(a))

	runner.simulate_key_press(KEY_SHIFT)
	await drag(screen_of(b) - Vector2(20, 20), screen_of(b) + Vector2(20, 20))

	assert_array(human.selection).contains_exactly_in_any_order([a, b])


func test_escape_clears_the_selection() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	await runner.simulate_frames(2)
	await click(screen_of(a))

	runner.simulate_key_pressed(KEY_ESCAPE)
	await runner.await_input_processed()

	assert_array(human.selection).is_empty()



## Taps a key with exactly the given modifiers held. The runner's own key helpers carry
## modifiers over into every later event, so these tests send keys straight to Input.
func tap(keycode: Key, ctrl := false, shift := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	await runner.await_input_processed()


## Shift-clicks at `at`, sent straight to Input for the same reason as `tap`.
func shift_click(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = pressed
		event.shift_pressed = true
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	await runner.await_input_processed()


## Selects exactly `units` with a box drag around them (no other Unit may sit in between).
func select(units: Array[Unit]) -> void:
	await runner.simulate_frames(2)
	var box := Rect2(screen_of(units[0]), Vector2.ZERO)
	for unit in units:
		box = box.expand(screen_of(unit))
	await drag(box.position - Vector2(20, 20), box.end + Vector2(20, 20))


func test_ctrl_number_saves_the_selection_and_number_recalls_it() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	await select([a, b])

	await tap(KEY_1, true)
	await tap(KEY_ESCAPE)
	await tap(KEY_1)

	assert_array(human.selection).contains_exactly_in_any_order([a, b])


func test_shift_number_adds_the_selection_to_the_group() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	await select([a])
	await tap(KEY_2, true)

	await select([a, b])
	await tap(KEY_2, false, true)
	await tap(KEY_ESCAPE)
	await tap(KEY_2)

	assert_array(human.selection).contains_exactly_in_any_order([a, b])


func test_changing_a_recalled_selection_leaves_the_group_alone() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	await select([a])
	await tap(KEY_3, true)
	await tap(KEY_3)

	await shift_click(screen_of(b))
	assert_array(human.selection).contains_exactly_in_any_order([a, b])
	await tap(KEY_ESCAPE)
	await tap(KEY_3)

	assert_array(human.selection).contains_exactly([a])


func test_recalling_an_empty_group_keeps_the_selection() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	await select([a])

	await tap(KEY_4)

	assert_array(human.selection).contains_exactly([a])


func test_a_group_forgets_its_destroyed_units() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	await select([a, b])
	await tap(KEY_5, true)
	await tap(KEY_ESCAPE)

	b.free()
	await tap(KEY_5)
	await runner.simulate_frames(1)  # the selection rings redraw without touching the freed Unit

	assert_array(human.selection).contains_exactly([a])


func test_double_tapping_a_group_centres_the_camera_on_it() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 132))
	await select([a, b])
	await tap(KEY_6, true)
	camera.focus = Vector3(120, 0, 60)

	await tap(KEY_6)
	assert_vector(camera.focus).is_equal(Vector3(120, 0, 60))  # one tap only selects
	await tap(KEY_6)

	assert_vector(camera.focus).is_equal_approx(Vector3(41, 0, 130), Vector3(0.01, 0.01, 0.01))


func test_slow_taps_do_not_centre_the_camera() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	await select([a])
	await tap(KEY_7, true)
	camera.focus = Vector3(120, 0, 60)

	await tap(KEY_7)
	await await_millis(500)
	await tap(KEY_7)

	assert_vector(camera.focus).is_equal(Vector3(120, 0, 60))


## Waits until the human Side's Vision has updated around its Units (every 12 physics ticks).
func vision_updated() -> void:
	for i in 120:
		if skirmish.human.vision.sees(skirmish.units[0].global_position):
			return
		await get_tree().physics_frame


func test_right_click_on_a_seen_enemy_orders_an_attack() -> void:
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var enemy := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(60, 0, 128))
	await vision_updated()
	assert_bool(skirmish.human.vision.sees(enemy.global_position)).is_true()
	await click(screen_of(unit))

	await click(screen_of(enemy), MOUSE_BUTTON_RIGHT)

	assert_int(unit.order).is_equal(Unit.Order.ATTACK)
	assert_object(unit.target).is_same(enemy)


func test_right_click_on_an_unseen_enemy_moves_there() -> void:
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var enemy := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(40 + RIFLE_SQUAD.vision_range + 6, 0, 128))
	await vision_updated()
	assert_bool(skirmish.human.vision.sees(unit.global_position)).is_true()  # Vision did update
	assert_bool(skirmish.human.vision.sees(enemy.global_position)).is_false()
	await click(screen_of(unit))

	await click(screen_of(enemy), MOUSE_BUTTON_RIGHT)

	assert_int(unit.order).is_equal(Unit.Order.MOVE)


func test_ctrl_right_click_on_the_ground_orders_an_attack_move() -> void:
	var unit := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	await runner.simulate_frames(2)
	await click(screen_of(unit))

	runner.simulate_key_press(KEY_CTRL)
	await click(camera.unproject_position(Vector3(46, 0, 122)), MOUSE_BUTTON_RIGHT)
	runner.simulate_key_release(KEY_CTRL)

	assert_int(unit.order).is_equal(Unit.Order.ATTACK_MOVE)


func test_a_unit_that_dies_drops_out_of_the_selection() -> void:
	var a := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(38, 0, 128))
	var b := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(44, 0, 128))
	await select([a, b])

	b.take_hit(1000.0, null)
	await click(camera.unproject_position(Vector3(40, 0, 120)), MOUSE_BUTTON_RIGHT)

	assert_array(human.selection).contains_exactly([a])
	assert_int(a.order).is_equal(Unit.Order.MOVE)
