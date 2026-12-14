extends GdUnitTestSuite
## Combat rules (issue #5), headless and without a scene.


## Stands in for any Entity the rules look at: a Unit, or later a Structure with a footprint.
class Dummy:
	extends RefCounted
	var global_position: Vector3
	var armed: bool
	var structure: bool
	var footprint := Vector2.ZERO

	func _init(at: Vector3, p_armed := true, p_structure := false) -> void:
		global_position = at
		armed = p_armed
		structure = p_structure

	func is_armed() -> bool:
		return armed

	func is_structure() -> bool:
		return structure

	func is_alive() -> bool:
		return true

	func footprint_half_extents() -> Vector2:
		return footprint


## A Vision that sees a 40 m disc around (40, 128).
func _vision() -> Vision:
	var vision := Vision.new()
	vision.update(PackedVector3Array([Vector3(40, 0, 128)]), PackedFloat32Array([40.0]))
	return vision


func test_small_arms_are_strong_against_light_and_weak_against_heavy_and_structures() -> void:
	assert_float(Combat.damage(10.0, Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.LIGHT)).is_equal(10.0)
	assert_float(Combat.damage(10.0, Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.HEAVY)).is_less(5.0)
	assert_float(Combat.damage(10.0, Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.STRUCTURE)).is_less(5.0)


func test_anti_armour_is_strong_against_heavy_and_weak_against_light() -> void:
	assert_float(Combat.damage(10.0, Combat.DamageType.ANTI_ARMOUR, Combat.ArmourClass.HEAVY)).is_equal(10.0)
	assert_float(Combat.damage(10.0, Combat.DamageType.ANTI_ARMOUR, Combat.ArmourClass.LIGHT)).is_less(5.0)


func test_high_explosive_is_good_against_structures_and_light_and_middling_against_heavy() -> void:
	var light := Combat.damage(10.0, Combat.DamageType.HIGH_EXPLOSIVE, Combat.ArmourClass.LIGHT)
	var heavy := Combat.damage(10.0, Combat.DamageType.HIGH_EXPLOSIVE, Combat.ArmourClass.HEAVY)
	var structure := Combat.damage(10.0, Combat.DamageType.HIGH_EXPLOSIVE, Combat.ArmourClass.STRUCTURE)

	assert_float(light).is_greater(heavy)
	assert_float(structure).is_greater(heavy)
	assert_float(heavy).is_greater(Combat.damage(10.0, Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.HEAVY))


func test_range_to_a_unit_is_to_its_centre() -> void:
	assert_float(Combat.range_to(Vector3(40, 0, 128), Dummy.new(Vector3(50, 0, 128)))).is_equal_approx(10.0, 0.001)


func test_range_to_a_structure_is_to_the_edge_of_its_footprint() -> void:
	var structure := Dummy.new(Vector3(50, 0, 128), false, true)
	structure.footprint = Vector2(3, 4)

	assert_float(Combat.range_to(Vector3(40, 0, 128), structure)).is_equal_approx(7.0, 0.001)
	assert_float(Combat.range_to(Vector3(50, 0, 140), structure)).is_equal_approx(8.0, 0.001)
	assert_float(Combat.range_to(Vector3(50, 0, 129), structure)).is_equal(0.0)


func test_picks_armed_enemies_before_unarmed_units_before_unarmed_structures() -> void:
	var structure := Dummy.new(Vector3(42, 0, 128), false, true)
	var truck := Dummy.new(Vector3(44, 0, 128), false)
	var rifles := Dummy.new(Vector3(50, 0, 128))

	assert_object(Combat.pick_target(Vector3(40, 0, 128), 24.0, [structure, truck, rifles], _vision())).is_same(rifles)
	assert_object(Combat.pick_target(Vector3(40, 0, 128), 24.0, [structure, truck], _vision())).is_same(truck)
	assert_object(Combat.pick_target(Vector3(40, 0, 128), 24.0, [structure], _vision())).is_same(structure)


func test_picks_the_nearest_within_a_tier() -> void:
	var far := Dummy.new(Vector3(56, 0, 128))
	var near := Dummy.new(Vector3(40, 0, 136))

	assert_object(Combat.pick_target(Vector3(40, 0, 128), 24.0, [far, near], _vision())).is_same(near)


func test_picks_only_enemies_the_side_sees_and_within_reach() -> void:
	var unseen := Dummy.new(Vector3(90, 0, 128))  # outside the Vision disc
	var out_of_reach := Dummy.new(Vector3(70, 0, 128))  # seen, but 30 m away

	assert_object(Combat.pick_target(Vector3(40, 0, 128), 100.0, [unseen], _vision())).is_null()
	assert_object(Combat.pick_target(Vector3(40, 0, 128), 24.0, [out_of_reach], _vision())).is_null()


func test_a_target_is_kept_while_alive_and_seen() -> void:
	var vision := _vision()

	assert_bool(Combat.keeps_target(Dummy.new(Vector3(50, 0, 128)), vision)).is_true()
	assert_bool(Combat.keeps_target(Dummy.new(Vector3(90, 0, 128)), vision)).is_false()
	assert_bool(Combat.keeps_target(null, vision)).is_false()


func test_a_structure_is_kept_while_any_cell_of_its_footprint_is_seen() -> void:
	# The Vision disc ends at x 80; this footprint spans x 78..94, its centre unseen.
	var structure := Dummy.new(Vector3(86, 0, 128), false, true)
	structure.footprint = Vector2(8, 8)

	assert_bool(Combat.keeps_target(structure, _vision())).is_true()


func test_return_fire_replaces_no_target_or_an_unarmed_one_but_never_an_armed_one() -> void:
	var vision := _vision()
	var attacker := Dummy.new(Vector3(50, 0, 128))

	assert_bool(Combat.returns_fire(null, attacker, vision)).is_true()
	assert_bool(Combat.returns_fire(Dummy.new(Vector3(45, 0, 128), false), attacker, vision)).is_true()
	assert_bool(Combat.returns_fire(Dummy.new(Vector3(45, 0, 128)), attacker, vision)).is_false()


func test_return_fire_needs_the_side_to_see_the_attacker() -> void:
	var unseen := Dummy.new(Vector3(90, 0, 128))

	assert_bool(Combat.returns_fire(null, unseen, _vision())).is_false()


func test_splash_hits_every_listed_enemy_within_its_radius_at_full_damage() -> void:
	var centre := Dummy.new(Vector3(50, 0, 128))
	var close := Dummy.new(Vector3(52, 0, 128))
	var edge := Dummy.new(Vector3(50, 0, 131))
	var outside := Dummy.new(Vector3(54, 0, 128))

	var hit := Combat.splash_victims(centre.global_position, 3.0, [centre, close, edge, outside])

	assert_array(hit).contains_exactly_in_any_order([centre, close, edge])


func test_a_weapon_fires_only_in_range_when_ready_and_still_unless_it_fires_on_the_move() -> void:
	var weapon := WeaponType.new()
	weapon.attack_range = 18.0
	assert_bool(Combat.can_fire(weapon, 18.0, 0.0, false)).is_true()
	assert_bool(Combat.can_fire(weapon, 18.5, 0.0, false)).is_false()
	assert_bool(Combat.can_fire(weapon, 10.0, 0.3, false)).is_false()
	assert_bool(Combat.can_fire(weapon, 10.0, 0.0, true)).is_false()
	weapon.fires_while_moving = true
	assert_bool(Combat.can_fire(weapon, 10.0, 0.0, true)).is_true()


func test_every_weapon_reaches_no_further_than_its_unit_sees() -> void:
	var armed := 0
	for path in DirAccess.get_files_at("res://units/types"):
		var type: UnitType = load("res://units/types/" + path.trim_suffix(".remap"))
		if type.weapon:
			armed += 1
			assert_float(type.weapon.attack_range).override_failure_message(path).is_less_equal(type.vision_range)
	assert_int(armed).is_greater(0)
