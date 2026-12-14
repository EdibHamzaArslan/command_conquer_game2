class_name HumanInput
extends Node
## The human's hands on the Skirmish: turns mouse and number keys into a selection and Orders
## (issues #11, #5, #3, #4). Right-click orders a move, an attack on a seen enemy Unit or
## Structure, or for trucks a gather from the cache clicked; Ctrl+right-click on the ground orders
## an Attack-move. (A is taken: WASD pans the camera.) In placement mode a ghost footprint follows
## the cursor; left-click places the Ready Structure, right-click or Esc leaves the mode.
## Left-clicking one of the human's own Structures (where no own Unit is) selects it instead, for
## the panel to show its production queue; a selected Defence Turret takes right-click attacks.
## Orders go through the human Side's gate, the same one the AI uses (ADR-0002).

## How far from a Unit's on-screen body a click may land and still pick it.
const PICK_RADIUS_PX := 14.0
## A left press that moves further than this before release is a box drag, not a click.
const DRAG_THRESHOLD_PX := 6.0
## A second tap of the same control-group key within this many ms centres the camera on the group.
const DOUBLE_TAP_MSEC := 350

@export var camera: RtsCamera

## The human Side's currently selected Units.
var selection: Array[Unit] = []
## The on-screen Build menu and production queue control.
var panel: BuildMenuPanel
## The human Side's selected Structure, or null. Selecting Units clears it, and the other way round.
var selected_structure: Structure = null

## Where the left button went down, while it is held.
var _press_position: Variant = null
## The Units currently drawn as selected, to sync the selection rings with `selection`.
var _shown: Array[Unit] = []
## Control groups by number key: KEY_1..KEY_9 -> Array[Unit]. Each holds its own copy of Units.
var _groups := {}
## The group key last tapped to recall, and when, to spot a double tap.
var _last_recall_key := KEY_NONE
var _last_recall_msec := 0
var _drag_box := ColorRect.new()
## Whether the ghost of the Ready Structure follows the cursor (issue #4).
var placing := false
var _ghost := MeshInstance3D.new()
var _ghost_material := StandardMaterial3D.new()

@onready var _skirmish: Skirmish = get_parent()


func _ready() -> void:
	var layer := CanvasLayer.new()
	_drag_box.color = Color(0.6, 0.9, 0.6, 0.2)
	_drag_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_box.visible = false
	layer.add_child(_drag_box)
	panel = BuildMenuPanel.new()
	panel.input = self
	panel.skirmish = _skirmish
	layer.add_child(panel)
	add_child(layer)
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.material_override = _ghost_material
	_ghost.visible = false
	_skirmish.add_child.call_deferred(_ghost)


func _process(_delta: float) -> void:
	_update_ghost()
	selection.assign(_live(selection))
	if not selection.is_empty() or not (is_instance_valid(selected_structure) and selected_structure.is_alive()):
		selected_structure = null
	if _shown == selection:
		return
	for unit in _shown:
		if is_instance_valid(unit):
			unit.show_selected(false)
	for unit in selection:
		unit.show_selected(true)
	_shown = selection.duplicate()


## Enters placement mode for the Ready Structure. Does nothing unless one is Ready.
func begin_placement() -> void:
	placing = _skirmish.human.build_menu.state == BuildMenu.State.READY


## Leaves placement mode. The Structure stays Ready (issue #4).
func end_placement() -> void:
	placing = false
	_ghost.visible = false


## Places the Ready Structure at the ground under `screen_position`. Placement mode ends when it
## is placed; an invalid spot changes nothing.
func place_at(screen_position: Vector2) -> void:
	var point: Variant = camera.ground_point(screen_position)
	if point != null and _skirmish.human.order_place(point):
		end_placement()


func _update_ghost() -> void:
	if placing and _skirmish.human.build_menu.state != BuildMenu.State.READY:
		end_placement()  # cancelled from the panel, or the Command Post was lost
	if not placing:
		return
	var point: Variant = camera.ground_point(get_viewport().get_mouse_position())
	_ghost.visible = point != null
	if point == null:
		return
	var rect := _skirmish.human.placement_rect(point)
	var box := _ghost.mesh as BoxMesh
	if box == null:
		box = BoxMesh.new()
		_ghost.mesh = box
	box.size = Vector3(rect.size.x, 0.4, rect.size.y)
	_ghost.global_position = Vector3(rect.get_center().x, 0.2, rect.get_center().y)
	var valid := _skirmish.human.can_place(point)
	_ghost_material.albedo_color = Color(0.2, 0.9, 0.3, 0.45) if valid else Color(0.95, 0.2, 0.2, 0.45)


func _unhandled_input(event: InputEvent) -> void:
	if placing and _placement_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif _press_position != null:
			_select(_press_position, event.position, event.shift_pressed)
			_press_position = null
			_drag_box.visible = false
	elif event is InputEventMouseMotion and _press_position != null:
		var box := Rect2(_press_position, Vector2.ZERO).expand(event.position)
		_drag_box.visible = _press_position.distance_to(event.position) > DRAG_THRESHOLD_PX
		_drag_box.position = box.position
		_drag_box.size = box.size
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_order(event.position, event.ctrl_pressed)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		_on_group_key(event.keycode, event.ctrl_pressed, event.shift_pressed)
	elif event.is_action_pressed("ui_cancel"):
		selection.clear()
		selected_structure = null


## Placement mode's own input: left-click places, right-click or Esc leaves. True if consumed.
func _placement_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		place_at(event.position)
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		end_placement()
		return true
	if event.is_action_pressed("ui_cancel"):
		end_placement()
		return true
	return false


## Ctrl+N saves the selection as group N, Shift+N adds the selection to it, and N recalls it.
## Tapping N twice quickly also centres the camera on the group.
func _on_group_key(key: Key, ctrl: bool, shift: bool) -> void:
	var group: Array[Unit] = []
	group.assign(_live(_groups.get(key, [])))
	if ctrl:
		_groups[key] = selection.duplicate()
	elif shift:
		for unit in selection:
			if unit not in group:
				group.append(unit)
		_groups[key] = group
	elif not group.is_empty():
		_groups[key] = group
		selection.assign(group)
		var now := Time.get_ticks_msec()
		if key == _last_recall_key and now - _last_recall_msec <= DOUBLE_TAP_MSEC:
			camera.focus = _centroid(group)
		_last_recall_key = key
		_last_recall_msec = now


static func _centroid(units: Array[Unit]) -> Vector3:
	var sum := Vector3.ZERO
	for unit in units:
		sum += unit.global_position
	return sum / units.size()


## Orders the selection at `screen_position`: an attack on the seen enemy drawn there, otherwise
## a move (or with `attack_move`, an Attack-move) to the ground there.
func _order(screen_position: Vector2, attack_move: bool) -> void:
	selection.assign(_live(selection))  # one dead Unit would make the gate refuse the whole Order
	var enemy: Node3D = _unit_at(screen_position, _seen_enemies())
	var target: Variant = camera.ground_point(screen_position)
	if enemy == null and target != null:
		enemy = _structure_at(target)
	if selection.is_empty():
		# Only the turret takes Orders among Structures (issue #5).
		if enemy and is_instance_valid(selected_structure) and selected_structure.is_armed():
			_skirmish.human.order_structure_attack(selected_structure, enemy)
		return
	if enemy:
		_skirmish.human.order_attack(selection, enemy)
		return
	if target == null:
		return
	var cache := _cache_at(target)
	if cache and selection.all(func(unit: Unit) -> bool: return unit.type.gathers):
		_skirmish.human.order_gather(selection, cache)
		return
	if attack_move:
		_skirmish.human.order_attack_move(selection, Map.clamp_to_bounds(target))
	else:
		_skirmish.human.order_move(selection, Map.clamp_to_bounds(target))


## The Units in `units` that are still alive: a Unit may die or be freed while held here.
static func _live(units: Array) -> Array:
	return units.filter(func(unit: Variant) -> bool: return is_instance_valid(unit) and unit.is_alive())


## A click picks one Unit, a drag picks every Unit in the box. Without Shift the pick replaces
## the selection; with Shift a click toggles its Unit and a drag adds its Units (issue #11).
func _select(from: Vector2, to: Vector2, shift: bool) -> void:
	if from.distance_to(to) <= DRAG_THRESHOLD_PX:
		var unit := _unit_at(to, _own_units())
		if not shift:
			selection.assign([unit] if unit else [])
			selected_structure = null
			var point: Variant = camera.ground_point(to)
			if unit == null and point != null:
				selected_structure = _own_structure_at(point)
		elif unit in selection:
			selection.erase(unit)
		elif unit:
			selection.append(unit)
	else:
		var boxed := _units_in_box(Rect2(from, Vector2.ZERO).expand(to))
		if not shift:
			selection.assign(boxed)
		else:
			selection.append_array(boxed.filter(func(unit: Unit) -> bool: return unit not in selection))


## The human Side's Units whose on-screen feet lie inside `box` (screen-space test, issue #11).
func _units_in_box(box: Rect2) -> Array[Unit]:
	return _own_units().filter(func(unit: Unit) -> bool:
		return box.has_point(camera.unproject_position(unit.global_position)))


## The Unit among `units` drawn nearest `screen_position`, or null if none is close enough.
func _unit_at(screen_position: Vector2, units: Array[Unit]) -> Unit:
	var best: Unit = null
	var best_distance := PICK_RADIUS_PX
	for unit in units:
		var feet := camera.unproject_position(unit.global_position)
		var head := camera.unproject_position(unit.global_position + Vector3.UP * unit.type.height)
		var distance := screen_position.distance_to(Geometry2D.get_closest_point_to_segment(screen_position, feet, head))
		if distance <= best_distance:
			best = unit
			best_distance = distance
	return best


func _own_units() -> Array[Unit]:
	return _skirmish.units.filter(func(unit: Unit) -> bool: return unit.side == _skirmish.human)


## The human Side's own Structure whose footprint holds the ground `point`, or null.
func _own_structure_at(point: Vector3) -> Structure:
	for structure in _skirmish.structures:
		if structure.side == _skirmish.human and structure.is_alive() \
				and structure.rect().has_point(Vector2(point.x, point.z)):
			return structure
	return null


## The seen enemy Structure whose footprint holds the ground `point`, or null (ADR-0003).
func _structure_at(point: Vector3) -> Structure:
	for structure in _skirmish.structures:
		if structure.side != _skirmish.human and structure.rect().has_point(Vector2(point.x, point.z)) \
				and _skirmish.human.vision.sees_any(structure.rect()):
			return structure
	return null


## The cache whose square (with a little slack) holds the ground `point`, or null.
func _cache_at(point: Vector3) -> SupplyCache:
	for cache in _skirmish.caches:
		if cache.rect().grow(1.0).has_point(Vector2(point.x, point.z)):
			return cache
	return null


## The enemy Units the human Side sees now: the only ones it may pick (ADR-0003).
func _seen_enemies() -> Array[Unit]:
	return _skirmish.units.filter(func(unit: Unit) -> bool:
		return unit.side != _skirmish.human and _skirmish.human.vision.sees(unit.global_position))
