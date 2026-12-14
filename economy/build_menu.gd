class_name BuildMenu
extends RefCounted
## A Side's Build menu (issue #4): builds one Structure at a time, paid in full upfront. A built
## Structure waits Ready, for any time, until the Side places it or cancels it for a full refund.

enum State { IDLE, BUILDING, READY }

var state := State.IDLE
## The Structure building or Ready, or null.
var type: StructureType = null
## Seconds of building done so far.
var progress := 0.0
## What the Side paid for `type`: refunds give back exactly this.
var _paid := 0


## Starts building `type`, paying its cost from `side`. Refused, changing nothing, while another
## Structure is building or Ready, or if the Side can't afford it.
func start(p_type: StructureType, side: Side) -> bool:
	if state != State.IDLE or side.supply < p_type.cost:
		return false
	side.supply -= p_type.cost
	_paid = p_type.cost
	type = p_type
	progress = 0.0
	state = State.BUILDING
	return true


## Builds on for `delta` s. Build time is fixed per type (issue #4).
func advance(delta: float) -> void:
	if state != State.BUILDING:
		return
	progress += delta
	if progress >= type.build_time:
		state = State.READY


## Cancels what is building or Ready and refunds `side` in full. Does nothing when idle.
func cancel(side: Side) -> void:
	if state == State.IDLE:
		return
	side.supply += _paid
	_clear()


## Hands over the Ready Structure's type for placing and frees the menu. Null unless Ready.
func take() -> StructureType:
	if state != State.READY:
		return null
	var ready := type
	_clear()
	return ready


## How far building has got, 0 to 1.
func fraction() -> float:
	if type == null:
		return 0.0
	return 1.0 if type.build_time <= 0.0 else clampf(progress / type.build_time, 0.0, 1.0)


func _clear() -> void:
	state = State.IDLE
	type = null
	progress = 0.0
	_paid = 0
