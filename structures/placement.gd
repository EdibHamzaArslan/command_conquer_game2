class_name Placement
extends RefCounted
## Where a Side may place a Ready Structure (issue #4), as plain functions so they run headless
## (ADR-0002). Footprints snap to the 2 m Vision grid, so the rules and the fog line up (ADR-0003).
## A footprint is a ground Rect2 in (x, z).


## The centre a footprint of `cells` takes when placed at `at`: on a grid line for an even number
## of cells, on a cell's centre for an odd one, so every edge lies on the grid.
static func snap(at: Vector3, cells: Vector2i) -> Vector3:
	return Vector3(_snap_axis(at.x, cells.x), 0.0, _snap_axis(at.z, cells.y))


static func _snap_axis(value: float, cells: int) -> float:
	if cells % 2 == 0:
		return roundf(value / Vision.CELL) * Vision.CELL
	return floorf(value / Vision.CELL) * Vision.CELL + Vision.CELL / 2.0


## The ground footprint of `cells` centred on `centre`.
static func footprint_rect(centre: Vector3, cells: Vector2i) -> Rect2:
	var size := Vector2(cells) * Vision.CELL
	return Rect2(Vector2(centre.x, centre.z) - size / 2.0, size)


## Whether a Structure may go on `rect`. It must lie on the map, wholly within the Build radius
## of one of `own_centres` (the Side's Structures), overlap none of `structures` nor the map's
## obstacles, keep a one-cell
## gap around each of `caches`, have every cell Visible to the Side's `vision`, and hold none of
## `enemy_positions` (enemy Units). Friendly Units don't block: they are moved out.
static func is_valid(rect: Rect2, own_centres: Array, structures: Array, caches: Array, vision: Vision, enemy_positions: Array) -> bool:
	if not Rect2(0, 0, Map.SIZE, Map.SIZE).encloses(rect) or Map.blocked(rect):
		return false
	if not own_centres.any(func(centre: Vector3) -> bool: return _within_build_radius(rect, centre)):
		return false
	for other: Rect2 in structures:
		if rect.intersects(other):
			return false
	for cache: Rect2 in caches:
		if rect.intersects(cache.grow(Vision.CELL)):
			return false
	for point: Vector3 in enemy_positions:
		if rect.has_point(Vector2(point.x, point.z)):
			return false
	return vision.sees_all(rect)


static func _within_build_radius(rect: Rect2, centre: Vector3) -> bool:
	var from := Vector2(centre.x, centre.z)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		if from.distance_to(corner) > Economy.BUILD_RADIUS:
			return false
	return true


## Where a body of `radius` standing at `point` inside `rect` goes to clear it: just past the
## nearest edge. A point already outside stays put.
static func way_out(rect: Rect2, point: Vector3, radius: float) -> Vector3:
	var flat := Vector2(point.x, point.z)
	if not rect.grow(radius).has_point(flat):
		return point
	var to_left := flat.x - rect.position.x
	var to_right := rect.end.x - flat.x
	var to_top := flat.y - rect.position.y
	var to_bottom := rect.end.y - flat.y
	var nearest := minf(minf(to_left, to_right), minf(to_top, to_bottom))
	if nearest == to_left:
		return Vector3(rect.position.x - radius, point.y, point.z)
	if nearest == to_right:
		return Vector3(rect.end.x + radius, point.y, point.z)
	if nearest == to_top:
		return Vector3(point.x, point.y, rect.position.y - radius)
	return Vector3(point.x, point.y, rect.end.y + radius)
