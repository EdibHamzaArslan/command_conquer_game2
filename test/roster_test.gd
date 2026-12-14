extends GdUnitTestSuite
## The v1 roster as data (issues #5, #10): who makes what, what each needs, and which Weapon and
## Armour class each carries. Headless, without a scene.

const COMMAND_POST := preload("res://structures/types/command_post.tres")
const DEPOT := preload("res://structures/types/supply_depot.tres")
const BARRACKS := preload("res://structures/types/barracks.tres")
const VEHICLE_FACTORY := preload("res://structures/types/vehicle_factory.tres")
const DEFENCE_TURRET := preload("res://structures/types/defence_turret.tres")
const TECH_CENTRE := preload("res://structures/types/tech_centre.tres")
const TRUCK := preload("res://units/types/supply_truck.tres")
const RIFLE_SQUAD := preload("res://units/types/rifle_squad.tres")
const MISSILE_TEAM := preload("res://units/types/missile_team.tres")
const RECON_DRONE := preload("res://units/types/recon_drone.tres")
const BATTLE_TANK := preload("res://units/types/battle_tank.tres")
const ROCKET_ARTILLERY := preload("res://units/types/rocket_artillery.tres")


static func _types_in(dir: String) -> Array:
	var types := []
	for path in DirAccess.get_files_at(dir):
		if path.trim_suffix(".remap").ends_with(".tres"):
			types.append(load(dir + "/" + path.trim_suffix(".remap")))
	return types


func test_v1_has_six_structures_and_six_units() -> void:
	assert_int(_types_in("res://structures/types").size()).is_equal(6)
	assert_int(_types_in("res://units/types").size()).is_equal(6)


func test_each_producer_makes_its_units() -> void:
	assert_array(BARRACKS.produces).contains_exactly([RIFLE_SQUAD, MISSILE_TEAM])
	assert_array(VEHICLE_FACTORY.produces).contains_exactly([TRUCK, RECON_DRONE, BATTLE_TANK, ROCKET_ARTILLERY])
	for type: StructureType in [COMMAND_POST, DEPOT, DEFENCE_TURRET, TECH_CENTRE]:
		assert_array(type.produces).override_failure_message(type.display_name).is_empty()


func test_structure_prerequisites() -> void:
	assert_object(DEFENCE_TURRET.prerequisite).is_same(BARRACKS)
	assert_object(TECH_CENTRE.prerequisite).is_same(VEHICLE_FACTORY)
	assert_bool(DEFENCE_TURRET.buildable and TECH_CENTRE.buildable).is_true()


func test_only_rocket_artillery_needs_the_tech_centre() -> void:
	assert_str(ROCKET_ARTILLERY.prerequisite_path).is_equal(TECH_CENTRE.resource_path)
	for type: UnitType in [TRUCK, RIFLE_SQUAD, MISSILE_TEAM, RECON_DRONE, BATTLE_TANK]:
		assert_str(type.prerequisite_path).override_failure_message(type.display_name).is_empty()


func test_every_unit_prerequisite_path_is_a_structure_type() -> void:
	for type: UnitType in _types_in("res://units/types"):
		if not type.prerequisite_path.is_empty():
			assert_object(load(type.prerequisite_path)).override_failure_message(type.prerequisite_path).is_instanceof(StructureType)


func test_unit_weapons_and_armour_follow_the_roster() -> void:
	assert_object(TRUCK.weapon).is_null()
	var expected := {
		RIFLE_SQUAD: [Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.LIGHT],
		MISSILE_TEAM: [Combat.DamageType.ANTI_ARMOUR, Combat.ArmourClass.LIGHT],
		RECON_DRONE: [Combat.DamageType.SMALL_ARMS, Combat.ArmourClass.LIGHT],
		BATTLE_TANK: [Combat.DamageType.HIGH_EXPLOSIVE, Combat.ArmourClass.HEAVY],
		ROCKET_ARTILLERY: [Combat.DamageType.HIGH_EXPLOSIVE, Combat.ArmourClass.LIGHT],
	}
	for type: UnitType in expected:
		assert_int(type.weapon.damage_type).override_failure_message(type.display_name).is_equal(expected[type][0])
		assert_int(type.armour_class).override_failure_message(type.display_name).is_equal(expected[type][1])


func test_the_battle_tank_is_the_only_heavy_unit() -> void:
	for type: UnitType in _types_in("res://units/types"):
		assert_bool(type.armour_class == Combat.ArmourClass.HEAVY).override_failure_message(type.display_name) \
			.is_equal(type == BATTLE_TANK)


func test_only_rocket_artillery_splashes_and_it_cannot_fire_on_the_move() -> void:
	for type: UnitType in _types_in("res://units/types"):
		if type.weapon:
			assert_bool(type.weapon.splash_radius > 0.0).override_failure_message(type.display_name) \
				.is_equal(type == ROCKET_ARTILLERY)
	assert_bool(ROCKET_ARTILLERY.weapon.fires_while_moving).is_false()
	assert_float(ROCKET_ARTILLERY.weapon.attack_range).is_greater(BATTLE_TANK.weapon.attack_range)


func test_the_recon_drone_is_the_fastest_and_sees_furthest_among_the_direct_fire_units() -> void:
	for type: UnitType in [TRUCK, RIFLE_SQUAD, MISSILE_TEAM, BATTLE_TANK, ROCKET_ARTILLERY]:
		assert_float(RECON_DRONE.speed).override_failure_message(type.display_name).is_greater(type.speed)
	for type: UnitType in [TRUCK, RIFLE_SQUAD, MISSILE_TEAM, BATTLE_TANK]:
		assert_float(RECON_DRONE.vision_range).override_failure_message(type.display_name).is_greater(type.vision_range)


func test_the_defence_turret_is_the_only_armed_structure_and_is_anti_armour() -> void:
	for type: StructureType in _types_in("res://structures/types"):
		assert_bool(type.weapon != null).override_failure_message(type.display_name).is_equal(type == DEFENCE_TURRET)
	assert_int(DEFENCE_TURRET.weapon.damage_type).is_equal(Combat.DamageType.ANTI_ARMOUR)


func test_the_turret_weapon_reaches_no_further_than_it_sees() -> void:
	assert_float(DEFENCE_TURRET.weapon.attack_range).is_less_equal(DEFENCE_TURRET.vision_range)
