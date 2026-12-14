extends GdUnitTestSuite
## Vision grid rules (issue #15, ADR-0003), headless and without a scene.


func _update(vision: Vision, centres: Array[Vector3], radius: float) -> void:
	var radii := PackedFloat32Array()
	radii.resize(centres.size())
	radii.fill(radius)
	vision.update(PackedVector3Array(centres), radii)


func test_a_new_grid_is_all_shroud() -> void:
	var vision := Vision.new()

	assert_int(vision.state_at(Vector3(40, 0, 128))).is_equal(Vision.SHROUD)
	assert_int(vision.state_at(Vector3(0, 0, 0))).is_equal(Vision.SHROUD)
	assert_int(vision.state_at(Vector3(255, 0, 255))).is_equal(Vision.SHROUD)


func test_an_eye_makes_its_disc_visible_and_nothing_beyond() -> void:
	var vision := Vision.new()

	_update(vision, [Vector3(40, 0, 128)], 10.0)

	assert_bool(vision.sees(Vector3(40, 0, 128))).is_true()
	assert_bool(vision.sees(Vector3(48, 0, 128))).is_true()
	assert_bool(vision.sees(Vector3(40, 0, 120))).is_true()
	assert_bool(vision.sees(Vector3(46, 0, 134))).is_true()  # 8.5 m on the diagonal
	assert_int(vision.state_at(Vector3(53, 0, 128))).is_equal(Vision.SHROUD)
	assert_int(vision.state_at(Vector3(49, 0, 137))).is_equal(Vision.SHROUD)  # 12.7 m on the diagonal


func test_ground_left_behind_turns_to_fog() -> void:
	var vision := Vision.new()
	_update(vision, [Vector3(40, 0, 128)], 10.0)

	_update(vision, [Vector3(100, 0, 128)], 10.0)

	assert_int(vision.state_at(Vector3(40, 0, 128))).is_equal(Vision.FOG)
	assert_bool(vision.sees(Vector3(40, 0, 128))).is_false()
	assert_bool(vision.sees(Vector3(100, 0, 128))).is_true()


func test_fog_never_returns_to_shroud() -> void:
	var vision := Vision.new()
	_update(vision, [Vector3(40, 0, 128)], 10.0)

	for i in 3:
		_update(vision, [], 10.0)

	assert_int(vision.state_at(Vector3(40, 0, 128))).is_equal(Vision.FOG)


func test_a_point_is_seen_when_the_centre_of_its_cell_is() -> void:
	var vision := Vision.new()
	# The cell spanning x 40..42 has its centre at x 41, exactly 10 m from the eye.
	_update(vision, [Vector3(31, 0, 129)], 10.0)

	assert_bool(vision.sees(Vector3(41.9, 0, 129))).is_true()  # 10.9 m away, same cell
	assert_bool(vision.sees(Vector3(42.1, 0, 129))).is_false()  # next cell, centre 12 m away


func test_a_disc_over_the_map_edge_is_cut_at_the_edge() -> void:
	var vision := Vision.new()

	_update(vision, [Vector3(1, 0, 255)], 10.0)

	assert_bool(vision.sees(Vector3(0, 0, 256))).is_true()  # the corner itself lies in the last cell
	assert_bool(vision.sees(Vector3(9, 0, 255))).is_true()
	assert_int(vision.state_at(Vector3(255, 0, 0))).is_equal(Vision.SHROUD)


func test_off_the_map_is_never_seen() -> void:
	var vision := Vision.new()
	_update(vision, [Vector3(1, 0, 128)], 10.0)

	assert_int(vision.state_at(Vector3(-5, 0, 128))).is_equal(Vision.SHROUD)
	assert_bool(vision.sees(Vector3(-5, 0, 128))).is_false()


func test_a_footprint_is_seen_when_any_of_its_cells_is() -> void:
	var vision := Vision.new()
	# The disc reaches x 50 at most; the footprint spans x 48..56, so only its west column is Visible.
	_update(vision, [Vector3(40, 0, 128)], 10.0)

	assert_bool(vision.sees_any(Rect2(48, 124, 8, 8))).is_true()
	assert_bool(vision.sees_all(Rect2(48, 124, 8, 8))).is_false()
	assert_bool(vision.sees_any(Rect2(54, 124, 8, 8))).is_false()


func test_a_footprint_is_wholly_seen_when_every_cell_is() -> void:
	var vision := Vision.new()
	_update(vision, [Vector3(40, 0, 128)], 10.0)

	assert_bool(vision.sees_all(Rect2(36, 124, 8, 8))).is_true()
	assert_bool(vision.sees_all(Rect2(36, 124, 18, 8))).is_false()


func test_a_footprint_without_extent_is_seen_by_its_centre_cell() -> void:
	var vision := Vision.new()
	_update(vision, [Vector3(40, 0, 128)], 10.0)

	assert_bool(vision.sees_any(Rect2(48, 128, 0, 0))).is_true()
	assert_bool(vision.sees_any(Rect2(53, 128, 0, 0))).is_false()
