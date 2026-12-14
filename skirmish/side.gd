class_name Side
extends RefCounted
## A participant in a Skirmish. Its order_* methods are the one gate through which
## both the human and the AI act (ADR-0002); issued Orders apply immediately.

var name: String
## Colour of this Side's Entities (placeholder until issue #18).
var color: Color
## What this Side sees. Every rule about seeing asks it (ADR-0003).
var vision := Vision.new()
## Supply in hand (issue #3). Changes only by paying, refunds and trucks unloading; never negative.
var supply := 0
## The one Structure building or Ready at a time (issue #4).
var build_menu := BuildMenu.new()
## The match this Side plays in: where its gate looks up Structures, caches and enemy Units.
var skirmish: Skirmish


func _init(p_name: String, p_color: Color) -> void:
	name = p_name
	color = p_color


## Orders `units` to move to `target` in a Formation. Returns false and changes nothing if the
## Order is invalid.
func order_move(units: Array, target: Vector3) -> bool:
	if not _owns_all(units) or not Map.contains(target):
		return false
	var slots := _formation(units, target)
	for i in units.size():
		units[i].move_to(slots[i])
	return true


## Orders `units` to attack-move to `target` in a Formation: engage every enemy met on the way,
## then carry on (issue #5). Returns false and changes nothing if the Order is invalid.
func order_attack_move(units: Array, target: Vector3) -> bool:
	if not _owns_all(units) or not Map.contains(target):
		return false
	var slots := _formation(units, target)
	for i in units.size():
		units[i].attack_move_to(slots[i])
	return true


## Orders `units` to attack `enemy` (issue #5). Valid only for a live enemy this Side sees now.
## Returns false and changes nothing if the Order is invalid.
func order_attack(units: Array, enemy: Variant) -> bool:
	if not _owns_all(units) or not (is_instance_valid(enemy) and (enemy is Unit or enemy is Structure)):
		return false
	if enemy.side == self or not Combat.keeps_target(enemy, vision):
		return false
	for unit: Unit in units:
		unit.attack(enemy)
	return true


## Orders the gatherers `units` to gather from `cache` (issue #3). Valid only for a non-empty
## cache this Side has explored: one under Shroud can't be gathered (issue #15).
## Returns false and changes nothing if the Order is invalid.
func order_gather(units: Array, cache: Variant) -> bool:
	if not _owns_all(units) or not units.all(func(unit: Unit) -> bool: return unit.type.gathers):
		return false
	if not (is_instance_valid(cache) and cache is SupplyCache) or cache.is_empty():
		return false
	if vision.state_at(cache.global_position) == Vision.SHROUD:
		return false
	for unit: Unit in units:
		unit.gather(cache)
	return true


## Whether the Side may start building `type` now: it is in the Build menu, the Side owns a
## Command Post (issue #4) and the type's Prerequisite (issue #10). Supply and the one-at-a-time
## limit are the Build menu's to check.
func can_build(type: StructureType) -> bool:
	if not type.buildable or not owns_command_post():
		return false
	return type.prerequisite == null or owns(type.prerequisite)


## Starts building `type` in the Build menu, paying in full. False, changing nothing, if invalid.
func order_build(type: StructureType) -> bool:
	return can_build(type) and build_menu.start(type, self)


## Cancels what the Build menu is building or holds Ready, with a full refund (issue #4).
func order_cancel_build() -> bool:
	if build_menu.state == BuildMenu.State.IDLE:
		return false
	build_menu.cancel(self)
	return true


## The footprint the Ready Structure would take if placed at `at`, snapped to the Vision grid.
## Empty if nothing is Ready.
func placement_rect(at: Vector3) -> Rect2:
	if build_menu.state != BuildMenu.State.READY:
		return Rect2()
	return Placement.footprint_rect(Placement.snap(at, build_menu.type.footprint), build_menu.type.footprint)


## Whether the Ready Structure may be placed at `at` (issue #4).
func can_place(at: Vector3) -> bool:
	if build_menu.state != BuildMenu.State.READY:
		return false
	var own_centres: Array = []
	var footprints: Array = []
	for structure: Structure in skirmish.structures:
		footprints.append(structure.rect())
		if structure.side == self:
			own_centres.append(structure.global_position)
	var caches := skirmish.caches.map(func(cache: SupplyCache) -> Rect2: return cache.rect())
	var enemies := skirmish.units.filter(func(unit: Unit) -> bool: return unit.side != self) \
		.map(func(unit: Unit) -> Vector3: return unit.global_position)
	return Placement.is_valid(placement_rect(at), own_centres, footprints, caches, vision, enemies)


## Places the Ready Structure at `at`, at full HP (issue #4). Returns it, or null and changes
## nothing if the spot is invalid.
func order_place(at: Vector3) -> Structure:
	if not can_place(at):
		return null
	var type := build_menu.type
	var centre := Placement.snap(at, type.footprint)
	build_menu.take()
	return skirmish.place_structure(self, type, centre)


## Drops what the Build menu holds, with a full refund, once the Side may no longer build it:
## its Command Post or Prerequisite is gone (issues #4, #10).
func recheck_build_menu() -> void:
	if build_menu.state != BuildMenu.State.IDLE and not can_build(build_menu.type):
		build_menu.cancel(self)


## Whether the Side may queue a Unit of `type` at `producer` now: its own live producer of
## `type`, the Unit's extra Prerequisite owned (issue #10) and a free slot under the Unit cap
## (issue #3). Supply and queue depth are the queue's to check.
func can_produce(producer: Variant, type: UnitType) -> bool:
	return makes(producer, type) and unit_count() < Economy.UNIT_CAP


## Whether `producer` is this Side's live producer of `type` and the Side owns what `type` needs
## beyond it: can_produce without the Unit cap.
func makes(producer: Variant, type: UnitType) -> bool:
	return _owns_producer(producer) and type in producer.type.produces and owns_prerequisite(type)


## Queues a Unit of `type` at `producer`, paying in full (issues #3, #10). False, changing
## nothing, if the Side may not (can_produce) or the queue refuses it.
func order_produce(producer: Variant, type: UnitType) -> bool:
	return can_produce(producer, type) and producer.queue.enqueue(type, self)


## Whether the Side owns what `type` needs beyond its producer: true if it needs nothing.
func owns_prerequisite(type: UnitType) -> bool:
	return type.prerequisite_path.is_empty() or skirmish.structures.any(func(structure: Structure) -> bool:
		return structure.side == self and structure.is_alive() \
			and structure.type.resource_path == type.prerequisite_path)


## What counts against the Unit cap (issue #3): the Side's live Units plus every Unit queued at
## its producers, so a queued Unit holds its slot and coming out never breaks the cap. Counted,
## not kept, so deaths, cancels and refunds need no bookkeeping.
func unit_count() -> int:
	var count: int = skirmish.units.reduce(func(total: int, unit: Unit) -> int:
		return total + (1 if unit.side == self and unit.is_alive() else 0), 0)
	for structure in skirmish.structures:
		if structure.side == self and structure.is_alive() and structure.queue != null:
			count += structure.queue.size()
	return count


## Cancels, with a full refund, every queued Unit whose extra Prerequisite the Side no longer
## owns (issue #10). Units already out stay.
func recheck_production() -> void:
	for structure in skirmish.structures:
		if structure.side == self and structure.is_alive() and structure.queue != null:
			structure.queue.cancel_where(func(type: UnitType) -> bool: return not owns_prerequisite(type), self)


## Orders this Side's armed Structure `turret` to shoot `enemy` (issue #5): a live enemy this Side
## sees now, within the turret's Weapon range, since it can't move. Returns false and changes
## nothing if the Order is invalid.
func order_structure_attack(turret: Variant, enemy: Variant) -> bool:
	if not (is_instance_valid(turret) and turret is Structure and turret.side == self \
			and turret.is_alive() and turret.is_armed()):
		return false
	if not (is_instance_valid(enemy) and (enemy is Unit or enemy is Structure)) or enemy.side == self:
		return false
	if not Combat.keeps_target(enemy, vision) or not turret.in_reach(enemy):
		return false
	turret.attack(enemy)
	return true


## Cancels the last Unit queued at `producer`, with a full refund.
func order_cancel_production(producer: Variant) -> bool:
	return _owns_producer(producer) and producer.queue.cancel_last(self)


func owns_command_post() -> bool:
	return skirmish.structures.any(func(structure: Structure) -> bool:
		return structure.side == self and structure.is_alive() and structure.type.is_command_post)


## Whether the Side currently owns a live Structure of `type`: what a Prerequisite asks (issue #10).
func owns(type: StructureType) -> bool:
	return skirmish.structures.any(func(structure: Structure) -> bool:
		return structure.side == self and structure.is_alive() and structure.type == type)


func _owns_producer(producer: Variant) -> bool:
	return is_instance_valid(producer) and producer is Structure and producer.side == self \
		and producer.is_alive() and producer.queue != null


func _formation(units: Array, target: Vector3) -> Array[Vector3]:
	var starts: Array[Vector3] = []
	var body_radius := 0.0
	for unit: Unit in units:
		starts.append(unit.global_position)
		body_radius = maxf(body_radius, unit.type.radius)
	return Formation.slots(starts, body_radius, target)


func _owns_all(units: Array) -> bool:
	return units.all(func(unit: Variant) -> bool: return is_instance_valid(unit) and unit is Unit and unit.side == self and unit.is_alive())
