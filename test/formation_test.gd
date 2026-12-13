extends GdUnitTestSuite
## Formation: the grid a shared move ends in (issue #11). Pure rules, no scene.

const RIFLE_RADIUS := 0.6
## 2 x radius + gap for a Rifle Squad, matching the prototype the user played.
const RIFLE_SPACING := 1.8


func assert_near(actual: Vector3, expected: Vector3) -> void:
	assert_float(actual.distance_to(expected)).override_failure_message(
		"expected %s, got %s" % [expected, actual]).is_less(0.01)


func test_one_unit_goes_to_the_target() -> void:
	var slots := Formation.slots([Vector3(40, 0, 128)], RIFLE_RADIUS, Vector3(60, 0, 100))

	assert_int(slots.size()).is_equal(1)
	assert_near(slots[0], Vector3(60, 0, 100))


func test_four_units_form_a_two_by_two_grid_facing_the_travel_direction() -> void:
	# Moving north (-z): the front row sits on the target line, the second row behind it (south).
	var starts: Array[Vector3] = [Vector3(39, 0, 127), Vector3(41, 0, 127), Vector3(39, 0, 129), Vector3(41, 0, 129)]

	var slots := Formation.slots(starts, RIFLE_RADIUS, Vector3(40, 0, 100))

	var half := RIFLE_SPACING / 2.0
	assert_near(slots[0], Vector3(40 - half, 0, 100))
	assert_near(slots[1], Vector3(40 + half, 0, 100))
	assert_near(slots[2], Vector3(40 - half, 0, 100 + RIFLE_SPACING))
	assert_near(slots[3], Vector3(40 + half, 0, 100 + RIFLE_SPACING))


func test_the_front_most_units_take_the_front_row() -> void:
	# Moving east (+x): the two Units furthest east lead, whatever their order in the list.
	var starts: Array[Vector3] = [Vector3(30, 0, 128), Vector3(34, 0, 128), Vector3(31, 0, 130), Vector3(35, 0, 130)]

	var slots := Formation.slots(starts, RIFLE_RADIUS, Vector3(80, 0, 129))

	for front in [1, 3]:
		assert_float(slots[front].x).is_equal_approx(80.0, 0.01)
	for back in [0, 2]:
		assert_float(slots[back].x).is_equal_approx(80.0 - RIFLE_SPACING, 0.01)


func test_left_to_right_order_is_kept_within_a_row() -> void:
	# Moving north, right is +x: the westmost Unit stays leftmost.
	var starts: Array[Vector3] = [Vector3(50, 0, 128), Vector3(40, 0, 128), Vector3(45, 0, 128)]

	var slots := Formation.slots(starts, RIFLE_RADIUS, Vector3(45, 0, 90))

	assert_float(slots[1].x).is_less(slots[2].x)
	assert_float(slots[2].x).is_less(slots[0].x)


func test_a_short_last_row_is_centred_behind_the_target() -> void:
	# Three Units: two columns, so a full front row and one Unit centred behind it.
	var starts: Array[Vector3] = [Vector3(39, 0, 127), Vector3(41, 0, 127), Vector3(40, 0, 130)]

	var slots := Formation.slots(starts, RIFLE_RADIUS, Vector3(40, 0, 100))

	assert_near(slots[2], Vector3(40, 0, 100 + RIFLE_SPACING))


func test_bigger_bodies_widen_the_spacing() -> void:
	var starts: Array[Vector3] = [Vector3(39, 0, 128), Vector3(41, 0, 128)]

	var narrow := Formation.slots(starts, RIFLE_RADIUS, Vector3(40, 0, 100))
	var wide := Formation.slots(starts, 1.2, Vector3(40, 0, 100))

	assert_float(wide[0].distance_to(wide[1])).is_greater(narrow[0].distance_to(narrow[1]))


func test_slots_stay_on_the_map() -> void:
	# Moving north into the north-west corner: the left half of each row would sit west of x = 0.
	var starts: Array[Vector3] = []
	for i in 9:
		starts.append(Vector3(i % 3, 0, 200 + i / 3))

	var slots := Formation.slots(starts, RIFLE_RADIUS, Vector3(0, 0, 0))

	for slot in slots:
		assert_bool(Map.contains(slot)).override_failure_message("%s is off the map" % slot).is_true()
	# The whole grid shifts onto the map rather than piling its edge Units onto one spot.
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			assert_float(slots[i].distance_to(slots[j])).is_greater(1.7)
