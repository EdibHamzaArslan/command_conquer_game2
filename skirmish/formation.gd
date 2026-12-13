class_name Formation
extends RefCounted
## Where each Unit of a shared move Order ends: a grid facing the direction of travel (issue #11).
## The front row sits on the target; later rows fall in behind it. The front-most Units take the
## front row, and left-to-right order is kept within each row.

## Clear space between neighbouring bodies, in m. With a Rifle Squad this gives the prototype's 1.8 m.
const GAP := 0.6


## One slot per entry of `starts` (the Units' current positions), in the same order.
## `body_radius` is the largest body in the group, so bigger Units widen the whole grid.
static func slots(starts: Array[Vector3], body_radius: float, target: Vector3) -> Array[Vector3]:
	var count := starts.size()
	var centroid := Vector3.ZERO
	for start in starts:
		centroid += start
	centroid /= maxi(count, 1)

	var facing := Vector3(target.x - centroid.x, 0.0, target.z - centroid.z)
	facing = facing.normalized() if facing.length() > 0.1 else Vector3.FORWARD
	var right := facing.cross(Vector3.UP)
	var spacing := 2.0 * body_radius + GAP
	var columns := ceili(sqrt(count))

	var order := range(count)
	order.sort_custom(func(a: int, b: int) -> bool: return starts[a].dot(facing) > starts[b].dot(facing))

	var result: Array[Vector3] = []
	result.resize(count)
	for row in ceili(float(count) / columns):
		var row_units := order.slice(row * columns, (row + 1) * columns)
		row_units.sort_custom(func(a: int, b: int) -> bool: return starts[a].dot(right) < starts[b].dot(right))
		for i in row_units.size():
			var across := (i - (row_units.size() - 1) / 2.0) * spacing
			result[row_units[i]] = Map.clamp_to_bounds(target + right * across - facing * row * spacing)
	return result
