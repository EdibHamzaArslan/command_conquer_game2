# PROTOTYPE — throwaway. Camera rig: this node is the focus point on the ground,
# a Camera3D child sits at (pitch, distance) behind it. Three structurally different variants.
extends Node3D

const VARIANTS := [
	{"name": "A fixed angle, zoom = height only", "pitch_near": 55.0, "pitch_far": 55.0,
		"dist_near": 12.0, "dist_far": 55.0, "pan": 1.0, "rotate": false},
	{"name": "B rotate (Q/E, Alt+MMB) + zoom tilts pitch", "pitch_near": 35.0, "pitch_far": 65.0,
		"dist_near": 8.0, "dist_far": 60.0, "pan": 1.0, "rotate": true},
	{"name": "C steep overhead, faster pan", "pitch_near": 72.0, "pitch_far": 80.0,
		"dist_near": 18.0, "dist_far": 45.0, "pan": 1.4, "rotate": false},
]

var cam: Camera3D
var variant := 0
var zoom := 0.5          # 0 = closest, 1 = farthest; wheel moves this
var _zoom_smooth := 0.5
var yaw := 0.0
var edge_pan := true
var wasd_pans := true     # set by the key-scheme toggle in main
var bounds := 58.0

var pitch_deg := 0.0
var dist := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 400.0
	add_child(cam)
	cam.make_current()
	_apply(0.0)


func set_variant(i: int) -> void:
	variant = i
	if not VARIANTS[i]["rotate"]:
		yaw = 0.0


func center_on(p: Vector3) -> void:
	global_position = Vector3(p.x, 0, p.z)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.07, 0.0, 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.07, 0.0, 1.0)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
		if VARIANTS[variant]["rotate"] and event.alt_pressed:
			yaw -= event.relative.x * 0.006
		else:
			# Grab-the-ground drag pan.
			var k := dist * 0.0022
			_pan(Vector2(-event.relative.x, -event.relative.y) * k)


func _pan(d: Vector2) -> void:
	var right := global_transform.basis.x
	var fwd := -global_transform.basis.z
	right.y = 0
	fwd.y = 0
	global_position += right.normalized() * d.x + fwd.normalized() * (-d.y)
	global_position.x = clampf(global_position.x, -bounds, bounds)
	global_position.z = clampf(global_position.z, -bounds, bounds)


func _process(delta: float) -> void:
	var v: Dictionary = VARIANTS[variant]
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT): dir.x -= 1
	if Input.is_key_pressed(KEY_RIGHT): dir.x += 1
	if Input.is_key_pressed(KEY_UP): dir.y -= 1
	if Input.is_key_pressed(KEY_DOWN): dir.y += 1
	if wasd_pans and not Input.is_key_pressed(KEY_CTRL):
		if Input.is_key_pressed(KEY_A): dir.x -= 1
		if Input.is_key_pressed(KEY_D): dir.x += 1
		if Input.is_key_pressed(KEY_W): dir.y -= 1
		if Input.is_key_pressed(KEY_S): dir.y += 1
	if edge_pan and DisplayServer.window_is_focused():
		var vp := get_viewport()
		var m := vp.get_mouse_position()
		var size := vp.get_visible_rect().size
		var e := 8.0
		if m.x <= e: dir.x -= 1
		if m.x >= size.x - e: dir.x += 1
		if m.y <= e: dir.y -= 1
		if m.y >= size.y - e: dir.y += 1
	if dir != Vector2.ZERO:
		_pan(dir.normalized() * dist * 1.1 * v["pan"] * delta)
	if v["rotate"]:
		if Input.is_key_pressed(KEY_Q): yaw += 1.8 * delta
		if Input.is_key_pressed(KEY_E): yaw -= 1.8 * delta
	_apply(delta)


func _apply(delta: float) -> void:
	var v: Dictionary = VARIANTS[variant]
	_zoom_smooth = zoom if delta == 0.0 else lerpf(_zoom_smooth, zoom, clampf(12.0 * delta, 0.0, 1.0))
	pitch_deg = lerpf(v["pitch_near"], v["pitch_far"], _zoom_smooth)
	dist = lerpf(v["dist_near"], v["dist_far"], _zoom_smooth)
	rotation.y = yaw
	var p := deg_to_rad(pitch_deg)
	cam.position = Vector3(0, sin(p) * dist, cos(p) * dist)
	cam.rotation = Vector3(-p, 0, 0)
