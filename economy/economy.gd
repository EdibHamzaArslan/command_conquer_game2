class_name Economy
extends RefCounted
## The economy rules (issues #3, #4) as plain functions, so they run headless (ADR-0002).
##
## Placeholder numbers until the balance numbers are settled (issue #19). The rule-wide ones are
## the consts below; per-type ones (cost, build time, footprint) are in the type Resources under
## structures/types/ and units/types/.

## Supply each Side starts with, beside its Command Post (issue #3).
const STARTING_SUPPLY := 1500
## Every cell of a new footprint must lie within this many m of the centre of one of the Side's
## Structures (issue #4; the 40 m placeholder from issue #13).
const BUILD_RADIUS := 40.0
## Supply a safe or flank Supply cache holds when the match starts.
const CACHE_SUPPLY := 2000
## Supply the rich centre cache holds (issue #13).
const RICH_CACHE_SUPPLY := 4000
## Side of a Supply cache's square, in m (2 x 2 Vision cells).
const CACHE_SIZE := 4.0
## Supply one Supply Truck carries per trip.
const TRUCK_LOAD := 100
## Seconds a truck spends loading at a cache. Unloading is instant.
const LOAD_SECONDS := 3.0
## A truck loads or unloads within this many m of the edge of its cache or depot.
const DOCK_REACH := 4.0
## A truck whose cache ran dry moves on only to a cache this close; otherwise it idles (issue #3).
const CACHE_RETARGET_RANGE := 80.0
## Most Units one producer may have queued, the one in production included.
const QUEUE_DEPTH := 5
## The flat per-Side Unit cap (issue #3): live Units plus Units queued at its producers. Nothing
## raises it. Half the ~150-Unit performance target per Side.
const UNIT_CAP := 75


## The cache a truck at `from` moves on to: the nearest non-empty one among `caches` within
## CACHE_RETARGET_RANGE that `vision` has explored (no Shroud, issue #15). Null if there is none.
static func next_cache(from: Vector3, caches: Array, vision: Vision) -> Object:
	var best: Object = null
	var best_distance := CACHE_RETARGET_RANGE
	for cache: Object in caches:
		if not is_instance_valid(cache) or cache.is_empty():
			continue
		if vision.state_at(cache.global_position) == Vision.SHROUD:
			continue
		var distance := flat_distance(from, cache.global_position)
		if distance <= best_distance:
			best = cache
			best_distance = distance
	return best


## The Entity among `entities` whose footprint edge is nearest `from`, or null if there is none.
static func nearest(from: Vector3, entities: Array) -> Object:
	var best: Object = null
	var best_distance := INF
	for entity: Object in entities:
		if not is_instance_valid(entity) or not entity.is_alive():
			continue
		var distance := Combat.range_to(from, entity)
		if distance < best_distance:
			best = entity
			best_distance = distance
	return best


## The point of a ground rectangle (x, z) nearest `from`, at `from`'s height.
static func nearest_point(rect: Rect2, from: Vector3) -> Vector3:
	var flat := Vector2(from.x, from.z).clamp(rect.position, rect.end)
	return Vector3(flat.x, from.y, flat.y)


## The ground footprint of a Supply cache at `at`.
static func cache_rect(at: Vector3) -> Rect2:
	return Rect2(at.x - CACHE_SIZE / 2.0, at.z - CACHE_SIZE / 2.0, CACHE_SIZE, CACHE_SIZE)


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
