class_name SupplyCache
extends Node3D
## A fixed spot holding Supply that trucks load from (issue #3). It belongs to no Side, so it is
## not an Entity: it can't be targeted, doesn't block, and is removed when empty.

## Emitted once, when its last Supply is taken. It is freed right after.
signal emptied

var supply := 0

var _view := MeshInstance3D.new()


func _ready() -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = Economy.CACHE_SIZE / 2.0
	mesh.bottom_radius = Economy.CACHE_SIZE / 2.0
	mesh.height = 0.6
	_view.mesh = mesh
	_view.position.y = 0.3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.95, 0.8, 0.2)
	_view.material_override = material
	add_child(_view)


## Takes up to `amount` Supply out and returns how much it gave. Never goes below empty.
func take(amount: int) -> int:
	var given := mini(amount, supply)
	if given <= 0:
		return 0
	supply -= given
	if supply <= 0:
		emptied.emit()
		queue_free()
	return given


func is_empty() -> bool:
	return supply <= 0


## The ground it covers (x, z): Structures keep a one-cell gap around it (issue #4).
func rect() -> Rect2:
	return Economy.cache_rect(global_position)


## Draws or hides the cache: hidden under Shroud, shown under Fog and in Vision (issue #15).
## Visual only; no rule reads it.
func show_seen(on: bool) -> void:
	_view.visible = on


## Half its size in m: trucks dock at its edge.
func footprint_half_extents() -> Vector2:
	return Vector2.ONE * Economy.CACHE_SIZE / 2.0
