class_name Map
extends NavigationRegion3D
## The single Skirmish map: flat 256 x 256 m ground, x east, z south, origin at the north-west corner (issue #13).
## It owns the navmesh. Structure footprints are cut out of it by rebaking (issue #6), one bake at
## a time, off the main thread.

## Emitted when a rebake has finished and the navigation map has synced it: paths now use it.
signal baked

const SIZE := 256.0
## Where each Side's Command Post stands (issue #13, Layout A).
const BLUE_BASE := Vector3(31, 0, 128)
const RED_BASE := Vector3(225, 0, 128)
## Supply caches (issue #13): two safe ones behind each Command Post, one on each flank lane, and
## the rich one in the centre plaza (the last entry).
const CACHES: Array[Vector3] = [
	Vector3(15, 0, 92), Vector3(15, 0, 164),
	Vector3(241, 0, 164), Vector3(241, 0, 92),
	Vector3(128, 0, 38), Vector3(128, 0, 218),
	Vector3(128, 0, 128),
]

## The ground as navmesh source, parsed once. Footprints are added to it as projected obstructions.
var _source := NavigationMeshSourceGeometryData3D.new()
var _baking := false
## Footprints changed while a bake ran: bake again when it ends.
var _dirty := false
## The footprints to cut out, as ground Rect2s (x, z).
var _holes: Array[Rect2] = []


func _ready() -> void:
	# Each Map rebakes its own navmesh: the scene's one resource is shared by every instance.
	navigation_mesh = navigation_mesh.duplicate()
	# Bake from static colliders (issue #7); synchronous so the map is walkable as soon as it is ready.
	NavigationServer3D.parse_source_geometry_data(navigation_mesh, _source, self)
	NavigationServer3D.bake_from_source_geometry_data(navigation_mesh, _source)


## Cuts `holes` out of the navmesh, replacing the previous ones. Bakes in the background; a change
## that comes while a bake runs is picked up by one more bake when it ends.
func set_holes(holes: Array[Rect2]) -> void:
	_holes = holes.duplicate()
	if _baking:
		_dirty = true
		return
	_bake()


func _bake() -> void:
	_baking = true
	_dirty = false
	_source.clear_projected_obstructions()
	for hole in _holes:
		_source.add_projected_obstruction(PackedVector3Array([
			Vector3(hole.position.x, 0, hole.position.y), Vector3(hole.end.x, 0, hole.position.y),
			Vector3(hole.end.x, 0, hole.end.y), Vector3(hole.position.x, 0, hole.end.y),
		]), -1.0, 10.0, false)
	NavigationServer3D.bake_from_source_geometry_data_async(navigation_mesh, _source, _on_baked)


func _on_baked() -> void:
	_baking = false
	if _dirty:
		_bake()
		return
	# The region hands the new navmesh to the navigation map, which syncs it a tick or two later.
	var iteration := NavigationServer3D.map_get_iteration_id(get_navigation_map())
	while is_inside_tree() and NavigationServer3D.map_get_iteration_id(get_navigation_map()) == iteration:
		await get_tree().physics_frame
	if is_inside_tree() and not _baking:
		baked.emit()


## Whether a ground point lies on the map.
static func contains(point: Vector3) -> bool:
	return point.x >= 0.0 and point.x <= SIZE and point.z >= 0.0 and point.z <= SIZE


## Clamps a point on the ground to the map's bounds.
static func clamp_to_bounds(point: Vector3) -> Vector3:
	return Vector3(clampf(point.x, 0.0, SIZE), point.y, clampf(point.z, 0.0, SIZE))
