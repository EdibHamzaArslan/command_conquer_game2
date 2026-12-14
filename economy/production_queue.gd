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


## Cancels every queued Unit with a full refund, as when the producer is destroyed.
func refund_all(side: Side) -> void:
	while cancel_last(side):
		pass


func size() -> int:
	return _entries.size()


## The type in production, or null.
func front() -> UnitType:
	return null if _entries.is_empty() else _entries[0].type
