class_name AlchemyPanel
extends Control

## Brewing screen, opened by clicking a Muddler in the bag at a brew site (world-map rest or town).
## Three ingredient slots (distinct ingredient types), Muddler / Distiller pickers over the apparatus
## the player owns, a live preview from Alchemy.preview(), and a name field pre-filled with the auto
## name until the player edits it. Signal-only: game.gd re-checks the brew, consumes the
## ingredients, adds the result to the bag, then calls refresh().

# --- Signals ---

## `ingredients` is an Array of IngredientData (one per filled slot); `distiller` may be null.
signal brew_requested(ingredients: Array, muddler: ItemInstance, distiller: ItemInstance, brew_name: String)
signal close_requested

# --- State ---

var _bag: Array = []  # Array[ItemInstance]
var _luck: float = 0.0
var _muddlers: Array[ItemInstance] = []
var _distillers: Array[ItemInstance] = []
var _muddler: ItemInstance = null
var _distiller: ItemInstance = null
var _slots: Array = [null, null, null]  # IngredientData or null, length Alchemy.SLOT_COUNT
var _name_edited: bool = false
var _preview: Dictionary = {}

# --- Node refs (built in _ready) ---

var _muddler_picker: OptionButton
var _distiller_picker: OptionButton
var _slot_buttons: Array[Button] = []
var _ingredient_list: VBoxContainer
var _empty_label: Label
var _preview_label: Label
var _error_label: Label
var _name_edit: LineEdit
var _brew_button: Button
var _status_label: Label

# --- Lifecycle ---

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	hide()


func _build() -> void:
	var dimmer := ColorRect.new()
	dimmer.color = Color(0, 0, 0, 0.6)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.custom_minimum_size = Vector2(760, 520)
	add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var title := Label.new()
	title.text = "Alchemy"
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	# Apparatus pickers.
	var apparatus_row := HBoxContainer.new()
	root.add_child(apparatus_row)
	apparatus_row.add_child(_label("Muddler:"))
	_muddler_picker = OptionButton.new()
	_muddler_picker.item_selected.connect(_on_muddler_selected)
	apparatus_row.add_child(_muddler_picker)
	apparatus_row.add_child(_label("   Distiller:"))
	_distiller_picker = OptionButton.new()
	_distiller_picker.item_selected.connect(_on_distiller_selected)
	apparatus_row.add_child(_distiller_picker)

	# Slots — click a filled slot to empty it.
	var slot_row := HBoxContainer.new()
	root.add_child(slot_row)
	for i in Alchemy.SLOT_COUNT:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220, 40)
		btn.pressed.connect(_on_slot_pressed.bind(i))
		slot_row.add_child(btn)
		_slot_buttons.append(btn)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	# Ingredient list — click to put one in the first empty slot.
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	left.add_child(_label("Ingredients"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_ingredient_list = VBoxContainer.new()
	_ingredient_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_ingredient_list)
	_empty_label = _label("You have no ingredients.")
	left.add_child(_empty_label)

	# Preview.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	right.add_child(_label("Result"))
	_preview_label = _label("")
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_preview_label)
	_error_label = _label("")
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	right.add_child(_error_label)

	var name_row := HBoxContainer.new()
	root.add_child(name_row)
	name_row.add_child(_label("Name:"))
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.max_length = 40
	_name_edit.text_changed.connect(_on_name_changed)
	name_row.add_child(_name_edit)

	_status_label = _label("")
	root.add_child(_status_label)

	var button_row := HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(button_row)
	_brew_button = Button.new()
	_brew_button.text = "Brew"
	_brew_button.pressed.connect(_on_brew_pressed)
	button_row.add_child(_brew_button)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.pressed.connect(func() -> void: close_requested.emit())
	button_row.add_child(close_button)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l

# --- Public API ---

## Opens the panel over the player's bag. `muddler` is the one that was clicked; the Distiller
## defaults to the best one owned.
func open(bag: Array, luck: float, muddler: ItemInstance) -> void:
	_luck = luck
	_slots = [null, null, null]
	_name_edited = false
	_name_edit.text = ""
	_status_label.text = ""
	_set_bag(bag)
	_muddler = muddler if _muddlers.has(muddler) else (_muddlers[0] if not _muddlers.is_empty() else null)
	_distiller = _distillers[0] if not _distillers.is_empty() else null
	_rebuild_pickers()
	_refresh()
	show()


## Re-reads the bag after a brew: keeps the chosen apparatus if still owned and drops any slotted
## ingredient the bag no longer holds.
func refresh(bag: Array) -> void:
	_set_bag(bag)
	if not _muddlers.has(_muddler):
		_muddler = _muddlers[0] if not _muddlers.is_empty() else null
	if _distiller != null and not _distillers.has(_distiller):
		_distiller = _distillers[0] if not _distillers.is_empty() else null
	var owned := _ingredient_counts()
	for i in _slots.size():
		if _slots[i] != null and not owned.has(_slots[i]):
			_slots[i] = null
	_rebuild_pickers()
	_refresh()


func show_status(message: String) -> void:
	_status_label.text = message

# --- Internals ---

func _set_bag(bag: Array) -> void:
	_bag = bag.duplicate()
	_muddlers = Alchemy.owned_apparatus(_bag, ApparatusData.Kind.MUDDLER)
	_distillers = Alchemy.owned_apparatus(_bag, ApparatusData.Kind.DISTILLER)


## IngredientData -> total units across all of its bag stacks, in first-seen bag order.
func _ingredient_counts() -> Dictionary:
	var out: Dictionary = {}
	for inst in _bag:
		if inst is ItemInstance and inst.base is IngredientData:
			out[inst.base] = int(out.get(inst.base, 0)) + inst.count
	return out


func _rebuild_pickers() -> void:
	_muddler_picker.clear()
	for i in _muddlers.size():
		_muddler_picker.add_item(_muddlers[i].display_name(), i)
	if _muddler != null:
		_muddler_picker.select(_muddlers.find(_muddler))
	_distiller_picker.clear()
	_distiller_picker.add_item("None (x%s uses)" % str(Alchemy.NO_DISTILLER_QUALITY), 0)
	for i in _distillers.size():
		_distiller_picker.add_item(_distillers[i].display_name(), i + 1)
	_distiller_picker.select(0 if _distiller == null else _distillers.find(_distiller) + 1)


func _refresh() -> void:
	var owned := _ingredient_counts()
	# Slots.
	for i in _slot_buttons.size():
		var ing: IngredientData = _slots[i]
		_slot_buttons[i].text = ing.item_name if ing != null else "Empty slot"
	# Ingredient list.
	for child in _ingredient_list.get_children():
		_ingredient_list.remove_child(child)
		child.queue_free()
	_empty_label.visible = owned.is_empty()
	var slots_full := not _slots.has(null)
	for ing in owned:
		var tags: Array[String] = []
		if (ing as IngredientData).splash_catalyst:
			tags.append("Catalyst")
		for eff in (ing as IngredientData).alchemy_effects:
			if eff != null:
				tags.append(Alchemy.effect_tag(eff))
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%s x%d — %s" % [ing.item_name, owned[ing], ", ".join(tags)]
		# Distinct types only: an ingredient already slotted can't fill a second slot.
		btn.disabled = slots_full or _slots.has(ing)
		btn.pressed.connect(_on_ingredient_pressed.bind(ing))
		_ingredient_list.add_child(btn)
	# Preview.
	var muddler_data: ApparatusData = _muddler.base if _muddler != null else null
	var distiller_data: ApparatusData = _distiller.base if _distiller != null else null
	_preview = Alchemy.preview(_slots, muddler_data, distiller_data, _luck)
	var lines: Array[String] = []
	if _preview["delivery"] != -1:
		lines.append(String(Alchemy.DELIVERY_NAMES.get(_preview["delivery"], "")))
	for entry in _preview["effects"]:
		lines.append("• %s %d" % [entry["effect"].display_name, entry["quality"]])
	if not _preview["effects"].is_empty():
		lines.append("Uses: %d" % _preview["uses"])
		lines.append("Value: %dg" % _preview["price"])
	_preview_label.text = "\n".join(lines)
	_error_label.text = _preview["error"]
	if not _name_edited:
		_name_edit.text = _preview["auto_name"]
	_brew_button.disabled = _preview["error"] != "" or _name_edit.text.strip_edges() == ""

# --- Handlers ---

func _on_ingredient_pressed(ing: IngredientData) -> void:
	if _slots.has(ing):
		return
	var free := _slots.find(null)
	if free == -1:
		return
	_slots[free] = ing
	_status_label.text = ""
	_refresh()


func _on_slot_pressed(index: int) -> void:
	if _slots[index] == null:
		return
	_slots[index] = null
	_refresh()


func _on_muddler_selected(item_index: int) -> void:
	var id := _muddler_picker.get_item_id(item_index)
	_muddler = _muddlers[id] if id >= 0 and id < _muddlers.size() else null
	_refresh()


func _on_distiller_selected(item_index: int) -> void:
	var id := _distiller_picker.get_item_id(item_index)
	_distiller = _distillers[id - 1] if id >= 1 and id - 1 < _distillers.size() else null
	_refresh()


## Typing a name stops auto-naming; clearing the field hands it back to the auto name.
func _on_name_changed(new_text: String) -> void:
	_name_edited = new_text.strip_edges() != ""
	_brew_button.disabled = _preview.get("error", "x") != "" or new_text.strip_edges() == ""


func _on_brew_pressed() -> void:
	var ingredients: Array = []
	for ing in _slots:
		if ing != null:
			ingredients.append(ing)
	brew_requested.emit(ingredients, _muddler, _distiller, _name_edit.text.strip_edges())
	# A fresh brew starts auto-named again.
	_name_edited = false
