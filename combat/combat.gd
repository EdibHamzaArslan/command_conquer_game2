class_name Combat
extends RefCounted
## The combat rules (issue #5) as plain functions, so they run headless without a scene (ADR-0002).
## An Entity here is anything with `global_position`, `is_armed()`, `is_structure()`, `is_alive()`
## and `footprint_half_extents()`.
##
## Placeholder numbers until the combat numbers are settled (issue #20): the rule-wide ones are the
## consts below; per-type ones (HP, Armour class, Weapon) are in the type Resources under units/types/.

enum DamageType { SMALL_ARMS, ANTI_ARMOUR, HIGH_EXPLOSIVE }
enum ArmourClass { LIGHT, HEAVY, STRUCTURE }

## Damage multiplier by Damage type, then by Armour class (Light, Heavy, Structure).
## Strong 1.0, middling 0.5, weak 0.25.
const MULTIPLIERS := {
	DamageType.SMALL_ARMS: [1.0, 0.25, 0.25],
	DamageType.ANTI_ARMOUR: [0.25, 1.0, 0.5],
	DamageType.HIGH_EXPLOSIVE: [1.0, 0.5, 1.0],
}
## How far from its post an idle Unit chases a target before it gives up and walks back.
const LEASH_DISTANCE := 30.0

## Self-picked target tiers, best first.
enum Tier { ARMED, UNARMED_UNIT, UNARMED_STRUCTURE }


## The damage a hit of `amount` deals to an Entity of `armour`.
static func damage(amount: float, damage_type: DamageType, armour: ArmourClass) -> float:
	return amount * MULTIPLIERS[damage_type][armour]


## The distance from `from` that a Weapon must reach to hit `entity`: to a Unit's centre, or to
## the edge of a Structure's footprint. Flat: height is ignored.
static func range_to(from: Vector3, entity: Object) -> float:
	var half: Vector2 = entity.footprint_half_extents()
	var offset := Vector2(from.x - entity.global_position.x, from.z - entity.global_position.z)
	var outside := Vector2(maxf(absf(offset.x) - half.x, 0.0), maxf(absf(offset.y) - half.y, 0.0))
	return outside.length()


## The target an Entity at `from` picks by itself among `enemies`: only those its Side's `vision`
## sees within `reach` m; armed enemies first, then unarmed Units, then unarmed Structures;
## the nearest within a tier. Null if there is none.
static func pick_target(from: Vector3, reach: float, enemies: Array, vision: Vision) -> Object:
	var best: Object = null
	var best_key := Vector2(INF, INF)
	for enemy: Object in enemies:
		if not keeps_target(enemy, vision):
			continue
		var distance := range_to(from, enemy)
		var key := Vector2(_tier(enemy), distance)
		if distance <= reach and key < best_key:
			best = enemy
			best_key = key
	return best


static func _tier(entity: Object) -> Tier:
	if entity.is_armed():
		return Tier.ARMED
	return Tier.UNARMED_STRUCTURE if entity.is_structure() else Tier.UNARMED_UNIT


## Whether an Entity keeps `target`: only while it lives and its Side's `vision` sees it, a Unit
## by its centre cell, a Structure by any cell of its footprint (ADR-0003).
## Untyped on purpose: a target freed since it was picked can't pass a typed argument.
static func keeps_target(target: Variant, vision: Vision) -> bool:
	return is_instance_valid(target) and target.is_alive() and vision.sees_any(footprint_of(target))


## The ground rectangle (x, z) an Entity covers: its footprint, or for a Unit just its centre.
static func footprint_of(entity: Object) -> Rect2:
	var half: Vector2 = entity.footprint_half_extents()
	var at: Vector3 = entity.global_position
	return Rect2(at.x - half.x, at.z - half.y, half.x * 2.0, half.y * 2.0)


## Whether an Entity shooting `target` (or nothing) turns on `attacker`, an armed enemy that just
## hit it. It does when it has no target or an unarmed one, and its Side sees the attacker.
static func returns_fire(target: Variant, attacker: Variant, vision: Vision) -> bool:
	if not keeps_target(attacker, vision):
		return false
	return not is_instance_valid(target) or not target.is_armed()


## The Entities among `enemies` within `radius` of a splash at `centre`. Each takes full damage.
static func splash_victims(centre: Vector3, radius: float, enemies: Array) -> Array:
	return enemies.filter(func(enemy: Variant) -> bool:
		return is_instance_valid(enemy) and enemy.is_alive() and range_to(centre, enemy) <= radius)


## Whether `weapon` may fire at a target `distance` m away with `cooldown_left` s still to wait,
## while its carrier is `moving` or not.
static func can_fire(weapon: WeaponType, distance: float, cooldown_left: float, moving: bool) -> bool:
	return distance <= weapon.attack_range and cooldown_left <= 0.0 and (weapon.fires_while_moving or not moving)
