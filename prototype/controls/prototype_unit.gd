# PROTOTYPE — throwaway. Answers "Do selection, moving and the camera feel right?" (issue #11).
# A Unit stand-in: a mesh, a selection ring, a NavigationAgent3D with RVO avoidance.
# No physics body: picking is done in screen space, and the navmesh keeps Units off obstacles.
extends Node3D

var kind := "rifle"
var speed := 5.0
var agent: NavigationAgent3D
var ring: MeshInstance3D
var moving := false
var attack_move := false
var _safe_velocity := Vector3.ZERO
var _stuck_time := 0.0


func setup(p_kind: String) -> void:
	kind = p_kind
	var body := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	var ring_radius := 0.6
	if kind == "rifle":
		var m := CapsuleMesh.new()
		m.radius = 0.35
		m.height = 1.4
		body.mesh = m
		body.position.y = 0.7
		mat.albedo_color = Color(0.42, 0.45, 0.3)
		speed = 5.0
	else:
		var b := BoxMesh.new()
		b.size = Vector3(1.6, 0.9, 2.2)
		body.mesh = b
		body.position.y = 0.45
		mat.albedo_color = Color(0.32, 0.34, 0.36)
		speed = 7.0
		ring_radius = 1.4
	body.material_override = mat
	add_child(body)

	# Team-colour accent so facing is readable.
	var accent := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.3, 0.2, 0.3)
	accent.mesh = am
	accent.position = Vector3(0, body.position.y * 2 + 0.1, 0.25 if kind == "rifle" else 0.8)
	var amat := StandardMaterial3D.new()
	amat.albedo_color = Color(0.2, 0.45, 1.0)
	accent.material_override = amat
	add_child(accent)

	ring = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = ring_radius
	t.outer_radius = ring_radius + 0.12
	ring.mesh = t
	ring.position.y = 0.05
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.3, 1.0, 0.4)
	ring.material_override = rmat
	ring.visible = false
	add_child(ring)

	agent = NavigationAgent3D.new()
	agent.radius = 0.5 if kind == "rifle" else 1.2
	agent.height = 1.5
	agent.max_speed = speed
	agent.avoidance_enabled = true
	agent.neighbor_distance = 8.0
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.6
	agent.velocity_computed.connect(func(v: Vector3) -> void: _safe_velocity = v)
	add_child(agent)


func _ready() -> void:
	# The agent needs a target or its safe velocity is always zero (pathfinding research).
	agent.target_position = global_position


func set_selected(on: bool) -> void:
	ring.visible = on


func order_move(target: Vector3, attack: bool) -> void:
	agent.target_position = target
	moving = true
	attack_move = attack
	_stuck_time = 0.0


func stop() -> void:
	agent.target_position = global_position
	moving = false
	attack_move = false


func _physics_process(delta: float) -> void:
	var desired := Vector3.ZERO
	if moving:
		if agent.is_navigation_finished():
			moving = false
		else:
			var to := agent.get_next_path_position() - global_position
			to.y = 0
			if to.length() > 0.01:
				desired = to.normalized() * speed
	# Idle Units still feed RVO, so they shuffle aside for passing Units.
	agent.velocity = desired

	var v := _safe_velocity
	v.y = 0
	if moving:
		# Give up when jammed near the goal (crowding onto one point).
		var near_goal := global_position.distance_to(agent.target_position) < 6.0
		_stuck_time = _stuck_time + delta if near_goal and v.length() < speed * 0.25 else 0.0
		if _stuck_time > 0.6:
			stop()
	if v.length() > 0.05:
		global_position += v * delta
		var map := get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			global_position = NavigationServer3D.map_get_closest_point(map, global_position)
		rotation.y = lerp_angle(rotation.y, atan2(v.x, v.z), clampf(10.0 * delta, 0.0, 1.0))
