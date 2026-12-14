class_name Player
extends Combatant

# --- Signals ---
## `amount` is the HP-pool damage (drives the floating number); `total_amount` is the full hit
## before armor absorption (drives the combat log, which reports damage dealt, not just HP lost).
signal damaged(amount: float, is_crit: bool, total_amount: float)
signal healed(amount: float)
signal died
signal turn_ended
signal attack_performed(attack_data: AttackData, targets: Array)
## `hand` is the slot whose action produced the hit (Enums.Slot.WEAPON = mainhand, OFFHAND = offhand),
## so game.gd can apply that hand's weapon coat.
signal attack_hit(attack_data: AttackData, targets: Array, hand: Enums.Slot)
## Offhand equivalents of attack_performed / cast_performed. Kept separate so a weapon in the
## offhand only animates on offhand actions (and vice-versa for the mainhand).
signal offhand_attack_performed(attack_data: AttackData, targets: Array)
signal offhand_cast_performed(spell: SpellData, targets: Array)
## One action slot's action finished resolving (animation + effects done). The turn does NOT
## end here — that's explicit via end_turn(). game.gd refreshes the action bar on this.
signal action_resolved(action_slot: int)
## An action slot's available actions changed (equip/unequip, spell prep). Triggers a full
## action-bar rebuild in game.gd. Distinct from prepared_spells_changed (spell-prep UI).
signal slot_actions_changed
signal gold_changed(new_total: int)
signal experience_changed(new_total: int)
signal stats_changed(stats: Dictionary)
signal leveled_up(new_level: int)
signal consumable_used(data: ConsumableData)
signal mana_spent(amount: float)
signal mana_restored(amount: float)
signal cast_performed(spell: SpellData, targets: Array)
signal cast_hit(spell: SpellData, targets: Array)
## A power resolved against its targets. Powers have no weapon scene, so this fires immediately on
## use; game.gd applies the effects (mirrors cast_hit).
signal power_hit(power: PowerData, targets: Array)
signal learned_spells_changed(spells: Array)
signal prepared_spells_changed(spells: Array)
signal prep_slots_changed(new_size: int)
signal dodged
## Per-round armor buffer (DEF-derived) changed — current/maximum. UI listens to draw it.
signal armor_changed(current: float, maximum: float)
## A hit was (partly or wholly) soaked by the armor buffer. Drives combat-log feedback.
## fully_absorbed is true when the buffer ate the whole hit (no HP will be lost this
## hit) — lets listeners show a single "damage taken" number colored by outcome.
signal armor_absorbed(absorbed: float, fully_absorbed: bool)
## The armor buffer was broken (drained to 0) and wore `lost` points off max armor for the event.
signal armor_worn(lost: int)
## Temporary HP pool changed (granted, drained by damage, or cleared at combat end).
signal temp_hp_changed(current: float)
## A hit was (partly or wholly) soaked by temporary HP. fully_absorbed means no real HP was lost;
## total_amount is the whole hit (armor + temp HP soak) so a listener can show one number for it.
signal temp_hp_absorbed(absorbed: float, fully_absorbed: bool, total_amount: float)
## A status was negated by a StatusResistRider charge (e.g. the half-plate helm's stun resist).
signal status_resisted(data: StatusData)

# --- Stats ---
@export var player_name: String = "Player"
@export var strength: float = 50.0
## Innate armor buffer. Not a class attribute — starts at 0 and comes from equipment.
@export var defense: float = 0.0
@export var constitution: float = 50.0
@export var agility: float = 50.0
@export var spirit: float = 50.0
@export var luck: float = 50.0

# --- Health / Mana Tuning ---
## max_health = effective_CON * health_modifier
@export var health_modifier: float = 2.0
## max_mana = effective_SPI * mana_modifier
@export var mana_modifier: float = 2.0


# --- XP Tuning ---
@export var xp_base: float = 100.0
@export var xp_growth_factor: float = 1.15

# --- State Machine ---
enum State { IDLE, DEAD }

# --- Action slots (multi-action combat) ---
# Each action slot is independently gated: one action per slot per round. The two hands map
# to equipment slots (mainhand = WEAPON, offhand = OFFHAND) and derive their action group
# from the item they hold; POWER holds every power granted by blessings and PowerRiders (see
# _rebuild_slot_actions). Actions never end the turn — only end_turn() does.
enum ActionSlot { MAINHAND, OFFHAND, POWER }

var _state: State = State.IDLE
var max_health: float = 0.0
var health: float = 0.0
# Per-round armor buffer: absorbs incoming damage before HP, refreshed to effective DEF at
# the start of each round (begin_turn). Transient combat state — not saved.
var armor: float = 0.0
var max_armor: float = 0.0
# Armor wear: ItemInstance -> DEF points lost this event. Each buffer break wears ARMOR_BREAK_WEAR
# points off random armor-slot pieces (floor 1 DEF each); cleared when the event ends.
var _armor_wear: Dictionary = {}
# Temporary HP: soaks damage after armor, before health. Healing never restores it and it doesn't
# raise max_health. Lasts until damage drains it or combat ends. Transient combat state — not saved.
var temp_hp: float = 0.0
# Armor-absorbed attack damage not yet reflected; game.gd drains it on enemy_attack_hit.
var _reflectable_absorbed: float = 0.0
# Status tag -> resist charges spent this combat (StatusResistRider).
var _status_resists_used: Dictionary = {}
var max_mana: float = 0.0
var mana: float = 0.0
var prep_slots: int = 0
var gold: int = 0
var experience: int = 0
var level: int = 1
var pending_stat_points: int = 0
var pending_growth_bonuses: Dictionary = {}
var is_dead: bool = false
var mana_regen: float = 0.0
var mana_on_kill: float = 0.0
var _used_slots := { ActionSlot.MAINHAND: false, ActionSlot.OFFHAND: false, ActionSlot.POWER: false }  # slot -> spent this round
var _action_resolving: bool = false   # one action in flight; blocks a second until it resolves
var _pending_action_slot: ActionSlot = ActionSlot.MAINHAND
var _attack_animation_pending: bool = false
var _cast_animation_pending: bool = false
# Offhand equivalents, used only when a weapon (with an animating scene) sits in the offhand.
var _offhand_attack_animation_pending: bool = false
var _offhand_cast_animation_pending: bool = false
var _offhand_in_flight_attack_data: AttackData = null
var _offhand_in_flight_targets: Array = []
var _offhand_in_flight_spell: SpellData = null
var _offhand_in_flight_spell_targets: Array = []
var _evaluating_conditionals: bool = false
var _weapon_visible: bool = false
var _hurt_overlay: ColorRect = null
var _class_data: PlayerClassData = null
var _pending_attack_data: AttackData = null
var _pending_targets: Array = []
var _in_flight_attack_data: AttackData = null
var _in_flight_targets: Array = []
var _in_flight_spell: SpellData = null
var _in_flight_spell_targets: Array = []
var _learned_spells: Array[SpellData] = []
var _prepared_spells: Array[SpellData] = []
var _innate_spell_names: Array[String] = []
var _pending_spell: SpellData = null
var _pending_spell_targets: Array = []
var _pending_power: PowerData = null
var _pending_power_targets: Array = []
var _game: Game = null
var _blessings: Array[BlessingData] = []
var _blessing_subs: Dictionary = {}  # BlessingData -> Subscription

# --- Character Creation Layers (background + patron saint) ---
var gold_reward_multiplier: float = 1.0  # background bonus, read by game.gd._resolve_rewards
var shop_buy_multiplier: float = 1.0     # background bonus, stacks onto ShopData
var shop_sell_multiplier: float = 1.0    # background bonus, stacks onto ShopData
var _background: BackgroundData = null
var _patron: PatronSaintData = null
var _patron_tier_index: int = -1         # which saint tier is active; -1 = none

# --- Node References ---
@onready var _hurt_player: AudioStreamPlayer2D = $SFX/HurtPlayer
@onready var _death_player: AudioStreamPlayer2D = $SFX/DeathPlayer
@onready var _inventory: Inventory = $Inventory

var _cond_eval: StatExprEval = StatExprEval.new()

# Baseline action for an empty hand — a bare-handed punch.
const ARMOR_BREAK_WEAR := 2
const _ARMOR_SLOTS: Array[Enums.Slot] = [Enums.Slot.HANDS, Enums.Slot.FEET, Enums.Slot.LEGS, Enums.Slot.TORSO, Enums.Slot.HEAD]
const _UNARMED: AttackData = preload("res://resources/equipment/weapons/unarmed_strike.tres")
# The punch is backed by an innate Fists weapon so its power/scaling reach the hit through the
# same weapon-anatomy path as any equipped weapon (fists aren't equippable, so it stays a bare
# base — no upgrade/rarity/tags to compose).
const _FISTS: WeaponData = preload("res://resources/equipment/weapons/fists.tres")

# --- Actions ---
# Per-slot registries: action slot -> {action_name: Callable}. A mainhand "Strike" and an
# offhand "Punch" never collide. Register via register_action(name, callable, action_slot);
# call via execute_action(action_slot, name). _slot_attacks / _slot_spells hold the source
# resources so game.gd can build buttons and resolve names without re-deriving.
var _slot_actions := { ActionSlot.MAINHAND: {}, ActionSlot.OFFHAND: {}, ActionSlot.POWER: {} }
# POWER keeps empty attack/spell lists so slot lookups stay uniform; its actions live in _powers.
var _slot_attacks := { ActionSlot.MAINHAND: [], ActionSlot.OFFHAND: [], ActionSlot.POWER: [] }   # slot -> Array[AttackData]
var _slot_spells := { ActionSlot.MAINHAND: [], ActionSlot.OFFHAND: [], ActionSlot.POWER: [] }    # slot -> Array[SpellData]
var _powers: Array[PowerData] = []   # the POWER slot's source list (blessings + PowerRiders)
# Live per-action cooldowns: action slot -> {action_name: turns_remaining}. Seeded on use from
# the source resource's `cooldown`, decremented once per player turn in begin_turn().
var _cooldowns := { ActionSlot.MAINHAND: {}, ActionSlot.OFFHAND: {}, ActionSlot.POWER: {} }


func _ready() -> void:
	_register_actions()
	_transition(State.IDLE)
	_inventory.slot_changed.connect(_on_slot_changed)
	_inventory.ring_changed.connect(_on_ring_changed)


func _process(_delta: float) -> void:
	# An action resolves (animation + effects done) one frame after it's issued. Mark its
	# slot used and notify listeners — but never end the turn here; that's explicit.
	if _action_resolving and _is_turn_complete():
		_action_resolving = false
		_set_slot_used(_pending_action_slot)
		action_resolved.emit(_pending_action_slot)


# --- Initialization ---

func initialize(p_name: String, class_data: PlayerClassData, background: BackgroundData = null, patron: PatronSaintData = null) -> void:
	reset_run_state()
	_class_data = class_data
	player_name = p_name
	strength = class_data.strength
	defense = 0.0  # Equipment-derived; classes grant no innate armor.
	constitution = class_data.constitution
	agility = class_data.agility
	spirit = class_data.spirit
	luck = class_data.luck
	level = 1
	experience = 0
	pending_stat_points = 0
	pending_growth_bonuses = {}
	gold = 0
	_setup_starting_equipment(class_data)
	_setup_starting_blessings(class_data)
	_setup_background(background)
	_setup_patron(patron)
	_recalculate_max_health()
	_recalculate_max_mana()
	health = max_health
	_recalculate_prep_slots()
	_setup_starting_spells(class_data)
	restore_mana_to_full()


func reset_run_state() -> void:
	_clear_equipment_nodes()
	for bd in _blessings.duplicate():
		remove_blessing(bd)
	_active_statuses.clear()
	_clear_slot_registries()
	_learned_spells.clear()
	_prepared_spells.clear()
	_innate_spell_names.clear()
	prep_slots = 0
	_pending_attack_data = null
	_pending_targets = []
	_in_flight_attack_data = null
	_in_flight_targets = []
	_in_flight_spell = null
	_in_flight_spell_targets = []
	_pending_spell = null
	_pending_spell_targets = []
	_pending_power = null
	_pending_power_targets = []
	for action_slot in _cooldowns:
		_cooldowns[action_slot].clear()
		_used_slots[action_slot] = false
	_action_resolving = false
	armor = 0.0
	max_armor = 0.0
	_armor_wear.clear()
	temp_hp = 0.0
	_reflectable_absorbed = 0.0
	_status_resists_used.clear()
	reset_dodge_streak()
	_attack_animation_pending = false
	_cast_animation_pending = false
	is_dead = false
	gold_reward_multiplier = 1.0
	shop_buy_multiplier = 1.0
	shop_sell_multiplier = 1.0
	_background = null
	_patron = null
	_patron_tier_index = -1
	_transition(State.IDLE)
	_inventory.set_dungeon_locked(false)


func _setup_starting_equipment(class_data: PlayerClassData) -> void:
	_inventory.set_belt_size(class_data.starting_consumable_slots)
	for slot_key in class_data.starting_equipped:
		_inventory.equip(slot_key as Enums.Slot, class_data.starting_equipped[slot_key])
	for ring in class_data.starting_rings:
		_inventory.equip_ring(ring)
	for i in class_data.starting_consumables.size():
		_inventory.equip_consumable_at(i, class_data.starting_consumables[i])
	for item in class_data.starting_bag:
		_inventory.add_to_bag(item)
	for tome_res in class_data.starting_tomes:
		if tome_res is TomeData:
			_inventory.add_to_bag(tome_res as TomeData)


func _setup_starting_blessings(class_data: PlayerClassData) -> void:
	for data in class_data.starting_blessings:
		add_blessing(data)


func _setup_background(background: BackgroundData) -> void:
	if background == null:
		return
	_background = background
	gold_reward_multiplier = background.gold_reward_multiplier
	shop_buy_multiplier = background.shop_buy_multiplier
	shop_sell_multiplier = background.shop_sell_multiplier
	add_gold(background.starting_gold)
	for item in background.starting_items:
		_inventory.add_to_bag(item)
	if background.passive != null:
		add_blessing(background.passive)


func _setup_patron(patron: PatronSaintData) -> void:
	if patron == null or patron.tiers.is_empty():
		return
	_patron = patron
	_patron_tier_index = 0
	var tier := patron.tiers[0]
	if tier != null:
		add_blessing(tier)


## Advances the active patron saint to its next tier (Phase 2 shrine ascension).
## Removes the current tier blessing and applies the next; no-op past the last tier.
func ascend_patron() -> void:
	if _patron == null or _patron_tier_index < 0 or _patron_tier_index >= _patron.tiers.size() - 1:
		return
	var current := _patron.tiers[_patron_tier_index]
	if current != null:
		remove_blessing(current)
	_patron_tier_index += 1
	var next := _patron.tiers[_patron_tier_index]
	if next != null:
		add_blessing(next)
	_recalculate_max_health()
	_recalculate_max_mana()


## The active patron saint, or null if none was chosen.
func get_patron() -> PatronSaintData:
	return _patron


## True when an active patron saint has a further tier to ascend into.
func can_ascend_patron() -> bool:
	return _patron != null and _patron_tier_index >= 0 and _patron_tier_index < _patron.tiers.size() - 1


## The currently active patron tier blessing, or null if none.
func get_active_tier() -> BlessingData:
	if _patron == null or _patron_tier_index < 0 or _patron_tier_index >= _patron.tiers.size():
		return null
	return _patron.tiers[_patron_tier_index]


## The tier the player would ascend into next, or null if already at the last tier.
func get_next_tier() -> BlessingData:
	if not can_ascend_patron():
		return null
	return _patron.tiers[_patron_tier_index + 1]


# --- Blessings ---

func add_blessing(data: BlessingData) -> void:
	_blessings.append(data)
	if not data.powers.is_empty():
		_rebuild_slot_actions()
	if _game == null or data.subscriptions.is_empty():
		return
	var sub := Subscription.new()
	var owner := self
	for trigger in data.subscriptions:
		var effect := data.subscriptions[trigger] as Effect
		if effect == null:
			continue
		sub.add(Signal(_game, trigger), func(_payload: Dictionary) -> void: effect.apply(owner, owner))
	_blessing_subs[data] = sub


func remove_blessing(data: BlessingData) -> void:
	_blessings.erase(data)
	if not data.powers.is_empty():
		_rebuild_slot_actions()
	if _blessing_subs.has(data):
		(_blessing_subs[data] as Subscription).clear_all()
		_blessing_subs.erase(data)


func get_blessings() -> Array[BlessingData]:
	return _blessings


# --- Actions ---

func _register_actions() -> void:
	pass


func register_action(action_name: String, callable: Callable, action_slot: ActionSlot = ActionSlot.MAINHAND) -> void:
	_slot_actions[action_slot][action_name] = callable


func unregister_action(action_name: String, action_slot: ActionSlot = ActionSlot.MAINHAND) -> void:
	_slot_actions[action_slot].erase(action_name)


## Resets every action slot at the start of the player's turn. The offhand starts spent only
## when it has no action to offer (locked by a two-hander with no supporting action).
func begin_turn() -> void:
	_used_slots[ActionSlot.MAINHAND] = false
	_used_slots[ActionSlot.OFFHAND] = _offhand_has_no_action()
	_used_slots[ActionSlot.POWER] = _powers.is_empty()
	_action_resolving = false
	# Round start: full dodge chance and a fresh armor buffer for the round ahead.
	reset_dodge_streak()
	_reflectable_absorbed = 0.0
	_tick_cooldowns()
	# Last round's buffs wear off before the new armor buffer is computed.
	expire_turn_start_statuses()
	refresh_armor()
	# Burn (if an enemy inflicted it) discharges at the start of the player's turn too.
	resolve_turn_start_bursts()


## Refills the armor buffer to the current effective DEF, less this event's armor wear (plus status
## armor_refresh_add). Called at the start of each round.
## Shatter: skipped while a suppressing status is active, so the buffer stays depleted.
func refresh_armor() -> void:
	if has_armor_refresh_suppressed():
		return
	max_armor = get_effective_stat(Enums.Stat.DEFENSE) - _total_armor_wear() + get_armor_refresh_add()
	armor = max_armor
	armor_changed.emit(armor, max_armor)


## Explicitly ends the player's turn. The End Turn button and the stun path both call
## this — an action never ends the turn on its own.
func end_turn() -> void:
	if is_dead or _action_resolving:
		return
	_tick_statuses()
	turn_ended.emit()


## Stun path: forfeit the whole turn.
func pass_turn() -> void:
	end_turn()


func is_slot_used(action_slot: ActionSlot) -> bool:
	return _used_slots[action_slot]


## True while an issued action is still animating / resolving.
func is_action_resolving() -> bool:
	return _action_resolving


func is_offhand_locked() -> bool:
	return _inventory.is_slot_locked(Enums.Slot.OFFHAND)


func get_slot_attacks(action_slot: ActionSlot) -> Array:
	return _slot_attacks[action_slot]


func get_slot_spells(action_slot: ActionSlot) -> Array:
	return _slot_spells[action_slot]


## Every power currently granted (blessings + PowerRiders) — the POWER slot's action group.
func get_powers() -> Array[PowerData]:
	return _powers


## The granted power with this display name, or null.
func find_power(action_name: String) -> PowerData:
	for p in _powers:
		if p.display_name == action_name:
			return p
	return null


## Weapon-anatomy variables for evaluating an attack's damage expressions: the effective power
## and scaling of the weapon whose hand owns this attack, plus the live value of that weapon's
## scaling stat bound to the neutral `scale` var. The empty-hand punch resolves through the innate
## Fists weapon; other non-weapon attacks (SELF actions with no backing item) return empty, so
## power/scaling/scale simply default to 0.
func weapon_context_for(attack_data: AttackData) -> Dictionary:
	if attack_data == null:
		return {}
	var slot := _weapon_slot_owning_attack(attack_data)
	var inst: ItemInstance = _inventory.get_equipped_instance(slot) if slot != -1 else null
	var ctx: Dictionary
	if inst != null and inst.base is WeaponData:
		# Effective (composed) power/scaling so rarity and tags reach the hit; smithing is added
		# per-attack below (scaled by this attack's upgrade_scale), not baked into effective_power.
		ctx = _weapon_context_from(inst.effective_power(), inst.effective_scaling(), inst.scaling_stat())
		ctx["power"] += inst.smith_power_bonus(attack_data.upgrade_scale)
	elif attack_data == _UNARMED:
		# No backing weapon instance (empty hand — the punch is registered into a hand's moveset even
		# when that hand holds nothing). The bare-handed punch is backed by the innate Fists weapon.
		ctx = _weapon_context_from(_FISTS.power, _FISTS.scaling, _FISTS.scaling_stat)
	else:
		return {}
	# Per-attack coefficient: the authored base K shifted by any active additive/multiplicative buffs.
	ctx["coeff"] = (attack_data.power_coefficient + get_attack_coeff_add()) * get_attack_coeff_mult()
	# Stack-bonus riders add flat stacks to STACK-policy statuses this hit applies; potency riders add
	# flat per-stack tick damage. StatusEffect reads both off the context and threads them onto the
	# StatusInstance. StatExprEval ignores the extra keys, so damage expressions are unaffected.
	ctx["bonus_stacks"] = inst.stack_bonus() if inst != null else 0
	ctx["potency_bonus"] = inst.potency_bonus() if inst != null else 0
	return ctx


## Damage-expression variables for a spell cast. Spells share the uniform form
## `power * coeff + scale * scaling` with weapons, but carry no stat term: `scale`/`scaling` are 0,
## so a spell's damage is its flat authored `power`. SPI gates mana, not spell power — see
## journal/ideas/mana-as-capacity.md. `coeff` stays neutral (1.0); spells are flat-authored, not
## buffed through the attack-coefficient knob.
func spell_context_for(spell: SpellData) -> Dictionary:
	if spell == null:
		return {}
	return {
		# Flat power buffs (get_power_add) apply to casts too — the uniform term is (power + add) * coeff
		# + scale*scaling. This is a temporary combat buff, NOT SPI scaling, so it does not conflict with
		# mana-as-capacity's "SPI doesn't scale spell damage" (see journal/ideas/mana-as-capacity.md).
		# SpellPowerRiders (Silk gloves) add flat power too; only damage spells read `power`.
		"power": spell.power + get_power_add() + _equipped_spell_power_bonus(),
		"scaling": 0.0,
		"scale": 0.0,
		"scale_stat": -1,  # no scaling stat; keeps the preview label from naming one
		"coeff": 1.0,
	}


## Damage-expression variables for a power. Powers are flat-authored like spells: `power` is the
## authored value plus any flat power buff, with no stat term (scale/scaling = 0) and neutral coeff.
func power_context_for(p: PowerData) -> Dictionary:
	if p == null:
		return {}
	return {
		"power": p.power + get_power_add(),
		"scaling": 0.0,
		"scale": 0.0,
		"scale_stat": -1,  # no scaling stat; keeps the preview label from naming one
		"coeff": 1.0,
	}


## Builds the weapon-anatomy context dict from resolved power/scaling and a scaling stat, binding
## the neutral `scale` var to that stat's live effective value. Callers add `coeff` per attack.
func _weapon_context_from(power: float, scaling: float, scale_stat: Enums.Stat) -> Dictionary:
	return {
		# Flat power buffs fold into the base here, so the hit resolves (power + add) * coeff + scale*scaling.
		"power": power + get_power_add(),
		"scaling": scaling,
		"scale": get_effective_stat(scale_stat),
		"scale_stat": scale_stat,  # identity, for preview labels (StatExprEval ignores it)
	}


## Which equipped weapon slot's hand holds this attack (WEAPON / OFFHAND), or -1 if neither —
## unarmed punches and SELF actions from an empty hand have no backing weapon.
func _weapon_slot_owning_attack(attack_data: AttackData) -> int:
	if _slot_attacks[ActionSlot.MAINHAND].has(attack_data):
		return Enums.Slot.WEAPON
	if _slot_attacks[ActionSlot.OFFHAND].has(attack_data):
		return Enums.Slot.OFFHAND
	return -1


func execute_action(action_slot: ActionSlot, action_name: String) -> void:
	if is_dead or _action_resolving or is_slot_used(action_slot):
		return
	if get_cooldown_remaining(action_slot, action_name) > 0:
		return
	if not _slot_actions[action_slot].has(action_name):
		return
	print("[PLAYER] Action (%s): %s" % [ActionSlot.keys()[action_slot].to_lower(), action_name])
	_pending_action_slot = action_slot
	_slot_actions[action_slot][action_name].call()
	_action_resolving = true
	# An action that reaches here always commits, so start its cooldown now.
	var cd := _action_base_cooldown(action_slot, action_name)
	if cd > 0:
		_cooldowns[action_slot][action_name] = cd


## Returns the authored cooldown of the named action in this action slot (0 if none).
func _action_base_cooldown(action_slot: ActionSlot, action_name: String) -> int:
	if action_slot == ActionSlot.POWER:
		var p := find_power(action_name)
		return p.cooldown if p != null else 0
	for atk in _slot_attacks[action_slot]:
		if atk != null and atk.display_name == action_name:
			return atk.cooldown
	for spell in _slot_spells[action_slot]:
		if spell != null and spell.display_name == action_name:
			return spell.cooldown
	return 0


## Turns left before the named action can be used again (0 = ready).
func get_cooldown_remaining(action_slot: ActionSlot, action_name: String) -> int:
	return _cooldowns[action_slot].get(action_name, 0)


## Snapshot of the hand's active cooldowns for the UI: {action_name: turns_remaining}.
func get_slot_cooldowns(action_slot: ActionSlot) -> Dictionary:
	var out := {}
	for action_name in _cooldowns[action_slot]:
		var remaining: int = _cooldowns[action_slot][action_name]
		if remaining > 0:
			out[action_name] = remaining
	return out


## Decrements every active cooldown by one player turn, clearing those that reach 0.
func _tick_cooldowns() -> void:
	for action_slot in _cooldowns:
		for action_name in _cooldowns[action_slot].keys():
			var remaining: int = _cooldowns[action_slot][action_name] - 1
			if remaining > 0:
				_cooldowns[action_slot][action_name] = remaining
			else:
				_cooldowns[action_slot].erase(action_name)


func _set_slot_used(action_slot: ActionSlot) -> void:
	_used_slots[action_slot] = true


## Clears fight-scoped action state so nothing leaks into the next combat: per-action
## cooldowns and slot-used flags. Called from CombatEvent._on_exit() when a fight ends.
func reset_combat_state() -> void:
	for action_slot in _cooldowns:
		_cooldowns[action_slot].clear()
		_used_slots[action_slot] = false
	_clear_temp_hp()
	_reflectable_absorbed = 0.0
	_status_resists_used.clear()
	_armor_wear.clear()


## Adds to the temporary HP pool. Repeat grants stack; there is no cap.
func add_temp_hp(amount: float) -> void:
	if is_dead:
		return
	amount = roundf(amount)
	if amount <= 0.0:
		return
	temp_hp += amount
	temp_hp_changed.emit(temp_hp)


func _clear_temp_hp() -> void:
	if temp_hp <= 0.0:
		return
	temp_hp = 0.0
	temp_hp_changed.emit(temp_hp)


## The offhand offers no action only when a two-handed weapon locks it, defines no
## locked_offhand_attacks, and no equipped item grants an offhand attack. An empty (unlocked) offhand still yields the unarmed punch.
func _offhand_has_no_action() -> bool:
	if not _inventory.is_slot_locked(Enums.Slot.OFFHAND):
		return false
	if not _granted_offhand_attacks().is_empty():
		return false
	var wdata := _inventory.get_equipped(Enums.Slot.WEAPON) as WeaponData
	return wdata == null or wdata.locked_offhand_attacks.is_empty()


func set_pending_attack_payload(attack_data: AttackData, targets: Array) -> void:
	_pending_attack_data = attack_data
	_pending_targets = targets


# --- Action Implementations ---

func _do_attack() -> void:
	var attack_data := _pending_attack_data
	var targets := _pending_targets.duplicate()
	_pending_attack_data = null
	_pending_targets = []
	if attack_data == null:
		push_warning("[PLAYER] _do_attack() called with no pending payload")
		return
	print("  Player performs: %s" % attack_data.display_name)
	if effective_target_mode(attack_data) == ActionData.TargetMode.ALL_ENEMIES:
		_apply_aoe_attack_effects()
	# Each hand animates its own weapon scene when it holds one; otherwise the hit resolves
	# immediately. A non-SELF attack defers its hit until the weapon's hit_landed fires.
	if _pending_action_slot == ActionSlot.MAINHAND:
		var weapon_data := _inventory.get_equipped(Enums.Slot.WEAPON)
		if weapon_data != null and weapon_data.scene != null and attack_data.target_mode != ActionData.TargetMode.SELF:
			_attack_animation_pending = true
			_in_flight_attack_data = attack_data
			_in_flight_targets = targets
		attack_performed.emit(attack_data, targets)
		if not _attack_animation_pending:
			attack_hit.emit(attack_data, targets, Enums.Slot.WEAPON)
	else:
		var off_data := _inventory.get_equipped(Enums.Slot.OFFHAND)
		if off_data is WeaponData and off_data.scene != null and attack_data.target_mode != ActionData.TargetMode.SELF:
			_offhand_attack_animation_pending = true
			_offhand_in_flight_attack_data = attack_data
			_offhand_in_flight_targets = targets
			offhand_attack_performed.emit(attack_data, targets)
		else:
			attack_hit.emit(attack_data, targets, Enums.Slot.OFFHAND)


# --- Rewards ---

func add_gold(amount: int) -> void:
	gold += amount
	gold_changed.emit(gold)


func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	gold_changed.emit(gold)
	return true


func add_experience(amount: int) -> void:
	experience += amount
	while experience >= xp_to_next_level():
		experience -= xp_to_next_level()
		_level_up()
	experience_changed.emit(experience)


# --- Leveling ---

func xp_to_next_level() -> int:
	return int(xp_base * pow(xp_growth_factor, level - 1))


func _level_up() -> void:
	level += 1
	_apply_growth_rates()
	pending_stat_points += 3
	leveled_up.emit(level)


func _apply_growth_rates() -> void:
	if _class_data == null:
		return
	for stat_key in _class_data.growth_rates:
		var amount: float = _class_data.growth_rates[stat_key]
		_add_to_base_stat(stat_key as Enums.Stat, amount)
		pending_growth_bonuses[stat_key] = pending_growth_bonuses.get(stat_key, 0.0) + amount
	_recalculate_max_health()
	_recalculate_max_mana()
	stats_changed.emit(build_stats_dict())


func clear_pending_growth_bonuses() -> void:
	pending_growth_bonuses = {}


func spend_stat_point(stat: Enums.Stat) -> void:
	if pending_stat_points <= 0:
		return
	_add_to_base_stat(stat, 1.0)
	pending_stat_points -= 1
	_recalculate_max_health()
	_recalculate_max_mana()
	stats_changed.emit(build_stats_dict())


func unspend_stat_point(stat: Enums.Stat) -> void:
	_add_to_base_stat(stat, -1.0)
	pending_stat_points += 1
	_recalculate_max_health()
	_recalculate_max_mana()
	stats_changed.emit(build_stats_dict())


func _add_to_base_stat(stat: Enums.Stat, amount: float) -> void:
	match stat:
		Enums.Stat.STRENGTH:     strength += amount
		Enums.Stat.DEFENSE:      defense += amount
		Enums.Stat.CONSTITUTION: constitution += amount
		Enums.Stat.AGILITY:      agility += amount
		Enums.Stat.SPIRIT:       spirit += amount
		Enums.Stat.LUCK:         luck += amount


# --- Combat ---

func _is_burst_bearer_defeated() -> bool:
	return is_dead


func take_damage(amount: float, pierce: float = 0.0, bypass_armor: bool = false, is_attack: bool = true, is_crit: bool = false) -> void:
	if is_dead:
		return
	# Only attacks can be dodged; DoT ticks and self-inflicted costs always land.
	if is_attack and _roll_dodge():
		dodged.emit()
		_apply_dodge_effects()
		return
	# Vulnerable/ward scales the incoming hit before armor soaks it — DoT ticks pass is_attack=false.
	if is_attack:
		amount *= get_incoming_attack_multiplier()
	# Commit the hit to a whole number before the pierce split so the shown damage and the
	# HP/armor breakdown agree (e.g. 14 at 50% pierce reads as 7 to HP, 7 to armor).
	amount = roundf(amount)
	var net_amount: float = amount
	var armor_absorbed_amount := 0.0
	if not bypass_armor:
		net_amount = _apply_defense(amount, pierce)
		armor_absorbed_amount = amount - net_amount
		if is_attack:
			_reflectable_absorbed += armor_absorbed_amount
	net_amount = roundf(net_amount)  # HP is integral — round the applied delta, not the raw math
	# Temp HP sits between armor and health. Pierce and armor-bypassing ticks skip armor, not this.
	var temp_absorbed := minf(temp_hp, maxf(net_amount, 0.0))
	if temp_absorbed > 0.0:
		temp_hp -= temp_absorbed
		net_amount -= temp_absorbed
		temp_hp_changed.emit(temp_hp)
	# Only one of the two absorb signals reports a full block, so listeners show a single number.
	if armor_absorbed_amount > 0.0:
		armor_absorbed.emit(armor_absorbed_amount, net_amount <= 0.0 and temp_absorbed <= 0.0)
	if temp_absorbed > 0.0:
		temp_hp_absorbed.emit(temp_absorbed, net_amount <= 0.0, amount)
	if net_amount <= 0.0:
		return  # armor and temp HP soaked the whole hit — no HP loss, no hurt feedback
	health = maxf(health - net_amount, 0.0)
	print("  Player HP: %.0f / %.0f" % [health, max_health])
	damaged.emit(net_amount, is_crit, roundf(amount))
	_flash_hurt_overlay()
	if health <= 0.0:
		_die()
	else:
		_play_sfx(_hurt_player)


## Returns and clears the armor-absorbed attack damage banked since the last drain. game.gd calls
## this on enemy_attack_hit to size an ArmorReflectRider's reflect.
func consume_reflectable_absorbed() -> float:
	var out := _reflectable_absorbed
	_reflectable_absorbed = 0.0
	return out


## Sum of every equipped ArmorReflectRider's ratio (0.0 = no reflect).
func get_armor_reflect_ratio() -> float:
	var total := 0.0
	for inst in _inventory.get_all_equipped_instances():
		for rider in inst.effective_riders():
			if rider is ArmorReflectRider:
				total += (rider as ArmorReflectRider).ratio
	return total


## A StatusResistRider charge negates the status outright; otherwise it applies as normal.
func apply_status(data: StatusData, source: Node, stacks: int = 1, potency: int = 0) -> void:
	if data != null and _try_resist_status(data.tag):
		status_resisted.emit(data)
		return
	super(data, source, stacks, potency)


func _try_resist_status(tag: StringName) -> bool:
	if tag == &"" or _inventory == null:
		return false
	var charges := 0
	for inst in _inventory.get_all_equipped_instances():
		for rider in inst.effective_riders():
			if rider is StatusResistRider and (rider as StatusResistRider).status_tag == tag:
				charges += (rider as StatusResistRider).charges_per_combat
	var used: int = _status_resists_used.get(tag, 0)
	if used >= charges:
		return false
	_status_resists_used[tag] = used + 1
	return true


func heal(amount: float) -> void:
	if is_dead:
		return
	var actual := roundf(minf(amount, max_health - health))
	health += actual
	healed.emit(actual)


func _die() -> void:
	print("  [PLAYER] Died!")
	is_dead = true
	_play_sfx(_death_player)
	_transition(State.DEAD)
	died.emit()


## The armor buffer soaks incoming damage before HP; only the overflow bleeds through. A hit
## bigger than the remaining buffer pierces to HP, so immunity is impossible by construction.
## `pierce` is a 0–1 ratio: that share of the hit goes straight to HP and never touches the
## buffer; the remainder hits armor normally and overflows if the buffer is spent. Armor drains
## only by what it absorbs, so pierce is a strict upgrade — it can never reduce total HP damage.
## Fortify (a persistent armor pool) soaks whatever the round buffer couldn't, before HP.
func _apply_defense(amount: float, pierce: float = 0.0) -> float:
	var ratio := clampf(pierce, 0.0, 1.0)
	var to_hp := floorf(amount * ratio)      # bypasses armor entirely
	var remainder := amount - to_hp
	var absorbed := minf(armor, remainder)
	var had_armor := armor > 0.0
	armor -= absorbed
	if absorbed > 0.0:
		armor_changed.emit(armor, max_armor)
	if had_armor and armor <= 0.0:
		_wear_armor()
	absorbed += _absorb_fortify(remainder - absorbed)
	return to_hp + (remainder - absorbed)


## Buffer broken: wear ARMOR_BREAK_WEAR points off max armor, one point at a time on a random
## equipped armor-slot piece that still has more than 1 DEF left. Lowers max_armor right away.
func _wear_armor() -> void:
	var lost := 0
	for i in ARMOR_BREAK_WEAR:
		var candidates: Array[ItemInstance] = []
		for inst in _equipped_armor_pieces():
			if _piece_def(inst) - int(_armor_wear.get(inst, 0)) >= 2:
				candidates.append(inst)
		if candidates.is_empty():
			break
		var piece: ItemInstance = candidates.pick_random()
		_armor_wear[piece] = int(_armor_wear.get(piece, 0)) + 1
		lost += 1
	if lost == 0:
		return
	max_armor = maxf(max_armor - lost, armor)
	armor_changed.emit(armor, max_armor)
	armor_worn.emit(lost)


## Sum of wear on the currently equipped armor pieces, each clamped so the piece keeps ≥1 DEF.
func _total_armor_wear() -> float:
	var total := 0
	for inst in _equipped_armor_pieces():
		total += clampi(int(_armor_wear.get(inst, 0)), 0, maxi(_piece_def(inst) - 1, 0))
	return float(total)


func _equipped_armor_pieces() -> Array[ItemInstance]:
	var result: Array[ItemInstance] = []
	for slot in _ARMOR_SLOTS:
		var inst := _inventory.get_equipped_instance(slot)
		if inst != null:
			result.append(inst)
	return result


func _piece_def(inst: ItemInstance) -> int:
	return int(inst.effective_stat_modifiers().get(Enums.Stat.DEFENSE, 0))


# --- Equipment ---

func _recalculate_max_health() -> void:
	if _class_data == null:
		return
	var old_max := max_health
	var effective_con := get_effective_stat(Enums.Stat.CONSTITUTION)
	max_health = roundf(effective_con * health_modifier)
	var delta := max_health - old_max
	if delta > 0.0:
		health += delta
	else:
		health = minf(health, max_health)


# --- Mana ---

func _recalculate_max_mana() -> void:
	if _class_data == null:
		return
	var old_max := max_mana
	var effective_spi := get_effective_stat(Enums.Stat.SPIRIT)
	max_mana = effective_spi * (mana_modifier + _equipped_mana_capacity_bonus())
	var delta := max_mana - old_max
	if delta > 0.0:
		mana += delta
	else:
		mana = minf(mana, max_mana)
	_recalculate_mana_regen()


func _recalculate_mana_regen() -> void:
	if _class_data == null:
		return
	mana_regen = _class_data.mana_regen_per_turn
	mana_on_kill = _class_data.mana_on_kill
	for equip_data in _inventory.get_all_equipped():
		mana_regen += equip_data.bonus_mana_regen


func restore_mana(amount: float) -> void:
	if is_dead:
		return
	var actual := minf(amount, max_mana - mana)
	if actual <= 0.0:
		return
	mana += actual
	mana_restored.emit(actual)


func restore_mana_to_full() -> void:
	var delta := max_mana - mana
	mana = max_mana
	if delta > 0.0:
		mana_restored.emit(delta)


func spend_mana(amount: float) -> bool:
	if mana < amount:
		return false
	mana -= amount
	mana_spent.emit(amount)
	return true


func compute_spell_cost(spell: SpellData) -> float:
	var multiplier := 1.0
	for equip_data in _inventory.get_all_equipped():
		multiplier *= equip_data.spell_cost_multiplier
	return spell.mana_cost * multiplier


# --- Spells ---

func _recalculate_prep_slots() -> void:
	var new_size := _class_data.starting_prep_slots if _class_data != null else 0
	for equip_data in _inventory.get_all_equipped():
		new_size += equip_data.bonus_prep_slots
	if new_size == prep_slots:
		return
	if new_size < prep_slots:
		_prepared_spells.resize(new_size)
	else:
		_prepared_spells.resize(new_size)
		for i in range(prep_slots, new_size):
			_prepared_spells[i] = null
	prep_slots = new_size
	prep_slots_changed.emit(prep_slots)
	prepared_spells_changed.emit(get_castable_spells())
	_rebuild_slot_actions()


func learn_spell(spell: SpellData) -> void:
	if _learned_spells.has(spell):
		return
	_learned_spells.append(spell)
	learned_spells_changed.emit(_learned_spells.duplicate())


func forget_spell(spell: SpellData) -> void:
	if not _learned_spells.has(spell):
		return
	for i in _prepared_spells.size():
		if _prepared_spells[i] == spell:
			unprepare_spell(i)
	_learned_spells.erase(spell)
	learned_spells_changed.emit(_learned_spells.duplicate())


func prepare_spell(spell: SpellData, index: int) -> void:
	if _inventory.is_dungeon_locked():
		return
	if index < 0 or index >= _prepared_spells.size():
		return
	if not _learned_spells.has(spell):
		return
	_prepared_spells[index] = spell
	prepared_spells_changed.emit(get_castable_spells())
	_rebuild_slot_actions()


func unprepare_spell(index: int) -> void:
	if index < 0 or index >= _prepared_spells.size():
		return
	var spell := _prepared_spells[index]
	if spell == null:
		return
	_prepared_spells[index] = null
	prepared_spells_changed.emit(get_castable_spells())
	_rebuild_slot_actions()


func get_castable_spells() -> Array[SpellData]:
	var result: Array[SpellData] = []
	for name in _innate_spell_names:
		var found := _find_spell_by_name(name)
		if found != null and not result.has(found):
			result.append(found)
	for spell in _prepared_spells:
		if spell != null and not result.has(spell):
			result.append(spell)
	# Innate spells granted by non-hand items (armor, rings) join the castable list, so any focus hand
	# can cast them. Hand items keep their hand-local registration in _build_hand_actions.
	for spell in _armor_granted_spells():
		if not result.has(spell):
			result.append(spell)
	return result


func _armor_granted_spells() -> Array[SpellData]:
	var out: Array[SpellData] = []
	if _inventory == null:
		return out
	var hands := [_inventory.get_equipped_instance(Enums.Slot.WEAPON), _inventory.get_equipped_instance(Enums.Slot.OFFHAND)]
	for inst in _inventory.get_all_equipped_instances():
		if hands.has(inst):
			continue
		for spell in inst.granted_innate_spells():
			if spell is SpellData:
				out.append(spell)
	return out


## Statuses (Keen Edge) plus every equipped CritDamageRider. Read by DamageEffect on crits.
func get_crit_damage_bonus() -> float:
	var total := super.get_crit_damage_bonus()
	if _inventory == null:
		return total
	for inst in _inventory.get_all_equipped_instances():
		total += inst.crit_damage_bonus()
	return total


## CritProcRider: a crit on an enemy applies one random effect from each equipped rider's pool.
func apply_crit_procs(target: Node) -> void:
	if _inventory == null:
		return
	for inst in _inventory.get_all_equipped_instances():
		for pool in inst.crit_proc_pools():
			(pool.pick_random() as Effect).apply(self, target)


## Flat stacks every equipped StatusStackRider adds to each status the player applies (read by
## StatusEffect.apply through the source node).
func get_status_stack_bonus() -> int:
	var total := 0
	if _inventory == null:
		return total
	for inst in _inventory.get_all_equipped_instances():
		total += inst.status_stack_bonus()
	return total


func _equipped_spell_power_bonus() -> float:
	var total := 0.0
	if _inventory == null:
		return total
	for inst in _inventory.get_all_equipped_instances():
		total += inst.spell_power_bonus()
	return total


func _equipped_mana_capacity_bonus() -> float:
	var total := 0.0
	if _inventory == null:
		return total
	for inst in _inventory.get_all_equipped_instances():
		total += inst.mana_capacity_bonus()
	return total


## Per-dodge chance decay: 0.5 (halving) unless a DodgeDecayRider lowers it; the lowest one wins.
func _dodge_decay() -> float:
	var decay := DEFAULT_DODGE_DECAY
	if _inventory == null:
		return decay
	for inst in _inventory.get_all_equipped_instances():
		var d: float = inst.dodge_decay()
		if d >= 0.0:
			decay = minf(decay, d)
	return decay


## DodgeProcRider: each successful dodge applies the riders' effects to the player.
func _apply_dodge_effects() -> void:
	if _inventory == null:
		return
	for inst in _inventory.get_all_equipped_instances():
		for effect in inst.dodge_effects():
			(effect as Effect).apply(self, self)


## The target mode an action actually resolves with. Hyperfocus (a widening status) turns a
## SINGLE_ENEMY attack or power into ALL_ENEMIES; spells and SELF actions are never widened.
func effective_target_mode(action: ActionData) -> ActionData.TargetMode:
	if action.target_mode == ActionData.TargetMode.SINGLE_ENEMY \
			and (action is AttackData or action is PowerData) and has_widened_targeting():
		return ActionData.TargetMode.ALL_ENEMIES
	return action.target_mode


## AoeAttackProcRider: each attack that hits all enemies applies the riders' effects to the player.
func _apply_aoe_attack_effects() -> void:
	if _inventory == null:
		return
	for inst in _inventory.get_all_equipped_instances():
		for effect in inst.aoe_attack_effects():
			(effect as Effect).apply(self, self)


## CoatHitsRider: extra hits every weapon coat lasts (Σ over equipped items). A coat lasts 1 + this.
func coat_hits_bonus() -> int:
	var total := 0
	if _inventory == null:
		return total
	for inst in _inventory.get_all_equipped_instances():
		total += inst.coat_hits_bonus()
	return total


## UnarmedHitRider: extra effects every equipped rider adds to each unarmed attack's hit.
func unarmed_hit_effects() -> Array:
	var out: Array = []
	if _inventory == null:
		return out
	for inst in _inventory.get_all_equipped_instances():
		out.append_array(inst.unarmed_hit_effects())
	return out


## Rolls whether an incoming enemy SPELL move is absorbed (SpellAbsorbRider). Chances add, capped at 1.
func roll_spell_absorb() -> bool:
	if _inventory == null:
		return false
	var chance := 0.0
	for inst in _inventory.get_all_equipped_instances():
		chance += inst.spell_absorb_chance()
	return chance > 0.0 and randf() < minf(chance, 1.0)


func _find_spell_by_name(name: String) -> SpellData:
	var weapon_data := _inventory.get_equipped(Enums.Slot.WEAPON)
	if weapon_data is WeaponData:
		for spell_res in (weapon_data as WeaponData).innate_spells:
			var spell := spell_res as SpellData
			if spell != null and spell.display_name == name:
				return spell
	return null


func get_learned_spells() -> Array[SpellData]:
	return _learned_spells.duplicate()


func get_prepared_spells() -> Array[SpellData]:
	return _prepared_spells.duplicate()


func _setup_starting_spells(class_data: PlayerClassData) -> void:
	for spell_res in class_data.starting_learned_spells:
		var spell := spell_res as SpellData
		if spell != null:
			learn_spell(spell)
	var slot_index := 0
	for spell_res in class_data.starting_prepared_spells:
		var spell := spell_res as SpellData
		if spell != null and slot_index < prep_slots:
			prepare_spell(spell, slot_index)
			slot_index += 1


func set_pending_spell_payload(spell: SpellData, targets: Array) -> void:
	_pending_spell = spell
	_pending_spell_targets = targets


func set_pending_power_payload(p: PowerData, targets: Array) -> void:
	_pending_power = p
	_pending_power_targets = targets


## Powers have no weapon scene to animate, so the hit resolves immediately.
func _do_power() -> void:
	var p := _pending_power
	var targets := _pending_power_targets.duplicate()
	_pending_power = null
	_pending_power_targets = []
	if p == null:
		push_warning("[PLAYER] _do_power() called with no pending payload")
		return
	print("  Player uses power: %s" % p.display_name)
	power_hit.emit(p, targets)


func _do_cast() -> void:
	var spell := _pending_spell
	var targets := _pending_spell_targets.duplicate()
	_pending_spell = null
	_pending_spell_targets = []
	if spell == null:
		push_warning("[PLAYER] _do_cast() called with no pending payload")
		return
	var cost := compute_spell_cost(spell)
	if not spend_mana(cost):
		push_warning("[PLAYER] _do_cast() insufficient mana for: %s" % spell.display_name)
		return
	print("  Player casts: %s" % spell.display_name)
	# Each hand animates its own weapon scene when it holds one; otherwise the cast resolves
	# immediately. A non-SELF cast defers its hit until the weapon's cast animation finishes.
	if _pending_action_slot == ActionSlot.MAINHAND:
		var weapon_data := _inventory.get_equipped(Enums.Slot.WEAPON)
		if weapon_data != null and weapon_data.scene != null and spell.target_mode != ActionData.TargetMode.SELF:
			_cast_animation_pending = true
			_in_flight_spell = spell
			_in_flight_spell_targets = targets
		cast_performed.emit(spell, targets)
		if not _cast_animation_pending:
			cast_hit.emit(spell, targets)
	else:
		var off_data := _inventory.get_equipped(Enums.Slot.OFFHAND)
		if off_data is WeaponData and off_data.scene != null and spell.target_mode != ActionData.TargetMode.SELF:
			_offhand_cast_animation_pending = true
			_offhand_in_flight_spell = spell
			_offhand_in_flight_spell_targets = targets
			offhand_cast_performed.emit(spell, targets)
		else:
			cast_hit.emit(spell, targets)


func _on_stat_modifiers_changed() -> void:
	_recalculate_max_health()
	_recalculate_max_mana()
	stats_changed.emit(build_stats_dict())


func _on_slot_changed(slot: Enums.Slot, new_data: EquipmentData, old_data: EquipmentData) -> void:
	if old_data != null:
		_teardown_equipment(slot, old_data)
	if new_data != null:
		_setup_equipment(slot, new_data)
	_recalculate_max_health()
	_recalculate_max_mana()
	_recalculate_prep_slots()
	_rebuild_slot_actions()
	stats_changed.emit(build_stats_dict())


func _on_ring_changed(_index: int, new_data: EquipmentData, old_data: EquipmentData) -> void:
	if old_data != null:
		_teardown_equipment(null, old_data)
	if new_data != null:
		_setup_equipment(null, new_data)
	_recalculate_max_health()
	_recalculate_max_mana()
	_recalculate_prep_slots()
	_rebuild_slot_actions()
	stats_changed.emit(build_stats_dict())


# --- Action slot registry ---

## Single source of truth for what each action slot can do. Rebuilds every registry and their
## source-resource lists from the currently equipped items + castable repertoire, then
## announces the change so the action bar rebuilds. Called on any equip/unequip or
## spell-prep change — never per turn.
## Public re-entry for callers that changed what an equipped item grants without touching the
## equip itself — the town Trainer, which swaps an attack for a higher authored tier.
func refresh_slot_actions() -> void:
	_rebuild_slot_actions()


func _rebuild_slot_actions() -> void:
	_clear_slot_registries()
	_rebuild_innate_spell_names()
	_build_hand_actions(ActionSlot.MAINHAND, Enums.Slot.WEAPON)
	_build_hand_actions(ActionSlot.OFFHAND, Enums.Slot.OFFHAND)
	_build_granted_mainhand_attacks()
	_build_granted_offhand_attacks()
	_build_power_actions()
	slot_actions_changed.emit()


func _clear_slot_registries() -> void:
	for action_slot in _slot_actions:
		_slot_actions[action_slot].clear()
	for action_slot in _slot_attacks:
		_slot_attacks[action_slot] = []
		_slot_spells[action_slot] = []
	_powers = []


## Populates the POWER slot from every held blessing's `powers` and every equipped item's
## PowerRiders. The registry is keyed by name, so a power granted twice registers once.
func _build_power_actions() -> void:
	var sources: Array = []
	for blessing in _blessings:
		sources.append_array(blessing.powers)
	for inst in _inventory.get_all_equipped_instances():
		sources.append_array(inst.granted_powers())
	for p in sources:
		var power_data := p as PowerData
		if power_data == null or _slot_actions[ActionSlot.POWER].has(power_data.display_name):
			continue
		register_action(power_data.display_name, _do_power, ActionSlot.POWER)
		_powers.append(power_data)


## Adds every equipped item's MainhandAttackRider attacks to the MAINHAND row, after the main weapon's
## own moveset (or the unarmed strike). Keyed by name, so an attack granted twice registers once.
func _build_granted_mainhand_attacks() -> void:
	for inst in _inventory.get_all_equipped_instances():
		for atk in inst.granted_mainhand_attacks():
			if _slot_actions[ActionSlot.MAINHAND].has(atk.display_name):
				continue
			_register_slot_attack(ActionSlot.MAINHAND, atk)


## Adds every equipped item's OffhandAttackRider attacks to the OFFHAND row, alongside whatever the
## offhand itself offers (including a two-hander's locked offhand). Keyed by name, so an attack
## granted twice registers once.
func _build_granted_offhand_attacks() -> void:
	for atk in _granted_offhand_attacks():
		if _slot_actions[ActionSlot.OFFHAND].has(atk.display_name):
			continue
		_register_slot_attack(ActionSlot.OFFHAND, atk)


func _granted_offhand_attacks() -> Array:
	var out: Array = []
	for inst in _inventory.get_all_equipped_instances():
		out.append_array(inst.granted_offhand_attacks())
	return out


## Populates one hand from the item in its slot. Attacks come from the item's `attacks`;
## casting (the prepared repertoire) requires the item to be a focus (grants_casting);
## a weapon always channels its own innate spells. A locked offhand draws its supporting
## actions from the two-hander; an empty, capability-less hand falls back to the punch.
func _build_hand_actions(action_slot: ActionSlot, slot: Enums.Slot) -> void:
	if slot == Enums.Slot.OFFHAND and _inventory.is_slot_locked(Enums.Slot.OFFHAND):
		var wdata := _inventory.get_equipped(Enums.Slot.WEAPON) as WeaponData
		if wdata != null:
			# The two-hander in the mainhand owns these attacks, so its instance carries their
			# training ranks.
			var main_inst := _inventory.get_equipped_instance(Enums.Slot.WEAPON)
			for chain in wdata.locked_offhand_attacks:
				_register_slot_attack(action_slot, _resolve_attack(main_inst, chain))
		return
	var data := _inventory.get_equipped(slot)
	if data == null:
		_register_slot_attack(action_slot, _UNARMED)
		return
	var inst := _inventory.get_equipped_instance(slot)
	# A weapon placed in the offhand uses its as_offhand_attacks moveset if it defines one,
	# otherwise its normal attacks.
	var attack_source: Array[AttackChain] = data.attacks
	if slot == Enums.Slot.OFFHAND and data is WeaponData:
		var off_moveset := (data as WeaponData).as_offhand_attacks
		if not off_moveset.is_empty():
			attack_source = off_moveset
	var granted := false
	for chain in attack_source:
		granted = _register_slot_attack(action_slot, _resolve_attack(inst, chain)) or granted
	if data.grants_casting:
		for spell in get_castable_spells():
			granted = _register_slot_spell(action_slot, spell) or granted
	elif data is WeaponData:
		for spell_res in (data as WeaponData).innate_spells:
			granted = _register_slot_spell(action_slot, spell_res as SpellData) or granted
	# Innate-spell riders grant a hand-local castable that bypasses prep slots. _do_cast resolves
	# from _slot_spells[action_slot], so registering the instance's granted spells here is sufficient.
	if inst != null:
		for spell in inst.granted_innate_spells():
			granted = _register_slot_spell(action_slot, spell as SpellData) or granted
	if not granted:
		_register_slot_attack(action_slot, _UNARMED)


## Maps one of a weapon's AttackChains to the tier this particular instance has been trained to
## (town Trainer). Falls back to the chain's base tier when the item has no instance — the base
## weapon resource is shared, so training lives on the instance alone.
func _resolve_attack(inst: ItemInstance, chain: AttackChain) -> AttackData:
	if chain == null:
		return null
	if inst == null:
		return chain.resolve(chain.base_rarity())
	return inst.effective_attack(chain)


func _register_slot_attack(action_slot: ActionSlot, atk: AttackData) -> bool:
	if atk == null:
		return false
	register_action(atk.display_name, _do_attack, action_slot)
	_slot_attacks[action_slot].append(atk)
	return true


func _register_slot_spell(action_slot: ActionSlot, spell: SpellData) -> bool:
	if spell == null:
		return false
	register_action(spell.display_name, _do_cast, action_slot)
	_slot_spells[action_slot].append(spell)
	return true


## Rebuilds the innate-spell name list from the mainhand weapon so get_castable_spells()
## (which resolves innate names against the equipped weapon) stays correct.
func _rebuild_innate_spell_names() -> void:
	_innate_spell_names.clear()
	var wdata := _inventory.get_equipped(Enums.Slot.WEAPON) as WeaponData
	if wdata == null:
		return
	for spell_res in wdata.innate_spells:
		var spell := spell_res as SpellData
		if spell != null:
			_innate_spell_names.append(spell.display_name)


func _setup_equipment(slot, data: EquipmentData) -> void:
	for effect_res in data.on_equip_effects:
		if effect_res is Effect:
			(effect_res as Effect).apply(self, self)
	if data.scene != null:
		var node := data.scene.instantiate() as Equipment
		node.data = data
		# Named slots carry an ItemInstance so tag-composed procs subscribe; rings pass slot=null.
		if slot != null:
			node.item_instance = _inventory.get_equipped_instance(slot)
		node._game = get_parent() as Game
		add_child(node)
		node.play_equip()
		node._on_equipped()
		if slot == Enums.Slot.WEAPON:
			print("[PLAYER] Equipped weapon scene: %s" % data.item_name)
			node.visible = _weapon_visible
			attack_performed.connect((node as Weapon)._on_player_attacked)
			(node as Weapon).animation_finished.connect(_on_weapon_animation_finished)
			(node as Weapon).hit_landed.connect(_on_weapon_hit_landed)
			cast_performed.connect((node as Weapon)._on_player_cast)
			(node as Weapon).cast_animation_finished.connect(_on_weapon_cast_animation_finished)
		elif slot == Enums.Slot.OFFHAND and node is Weapon:
			print("[PLAYER] Equipped offhand weapon scene: %s" % data.item_name)
			node.visible = _weapon_visible
			node.scale.x = -1  # mirror the mainhand animation for the offhand
			offhand_attack_performed.connect((node as Weapon)._on_player_attacked)
			(node as Weapon).animation_finished.connect(_on_offhand_animation_finished)
			(node as Weapon).hit_landed.connect(_on_offhand_hit_landed)
			offhand_cast_performed.connect((node as Weapon)._on_player_cast)
			(node as Weapon).cast_animation_finished.connect(_on_offhand_cast_animation_finished)
	# A two-handed weapon evicts and locks the offhand. Hand action registries are
	# rebuilt centrally in _rebuild_slot_actions() (called from _on_slot_changed).
	if slot == Enums.Slot.WEAPON and data is WeaponData:
		print("[PLAYER] Equipped weapon: %s" % data.item_name)
		var wdata := data as WeaponData
		if wdata.is_two_handed:
			if _inventory.get_equipped(Enums.Slot.OFFHAND) != null:
				_inventory.unequip(Enums.Slot.OFFHAND)
			_inventory.lock_slot(Enums.Slot.OFFHAND)


func _teardown_equipment(slot, data: EquipmentData) -> void:
	for effect_res in data.on_unequip_effects:
		if effect_res is Effect:
			(effect_res as Effect).apply(self, self)
	if data.scene != null:
		for child in get_children():
			if child is Equipment and child.data == data:
				child.play_unequip()
				child._on_unequipped()
				if slot == Enums.Slot.WEAPON:
					attack_performed.disconnect((child as Weapon)._on_player_attacked)
					(child as Weapon).animation_finished.disconnect(_on_weapon_animation_finished)
					(child as Weapon).hit_landed.disconnect(_on_weapon_hit_landed)
					cast_performed.disconnect((child as Weapon)._on_player_cast)
					(child as Weapon).cast_animation_finished.disconnect(_on_weapon_cast_animation_finished)
				elif slot == Enums.Slot.OFFHAND and child is Weapon:
					offhand_attack_performed.disconnect((child as Weapon)._on_player_attacked)
					(child as Weapon).animation_finished.disconnect(_on_offhand_animation_finished)
					(child as Weapon).hit_landed.disconnect(_on_offhand_hit_landed)
					offhand_cast_performed.disconnect((child as Weapon)._on_player_cast)
					(child as Weapon).cast_animation_finished.disconnect(_on_offhand_cast_animation_finished)
				child.queue_free()
				break
	# Unlock the offhand a two-hander held. Action registries are rebuilt centrally.
	if slot == Enums.Slot.WEAPON and data is WeaponData:
		var wdata := data as WeaponData
		if wdata.is_two_handed:
			_inventory.unlock_slot(Enums.Slot.OFFHAND)


func get_equipped_node(slot: Enums.Slot) -> Equipment:
	var data := _inventory.get_equipped(slot)
	if data == null:
		return null
	for child in get_children():
		if child is Equipment and child.data == data:
			return child
	return null


func set_weapon_visible(show: bool) -> void:
	_weapon_visible = show
	var weapon := get_equipped_node(Enums.Slot.WEAPON)
	if weapon != null:
		weapon.visible = show
	# An offhand weapon shares the mainhand's exploration/combat visibility.
	var offhand := get_equipped_node(Enums.Slot.OFFHAND)
	if offhand is Weapon:
		offhand.visible = show


func get_base_stat(stat: Enums.Stat) -> float:
	return _get_base_stat(stat)


func get_inventory() -> Inventory:
	return _inventory


# --- Save / Load ---

func to_save_dict() -> Dictionary:
	var blessings: Array[String] = []
	for bd in _blessings:
		if bd != null and not bd.resource_path.is_empty():
			blessings.append(bd.resource_path)
	return {
		"name": player_name,
		"class_data_path": _class_data.resource_path if _class_data != null else "",
		"strength": strength,
		"defense": defense,
		"constitution": constitution,
		"agility": agility,
		"spirit": spirit,
		"luck": luck,
		"level": level,
		"experience": experience,
		"gold": gold,
		"pending_stat_points": pending_stat_points,
		"pending_growth_bonuses": pending_growth_bonuses.duplicate(),
		"max_health": max_health,
		"health": health,
		"mana": mana,
		"is_dead": is_dead,
		"background_path": _background.resource_path if _background != null else "",
		"patron_path": _patron.resource_path if _patron != null else "",
		"patron_tier_index": _patron_tier_index,
		"gold_reward_multiplier": gold_reward_multiplier,
		"shop_buy_multiplier": shop_buy_multiplier,
		"shop_sell_multiplier": shop_sell_multiplier,
		"blessings": blessings,
		"learned_spells": _spell_paths(_learned_spells),
		"prepared_spells": _prepared_spell_paths(),
		"active_statuses": to_status_save_array(),
		"inventory": _inventory.to_save_dict(),
	}


func apply_save_dict(d: Dictionary) -> void:
	reset_run_state()
	_class_data = load(d["class_data_path"]) as PlayerClassData
	player_name = d["name"]
	strength = d["strength"]
	defense = d["defense"]
	constitution = d["constitution"]
	agility = d["agility"]
	spirit = d["spirit"]
	luck = d["luck"]
	level = d["level"]
	experience = d["experience"]
	gold = d["gold"]
	pending_stat_points = d["pending_stat_points"]
	pending_growth_bonuses = d["pending_growth_bonuses"].duplicate()
	is_dead = d["is_dead"]
	# The background passive and active saint tier are restored via the blessings
	# array below; here we only re-bind the layer references and economy multipliers.
	var bg_path: String = d.get("background_path", "")
	_background = load(bg_path) as BackgroundData if not bg_path.is_empty() else null
	var patron_path: String = d.get("patron_path", "")
	_patron = load(patron_path) as PatronSaintData if not patron_path.is_empty() else null
	_patron_tier_index = d.get("patron_tier_index", -1)
	gold_reward_multiplier = d.get("gold_reward_multiplier", 1.0)
	shop_buy_multiplier = d.get("shop_buy_multiplier", 1.0)
	shop_sell_multiplier = d.get("shop_sell_multiplier", 1.0)
	_transition(State.DEAD if is_dead else State.IDLE)
	_recalculate_max_health()
	_recalculate_max_mana()
	health = max_health
	_inventory.apply_save_dict(d["inventory"])
	for path in d["blessings"]:
		var bd := load(path) as BlessingData
		if bd != null:
			add_blessing(bd)
	apply_status_save_array(d["active_statuses"])
	# Final recalc picks up any blessing/status CON modifiers, then pin health and mana.
	_recalculate_max_health()
	_recalculate_max_mana()
	_recalculate_prep_slots()
	health = roundf(minf(d["health"], max_health))
	for path in d.get("learned_spells", []):
		var spell := load(path) as SpellData
		if spell != null:
			learn_spell(spell)
	var saved_prepared: Array = d.get("prepared_spells", [])
	for i in saved_prepared.size():
		if i >= prep_slots:
			break
		var path = saved_prepared[i]
		if path == null or path == "":
			continue
		var spell := load(path) as SpellData
		if spell != null:
			prepare_spell(spell, i)
	mana = minf(d.get("mana", max_mana), max_mana)
	stats_changed.emit(build_stats_dict())
	gold_changed.emit(gold)
	experience_changed.emit(experience)


func _spell_paths(spells: Array[SpellData]) -> Array[String]:
	var paths: Array[String] = []
	for spell in spells:
		if spell != null and not spell.resource_path.is_empty():
			paths.append(spell.resource_path)
	return paths


func _prepared_spell_paths() -> Array:
	var paths := []
	for spell in _prepared_spells:
		paths.append(spell.resource_path if spell != null and not spell.resource_path.is_empty() else null)
	return paths


func _clear_equipment_nodes() -> void:
	for slot_key in Enums.Slot.values():
		var data := _inventory.get_equipped(slot_key)
		if data != null:
			_teardown_equipment(slot_key, data)
	for ring in _inventory.get_rings():
		if ring != null:
			_teardown_equipment(null, ring)
	_inventory.clear()


func get_effective_stat(stat: Enums.Stat) -> float:
	var value: float = super.get_effective_stat(stat)
	# Effective modifiers = base + tags, composed per instance (ItemInstance folds tag deltas on
	# top of the base's stat_modifiers / conditional_modifiers).
	for inst in _inventory.get_all_equipped_instances():
		var mods := inst.effective_stat_modifiers()
		if mods.has(stat):
			value += mods[stat]
	if not _evaluating_conditionals:
		_evaluating_conditionals = true
		for inst in _inventory.get_all_equipped_instances():
			for cm_res in inst.effective_conditional_modifiers():
				var cm := cm_res as ConditionalModifier
				if cm == null or cm.stat != stat:
					continue
				if _cond_eval.evaluate(cm.guard_expression, self) > 0.0:
					value += _cond_eval.evaluate(cm.amount_expression, self)
		_evaluating_conditionals = false
	for blessing in _blessings:
		if blessing.stat_modifiers.has(stat):
			value += blessing.stat_modifiers[stat]
	if _background != null and _background.stat_modifiers.has(stat):
		value += _background.stat_modifiers[stat]
	return value


func build_stats_dict() -> Dictionary:
	var stats := {}
	for stat_key in Enums.Stat.values():
		stats[stat_key] = get_effective_stat(stat_key as Enums.Stat)
	return stats


func _get_base_stat(stat: Enums.Stat) -> float:
	match stat:
		Enums.Stat.STRENGTH:     return strength
		Enums.Stat.DEFENSE:      return defense
		Enums.Stat.CONSTITUTION: return constitution
		Enums.Stat.AGILITY:      return agility
		Enums.Stat.SPIRIT:       return spirit
		Enums.Stat.LUCK:         return luck
	return 0.0


func set_hurt_overlay(overlay: ColorRect) -> void:
	_hurt_overlay = overlay


# --- Internal ---

func _is_turn_complete() -> bool:
	if _attack_animation_pending or _cast_animation_pending:
		return false
	if _offhand_attack_animation_pending or _offhand_cast_animation_pending:
		return false
	return _state == State.IDLE or _state == State.DEAD


func _transition(next: State) -> void:
	_state = next


func _on_weapon_animation_finished() -> void:
	_attack_animation_pending = false


func _on_weapon_cast_animation_finished() -> void:
	_cast_animation_pending = false
	if _in_flight_spell == null:
		return
	var spell := _in_flight_spell
	var targets := _in_flight_spell_targets
	_in_flight_spell = null
	_in_flight_spell_targets = []
	cast_hit.emit(spell, targets)


func _on_weapon_hit_landed() -> void:
	if _in_flight_attack_data == null:
		return
	var attack_data := _in_flight_attack_data
	var targets := _in_flight_targets
	_in_flight_attack_data = null
	_in_flight_targets = []
	attack_hit.emit(attack_data, targets, Enums.Slot.WEAPON)


func _on_offhand_animation_finished() -> void:
	_offhand_attack_animation_pending = false


func _on_offhand_cast_animation_finished() -> void:
	_offhand_cast_animation_pending = false
	if _offhand_in_flight_spell == null:
		return
	var spell := _offhand_in_flight_spell
	var targets := _offhand_in_flight_spell_targets
	_offhand_in_flight_spell = null
	_offhand_in_flight_spell_targets = []
	cast_hit.emit(spell, targets)


func _on_offhand_hit_landed() -> void:
	if _offhand_in_flight_attack_data == null:
		return
	var attack_data := _offhand_in_flight_attack_data
	var targets := _offhand_in_flight_targets
	_offhand_in_flight_attack_data = null
	_offhand_in_flight_targets = []
	attack_hit.emit(attack_data, targets, Enums.Slot.OFFHAND)


func _flash_hurt_overlay() -> void:
	if _hurt_overlay == null:
		return
	var tween := create_tween()
	tween.tween_property(_hurt_overlay, "modulate:a", 0.5, 0.05)
	tween.tween_property(_hurt_overlay, "modulate:a", 0.0, 0.2)


func _play_sfx(player: AudioStreamPlayer2D) -> void:
	if player != null and player.stream != null:
		player.play()
