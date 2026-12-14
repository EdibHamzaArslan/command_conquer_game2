class_name BuildMenuPanel
extends VBoxContainer
## The minimal Build menu control (issues #3, #4, #10): the human Side's Supply, the Build menu (build,
## progress, place, cancel) and a queue button per Unit type its producers make. Placeholder UI;
## every action goes through the human Side's gate.

const BUILDABLE: Array[StructureType] = [
	preload("res://structures/types/supply_depot.tres"),
	preload("res://structures/types/barracks.tres"),
	preload("res://structures/types/vehicle_factory.tres"),
]
const PRODUCIBLE: Array[UnitType] = [
	preload("res://units/types/rifle_squad.tres"),
	preload("res://units/types/supply_truck.tres"),
]

var input: HumanInput
var skirmish: Skirmish

var _supply := Label.new()
var _status := Label.new()
var _build_buttons: Array[Button] = []
var _place: Button
var _cancel: Button
var _produce_buttons: Array[Button] = []


func _ready() -> void:
	position = Vector2(8, 8)
	add_child(_supply)
	add_child(_status)
	for type in BUILDABLE:
		var button := _button("%s (%d)" % [type.display_name, type.cost])
		button.pressed.connect(func() -> void: _side().order_build(type))
		_build_buttons.append(button)
	_place = _button("Place")
	_place.pressed.connect(func() -> void: input.begin_placement())
	_cancel = _button("Cancel build")
	_cancel.pressed.connect(func() -> void: _side().order_cancel_build())
	for type in PRODUCIBLE:
		var button := _button("Train %s (%d)" % [type.display_name, type.cost])
		button.pressed.connect(func() -> void: _produce(type))
		_produce_buttons.append(button)


func _process(_delta: float) -> void:
	var side := _side()
	var menu := side.build_menu
	_supply.text = "Supply: %d" % side.supply
	match menu.state:
		BuildMenu.State.IDLE:
			_status.text = "Build menu" if side.owns_command_post() else "No Command Post"
		BuildMenu.State.BUILDING:
			_status.text = "Building %s %d%%" % [menu.type.display_name, int(menu.fraction() * 100.0)]
		BuildMenu.State.READY:
			_status.text = "%s ready%s" % [menu.type.display_name, " - placing" if input.placing else ""]
	for i in BUILDABLE.size():
		_build_buttons[i].disabled = menu.state != BuildMenu.State.IDLE or not side.can_build(BUILDABLE[i]) \
			or side.supply < BUILDABLE[i].cost
	_place.disabled = menu.state != BuildMenu.State.READY or input.placing
	_cancel.disabled = menu.state == BuildMenu.State.IDLE
	for i in PRODUCIBLE.size():
		_produce_buttons[i].disabled = _producer_for(PRODUCIBLE[i]) == null or side.supply < PRODUCIBLE[i].cost


## Queues `type` at the human Side's producer of it with the shortest queue.
func _produce(type: UnitType) -> void:
	var producer := _producer_for(type)
	if producer:
		_side().order_produce(producer, type)


func _producer_for(type: UnitType) -> Structure:
	var best: Structure = null
	for structure in skirmish.structures:
		if structure.side == _side() and structure.is_alive() and type in structure.type.produces \
				and structure.queue.size() < Economy.QUEUE_DEPTH:
			if best == null or structure.queue.size() < best.queue.size():
				best = structure
	return best


func _side() -> Side:
	return skirmish.human


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	add_child(button)
	return button
