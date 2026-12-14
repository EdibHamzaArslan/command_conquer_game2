class_name Map
extends NavigationRegion3D
## The single Skirmish map: flat 256 x 256 m ground, x east, z south, origin at the north-west corner (issue #13).
## Walls and rocks split its middle third into three Lanes. It owns the navmesh. The obstacles and
## Structure footprints are cut out of it by rebaking (issue #6), one bake at a time, off the main
## thread.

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
## Impassable ground (issue #13, Layout A), as ground Rect2s (x, z). Blue's items first, then Red's,
## each the 180-degree rotation about the centre of the Blue item in the same place.
const OBSTACLES: Array[Rect2] = [
	# North lane wall in two parts beside the plaza, and its cap over the plaza.
	Rect2(72, 69, 41, 48), Rect2(143, 69, 41, 48), Rect2(113, 69, 30, 28),
	# North edge bump, pinching the north flank lane.
	Rect2(113, 0, 30, 18),
	# Rocks by Blue's north exit.
	Rect2(46, 31, 10, 20),
	# South lane wall, its cap, the south edge bump and the rocks by Red's south exit.
	Rect2(143, 139, 41, 48), Rect2(72, 139, 41, 48), Rect2(113, 159, 30, 28),
	Rect2(113, 238, 30, 18),
	Rect2(200, 205, 10, 20),
]
## How tall the obstacles are drawn and block. Cosmetic beyond blocking Units.
const OBSTACLE_HEIGHT := 3.0
## Physics layer of the obstacles: the one Units collide with and the navmesh bake doesn't parse,
## shared with Structures.
const OBSTACLE_LAYER := 4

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
	# Bake from the ground's collider (issue #7); synchronous so the map is walkable as soon as it is
	# ready. The obstacles are cut out as projected obstructions, not parsed: parsed boxes would
	# leave walkable navmesh on their tops.
	NavigationServer3D.parse_source_geometry_data(navigation_mesh, _source, self)
	_add_obstructions()
	NavigationServer3D.bake_from_source_geometry_data(navigation_mesh, _source)
	for rect in OBSTACLES:
		add_child(_obstacle_body(rect))


## A static body that blocks Units on `rect`, drawn as a plain grey block.
static func _obstacle_body(rect: Rect2) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Obstacle"
	body.collision_layer = OBSTACLE_LAYER
	body.collision_mask = 0
	body.position = Vector3(rect.get_center().x, OBSTACLE_HEIGHT / 2.0, rect.get_center().y)
	var size := Vector3(rect.size.x, OBSTACLE_HEIGHT, rect.size.y)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.4, 0.37)
	view.material_override = material
	body.add_child(view)
	return body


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
	_add_obstructions()
	NavigationServer3D.bake_from_source_geometry_data_async(navigation_mesh, _source, _on_baked)


## Replaces the source's projected obstructions with the obstacles and the current holes.
func _add_obstructions() -> void:
	_source.clear_projected_obstructions()
	for rect in OBSTACLES + _holes:
		_source.add_projected_obstruction(PackedVector3Array([
			Vector3(rect.position.x, 0, rect.position.y), Vector3(rect.end.x, 0, rect.position.y),
			Vector3(rect.end.x, 0, rect.end.y), Vector3(rect.position.x, 0, rect.end.y),
		]), -1.0, 10.0, false)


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


## Whether the ground rectangle `rect` (x, z) overlaps an obstacle.
static func blocked(rect: Rect2) -> bool:
	return OBSTACLES.any(func(obstacle: Rect2) -> bool: return obstacle.intersects(rect))


## Whether a ground point lies on the map.
static func contains(point: Vector3) -> bool:
	return point.x >= 0.0 and point.x <= SIZE and point.z >= 0.0 and point.z <= SIZE


## Clamps a point on the ground to the map's bounds.
static func clamp_to_bounds(point: Vector3) -> Vector3:
	return Vector3(clampf(point.x, 0.0, SIZE), point.y, clampf(point.z, 0.0, SIZE))
