class_name ProductionQueue
extends RefCounted
## One producer's Unit queue (issue #10): Units are paid in full when queued and come out one at
## a time, in order. Each producer has its own.

## Each entry: { "type": UnitType, "paid": int }. The front one is in production.
var _entries: Array[Dictionary] = []
## Seconds of production done on the front entry.
var progress := 0.0


## Queues `type`, paying its cost from `side`. Refused, changing nothing, when the queue is full
## or the Side can't afford it.
func enqueue(type: UnitType, side: Side) -> bool:
	if _entries.size() >= Economy.QUEUE_DEPTH or side.supply < type.cost:
		return false
	side.supply -= type.cost
	_entries.append({ "type": type, "paid": type.cost })
	return true


## Produces for `delta` s. Returns the type of the Unit finished this step, or null.
func advance(delta: float) -> UnitType:
	if _entries.is_empty():
		return null
	progress += delta
	var front: UnitType = _entries[0].type
	if progress < front.build_time:
		return null
	_entries.pop_front()
	progress = 0.0
	return front


## Cancels the last queued Unit and refunds `side` in full. False if the queue is empty.
func cancel_last(side: Side) -> bool:
	if _entries.is_empty():
		return false
	side.supply += _entries.pop_back().paid
	if _entries.is_empty():
		progress = 0.0
	return true


## Cancels every queued Unit whose type `matches`, each with a full refund to `side`, as when a
## Prerequisite is lost (issue #10). Production restarts only if the front Unit was cancelled.
## Returns how many were cancelled.
func cancel_where(matches: Callable, side: Side) -> int:
	var front_cancelled: bool = not _entries.is_empty() and matches.call(_entries[0].type)
	var kept: Array[Dictionary] = []
	for entry in _entries:
		if matches.call(entry.type):
			side.supply += entry.paid
		else:
			kept.append(entry)
	var cancelled := _entries.size() - kept.size()
	if front_cancelled:
		progress = 0.0
	_entries = kept
	return cancelled


## Cancels every queued Unit with a full refund, as when the producer is destroyed.
func refund_all(side: Side) -> void:
	while cancel_last(side):
		pass


func size() -> int:
	return _entries.size()


## The queued types in order, the one in production first.
func types() -> Array[UnitType]:
	var queued: Array[UnitType] = []
	for entry in _entries:
		queued.append(entry.type)
	return queued


## How far the Unit in production is, from 0 to 1. 0 when the queue is empty.
func fraction() -> float:
	return 0.0 if _entries.is_empty() else progress / _entries[0].type.build_time


## The type in production, or null.
func front() -> UnitType:
	return null if _entries.is_empty() else _entries[0].type
