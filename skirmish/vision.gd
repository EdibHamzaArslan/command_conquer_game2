class_name Vision
extends RefCounted
## One Side's Vision: a grid of 2 m cells over the map, each Visible, Fog or Shroud. The single
## truth for every question about seeing, in the rules and on screen (ADR-0003, issue #15).

enum { SHROUD, FOG, VISIBLE }

const CELL := 2.0
const CELLS := int(Map.SIZE / CELL)
## Cell values in the L8 images, which double as the drawn brightness (issue #15).
const _SHROUD_VALUE := Color(0, 0, 0)
const _FOG_VALUE := Color(0.4, 0.4, 0.4)
const _VISIBLE_VALUE := Color(1, 1, 1)

## The grid as an L8 image: Shroud 0, Fog ~0.4, Visible 1. Read it; don't write it.
var current := Image.create_empty(CELLS, CELLS, false, Image.FORMAT_L8)
## Every cell ever seen, at the Fog value. Never cleared, so Fog never returns to Shroud.
var _explored := Image.create_empty(CELLS, CELLS, false, Image.FORMAT_L8)


## Recomputes the grid from every eye of the Side: `centres[i]` sees `radii[i]` metres.
## Native span fills only; nothing loops over cells here.
func update(centres: PackedVector3Array, radii: PackedFloat32Array) -> void:
	for i in centres.size():
		_stamp(_explored, centres[i], radii[i], _FOG_VALUE)
	current.blit_rect(_explored, Rect2i(0, 0, CELLS, CELLS), Vector2i.ZERO)
	for i in centres.size():
		_stamp(current, centres[i], radii[i], _VISIBLE_VALUE)


## The state of the cell under a ground point. Off the map is Shroud.
func state_at(point: Vector3) -> int:
	if not Map.contains(point):
		return SHROUD
	var x := mini(int(point.x / CELL), CELLS - 1)
	var y := mini(int(point.z / CELL), CELLS - 1)
	var value := current.get_pixel(x, y).r
	if value > 0.7:
		return VISIBLE
	return FOG if value > 0.2 else SHROUD


## Whether the cell under a ground point is Visible. A Unit is seen when its centre is.
func sees(point: Vector3) -> bool:
	return state_at(point) == VISIBLE


## Whether any cell under a ground rectangle (x, z) is Visible. A Structure is seen when any
## cell of its footprint is (ADR-0003); a zero-size rect asks the one cell under its point.
func sees_any(rect: Rect2) -> bool:
	if not Rect2(0, 0, Map.SIZE, Map.SIZE).intersects(rect, true):
		return false  # off the map is never seen
	var cells := _cells_under(rect)
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			if current.get_pixel(x, y).r > 0.7:
				return true
	return false


## Whether every cell under a ground rectangle (x, z) is Visible, as placing a Structure needs.
## Ground off the map is never seen.
func sees_all(rect: Rect2) -> bool:
	if not (Map.contains(Vector3(rect.position.x, 0, rect.position.y)) and Map.contains(Vector3(rect.end.x, 0, rect.end.y))):
		return false
	var cells := _cells_under(rect)
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			if current.get_pixel(x, y).r <= 0.7:
				return false
	return true


## The cells a ground rectangle covers, clipped to the map. A cell it only touches at an edge
## doesn't count; a zero-size rect covers the cell under its point.
static func _cells_under(rect: Rect2) -> Rect2i:
	var first := Vector2i(floori(rect.position.x / CELL), floori(rect.position.y / CELL))
	var last := Vector2i(ceili(rect.end.x / CELL) - 1, ceili(rect.end.y / CELL) - 1)
	last = last.max(first)
	first = first.clamp(Vector2i.ZERO, Vector2i(CELLS - 1, CELLS - 1))
	last = last.clamp(Vector2i.ZERO, Vector2i(CELLS - 1, CELLS - 1))
	return Rect2i(first, last - first + Vector2i.ONE)


## Fills every cell whose centre lies within `radius` of `centre`, one row span at a time.
## fill_rect clips spans that overhang the map's edge.
static func _stamp(image: Image, centre: Vector3, radius: float, value: Color) -> void:
	var first_row := ceili((centre.z - radius) / CELL - 0.5)
	var last_row := floori((centre.z + radius) / CELL - 0.5)
	for row in range(maxi(first_row, 0), mini(last_row, CELLS - 1) + 1):
		var dz := (row + 0.5) * CELL - centre.z
		var half := sqrt(maxf(radius * radius - dz * dz, 0.0))
		var first := ceili((centre.x - half) / CELL - 0.5)
		var last := floori((centre.x + half) / CELL - 0.5)
		if last >= first:
			image.fill_rect(Rect2i(first, row, last - first + 1, 1), value)
