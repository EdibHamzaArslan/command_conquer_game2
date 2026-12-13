extends GdUnitTestSuite
## Each Side's Vision in a running Skirmish, and the fog of war drawn for the human Side (issue #15).

const SKIRMISH := "res://skirmish/skirmish.tscn"
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
## One Vision update per Side every 12 physics ticks (5 Hz at 60 Hz).
const UPDATE_TICKS := 12


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func test_a_side_sees_around_its_own_units() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))

	await _ticks(UPDATE_TICKS + 1)

	assert_bool(skirmish.blue.vision.sees(Vector3(40, 0, 128))).is_true()
	assert_bool(skirmish.blue.vision.sees(Vector3(40 + RIFLE_SQUAD.vision_range - 2, 0, 128))).is_true()
	assert_bool(skirmish.blue.vision.sees(Vector3(40 + RIFLE_SQUAD.vision_range + 3, 0, 128))).is_false()
	assert_bool(skirmish.red.vision.sees(Vector3(40, 0, 128))).is_false()


func test_the_sides_update_their_vision_on_different_ticks() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var blue_at := Vector3(40, 0, 128)
	var red_at := Vector3(216, 0, 128)
	skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, blue_at)
	skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, red_at)

	var blue_tick := -1
	var red_tick := -1
	for tick in UPDATE_TICKS * 2:
		await get_tree().physics_frame
		if blue_tick < 0 and skirmish.blue.vision.sees(blue_at):
			blue_tick = tick
		if red_tick < 0 and skirmish.red.vision.sees(red_at):
			red_tick = tick

	assert_int(blue_tick).is_not_equal(-1)
	assert_int(red_tick).is_not_equal(-1)
	assert_int(blue_tick).is_not_equal(red_tick)


func test_enemy_units_show_only_while_the_human_side_sees_them() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var near := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(48, 0, 128))
	var far := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(200, 0, 128))

	await _ticks(UPDATE_TICKS * 2)

	assert_bool(near.get_node("View").visible).is_true()
	assert_bool(far.get_node("View").visible).is_false()


func test_an_enemy_unit_spawned_out_of_sight_is_never_drawn() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()

	var far := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(200, 0, 128))

	assert_bool(far.get_node("View").visible).is_false()


func test_own_units_are_always_drawn() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	var own := skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))

	await _ticks(UPDATE_TICKS * 2)

	assert_bool(own.get_node("View").visible).is_true()


# The dummy renderer of a headless run drops texture uploads and can't read globals back, so
# this checks the wiring only. The drawn fog is checked by eye in a windowed run.
func test_the_human_sides_vision_is_drawn_through_the_fog_tex_global() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()

	assert_array(RenderingServer.global_shader_parameter_get_list()).contains([&"fog_tex"])
	assert_int(skirmish.fog.get_width()).is_equal(Vision.CELLS)
	assert_int(skirmish.fog.get_height()).is_equal(Vision.CELLS)


func test_an_enemy_unit_is_drawn_exactly_while_the_human_side_sees_it() -> void:
	var runner := scene_runner(SKIRMISH)
	var skirmish: Skirmish = runner.scene()
	skirmish.spawn_unit(skirmish.blue, RIFLE_SQUAD, Vector3(40, 0, 128))
	var red := skirmish.spawn_unit(skirmish.red, RIFLE_SQUAD, Vector3(40 + RIFLE_SQUAD.vision_range + 6, 0, 128))
	await _ticks(UPDATE_TICKS + 1)

	skirmish.red.order_move([red], Vector3(44, 0, 128))
	for tick in 120:
		await get_tree().physics_frame
		assert_bool(red.get_node("View").visible) \
				.override_failure_message("tick %d: drawn state and sees() disagree" % tick) \
				.is_equal(skirmish.blue.vision.sees(red.global_position))
