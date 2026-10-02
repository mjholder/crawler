class_name TrainerPanel
extends Control

## Town Trainer UI. Two-level selection: pick one of the player's weapons, then train one of its
## attacks into the next authored tier. Training every attack on a weapon promotes the weapon
## itself a rarity tier and grants a rider — the progress toward that is always on screen, since
## the "one step above the weapon" cap otherwise reads as arbitrary.
##
## Follows the index-based contract SmithPanel established: this panel only ever emits row indices,
## and game.gd rebuilds the same-ordered lists to resolve them back to an ItemInstance / AttackChain.

# --- Signals ---

## Train the attack at `attack_index` on the weapon at `weapon_index`, in the lists last passed
## to setup()/refresh().
signal train_requested(weapon_index: int, attack_index: int)
signal leave_requested

# --- Node References ---

@onready var _gold_label: Label = $PanelContainer/VBoxContainer/GoldLabel
@onready var _weapon_list: VBoxContainer = $PanelContainer/VBoxContainer/WeaponList
@onready var _promotion_label: Label = $PanelContainer/VBoxContainer/PromotionLabel
@onready var _attack_list: VBoxContainer = $PanelContainer/VBoxContainer/AttackList
@onready var _status_label: Label = $PanelContainer/VBoxContainer/StatusLabel
@onready var _empty_label: Label = $PanelContainer/VBoxContainer/EmptyLabel
@onready var _leave_button: Button = $PanelContainer/VBoxContainer/LeaveButton

# --- State ---

var _weapons: Array = []
var _costs: Dictionary = {}  # Enums.Rarity -> int
var _gold: int = 0
## Which weapon's attacks are listed. Survives refresh() so training doesn't kick the player back
## to the weapon list after every purchase.
var _selected: int = 0


func _ready() -> void:
	_leave_button.pressed.connect(func() -> void: leave_requested.emit())


## Seeds the panel with the trainable weapons (ItemInstances whose base is WeaponData), the
## player's gold, and the cost table keyed by the rarity being trained INTO.
func setup(weapons: Array, player_gold: int, costs: Dictionary) -> void:
	_costs = costs
	_selected = 0
	_status_label.text = ""
	refresh(weapons, player_gold)


## Rebuilds every row in place — called after each training so tiers, promotion progress and
## affordability update while the panel stays open.
func refresh(weapons: Array, player_gold: int) -> void:
	_weapons = weapons
	_gold = player_gold
	_gold_label.text = "Gold: %d" % player_gold
	_empty_label.visible = weapons.is_empty()
	if _selected >= weapons.size():
		_selected = 0
	_build_weapon_rows()
	_build_attack_rows(player_gold)


## One-line feedback after a promotion — riders are otherwise invisible to the player.
func show_status(message: String) -> void:
	_status_label.text = message


# --- Weapon selector ---

func _build_weapon_rows() -> void:
	for child in _weapon_list.get_children():
		child.queue_free()
	for i in _weapons.size():
		var inst: ItemInstance = _weapons[i]
		var btn := Button.new()
		btn.add_theme_font_size_override("font_size", 20)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s  —  %s" % [_weapon_name(inst), _rarity_name(inst.rarity)]
		btn.add_theme_color_override("font_color", _rarity_color(inst.rarity))
		# The selected weapon reads as pressed so the attack list below has an obvious owner.
		btn.toggle_mode = true
		btn.button_pressed = i == _selected
		btn.pressed.connect(_on_weapon_pressed.bind(i))
		_weapon_list.add_child(btn)


func _on_weapon_pressed(index: int) -> void:
	_selected = index
	_status_label.text = ""
	# Selection is pure UI state — no game state changed, so rebuild against the gold we already
	# hold rather than round-tripping through game.gd.
	_build_weapon_rows()
	_build_attack_rows(_gold)


# --- Attack rows ---

func _build_attack_rows(player_gold: int) -> void:
	for child in _attack_list.get_children():
		child.queue_free()
	if _weapons.is_empty():
		_promotion_label.text = ""
		return
	var inst: ItemInstance = _weapons[_selected]
	_update_promotion_label(inst)
	for i in inst.base.attacks.size():
		var chain: AttackChain = inst.base.attacks[i]
		if chain == null or inst.effective_attack(chain) == null:
			continue
		_attack_list.add_child(_make_attack_row(inst, chain, i, player_gold))


func _make_attack_row(inst: ItemInstance, chain: AttackChain, index: int, player_gold: int) -> Button:
	var current := inst.effective_attack(chain)
	var current_tier := inst.attack_tier(chain)
	var next_rarity := chain.next_rarity(current_tier)
	var btn := Button.new()
	btn.add_theme_font_size_override("font_size", 20)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_color_override("font_color", _rarity_color(current_tier))

	var label := "%s  (%s)" % [current.display_name, _rarity_name(current_tier)]

	# Three distinct disabled states, each spelled out — a bare greyed button leaves the player
	# guessing which rule stopped them.
	if next_rarity == -1:
		btn.text = "%s   —   Mastered" % label
		btn.disabled = true
		return btn
	if not inst.can_train_attack(chain):
		# Capped by the weapon's own tier: an attack may sit at most one rarity step ahead.
		btn.text = "%s   —   Requires %s weapon" % [label, _rarity_name(next_rarity - 1)]
		btn.disabled = true
		return btn

	var next := chain.tier(next_rarity)
	var cost := _cost_for(next_rarity)
	btn.text = "%s  →  %s (%s)   —   Train (%dg)" % [
		label, next.display_name, _rarity_name(next_rarity), cost
	]
	btn.disabled = player_gold < cost
	btn.pressed.connect(func() -> void: train_requested.emit(_selected, index))
	return btn


func _update_promotion_label(inst: ItemInstance) -> void:
	var total: int = inst.base.attacks.size()
	if total == 0:
		_promotion_label.text = ""
		return
	var goal := int(inst.rarity) + 1
	if goal > int(Enums.Rarity.LEGENDARY):
		_promotion_label.text = "This weapon has reached its final tier."
		_promotion_label.add_theme_color_override("font_color", _rarity_color(Enums.Rarity.LEGENDARY))
		return

	# An attack with no authored next tier that still sits below the goal can never reach it, so the
	# weapon can never ascend. Say which one rather than leaving an unreachable "2 / 3" on screen.
	var blocked: Array[String] = []
	for chain in inst.base.attacks:
		if chain == null:
			continue
		var tier := inst.attack_tier(chain)
		if tier < goal and chain.next_rarity(tier) == -1:
			var resolved := inst.effective_attack(chain)
			if resolved != null:
				blocked.append(resolved.display_name)
	if not blocked.is_empty():
		_promotion_label.text = "Cannot ascend to %s — %s %s no further training." % [
			_rarity_name(goal),
			", ".join(blocked),
			"has" if blocked.size() == 1 else "have",
		]
		_promotion_label.add_theme_color_override("font_color", Color("e57373"))
		return

	var trained := inst.attacks_at_rarity(goal)
	# Ascension is automatic on the last attack — never imply a separate action to hunt for.
	_promotion_label.text = "Train all %d attacks to %s and this weapon ascends, drawing a rider. (%d / %d)" % [
		total, _rarity_name(goal), trained, total
	]
	_promotion_label.add_theme_color_override("font_color", _rarity_color(goal))


# --- Helpers ---

func _cost_for(rarity: int) -> int:
	return int(_costs.get(rarity, 0))


func _weapon_name(inst: ItemInstance) -> String:
	return inst.base.item_name if inst.base.item_name != "" else "Weapon"


func _rarity_name(rarity: int) -> String:
	return Enums.RARITY_NAMES.get(rarity, "Common")


func _rarity_color(rarity: int) -> Color:
	return Enums.RARITY_COLORS.get(rarity, Color.WHITE)
