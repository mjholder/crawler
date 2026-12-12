class_name RewardPanel
extends Control

## End-of-event spoils screen. Gold/XP are already granted when this opens (shown as a summary);
## the rolled items are offered as icon buttons — hover for details, click to claim into the bag.
## The player can drop bag items to make room. Whatever is still unclaimed on Continue is lost.
## Signal-only: game.gd performs every inventory mutation and calls refresh().

# --- Signals ---

signal claim_requested(index: int)
signal take_all_requested
signal discard_requested(bag_index: int)
signal continue_requested

# --- State ---

var _loot: Array = []  # Array[ItemInstance]
var _bag: Array = []  # Array[ItemInstance]
var _bag_max: int = 0
var _confirm_leave: bool = false

# --- Node refs (built in _ready) ---

var _summary_label: Label
var _loot_row: HBoxContainer
var _empty_loot_label: Label
var _detail_name: Label
var _detail_body: Label
var _bag_label: Label
var _bag_list: VBoxContainer
var _take_all_button: Button
var _continue_button: Button

# --- Lifecycle ---

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.15, 0.15, 0.15, 0.6)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dimmer)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 560)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	panel.add_child(root)

	var title := Label.new()
	title.text = "Spoils"
	title.add_theme_font_size_override("font_size", 28)
	root.add_child(title)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 18)
	root.add_child(_summary_label)

	_loot_row = HBoxContainer.new()
	_loot_row.add_theme_constant_override("separation", 10)
	_loot_row.custom_minimum_size.y = 80
	root.add_child(_loot_row)

	_empty_loot_label = Label.new()
	_empty_loot_label.text = "Nothing left to take."
	_empty_loot_label.add_theme_font_size_override("font_size", 16)
	_empty_loot_label.visible = false
	root.add_child(_empty_loot_label)

	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 20)
	root.add_child(_detail_name)

	_detail_body = Label.new()
	_detail_body.add_theme_font_size_override("font_size", 16)
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.custom_minimum_size = Vector2(700, 90)
	root.add_child(_detail_body)

	root.add_child(HSeparator.new())

	_bag_label = Label.new()
	_bag_label.add_theme_font_size_override("font_size", 18)
	root.add_child(_bag_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 150
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_bag_list = VBoxContainer.new()
	_bag_list.add_theme_constant_override("separation", 4)
	_bag_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_bag_list)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 12)
	button_row.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(button_row)

	_take_all_button = Button.new()
	_take_all_button.text = "Take all"
	_take_all_button.add_theme_font_size_override("font_size", 20)
	button_row.add_child(_take_all_button)

	_continue_button = Button.new()
	_continue_button.text = "Continue"
	_continue_button.add_theme_font_size_override("font_size", 20)
	button_row.add_child(_continue_button)

	_take_all_button.pressed.connect(func() -> void: take_all_requested.emit())
	_continue_button.pressed.connect(_on_continue_pressed)

	hide()

# --- Public API ---

## Opens the screen. `loot` / `bag` are Arrays of ItemInstance.
func show_rewards(xp: int, gold: int, loot: Array, bag: Array, bag_max: int) -> void:
	var parts: Array[String] = []
	if xp > 0:
		parts.append("+%d XP" % xp)
	if gold > 0:
		parts.append("+%d gold" % gold)
	_summary_label.text = "   ·   ".join(parts) if not parts.is_empty() else "No coin or experience."
	_confirm_leave = false
	refresh(loot, bag, bag_max)
	show()


## Rebuilds loot buttons and the bag list after any claim/discard.
func refresh(loot: Array, bag: Array, bag_max: int) -> void:
	_loot = loot
	_bag = bag
	_bag_max = bag_max
	_clear_detail()
	_rebuild_loot()
	_rebuild_bag()
	_take_all_button.disabled = _loot.is_empty() or _bag.size() >= _bag_max
	_confirm_leave = false
	_continue_button.text = "Continue"

# --- Private helpers ---

func _rebuild_loot() -> void:
	for child in _loot_row.get_children():
		child.queue_free()
	_empty_loot_label.visible = _loot.is_empty()
	var full := _bag.size() >= _bag_max
	for i in _loot.size():
		var inst: ItemInstance = _loot[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(72, 72)
		var tex := _icon_for(inst.base)
		if tex != null:
			btn.icon = tex
			btn.expand_icon = true
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			btn.text = inst.base.item_name
			btn.custom_minimum_size = Vector2(140, 72)
		btn.tooltip_text = inst.base.item_name
		_rarity_style(btn, inst.rarity)
		btn.disabled = full
		btn.mouse_entered.connect(_show_detail.bind(inst))
		btn.pressed.connect(claim_requested.emit.bind(i))
		_loot_row.add_child(btn)


func _rebuild_bag() -> void:
	for child in _bag_list.get_children():
		child.queue_free()
	_bag_label.text = "Bag  %d / %d" % [_bag.size(), _bag_max]
	if _bag.size() >= _bag_max:
		_bag_label.text += "  — full: drop something to make room"
	for i in _bag.size():
		var inst: ItemInstance = _bag[i]
		var row := HBoxContainer.new()
		var name_btn := Button.new()
		name_btn.flat = true
		name_btn.text = inst.base.item_name
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.add_theme_color_override("font_color", Enums.RARITY_COLORS.get(inst.rarity, Color.WHITE))
		name_btn.mouse_entered.connect(_show_detail.bind(inst))
		row.add_child(name_btn)
		var drop_btn := Button.new()
		drop_btn.text = "Drop"
		drop_btn.pressed.connect(discard_requested.emit.bind(i))
		row.add_child(drop_btn)
		_bag_list.add_child(row)


func _rarity_style(btn: Button, rarity: int) -> void:
	var color: Color = Enums.RARITY_COLORS.get(rarity, Color.WHITE)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.2, 0.2, 0.2, 0.9) if state == "hover" else Color(0.1, 0.1, 0.1, 0.9)
		sb.set_border_width_all(3)
		sb.border_color = color.darkened(0.5) if state == "disabled" else color
		sb.set_corner_radius_all(4)
		btn.add_theme_stylebox_override(state, sb)


static func _icon_for(base: EquipmentData) -> Texture2D:
	if base == null:
		return null
	if base.icon != null:
		return base.icon
	if base.sprite_frames != null and base.sprite_frames.has_animation(&"idle") and base.sprite_frames.get_frame_count(&"idle") > 0:
		return base.sprite_frames.get_frame_texture(&"idle", 0)
	if base.paper_doll_front != null:
		return base.paper_doll_front
	return null


func _show_detail(inst: ItemInstance) -> void:
	if inst == null:
		return
	_detail_name.text = inst.base.item_name
	_detail_name.add_theme_color_override("font_color", Enums.RARITY_COLORS.get(inst.rarity, Color.WHITE))
	_detail_body.text = describe(inst)


func _clear_detail() -> void:
	_detail_name.text = ""
	_detail_body.text = ""

# --- Description ---

## Player-facing description of an instance: rarity, flavor text, stat mods, and every tag/rider.
static func describe(inst: ItemInstance) -> String:
	var lines: Array[String] = []
	lines.append(Enums.RARITY_NAMES.get(inst.rarity, ""))
	if inst.base.description != "":
		lines.append(inst.base.description)
	var stat_names := Enums.Stat.keys()
	for stat_key in inst.base.stat_modifiers:
		var value := float(inst.base.stat_modifiers[stat_key])
		var stat_name: String = stat_names[int(stat_key)] if int(stat_key) < stat_names.size() else str(stat_key)
		var amount := ("+" if value >= 0 else "") + (str(int(value)) if value == floorf(value) else "%.1f" % value)
		lines.append(amount + " " + stat_name.capitalize())
	for tag in inst.tags:
		if tag == null:
			continue
		lines.append("◆ %s — %s" % [tag.tag_name, tag.description])
	for rider in inst.riders:
		if rider == null:
			continue
		lines.append("◆ %s — %s" % [rider.rider_name, rider.description])
	return "\n".join(lines)

# --- Input handlers ---

func _on_continue_pressed() -> void:
	if not _loot.is_empty() and not _confirm_leave:
		_confirm_leave = true
		_continue_button.text = "Leave %d item(s) behind?" % _loot.size()
		return
	continue_requested.emit()