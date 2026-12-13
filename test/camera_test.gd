extends GdUnitTestSuite

const SKIRMISH := "res://skirmish/skirmish.tscn"


func _camera(runner: GdUnitSceneRunner) -> RtsCamera:
	var camera: RtsCamera = runner.find_child("Camera")
	camera.edge_pan_enabled = false  # the headless mouse sits at a window corner
	return camera


func test_focus_set_off_the_map_is_clamped_to_its_edge() -> void:
	var camera := _camera(scene_runner(SKIRMISH))

	camera.focus = Vector3(-50, 0, 300)

	assert_vector(camera.focus).is_equal(Vector3(0, 0, 256))


func test_panning_past_the_edge_stops_at_the_edge() -> void:
	var runner := scene_runner(SKIRMISH)
	var camera := _camera(runner)
	camera.focus = Vector3(250, 0, 128)

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(60)

	assert_vector(camera.focus).is_equal(Vector3(256, 0, 128))
