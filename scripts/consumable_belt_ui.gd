class_name ConsumableBeltUI
extends HFlowContainer

signal consumable_pressed(index: int)

@export var template_button: Button

var _inventory: Inventory
var _can_use: bool = true
var _management_mode: bool = false


func _ready() -> void:
	if template_button == null:
		template_button = get_parent().get_node_or_null("ConsumableButton") as Button


func setup(inventory: Inventory) -> void:
	_inventory = inventory
	_inventory.consumable_belt_changed.connect(_on_belt_changed)
	_inventory.belt_size_changed.connect(_on_belt_size_changed)
	_rebuild()


func set_can_use(value: bool) -> void:
	_can_use = value
	refresh()


func is_management_mode() -> bool:
	return _management_mode


func set_management_mode(value: bool) -> void:
	_management_mode = value
	refresh()


## Re-reads every slot (labels, used-this-turn state).
func refresh() -> void:
	if _inventory == null:
		return
	for i in get_child_count():
		var btn := get_child(i) as Button
		if btn != null:
			_apply_slot_state(btn, _inventory.get_consumable_instance_at(i))


func _rebuild() -> void:
	# Detach before freeing so child indices match belt indices immediately (queue_free is deferred).
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _inventory == null or template_button == null:
		return
	var belt_size := _inventory.get_consumable_belt().size()
	for i in belt_size:
		var btn := template_button.duplicate() as Button
		_apply_slot_state(btn, _inventory.get_consumable_instance_at(i))
		btn.visible = true
		btn.pressed.connect(consumable_pressed.emit.bind(i))
		add_child(btn)


## Label shows remaining uses ("Healing Potion (2)"). Outside management mode a slot is disabled
## when using is off, or once its item has been used this turn (one use per item per turn in combat;
## game.gd resets the flags at each player turn and when an event ends).
func _apply_slot_state(btn: Button, inst: ItemInstance) -> void:
	btn.text = inst.label() if inst != null else "—"
	if inst == null:
		btn.disabled = true
		return
	if _management_mode:
		btn.disabled = false
		return
	btn.disabled = not _can_use or inst.used_this_turn


func _on_belt_changed(index: int, _new_data: ConsumableData, _old_data: ConsumableData) -> void:
	if index < 0 or index >= get_child_count():
		return
	var btn := get_child(index) as Button
	if btn == null:
		return
	_apply_slot_state(btn, _inventory.get_consumable_instance_at(index))


func _on_belt_size_changed(_new_size: int) -> void:
	_rebuild()
