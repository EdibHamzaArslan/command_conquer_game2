class_name RtsCamera
extends Camera3D
## Camera A from issue #11: fixed 55 degree pitch, no rotation. Zoom changes only the distance
## to the focus point (12-55 m, smoothed). Pan with WASD/arrows, screen edge, or middle-drag
## (grab the ground). Pan speed scales with zoom distance; the focus point stays on the map.

const PITCH_DEG := 55.0
const MIN_DISTANCE := 12.0
const MAX_DISTANCE := 55.0
const ZOOM_STEP := 4.0
const ZOOM_SMOOTHING := 12.0
## Pan speed in m/s per metre of zoom distance (placeholder tuning).
const PAN_SPEED_PER_DISTANCE := 1.2
const EDGE_MARGIN_PX := 8.0

## Player setting, on by default (issue #11). While on, the mouse is confined to the window.
@export var edge_pan_enabled := true:
	set(value):
		edge_pan_enabled = value
		if is_inside_tree():
			_apply_mouse_confinement()

## The ground point the camera looks at, always inside the map.
var focus := Vector3(31, 0, 128):
	set(value):
		focus = Map.clamp_to_bounds(Vector3(value.x, 0.0, value.z))
		if is_inside_tree():
			_place()

var _distance := 35.0
var _target_distance := 35.0
var _dragging := false


func _ready() -> void:
	rotation_degrees = Vector3(-PITCH_DEG, 0.0, 0.0)
	_apply_mouse_confinement()
	_place()


func _process(delta: float) -> void:
	var direction := Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")
	if edge_pan_enabled:
		direction += _edge_pan_direction()
	if direction != Vector2.ZERO:
		var step := direction.limit_length(1.0) * _distance * PAN_SPEED_PER_DISTANCE * delta
		focus += Vector3(step.x, 0.0, step.y)
	_distance = lerpf(_distance, _target_distance, 1.0 - exp(-ZOOM_SMOOTHING * delta))
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP when event.pressed:
				_target_distance = clampf(_target_distance - ZOOM_STEP, MIN_DISTANCE, MAX_DISTANCE)
			MOUSE_BUTTON_WHEEL_DOWN when event.pressed:
				_target_distance = clampf(_target_distance + ZOOM_STEP, MIN_DISTANCE, MAX_DISTANCE)
			MOUSE_BUTTON_MIDDLE:
				_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		var before: Variant = ground_point(event.position - event.relative)
		var after: Variant = ground_point(event.position)
		if before != null and after != null:
			focus += before - after


## The point on the ground (y = 0) under `screen_position`, or null if the ray misses it.
func ground_point(screen_position: Vector2) -> Variant:
	return Plane.PLANE_XZ.intersects_ray(project_ray_origin(screen_position), project_ray_normal(screen_position))


func _place() -> void:
	var pitch := deg_to_rad(PITCH_DEG)
	global_position = focus + Vector3(0.0, sin(pitch), cos(pitch)) * _distance


func _edge_pan_direction() -> Vector2:
	var rect := get_viewport().get_visible_rect()
	var mouse := get_viewport().get_mouse_position()
	if not get_window().has_focus() or not rect.has_point(mouse):
		return Vector2.ZERO
	var direction := Vector2.ZERO
	if mouse.x <= rect.position.x + EDGE_MARGIN_PX:
		direction.x -= 1.0
	elif mouse.x >= rect.end.x - EDGE_MARGIN_PX:
		direction.x += 1.0
	if mouse.y <= rect.position.y + EDGE_MARGIN_PX:
		direction.y -= 1.0
	elif mouse.y >= rect.end.y - EDGE_MARGIN_PX:
		direction.y += 1.0
	return direction


func _apply_mouse_confinement() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED if edge_pan_enabled else Input.MOUSE_MODE_VISIBLE
