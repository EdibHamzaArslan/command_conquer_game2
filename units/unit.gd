class_name Unit
extends CharacterBody3D
## A mobile Entity. Moves on the navmesh with a NavigationAgent3D and RVO avoidance (issue #6).

const HEIGHT := 1.8

var side: Side
var type: UnitType

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _view: MeshInstance3D = $View


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = side.color
	_view.material_override = material
	_agent.max_speed = type.speed
	_agent.radius = type.radius
	_agent.target_position = global_position
	_agent.velocity_computed.connect(_on_velocity_computed)


## Starts moving toward `target`. Called by the owning Side's gate only.
func move_to(target: Vector3) -> void:
	_agent.target_position = target


func _physics_process(_delta: float) -> void:
	var desired := Vector3.ZERO
	if not _agent.is_navigation_finished():
		desired = global_position.direction_to(_agent.get_next_path_position())
		desired.y = 0.0
		desired = desired.normalized() * type.speed
	_agent.velocity = desired


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	velocity = safe_velocity
	move_and_slide()


## Shows or hides the selection ring. Visual only; no rule reads it.
func show_selected(on: bool) -> void:
	$View/SelectionRing.visible = on
