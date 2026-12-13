# PROTOTYPE — throwaway. Answers "Do selection, moving and the camera feel right?" (issue #11).
# Builds the whole test map in code: flat ground, box obstacles, a wall with a chokepoint,
# a navmesh baked from colliders, Units, the camera rig, a HUD that shows live state.
extends Node3D

const Unit := preload("res://prototype_unit.gd")
const CameraRig := preload("res://prototype_camera.gd")

const FORMATIONS := ["same point (RVO sorts it out)", "keep relative offsets", "box formation facing the move"]
const DRAG_PX := 6.0
const DOUBLE_CLICK_S := 0.3
const DOUBLE_TAP_S := 0.35

var rig: Node3D
var nav_region: NavigationRegion3D
var units: Array = []
var selected: Array = []
var groups := {}            # digit -> Array of Units
var formation_mode := 1
var wasd_scheme := true     # true: WASD+arrows pan, Ctrl+RMB attack-move, X stop. false: arrows pan, A attack-move, S stop.
var big_army := false
var attack_armed := false
var mouse_down := false
var dragging := false
var drag_start := Vector2.ZERO
var last_click_t := -10.0
var last_tap := {"digit": -1, "t": -10.0}
var last_order := "-"
var hud: Label
var overlay: Control
var marker: MeshInstance3D
var marker_t := 0.0


func _ready() -> void:
	_build_world()
	rig = CameraRig.new()
	add_child(rig)
	rig.center_on(Vector3(-36, 0, 0))
	_build_hud()
	_spawn_units(30)
	_set_edge_pan(true)


# ---------- world ----------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)

	nav_region = NavigationRegion3D.new()
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.agent_radius = 0.5
	nm.agent_height = 1.5
	nav_region.navigation_mesh = nm
	add_child(nav_region)

	_add_box(Vector3(0, -0.5, 0), Vector3(120, 1, 120), Color(0.36, 0.42, 0.3))  # ground
	# North-south wall with one 8 m chokepoint at z = 0.
	_add_box(Vector3(0, 1.5, -32), Vector3(2, 3, 56), Color(0.5, 0.48, 0.44))
	_add_box(Vector3(0, 1.5, 32), Vector3(2, 3, 56), Color(0.5, 0.48, 0.44))
	for p in [Vector3(-22, 1, -14), Vector3(-30, 1, 16), Vector3(-14, 1, 8), Vector3(20, 1, -10),
			Vector3(28, 1, 18), Vector3(-44, 1, -30), Vector3(36, 1, -36)]:
		_add_box(p, Vector3(5, 2, 5), Color(0.45, 0.4, 0.35))
	nav_region.bake_navigation_mesh(false)

	marker = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.6
	cyl.bottom_radius = 0.6
	cyl.height = 0.05
	marker.mesh = cyl
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mm
	marker.visible = false
	add_child(marker)


func _add_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	body.add_child(mesh)
	nav_region.add_child(body)


func _spawn_units(n: int) -> void:
	for u in units:
		u.queue_free()
	units.clear()
	selected.clear()
	groups.clear()
	var cols := int(ceil(sqrt(n)))
	for i in n:
		var u := Unit.new()
		u.setup("tank" if i % 3 == 2 else "rifle")
		u.position = Vector3(-48 + (i % cols) * 2.6, 0, -12 + (i / cols) * 2.6)
		add_child(u)
		units.append(u)


# ---------- HUD ----------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	layer.add_child(overlay)
	var panel := PanelContainer.new()
	panel.position = Vector2(10, 10)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panel)
	hud = Label.new()
	panel.add_child(hud)


func _draw_overlay() -> void:
	if dragging:
		var r := Rect2(drag_start, overlay.get_local_mouse_position() - drag_start).abs()
		overlay.draw_rect(r, Color(0.3, 1.0, 0.4, 0.12), true)
		overlay.draw_rect(r, Color(0.3, 1.0, 0.4, 0.9), false, 1.5)


func _update_hud() -> void:
	var counts := {"rifle": 0, "tank": 0}
	for u in selected:
		counts[u.kind] += 1
	var gtxt := ""
	for d in range(1, 10):
		if groups.has(d) and not groups[d].is_empty():
			gtxt += "%d:%d  " % [d, groups[d].size()]
	var keys := ("WASD + arrows pan | attack-move = Ctrl+RMB | stop = X" if wasd_scheme
			else "arrows pan only | attack-move = A then LMB | stop = S")
	var lines := [
		"PROTOTYPE: controls feel test (issue #11). Throwaway.",
		"Camera [F1/F2/F3]: %s" % rig.VARIANTS[rig.variant]["name"],
		"    pitch %.0f deg | distance %.0f m | yaw %.0f deg" % [rig.pitch_deg, rig.dist, rad_to_deg(rig.yaw)],
		"Edge pan [F4]: %s" % ("on (mouse confined to window)" if rig.edge_pan else "off"),
		"Key scheme [F6]: %s" % keys,
		"Group move [F5]: %s" % FORMATIONS[formation_mode],
		"Army [F8]: %d Units | FPS %d" % [units.size(), Engine.get_frames_per_second()],
		"Selected: %d  (%d rifle, %d tank)" % [selected.size(), counts["rifle"], counts["tank"]],
		"Groups [Ctrl+N set, Shift+N add, N recall, N N centre]: %s" % (gtxt if gtxt != "" else "none"),
		"Last order: %s" % last_order,
	]
	if attack_armed:
		lines.append(">> ATTACK-MOVE ARMED: left-click the ground (RMB/Esc cancels)")
	hud.text = "\n".join(lines)


func _process(delta: float) -> void:
	if marker.visible:
		marker_t -= delta
		marker.scale = Vector3.ONE * (1.0 + (0.5 - marker_t) * 1.5)
		marker.visible = marker_t > 0.0
	_update_hud()


# ---------- input ----------

func _set_edge_pan(on: bool) -> void:
	rig.edge_pan = on
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED if on else Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_on_key(event)
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion and mouse_down:
		if not dragging and event.position.distance_to(drag_start) > DRAG_PX:
			dragging = true
		overlay.queue_redraw()


func _on_key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_F1, KEY_F2, KEY_F3:
			rig.set_variant(e.keycode - KEY_F1)
			return
		KEY_F4:
			_set_edge_pan(not rig.edge_pan)
			return
		KEY_F5:
			formation_mode = (formation_mode + 1) % FORMATIONS.size()
			return
		KEY_F6:
			wasd_scheme = not wasd_scheme
			rig.wasd_pans = wasd_scheme
			attack_armed = false
			return
		KEY_F8:
			big_army = not big_army
			_spawn_units(150 if big_army else 30)
			return
		KEY_ESCAPE:
			if attack_armed:
				attack_armed = false
			else:
				_select([], false)
			return
	if e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_9:
		_on_group_key(e.physical_keycode - KEY_0, e)
		return
	if wasd_scheme:
		if e.keycode == KEY_X:
			_stop_selected()
	else:
		if e.keycode == KEY_A and not selected.is_empty():
			attack_armed = true
		elif e.keycode == KEY_S:
			_stop_selected()


func _on_group_key(d: int, e: InputEventKey) -> void:
	if e.ctrl_pressed:
		groups[d] = selected.duplicate()
		last_order = "group %d = %d Units" % [d, selected.size()]
	elif e.shift_pressed:
		var g: Array = groups.get(d, [])
		for u in selected:
			if not g.has(u):
				g.append(u)
		groups[d] = g
	else:
		var now := Time.get_ticks_msec() / 1000.0
		var g: Array = groups.get(d, [])
		if g.is_empty():
			return
		if last_tap["digit"] == d and now - last_tap["t"] < DOUBLE_TAP_S:
			rig.center_on(_centroid(g))
		_select(g.duplicate(), false)
		last_tap = {"digit": d, "t": now}


func _on_mouse_button(e: InputEventMouseButton) -> void:
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if attack_armed:
				attack_armed = false
				var p = _mouse_ground(e.position)
				if p != null:
					_issue_move(p, true)
				return
			mouse_down = true
			dragging = false
			drag_start = e.position
		elif mouse_down:
			mouse_down = false
			if dragging:
				_box_select(Rect2(drag_start, e.position - drag_start).abs(), e.shift_pressed)
			else:
				_click_select(e.position, e.shift_pressed)
			dragging = false
			overlay.queue_redraw()
	elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		if attack_armed:
			attack_armed = false
			return
		var p = _mouse_ground(e.position)
		if p != null:
			_issue_move(p, wasd_scheme and e.ctrl_pressed)


# ---------- selection ----------

func _select(list: Array, add: bool) -> void:
	if not add:
		for u in selected:
			u.set_selected(false)
		selected.clear()
	for u in list:
		if not selected.has(u):
			selected.append(u)
			u.set_selected(true)


func _screen_pos(u: Node3D) -> Variant:
	var c: Camera3D = rig.cam
	var p := u.global_position + Vector3(0, 0.6, 0)
	if c.is_position_behind(p):
		return null
	return c.unproject_position(p)


func _click_select(pos: Vector2, shift: bool) -> void:
	var c: Camera3D = rig.cam
	var best = null
	var best_d := INF
	for u in units:
		var sp = _screen_pos(u)
		if sp == null:
			continue
		var r: float = u.agent.radius
		var edge := c.unproject_position(u.global_position + Vector3(0, 0.6, 0) + c.global_transform.basis.x * r)
		var pick_r: float = sp.distance_to(edge) + 6.0
		var d: float = sp.distance_to(pos)
		if d < pick_r and d < best_d:
			best = u
			best_d = d
	var now := Time.get_ticks_msec() / 1000.0
	var double := now - last_click_t < DOUBLE_CLICK_S
	last_click_t = now
	if best == null:
		if not shift:
			_select([], false)
		return
	if double:
		# Double-click: every on-screen Unit of the same type.
		var screen := get_viewport().get_visible_rect()
		var same := []
		for u in units:
			var sp = _screen_pos(u)
			if u.kind == best.kind and sp != null and screen.has_point(sp):
				same.append(u)
		_select(same, shift)
	elif shift and selected.has(best):
		selected.erase(best)
		best.set_selected(false)
	else:
		_select([best], shift)


func _box_select(r: Rect2, shift: bool) -> void:
	var hits := []
	for u in units:
		var sp = _screen_pos(u)
		if sp != null and r.has_point(sp):
			hits.append(u)
	_select(hits, shift)


# ---------- orders ----------

func _mouse_ground(pos: Vector2) -> Variant:
	var c: Camera3D = rig.cam
	return Plane(Vector3.UP, 0).intersects_ray(c.project_ray_origin(pos), c.project_ray_normal(pos))


func _centroid(list: Array) -> Vector3:
	var s := Vector3.ZERO
	for u in list:
		s += u.global_position
	return s / max(1, list.size())


func _stop_selected() -> void:
	for u in selected:
		u.stop()
	last_order = "stop (%d)" % selected.size()


func _issue_move(target: Vector3, attack: bool) -> void:
	if selected.is_empty():
		return
	var n := selected.size()
	var c := _centroid(selected)
	var slots := {}
	match formation_mode:
		0:
			for u in selected:
				slots[u] = target
		1:
			# Keep the group's shape, but squash a spread-out group to a sane radius.
			var max_r := sqrt(n) * 1.8
			var far := 0.0
			for u in selected:
				far = max(far, (u.global_position - c).length())
			var k: float = min(1.0, max_r / max(far, 0.01))
			for u in selected:
				slots[u] = target + (u.global_position - c) * k
		2:
			var facing := target - c
			facing.y = 0
			facing = facing.normalized() if facing.length() > 0.1 else Vector3.FORWARD
			var right := facing.cross(Vector3.UP)
			var has_tank := selected.any(func(u): return u.kind == "tank")
			var spacing := 3.0 if has_tank else 1.8
			var cols := int(ceil(sqrt(n)))
			var rows := int(ceil(float(n) / cols))
			# Front-most Units take the front rows; left-right order is kept inside a row.
			var order := selected.duplicate()
			order.sort_custom(func(a, b): return (a.global_position - c).dot(facing) > (b.global_position - c).dot(facing))
			for row in rows:
				var row_units := order.slice(row * cols, min(n, (row + 1) * cols))
				row_units.sort_custom(func(a, b): return (a.global_position - c).dot(right) < (b.global_position - c).dot(right))
				for i in row_units.size():
					var x := (i - (row_units.size() - 1) / 2.0) * spacing
					slots[row_units[i]] = target + right * x - facing * row * spacing
	var map := get_world_3d().navigation_map
	for u in selected:
		u.order_move(NavigationServer3D.map_get_closest_point(map, slots[u]), attack)
	last_order = "%s %d Units -> (%.0f, %.0f), %s" % [
		"ATTACK-MOVE" if attack else "move", n, target.x, target.z, FORMATIONS[formation_mode]]
	marker.global_position = target + Vector3(0, 0.05, 0)
	(marker.material_override as StandardMaterial3D).albedo_color = Color(1, 0.25, 0.2) if attack else Color(0.3, 1, 0.4)
	marker.visible = true
	marker_t = 0.5
