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
