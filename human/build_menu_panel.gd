class_name BuildMenuPanel
extends VBoxContainer
## The minimal Build menu control (issues #3, #4, #10): the human Side's Supply and Unit count, the
## Build menu (build, progress, place, cancel), a queue button per Unit type its producers make,
## and the selected Structure's production queue with a cancel. Placeholder UI; every action goes
## through the human Side's gate.

const BUILDABLE: Array[StructureType] = [
	preload("res://structures/types/supply_depot.tres"),
	preload("res://structures/types/barracks.tres"),
	preload("res://structures/types/vehicle_factory.tres"),
	preload("res://structures/types/defence_turret.tres"),
	preload("res://structures/types/tech_centre.tres"),
]
const PRODUCIBLE: Array[UnitType] = [
	preload("res://units/types/rifle_squad.tres"),
	preload("res://units/types/missile_team.tres"),
	preload("res://units/types/supply_truck.tres"),
	preload("res://units/types/recon_drone.tres"),
	preload("res://units/types/battle_tank.tres"),
	preload("res://units/types/rocket_artillery.tres"),
]

var input: HumanInput
var skirmish: Skirmish

var _supply := Label.new()
var _status := Label.new()
var _build_buttons: Array[Button] = []
var _place: Button
var _cancel: Button
var _produce_buttons: Array[Button] = []
## The selected Structure and its queue, as shown.
var selected_label := Label.new()
## Cancels the last Unit queued at the selected Structure.
var cancel_unit: Button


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
	add_child(selected_label)
	cancel_unit = _button("Cancel last Unit")
	cancel_unit.pressed.connect(func() -> void: _side().order_cancel_production(input.selected_structure))


func _process(_delta: float) -> void:
	var side := _side()
	var menu := side.build_menu
	var count := side.unit_count()
	_supply.text = "Supply: %d   Units: %d/%d" % [side.supply, count, Economy.UNIT_CAP]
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
	var at_cap := count >= Economy.UNIT_CAP
	for i in PRODUCIBLE.size():
		_produce_buttons[i].disabled = at_cap or _producer_for(PRODUCIBLE[i]) == null \
			or side.supply < PRODUCIBLE[i].cost
	_show_selected()


## The selected Structure and, for a producer, its queue: the Unit in production with its
## progress, then the rest in order.
func _show_selected() -> void:
	var structure := input.selected_structure
	selected_label.visible = structure != null
	cancel_unit.visible = structure != null and structure.queue != null
	if structure == null:
		return
	var text := structure.type.display_name
	if structure.queue != null:
		var names := structure.queue.types().map(func(type: UnitType) -> String: return type.display_name)
		if names.is_empty():
			text += ": queue empty"
		else:
			names[0] += " %d%%" % int(structure.queue.fraction() * 100.0)
			text += ": " + ", ".join(names)
		cancel_unit.disabled = names.is_empty()
	selected_label.text = text


## Queues `type` at the selected Structure if it makes `type`, else at the human Side's producer of
## it with the shortest queue.
func _produce(type: UnitType) -> void:
	var producer := _producer_for(type)
	if producer:
		_side().order_produce(producer, type)


func _producer_for(type: UnitType) -> Structure:
	var selected := input.selected_structure
	if selected and _side().makes(selected, type) and selected.queue.size() < Economy.QUEUE_DEPTH:
		return selected
	var best: Structure = null
	for structure in skirmish.structures:
		if _side().makes(structure, type) and structure.queue.size() < Economy.QUEUE_DEPTH:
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
