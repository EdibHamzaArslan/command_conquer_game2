class_name Map
extends NavigationRegion3D
## The single Skirmish map: flat 256 x 256 m ground, x east, z south, origin at the north-west corner (issue #13).

const SIZE := 256.0


func _ready() -> void:
	# Bake from static colliders (issue #7); synchronous so the map is walkable as soon as it is ready.
	bake_navigation_mesh(false)


## Clamps a point on the ground to the map's bounds.
static func clamp_to_bounds(point: Vector3) -> Vector3:
	return Vector3(clampf(point.x, 0.0, SIZE), point.y, clampf(point.z, 0.0, SIZE))
