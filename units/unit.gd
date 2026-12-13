class_name Unit
extends CharacterBody3D
## A mobile Entity. Moves on the navmesh with a NavigationAgent3D and RVO avoidance (issue #6).

## A moving Unit this close to its goal...
const JAM_NEAR_GOAL := 6.0
## ...and slower than this fraction of its top speed...
const JAM_SPEED_FRACTION := 0.25
## ...for this long gives up its move (issue #11), so a crowd sent to one point comes to rest.
const JAM_GIVE_UP_SECONDS := 0.6

var side: Side
var type: UnitType

var _jammed_seconds := 0.0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _view: MeshInstance3D = $View


func _ready() -> void:
	_apply_body_size()
	var material := StandardMaterial3D.new()
	material.albedo_color = side.color
	_view.material_override = material
	_agent.max_speed = type.speed
	_agent.radius = type.radius
	_agent.target_position = global_position
	_agent.velocity_computed.connect(_on_velocity_computed)


## Sizes the collision shape and drawn body from the UnitType (ADR-0002: stats live in the type).
func _apply_body_size() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = type.radius
	shape.height = type.height
	$Shape.shape = shape
	$Shape.position.y = type.height / 2.0
	var body := CapsuleMesh.new()
	body.radius = type.radius
	body.height = type.height
	_view.mesh = body
	_view.position.y = type.height / 2.0
	$View/SelectionRing.position.y = 0.05 - type.height / 2.0


## Starts moving toward the navmesh point nearest `target` (issue #11). Called by the owning
## Side's gate only.
func move_to(target: Vector3) -> void:
	_jammed_seconds = 0.0
	var map := _agent.get_navigation_map()
	# Until the map has synced a navmesh there is nothing to snap to, and the query answers ZERO.
	if NavigationServer3D.map_get_closest_point_owner(map, target).is_valid():
		var on_mesh := NavigationServer3D.map_get_closest_point(map, target)
		# Keep the ground height: the navmesh floats above the ground, and a target up there
		# stays further than target_desired_distance from a body standing on the ground.
		target = Vector3(on_mesh.x, target.y, on_mesh.z)
	_agent.target_position = target


func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	if not _agent.is_navigation_finished():
		_give_up_if_jammed(delta)
	if not _agent.is_navigation_finished():
		desired = global_position.direction_to(_agent.get_next_path_position())
		desired.y = 0.0
		desired = desired.normalized() * type.speed
	_agent.velocity = desired


func _give_up_if_jammed(delta: float) -> void:
	var near_goal := global_position.distance_to(_agent.target_position) < JAM_NEAR_GOAL
	var slow := velocity.length() < type.speed * JAM_SPEED_FRACTION
	_jammed_seconds = _jammed_seconds + delta if near_goal and slow else 0.0
	if _jammed_seconds > JAM_GIVE_UP_SECONDS:
		_agent.target_position = global_position


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	velocity = safe_velocity
	move_and_slide()


## Draws or hides the whole Unit. The human Side doesn't see an enemy Unit outside its Vision
## (issue #15). Visual only; no rule reads it.
func show_seen(on: bool) -> void:
	_view.visible = on


## Shows or hides the selection ring. Visual only; no rule reads it.
func show_selected(on: bool) -> void:
	$View/SelectionRing.visible = on
