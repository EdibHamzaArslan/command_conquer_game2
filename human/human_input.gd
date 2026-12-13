class_name HumanInput
extends Node
## The human's hands on the Skirmish: turns mouse and number keys into a selection and Orders
## (issues #11, #5). Right-click orders a move, or an attack on a seen enemy; Ctrl+right-click
## on the ground orders an Attack-move. (A is taken: WASD pans the camera.)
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

@onready var _skirmish: Skirmish = get_parent()


func _ready() -> void:
	var layer := CanvasLayer.new()
	_drag_box.color = Color(0.6, 0.9, 0.6, 0.2)
	_drag_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_box.visible = false
	layer.add_child(_drag_box)
	add_child(layer)


func _process(_delta: float) -> void:
	selection.assign(_live(selection))
	if _shown == selection:
		return
	for unit in _shown:
		if is_instance_valid(unit):
			unit.show_selected(false)
	for unit in selection:
		unit.show_selected(true)
	_shown = selection.duplicate()


func _unhandled_input(event: InputEvent) -> void:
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
	if selection.is_empty():
		return
	var enemy := _unit_at(screen_position, _seen_enemies())
	if enemy:
		_skirmish.human.order_attack(selection, enemy)
		return
	var target: Variant = camera.ground_point(screen_position)
	if target == null:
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


## The enemy Units the human Side sees now: the only ones it may pick (ADR-0003).
func _seen_enemies() -> Array[Unit]:
	return _skirmish.units.filter(func(unit: Unit) -> bool:
		return unit.side != _skirmish.human and _skirmish.human.vision.sees(unit.global_position))
