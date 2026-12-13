class_name HumanInput
extends Node
## The human's hands on the Skirmish: turns mouse input into a selection and Orders (issue #11).
## Orders go through the human Side's gate, the same one the AI uses (ADR-0002).

## How far from a Unit's on-screen body a click may land and still pick it.
const PICK_RADIUS_PX := 14.0
## A left press that moves further than this before release is a box drag, not a click.
const DRAG_THRESHOLD_PX := 6.0

@export var camera: RtsCamera

## The human Side's currently selected Units.
var selection: Array[Unit] = []

## Where the left button went down, while it is held.
var _press_position: Variant = null

@onready var _skirmish: Skirmish = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif _press_position != null:
			_select(_press_position, event.position, event.shift_pressed)
			_press_position = null
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_order_move(event.position)
	elif event.is_action_pressed("ui_cancel"):
		selection.clear()


func _order_move(screen_position: Vector2) -> void:
	var target: Variant = camera.ground_point(screen_position)
	if target != null and not selection.is_empty():
		_skirmish.blue.order_move(selection, Map.clamp_to_bounds(target))


## A click picks one Unit, a drag picks every Unit in the box. Without Shift the pick replaces
## the selection; with Shift a click toggles its Unit and a drag adds its Units (issue #11).
func _select(from: Vector2, to: Vector2, shift: bool) -> void:
	if from.distance_to(to) <= DRAG_THRESHOLD_PX:
		var unit := _unit_at(to)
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


## The human Side's Unit drawn nearest `screen_position`, or null if none is close enough.
func _unit_at(screen_position: Vector2) -> Unit:
	var best: Unit = null
	var best_distance := PICK_RADIUS_PX
	for unit in _own_units():
		var feet := camera.unproject_position(unit.global_position)
		var head := camera.unproject_position(unit.global_position + Vector3.UP * Unit.HEIGHT)
		var distance := screen_position.distance_to(Geometry2D.get_closest_point_to_segment(screen_position, feet, head))
		if distance <= best_distance:
			best = unit
			best_distance = distance
	return best


func _own_units() -> Array[Unit]:
	return _skirmish.units.filter(func(unit: Unit) -> bool: return unit.side == _skirmish.blue)
