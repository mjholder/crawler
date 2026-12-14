class_name Game
extends Node2D

const TARGET_OVERLAY_SCENE := preload("res://scenes/target.tscn")
const FIRST_ACT_MAP := preload("res://scenes/world_map.tscn")

## Flat gold cost for one smith upgrade at the town Smith service (placeholder economy).
const SMITH_COST := 25

## Gold to train an attack, keyed by the rarity being trained INTO. Climbs steeply: training every
## attack on a weapon promotes the weapon itself, so the last step of a tier buys a rider too.
const TRAIN_COSTS := {
	Enums.Rarity.UNCOMMON: 40,
	Enums.Rarity.RARE: 90,
	Enums.Rarity.EPIC: 180,
	Enums.Rarity.LEGENDARY: 350,
}

# --- Screen Transform ---
var screen_size: Vector2
var screen_center: Vector2

# --- Game / Turn State ---

var game_state: Enums.GameState = Enums.GameState.MAIN_MENU
var state: Enums.TurnState = Enums.TurnState.NO_TURN
var game_started: bool = false
var round_number: int = 0
var _pre_dialogue_state: Enums.TurnState = Enums.TurnState.NO_TURN

# --- Rider generation (town Trainer) ---
# Promoting a weapon a rarity tier draws one rider from that tier's pool. Built once; no RNG state
# of its own, so the roll uses this node's generator.
var _rng := RandomNumberGenerator.new()
var _rider_pool := RiderPool.new()
var _loot_generator := LootGenerator.new()
# Rolled items still on the reward screen, unclaimed (Array[ItemInstance]). Lost on Continue.
var _pending_loot: Array = []

# --- Lifecycle Signal Bus ---
# game.gd is the sole publisher. Statuses, blessings, and equipment procs subscribe here.
# game.gd never subscribes to its own bus signals.
# Every bus signal carries one `payload: Dictionary`. Godot does not drop extra signal args, so a
# uniform signature lets data-driven subscribers connect `func(payload: Dictionary)` to any
# signal by name and read only the keys they need. Keys per signal:
#   player_turn_started/ended, combat_wave_started/completed  {}
#   enemy_turn_started/ended, enemy_died                      {"enemy": Enemy}
#   event_started/completed                                   {"event": Event}
#   player_attack_hit                                         {"attack": AttackData, "targets": Array}
#   enemy_attack_hit, enemy_damaged                           {"enemy": Enemy, "amount": float}
#   player_damaged, player_healed                             {"amount": float}
#   consumable_used                                           {"consumable": ConsumableData}
#   player_power_used                                         {"power": PowerData}
#   player_dodged                                             {"enemy": Enemy} (attacker; null outside an enemy turn)
signal player_turn_started(payload: Dictionary)
signal player_turn_ended(payload: Dictionary)
signal enemy_turn_started(payload: Dictionary)
signal enemy_turn_ended(payload: Dictionary)
signal event_started(payload: Dictionary)
signal event_completed(payload: Dictionary)
signal combat_wave_started(payload: Dictionary)
signal combat_wave_completed(payload: Dictionary)
signal player_attack_hit(payload: Dictionary)
signal enemy_attack_hit(payload: Dictionary)
signal player_damaged(payload: Dictionary)
signal player_healed(payload: Dictionary)
signal enemy_damaged(payload: Dictionary)
signal enemy_died(payload: Dictionary)
signal consumable_used(payload: Dictionary)
signal player_power_used(payload: Dictionary)
signal player_dodged(payload: Dictionary)

# --- Music ---

@export var _combat_music: AudioStream
@export var _exploration_music: AudioStream

# --- Participants ---

var player: Player

# --- Current Event ---

var current_event: Event = null
# The enemy whose turn is resolving, so a dodge can name its attacker (player_dodged).
var _acting_enemy: Enemy = null
# True while an enemy's ALLY-target move part resolves. Friendly fire isn't the player's doing, so
# the enemy_damaged / enemy_died bus emits and on-kill rewards are suppressed for its duration.
var _friendly_fire: bool = false

# --- World Map ---

var _pending_event_configs: Array[Dictionary] = []
var _event_index: int = 0
var _active_world_node: WorldMapNode = null
var current_act: int = 1
# Rolled once per run; each act's map is generated from a seed derived from it (see _act_seed()).
var run_seed: int = 0

# --- Targeting State ---

var _targeting_action: String = ""
var _targeting_action_slot: Player.ActionSlot = Player.ActionSlot.MAINHAND
var _targeting_attack: AttackData = null
var _targeting_spell: SpellData = null
var _targeting_power: PowerData = null
var _targeting_candidates: Array = []
var _targeting_index: int = 0
var _target_indicators: Array = []

# --- Vignette (SELF targeting) ---

var _vignette_layer: CanvasLayer = null
var _self_vignette: ColorRect = null

# --- GUI ---

@onready var _gui: GUI = $GUI
@onready var _dialogue_consequences: DialogueConsequences = $DialogueCondsequences


func _ready() -> void:
	screen_size = get_viewport_rect().size
	screen_center = screen_size / 2
	_rng.randomize()
	_rider_pool.build()
	_loot_generator.build()
	_setup_vignette()
	set_player($Player)
	$Player.position = screen_center
	$Player.set_hurt_overlay($HurtOverlay/HurtRect)
	_gui.setup_inventory($Player.get_node("Inventory") as Inventory)
	_gui.set_preview_source($Player)

	_gui.character_created.connect(_on_character_created)
	enemy_attack_hit.connect(_on_enemy_attack_hit_reflect)
	_gui.continue_requested.connect(_on_continue_requested)
	_gui.level_up_complete.connect(_on_level_up_complete)
	_gui.quit_to_main_requested.connect(quit_to_main)
	_gui.attack_requested.connect(_on_action_requested)
	_gui.end_turn_requested.connect(_on_end_turn_requested)
	_gui.consumable_use_requested.connect(_on_consumable_use_requested)
	_gui.coat_hand_chosen.connect(_on_gui_coat_hand_chosen)
	_gui.alchemy_requested.connect(_on_gui_alchemy_requested)
	_gui.alchemy_brew_requested.connect(_on_gui_alchemy_brew_requested)
	_gui.dialogue_complete.connect(_on_gui_dialogue_complete)
	_gui.skill_check_complete.connect(_on_gui_skill_check_complete)
	_gui.rest_requested.connect(_on_gui_rest_requested)
	_gui.rest_complete.connect(_on_gui_rest_complete)
	_gui.node_selected.connect(_on_world_node_selected)
	_gui.shop_buy_requested.connect(_on_gui_shop_buy_requested)
	_gui.shop_sell_requested.connect(_on_gui_shop_sell_requested)
	_gui.shop_leave_requested.connect(_on_gui_shop_leave_requested)
	_gui.shrine_ascend_requested.connect(_on_gui_shrine_ascend_requested)
	_gui.shrine_leave_requested.connect(_on_gui_shrine_leave_requested)
	_gui.town_temple_requested.connect(_on_gui_town_temple_requested)
	_gui.town_smith_requested.connect(_on_gui_town_smith_requested)
	_gui.smith_upgrade_requested.connect(_on_gui_smith_upgrade_requested)
	_gui.smith_leave_requested.connect(_on_gui_smith_leave_requested)
	_gui.reward_claim_requested.connect(_on_gui_reward_claim_requested)
	_gui.reward_take_all_requested.connect(_on_gui_reward_take_all_requested)
	_gui.reward_discard_requested.connect(_on_gui_reward_discard_requested)
	_gui.reward_continue_requested.connect(_on_gui_reward_continue_requested)
	_gui.town_trainer_requested.connect(_on_gui_town_trainer_requested)
	_gui.trainer_train_requested.connect(_on_gui_trainer_train_requested)
	_gui.trainer_leave_requested.connect(_on_gui_trainer_leave_requested)
	_gui.town_travel_requested.connect(_on_gui_town_travel_requested)

	_enter_main_menu()


# --- Vignette Setup ---

func _setup_vignette() -> void:
	_vignette_layer = CanvasLayer.new()
	_vignette_layer.layer = 2
	add_child(_vignette_layer)
	_self_vignette = ColorRect.new()
	_self_vignette.color = Color(0.4, 0.0, 0.5, 0.3)
	_self_vignette.size = screen_size
	_self_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_layer.add_child(_self_vignette)
	_vignette_layer.visible = false


# --- Input Handling ---

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _targeting_action != "":
			_cancel_targeting()
			get_viewport().set_input_as_handled()
			return
		if game_started and state not in [Enums.TurnState.GAME_OVER, Enums.TurnState.VICTORY]:
			_gui.handle_esc()
		return
	if event.is_action_pressed("inventory"):
		if game_started and state not in [Enums.TurnState.ENEMY_TURN, Enums.TurnState.DIALOGUE, Enums.TurnState.GAME_OVER, Enums.TurnState.VICTORY]:
			_gui.toggle_inventory(state == Enums.TurnState.NO_TURN)
		return
	if state in [Enums.TurnState.GAME_OVER, Enums.TurnState.VICTORY]:
		return
	if state != Enums.TurnState.PLAYER_TURN:
		return
	if _targeting_action != "":
		if event.is_action_pressed("attack"):
			_confirm_targeting()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_right"):
			_cycle_target(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_left"):
			_cycle_target(-1)
			get_viewport().set_input_as_handled()


# --- Targeting ---

func _on_action_requested(action_slot: int, action_name: String) -> void:
	if state != Enums.TurnState.PLAYER_TURN:
		return
	if _targeting_action == action_name and _targeting_action_slot == action_slot:
		_confirm_targeting()
		return
	_cancel_targeting()
	if player.get_cooldown_remaining(action_slot, action_name) > 0:
		_gui.show_status("On cooldown")
		return
	# Resolve the name within the requesting slot's own action list.
	if action_slot == Player.ActionSlot.POWER:
		_targeting_power = player.find_power(action_name)
	for atk_res in player.get_slot_attacks(action_slot):
		var atk := atk_res as AttackData
		if atk != null and atk.display_name == action_name:
			_targeting_attack = atk
			break
	if _targeting_attack == null:
		for spell_res in player.get_slot_spells(action_slot):
			var spell := spell_res as SpellData
			if spell != null and spell.display_name == action_name:
				var cost := player.compute_spell_cost(spell)
				if player.mana < cost:
					_gui.show_status("Not enough mana")
					return
				_targeting_spell = spell
				break
	if _targeting_attack == null and _targeting_spell == null and _targeting_power == null:
		return
	_targeting_action = action_name
	_targeting_action_slot = action_slot
	_targeting_candidates = _build_candidates(_active_target_mode())
	if _targeting_candidates.is_empty():
		_targeting_action = ""
		_targeting_attack = null
		_targeting_spell = null
		_targeting_power = null
		return
	_targeting_index = 0
	_show_targeting_visuals()
	_gui.set_targeting_action(_targeting_action_slot, action_name)


func _active_target_mode() -> ActionData.TargetMode:
	# Attacks and powers go through the player so Hyperfocus can widen them to every enemy.
	if _targeting_attack != null:
		return player.effective_target_mode(_targeting_attack)
	if _targeting_spell != null:
		return _targeting_spell.target_mode
	if _targeting_power != null:
		return player.effective_target_mode(_targeting_power)
	return ActionData.TargetMode.SINGLE_ENEMY


## The AttackData, SpellData or PowerData currently being aimed, whichever is set (for the damage preview).
func _active_action_data() -> Object:
	if _targeting_attack != null:
		return _targeting_attack
	if _targeting_spell != null:
		return _targeting_spell
	return _targeting_power


func _confirm_targeting() -> void:
	if _targeting_attack == null and _targeting_spell == null and _targeting_power == null:
		return
	var targets: Array = []
	match _active_target_mode():
		ActionData.TargetMode.SINGLE_ENEMY:
			if _targeting_index < _targeting_candidates.size():
				var candidate = _targeting_candidates[_targeting_index]
				if candidate is Enemy and not (candidate as Enemy).is_dead:
					targets = [candidate]
		ActionData.TargetMode.ALL_ENEMIES:
			for c in _targeting_candidates:
				if c is Enemy and not (c as Enemy).is_dead:
					targets.append(c)
		ActionData.TargetMode.SELF:
			targets = [player]
	if targets.is_empty():
		_cancel_targeting()
		return
	var confirmed_action := _targeting_action
	var confirmed_action_slot := _targeting_action_slot
	_hide_targeting_visuals()
	_gui.set_targeting_action(_targeting_action_slot, "")
	_targeting_action = ""
	_targeting_candidates = []
	_targeting_index = 0
	_gui.set_player_turn(false)
	if _targeting_attack != null:
		var confirmed_attack := _targeting_attack
		_targeting_attack = null
		player.set_pending_attack_payload(confirmed_attack, targets)
	elif _targeting_spell != null:
		var confirmed_spell := _targeting_spell
		_targeting_spell = null
		player.set_pending_spell_payload(confirmed_spell, targets)
	elif _targeting_power != null:
		var confirmed_power := _targeting_power
		_targeting_power = null
		player.set_pending_power_payload(confirmed_power, targets)
	player.execute_action(confirmed_action_slot, confirmed_action)


func _cancel_targeting() -> void:
	if _targeting_action == "":
		return
	_hide_targeting_visuals()
	_gui.set_targeting_action(_targeting_action_slot, "")
	_targeting_action = ""
	_targeting_attack = null
	_targeting_spell = null
	_targeting_power = null
	_targeting_candidates = []
	_targeting_index = 0


func _build_candidates(mode: ActionData.TargetMode) -> Array:
	match mode:
		ActionData.TargetMode.SINGLE_ENEMY, ActionData.TargetMode.ALL_ENEMIES:
			if not current_event is CombatEvent:
				return []
			return (current_event as CombatEvent)._enemies.filter(
				func(e: Enemy) -> bool: return not e.is_dead)
		ActionData.TargetMode.SELF:
			return [player]
	return []


func _show_targeting_visuals() -> void:
	_hide_targeting_visuals()
	match _active_target_mode():
		ActionData.TargetMode.SINGLE_ENEMY:
			_spawn_indicator(_targeting_candidates[_targeting_index])
		ActionData.TargetMode.ALL_ENEMIES:
			for c in _targeting_candidates:
				_spawn_indicator(c)
		ActionData.TargetMode.SELF:
			_vignette_layer.visible = true


func _hide_targeting_visuals() -> void:
	for ind in _target_indicators:
		if is_instance_valid(ind):
			ind.queue_free()
	_target_indicators.clear()
	_vignette_layer.visible = false


func _spawn_indicator(target: Node) -> void:
	var overlay := TARGET_OVERLAY_SCENE.instantiate() as Control
	target.add_child(overlay)
	# Sit the 64-wide overlay centered above the enemy sprite. Offsets are tuned against the
	# enemy anchor; adjust here if art placement changes.
	overlay.position = Vector2(-32, -100)
	overlay.set_preview(AttackPreview.compute(_active_action_data(), player), target)
	_target_indicators.append(overlay)


func _cycle_target(direction: int) -> void:
	if _active_target_mode() != ActionData.TargetMode.SINGLE_ENEMY or _targeting_action == "":
		return
	if _targeting_candidates.is_empty():
		return
	_hide_targeting_visuals()
	_targeting_index = (_targeting_index + direction) % _targeting_candidates.size()
	if _targeting_index < 0:
		_targeting_index += _targeting_candidates.size()
	_show_targeting_visuals()


# --- GUI Callbacks ---

func _reset_run_state() -> void:
	if current_event != null:
		_exit_event()
	_cancel_targeting()
	_pending_event_configs = []
	_event_index = 0
	_active_world_node = null
	current_act = 1
	round_number = 0
	state = Enums.TurnState.NO_TURN
	_pre_dialogue_state = Enums.TurnState.NO_TURN
	_gui.hide_event_hud()


func _on_character_created(p_name: String, class_data: PlayerClassData, background: BackgroundData = null, patron: PatronSaintData = null) -> void:
	_reset_run_state()
	player.initialize(p_name, class_data, background, patron)
	run_seed = 0
	while run_seed == 0:
		run_seed = randi()
	game_started = true
	_gui.start_game()
	_gui.swap_world_map(FIRST_ACT_MAP, _act_seed())
	_enter_world_map()


func _on_continue_requested() -> void:
	var save := SaveManager.read()
	if save == null:
		_gui.return_to_main_menu()
		return
	_reset_run_state()
	player.apply_save_dict(save.player)
	game_started = true
	_gui.start_game()
	current_act = save.current_act
	run_seed = save.run_seed
	# Always rebuild from a fresh instance so the same seed regenerates the same map.
	var act_scene := load(save.active_act_scene_path) as PackedScene
	if act_scene == null:
		push_error("[GAME] Continue: could not load act map '%s' — save discarded" % save.active_act_scene_path)
		SaveManager.clear()
		_gui.return_to_main_menu()
		return
	_gui.swap_world_map(act_scene, _act_seed())
	_gui.get_world_map().apply_state_dict(save.world_map_node_states)
	if save.active_world_node_path.is_empty():
		_enter_world_map()
	else:
		var world_node := _gui.get_world_map().get_world_map_node(save.active_world_node_path)
		if world_node == null:
			push_error("[GAME] Continue: unknown world node '%s' — save discarded" % save.active_world_node_path)
			SaveManager.clear()
			_gui.return_to_main_menu()
			return
		var configs: Array[Dictionary] = []
		for entry in save.pending_event_configs:
			var scene := load(entry["scene_path"]) as PackedScene
			if scene == null:
				push_error("[GAME] Continue: could not load scene '%s' — save discarded" % entry["scene_path"])
				SaveManager.clear()
				_gui.return_to_main_menu()
				return
			configs.append({"scene": scene, "data": entry["data"]})
		game_state = Enums.GameState.DUNGEON
		_active_world_node = world_node
		_pending_event_configs = configs
		_event_index = save.event_index
		player.get_inventory().set_dungeon_locked(true)
		_gui.set_dungeon_locked(true)
		if player.pending_stat_points > 0:
			_gui.show_level_up(player)
			return
		_start_next_dungeon_event()


# --- Participant Setup ---

func set_player(p: Player) -> void:
	player = p
	player._game = self
	player._status_bus = self
	player.turn_ended.connect(_on_player_turn_ended)
	player.died.connect(_on_player_died)
	player.damaged.connect(_on_player_damaged)
	player.healed.connect(_on_player_healed)
	player.gold_changed.connect(_on_player_gold_changed)
	player.experience_changed.connect(_on_player_experience_changed)
	player.stats_changed.connect(_on_player_stats_changed)
	player.attack_hit.connect(_on_player_attack_hit)
	player.cast_hit.connect(_on_player_cast_hit)
	player.power_hit.connect(_on_player_power_hit)
	player.slot_actions_changed.connect(_on_player_slot_actions_changed)
	player.action_resolved.connect(_on_player_action_resolved)
	player.mana_spent.connect(_on_player_mana_spent)
	player.mana_restored.connect(_on_player_mana_restored)
	player.dodged.connect(_on_player_dodged)
	player.armor_changed.connect(_on_player_armor_changed)
	player.armor_absorbed.connect(_on_player_armor_absorbed)
	player.armor_worn.connect(func(lost: int) -> void:
		_gui.log_message("Your armor buckles (-%d max armor)." % lost))
	player.temp_hp_changed.connect(_gui.update_player_temp_hp)
	player.temp_hp_absorbed.connect(_on_player_temp_hp_absorbed)
	player.status_resisted.connect(func(d: StatusData) -> void:
		_gui.log_message("You resist %s!" % d.display_name))
	player.status_applied.connect(func(d: StatusData) -> void:
		_gui.refresh_player_statuses(player.get_active_statuses())
		_gui.log_message("You gain %s." % d.display_name))
	player.status_ticked.connect(func(_d: StatusData, _t: int) -> void: _gui.refresh_player_statuses(player.get_active_statuses()))
	player.status_expired.connect(func(d: StatusData) -> void:
		_gui.refresh_player_statuses(player.get_active_statuses())
		if not player.is_clearing_combat_statuses():
			_gui.log_message("%s wears off." % d.display_name))
	_gui.setup_consumable_belt(player.get_node("Inventory") as Inventory)
	_gui.setup_spell_prep(player)
	_gui.update_player_health(player.max_health, player.max_health)
	_gui.update_player_mana(player.mana, player.max_mana)
	_gui.update_player_armor(player.armor, player.max_armor)
	_gui.update_player_stats(player.build_stats_dict())


func _on_player_dodged() -> void:
	_gui.log_message("You dodged the attack!")
	player_dodged.emit({"enemy": _acting_enemy})


func _on_player_armor_changed(current: float, maximum: float) -> void:
	_gui.update_player_armor(current, maximum)


func _on_player_armor_absorbed(absorbed: float, fully_absorbed: bool) -> void:
	_gui.log_message("Your armor absorbs %d damage." % int(absorbed))
	# One number per hit: gray when the armor ate the whole hit; a partial hit shows the white
	# total-damage number (via _on_player_damaged, which doesn't fire on a full absorb) instead,
	# so the two never stack.
	if fully_absorbed:
		_gui.spawn_player_armor_damage(absorbed)


func _on_player_temp_hp_absorbed(absorbed: float, fully_absorbed: bool, total_amount: float) -> void:
	_gui.log_message("Your temporary HP absorbs %d damage." % int(absorbed))
	# Same one-number rule as armor: a full block (armor + temp HP) shows the gray total here.
	if fully_absorbed:
		_gui.spawn_player_armor_damage(total_amount)


## ArmorReflectRider: both enemy attack paths emit enemy_attack_hit after the hit landed, so the
## player's banked armor soak is complete here. The reflect is a normal hit on the attacker.
func _on_enemy_attack_hit_reflect(payload: Dictionary) -> void:
	var enemy := payload.get("enemy") as Enemy
	var absorbed := player.consume_reflectable_absorbed()
	var ratio := player.get_armor_reflect_ratio()
	if absorbed <= 0.0 or ratio <= 0.0 or enemy == null or enemy.is_dead:
		return
	var reflect := roundf(absorbed * ratio)
	if reflect <= 0.0:
		return
	_gui.log_message("Your armor reflects %d damage to %s." % [int(reflect), enemy.enemy_name])
	enemy.take_damage(reflect)


func _on_player_damaged(amount: float, is_crit: bool, total_amount: float) -> void:
	_gui.update_player_health(player.health, player.max_health)
	# The floating number shows total damage dealt (pre-armor); the armor bar shows the soak.
	_gui.spawn_player_damage(total_amount, is_crit)
	if is_crit:
		_gui.log_message("Critical hit! You take %d damage." % int(total_amount))
	player_damaged.emit({"amount": amount})


func _on_player_healed(amount: float) -> void:
	_gui.update_player_health(player.health, player.max_health)
	_gui.spawn_player_heal(amount)
	player_healed.emit({"amount": amount})


func _on_player_gold_changed(new_total: int) -> void:
	_gui.update_player_gold(new_total)
	if current_event is ShopEvent:
		_gui.refresh_shop_gold(new_total)


func _on_player_experience_changed(new_total: int) -> void:
	_gui.update_player_xp(new_total, player.xp_to_next_level())


func _on_player_stats_changed(stats: Dictionary) -> void:
	_gui.update_player_stats(stats)
	_gui.update_player_health(player.health, player.max_health)


func _on_player_attack_hit(attack_data: AttackData, targets: Array, hand: Enums.Slot = Enums.Slot.WEAPON) -> void:
	# SELF-mode attacks (e.g. Brace) keep targets=[player] for effect-application below,
	# but don't fire the bus signal — procs want "hostile hit" semantics, not self-buffs.
	if attack_data.target_mode != ActionData.TargetMode.SELF:
		player_attack_hit.emit({"attack": attack_data, "targets": targets})
	# Weapon-anatomy context (power/scaling/scale) for this attack's damage expressions; the same
	# for every target of the hit, so resolve it once.
	var weapon_ctx := player.weapon_context_for(attack_data)
	# Unarmed attacks also carry every equipped UnarmedHitRider's effect (Spiked Gauntlets' Bleed),
	# resolved with the attack's own so HP-gating and crit stacking apply the same way.
	var effects: Array = attack_data.effects
	if attack_data.unarmed:
		effects = attack_data.effects + player.unarmed_hit_effects()
	# Alchemy: a coated weapon adds its poison to every target the swing lands on (not missed, not
	# dodged). One charge per attack, spent only if the swing landed on at least one target.
	var coated := _coated_weapon_for(attack_data, hand)
	var coat_effects: Array = coated.coat_hit_effects() if coated != null else []
	var landed_any := false
	for target in targets:
		if target == null:
			continue
		if target is Enemy and (target as Enemy).is_dead:
			continue
		# Blind: a miss rolls before the target's dodge, so it never decays the target's dodge chance.
		if target is Enemy and player.roll_miss():
			_gui.log_message("You miss %s!" % (target as Enemy).enemy_name)
			continue
		# One crit roll per target governs the whole hit — damage and stacks double together.
		var crit_mult := Combatant.CRIT_MULTIPLIER if player.roll_crit() else 1.0
		# Enemies dodge inside take_damage; listen for it so a dodged swing doesn't deliver the coat.
		var dodged := [false]
		var on_dodged := func() -> void: dodged[0] = true
		if target is Enemy:
			(target as Enemy).dodged.connect(on_dodged)
		var hit := Hit.resolve(effects, player, target, crit_mult, weapon_ctx)
		if target is Enemy:
			(target as Enemy).dodged.disconnect(on_dodged)
		if not coat_effects.is_empty() and not dodged[0]:
			landed_any = true
			_apply_coat_effects(coat_effects, target, crit_mult, weapon_ctx, hit)
		_apply_player_crit_procs(target, crit_mult)
		if target is Enemy:
			print("[PLAYER] %s on %s" % [attack_data.display_name, (target as Enemy).enemy_name])
	if coated != null and landed_any:
		coated.spend_coat_hit()
		if not coated.has_coat():
			_gui.log_message("The coating on your %s is spent." % coated.display_name())


func _on_enemy_move_performed(enemy: Enemy, move: EnemyMoveData) -> void:
	# Mirror of _on_player_attack_hit for the enemy side: the game owns effect
	# resolution because enemies hold no player reference.
	if not move.animates:
		_gui.log_message("%s loses a turn (%s)." % [enemy.enemy_name, move.move_name])
	_resolve_enemy_move_part(enemy, move)
	# Multi-part moves: each follow-up resolves in order, with its own target and crit roll.
	for part in move.follow_ups:
		if enemy.is_dead:
			return
		_resolve_enemy_move_part(enemy, part as EnemyMoveData)


func _resolve_enemy_move_part(enemy: Enemy, part: EnemyMoveData) -> void:
	if part == null:
		return
	if part.target == EnemyMoveData.Target.ALLY:
		_resolve_friendly_fire(enemy, part)
		return
	var target: Node = enemy if part.target == EnemyMoveData.Target.SELF else player
	# Enemies roll crit off their own LUCK (0 by default, so unauthored enemies never crit).
	var crit_mult := Combatant.CRIT_MULTIPLIER if enemy.roll_crit() else 1.0
	if target == player and part.move_type == Enums.MoveType.SPELL and player.roll_spell_absorb():
		_absorb_spell_move(enemy, part, crit_mult)
		return
	Hit.resolve(part.effects, enemy, target, crit_mult)
	var deals_damage := part.effects.any(func(e): return e is DamageEffect)
	# Keep equipment retaliation procs firing (equipment.gd keys on enemy_attack_hit).
	# The damage itself already reached the player via take_damage inside the effect,
	# so the amount here is unused by the proc — pass 0.0.
	if part.target == EnemyMoveData.Target.PLAYER and deals_damage:
		enemy_attack_hit.emit({"enemy": enemy, "amount": 0.0})


## An ALLY-target part hits another enemy by tag. A dead or absent ally skips just this part.
func _resolve_friendly_fire(enemy: Enemy, part: EnemyMoveData) -> void:
	if not current_event is CombatEvent:
		return
	var ally := (current_event as CombatEvent).find_enemy_by_tag(part.ally_tag)
	if ally == null:
		return
	_gui.log_message("%s's %s hits %s." % [enemy.enemy_name, part.move_name, ally.enemy_name])
	var crit_mult := Combatant.CRIT_MULTIPLIER if enemy.roll_crit() else 1.0
	# A dodged hit doesn't count as struck, so the victim's ally-caused beat (dazed) won't play.
	var dodged := [false]
	var on_dodged := func() -> void: dodged[0] = true
	ally.dodged.connect(on_dodged)
	_friendly_fire = true
	Hit.resolve(part.effects, enemy, ally, crit_mult)
	_friendly_fire = false
	ally.dodged.disconnect(on_dodged)
	if not dodged[0]:
		ally.note_struck_by(enemy.ally_tag)


## SpellAbsorbRider: the whole spell move is negated — no damage, no statuses, no retaliation procs —
## and the player restores MP equal to the damage it would have dealt (pre-armor, crit included).
func _absorb_spell_move(enemy: Enemy, move: EnemyMoveData, crit_mult: float) -> void:
	var total := 0.0
	for effect in move.effects:
		if effect is DamageEffect:
			total += (effect as DamageEffect).roll_amount(enemy, crit_mult)
	print("[ABSORB] %s's %s absorbed for %.0f MP" % [enemy.enemy_name, move.move_name, total])
	player.restore_mana(total)


func _on_player_slot_actions_changed() -> void:
	if _targeting_action != "":
		_cancel_targeting()
	_refresh_action_bar()


## One hand finished resolving. Refresh the bar so the used hand disables and the other
## re-enables (recomputing spell affordability against spent mana), then unlock input.
## Guard against the post-killing-blow window where the wave is clearing into RESOLUTION.
func _on_player_action_resolved(_action_slot: int) -> void:
	if state != Enums.TurnState.PLAYER_TURN:
		return
	if current_event is CombatEvent and _build_candidates(ActionData.TargetMode.SINGLE_ENEMY).is_empty():
		return
	_refresh_action_bar()
	_gui.set_player_turn(true)


func _on_end_turn_requested() -> void:
	if state != Enums.TurnState.PLAYER_TURN:
		return
	_cancel_targeting()
	player.end_turn()


func _refresh_action_bar() -> void:
	_gui.rebuild_action_buttons(
		player.get_slot_attacks(Player.ActionSlot.MAINHAND), player.get_slot_spells(Player.ActionSlot.MAINHAND),
		player.get_slot_attacks(Player.ActionSlot.OFFHAND), player.get_slot_spells(Player.ActionSlot.OFFHAND),
		player.mana,
		player.is_slot_used(Player.ActionSlot.MAINHAND), player.is_slot_used(Player.ActionSlot.OFFHAND),
		player.is_offhand_locked(),
		player.get_slot_cooldowns(Player.ActionSlot.MAINHAND), player.get_slot_cooldowns(Player.ActionSlot.OFFHAND),
		player.get_powers(), player.is_slot_used(Player.ActionSlot.POWER),
		player.get_slot_cooldowns(Player.ActionSlot.POWER))


func _on_player_cast_hit(spell: SpellData, targets: Array) -> void:
	# Spell-anatomy context (flat `power`, no stat term) so cast damage expressions resolve to the
	# spell's authored power; the same for every target, so resolve it once.
	var spell_ctx := player.spell_context_for(spell)
	for target in targets:
		if target == null:
			continue
		if target is Enemy and (target as Enemy).is_dead:
			continue
		# One crit roll per target governs the whole cast — damage and stacks double together.
		var crit_mult := Combatant.CRIT_MULTIPLIER if player.roll_crit() else 1.0
		Hit.resolve(spell.effects, player, target, crit_mult, spell_ctx)
		_apply_player_crit_procs(target, crit_mult)
		if target is Enemy:
			print("[PLAYER] %s on %s" % [spell.display_name, (target as Enemy).enemy_name])


func _on_player_power_hit(p: PowerData, targets: Array) -> void:
	player_power_used.emit({"power": p})
	# Power-anatomy context (flat `power`, no stat term), same for every target — resolve it once.
	var power_ctx := player.power_context_for(p)
	for target in targets:
		if target == null:
			continue
		if target is Enemy and (target as Enemy).is_dead:
			continue
		# One crit roll per target governs the whole power — damage and stacks double together.
		var crit_mult := Combatant.CRIT_MULTIPLIER if player.roll_crit() else 1.0
		Hit.resolve(p.effects, player, target, crit_mult, power_ctx)
		_apply_player_crit_procs(target, crit_mult)
		if target is Enemy:
			print("[PLAYER] %s on %s" % [p.display_name, (target as Enemy).enemy_name])


## CritProcRider: any player crit that lands on a living enemy applies the riders' random debuffs.
func _apply_player_crit_procs(target: Node, crit_mult: float) -> void:
	if crit_mult <= 1.0 or not target is Enemy or (target as Enemy).is_dead:
		return
	player.apply_crit_procs(target)


func _on_player_mana_spent(amount: float) -> void:
	_gui.update_player_mana(player.mana, player.max_mana)
	_gui.spawn_player_mana_cost(amount)


func _on_player_mana_restored(_amount: float) -> void:
	_gui.update_player_mana(player.mana, player.max_mana)


# --- State Enter / Exit ---

func _enter_main_menu() -> void:
	game_state = Enums.GameState.MAIN_MENU
	state = Enums.TurnState.NO_TURN
	game_started = false
	player.set_weapon_visible(false)
	_start_exploration_music()
	_gui.return_to_main_menu()


func _exit_main_menu() -> void:
	pass


func _enter_world_map(completed_node: WorldMapNode = null) -> void:
	game_state = Enums.GameState.WORLD_MAP
	state = Enums.TurnState.NO_TURN
	_start_exploration_music()
	player.set_weapon_visible(false)
	_gui.hide_event_hud()
	if completed_node != null:
		_gui.world_map_on_dungeon_complete(completed_node)
	else:
		_gui.show_world_map()
	_gui.update_player_health(player.health, player.max_health)
	_gui.update_player_stats(player.build_stats_dict())
	_gui.update_player_gold(player.gold)
	# Fill the armor and mana bars with the player's equipped values so they read correctly
	# on the map, rather than showing editor placeholders until the first combat round.
	player.refresh_armor()
	_gui.update_player_armor(player.armor, player.max_armor)
	_gui.update_player_mana(player.mana, player.max_mana)
	_gui.update_player_xp(player.experience, player.xp_to_next_level())


## Per-act map seed: stable for a given run, different for each act.
func _act_seed() -> int:
	return hash([run_seed, current_act])


func _exit_world_map() -> void:
	_gui.hide_world_map()


func _enter_dungeon(configs: Array[Dictionary], event_index: int, world_node: WorldMapNode) -> void:
	game_state = Enums.GameState.DUNGEON
	_active_world_node = world_node
	_pending_event_configs = configs
	_event_index = event_index
	player.get_inventory().set_dungeon_locked(true)
	_gui.set_dungeon_locked(true)
	_start_next_dungeon_event()


func _exit_dungeon() -> void:
	_exit_event()
	_pending_event_configs = []
	_event_index = 0
	_active_world_node = null
	player.get_inventory().set_dungeon_locked(false)
	_gui.set_dungeon_locked(false)


func _enter_game_over() -> void:
	game_state = Enums.GameState.GAME_OVER
	state = Enums.TurnState.GAME_OVER
	_pending_event_configs = []
	_event_index = 0
	_active_world_node = null
	_gui.set_consumables_enabled(false)
	_gui.show_game_over()


func _exit_game_over() -> void:
	_gui.hide_game_over()


func _enter_victory() -> void:
	SaveManager.clear()
	game_state = Enums.GameState.VICTORY
	state = Enums.TurnState.VICTORY
	_pending_event_configs = []
	_event_index = 0
	_active_world_node = null
	_gui.set_consumables_enabled(false)
	_gui.show_victory()


func _exit_victory() -> void:
	_gui.hide_victory()


# --- Event Control ---

func _enter_event(event: Event) -> void:
	_gui.show_event_hud()
	$EventContainer.add_child(event)
	current_event = event
	current_event.event_complete.connect(_on_event_complete, CONNECT_ONE_SHOT)
	event._on_enter(self)
	if game_state == Enums.GameState.DUNGEON and event.allows_inventory:
		player.get_inventory().set_dungeon_locked(false)
		_gui.set_dungeon_locked(false)
	current_event.start()
	event_started.emit({"event": current_event})
	if event is CombatEvent and state != Enums.TurnState.DIALOGUE:
		_start_player_turn()


func _exit_event() -> void:
	if current_event == null:
		return
	_cancel_targeting()
	_gui.hide_coat_hand_picker()
	_gui.hide_alchemy_panel()
	# The once-per-turn limit is combat-only; clear it so the belt isn't greyed out between events.
	player.get_inventory().reset_consumable_turn_flags()
	_gui.refresh_consumable_belt()
	current_event._on_exit(self)
	current_event.queue_free()
	current_event = null
	if game_state == Enums.GameState.DUNGEON:
		player.get_inventory().set_dungeon_locked(true)
		_gui.set_dungeon_locked(true)


func _on_event_complete() -> void:
	print("[GAME] Event complete")
	event_completed.emit({"event": current_event})
	var bundle := _resolve_rewards(current_event.rewards)
	_grant_rewards(bundle)
	_exit_event()
	var items: Array = bundle["items"]
	# The run ends on VICTORY — nothing to carry, so skip the spoils screen.
	if items.is_empty() or state == Enums.TurnState.VICTORY:
		_continue_after_rewards()
		return
	_pending_loot = items
	var inventory := player.get_inventory()
	_gui.show_rewards(bundle["experience"], bundle["gold"], _pending_loot,
		inventory.get_bag_instances(), inventory.max_bag_size)


## The rest of event completion, run once loot is settled (directly, or when the reward screen
## closes). Saving happens here so the save never captures a half-claimed spoils screen.
func _continue_after_rewards() -> void:
	if state == Enums.TurnState.VICTORY:
		SaveManager.clear()
		if player.pending_stat_points > 0:
			_gui.show_level_up(player)
		else:
			_enter_victory()
		return
	SaveManager.write(self)
	if player.pending_stat_points > 0:
		_gui.show_level_up(player)
		return
	_finish_event()


func _on_level_up_complete() -> void:
	if state == Enums.TurnState.VICTORY:
		_enter_victory()
		return
	if state == Enums.TurnState.GAME_OVER:
		_enter_game_over()
		return
	_finish_event()


func _finish_event() -> void:
	state = Enums.TurnState.NO_TURN
	_gui.set_consumables_enabled(true)
	if _active_world_node != null:
		_start_next_dungeon_event()
	else:
		_enter_main_menu()


# --- World Map ---

func _on_world_node_selected(node: WorldMapNode) -> void:
	player.restore_mana_to_full()
	_exit_world_map()
	_enter_dungeon(node.generate_event_configs(), 0, node)


func _start_next_dungeon_event() -> void:
	if _event_index >= _pending_event_configs.size():
		_on_dungeon_complete()
		return
	var config: Dictionary = _pending_event_configs[_event_index]
	_event_index += 1
	var event := (config["scene"] as PackedScene).instantiate() as Event
	var data: Dictionary = config["data"]
	if event is ShopEvent:
		data = data.duplicate()
		data["buy_mult_player"] = player.shop_buy_multiplier
		data["sell_mult_player"] = player.shop_sell_multiplier
		data["rolled_stock"] = _roll_shop_stock(data.get("shop") as ShopData)
	event.initialize(data)
	_enter_event(event)


func _on_dungeon_complete() -> void:
	var completed_node := _active_world_node
	if completed_node is EndActMapNode:
		_advance_to_next_act(completed_node as EndActMapNode)
		return
	_exit_dungeon()
	_enter_world_map(completed_node)
	SaveManager.write(self)


## Reached the end-of-act town's "travel onward". Loads the next act's world map, or
## ends the run in victory when the node has no next act (the final act).
func _advance_to_next_act(node: EndActMapNode) -> void:
	_exit_dungeon()
	if node.next_act_scene == null:
		_enter_victory()
		return
	current_act += 1
	_gui.swap_world_map(node.next_act_scene, _act_seed())
	print("[GAME] Advancing to act %d" % current_act)
	_enter_world_map()
	SaveManager.write(self)


func _on_player_attacked(damage: float) -> void:
	print("[PLAYER] Takes %.0f damage" % damage)
	player.take_damage(damage)


# --- Dialogue ---

func start_dialogue(data: Dictionary) -> void:
	_pre_dialogue_state = state
	state = Enums.TurnState.DIALOGUE
	_gui.set_consumables_enabled(true)
	_gui.show_dialogue(data, _dialogue_consequences)


func _on_dialogue_requested(data: Dictionary) -> void:
	start_dialogue(data)


func _on_skill_check_requested(stat: Enums.Stat, label: String, threshold_expression: String) -> void:
	var stat_value: float = player.get_effective_stat(stat)
	var threshold: float = stat_value
	if threshold_expression != "":
		threshold = StatExprEval.new().evaluate(threshold_expression, player)
	_gui.show_skill_check(Enums.Stat.keys()[stat], label, stat_value, threshold)


func _on_gui_skill_check_complete(success: bool) -> void:
	if current_event is SkillCheckEvent:
		(current_event as SkillCheckEvent).on_skill_check_complete(success)


# --- Rest ---

func _on_rest_requested() -> void:
	var heal_amount: float = minf((current_event as RestEvent).get_heal_amount(player), player.max_health - player.health)
	_gui.show_rest_panel(heal_amount)


func _on_gui_rest_requested() -> void:
	var heal_amount: float = (current_event as RestEvent).get_heal_amount(player)
	player.heal(heal_amount)


func _on_gui_rest_complete() -> void:
	_gui.hide_rest_panel()
	(current_event as RestEvent).on_rest_complete()


# --- Shop ---

## Extra stock rolled per visit from ShopData.stock_pool (empty when the shop has none). The pool's
## XP/gold are ignored — only its items are used.
func _roll_shop_stock(shop: ShopData) -> Array:
	if shop == null or shop.stock_pool == null:
		return []
	return _loot_generator.roll_pool(shop.stock_pool, _rng, int(player.get_effective_stat(Enums.Stat.LUCK)))["items"]


func _on_shop_requested(shop_name: String, stock: Array, buy_mult: float, sell_mult: float) -> void:
	var inventory: Inventory = player.get_node("Inventory")
	_gui.show_shop(shop_name, stock, inventory.get_bag_instances(), player.gold, buy_mult, sell_mult, inventory.is_bag_full())


func _on_shop_stock_changed(stock: Array) -> void:
	var inventory: Inventory = player.get_node("Inventory")
	_gui.refresh_shop_stock(stock, inventory.is_bag_full())


func _on_shop_bag_changed() -> void:
	var inventory: Inventory = player.get_node("Inventory")
	_gui.refresh_shop_bag(inventory.get_bag_instances(), inventory.is_bag_full())


func _on_gui_shop_buy_requested(item: ItemInstance) -> void:
	if not current_event is ShopEvent:
		return
	var se := current_event as ShopEvent
	var inventory: Inventory = player.get_node("Inventory")
	var price := se.get_buy_price(item)
	if player.gold < price:
		_gui.show_shop_status("Not enough gold")
		return
	if not inventory.can_accept(item):
		_gui.show_shop_status("Bag full")
		return
	_gui.show_shop_status("")
	player.spend_gold(price)
	se.on_buy(item)
	inventory.add_instance_to_bag(item)


func _on_gui_shop_sell_requested(item: ItemInstance) -> void:
	if not current_event is ShopEvent:
		return
	var se := current_event as ShopEvent
	var inventory: Inventory = player.get_node("Inventory")
	# A potion or poison that has been used can't be sold.
	if not item.is_sellable():
		_gui.show_shop_status("Used items can't be sold")
		return
	# Remove first: pay only if this exact instance actually left the bag.
	if not inventory.remove_instance_from_bag(item):
		return
	player.add_gold(se.get_sell_price(item))
	se.on_sell(item)


func _on_gui_shop_leave_requested() -> void:
	_gui.hide_shop()
	if current_event is ShopEvent:
		(current_event as ShopEvent).on_leave()


# --- Alchemy ---

## Brewing happens at world-map rest nodes and in the end-of-act town — never at a mid-dungeon rest.
func _can_brew() -> bool:
	if current_event is EndActEvent:
		return true
	return current_event is RestEvent and _active_world_node is RestMapNode


func _on_gui_alchemy_requested(muddler: ItemInstance) -> void:
	if not _can_brew():
		_gui.show_status("You can only brew at a rest site or in town.")
		return
	var inventory := player.get_inventory()
	_gui.show_alchemy_panel(inventory.get_bag_instances(), player.get_effective_stat(Enums.Stat.LUCK), muddler)


## Re-checks the brew against the live bag (the panel's preview is advisory), consumes one unit of
## each slotted ingredient, and adds the brewed consumable to the bag.
func _on_gui_alchemy_brew_requested(ingredients: Array, muddler: ItemInstance, distiller: ItemInstance, brew_name: String) -> void:
	if not _can_brew():
		return
	var inventory := player.get_inventory()
	var bag := inventory.get_bag_instances()
	if muddler == null or not bag.has(muddler) or (distiller != null and not bag.has(distiller)):
		_gui.show_alchemy_status("You no longer have that apparatus.")
		return
	var distiller_data: ApparatusData = distiller.base if distiller != null else null
	var result := Alchemy.preview(ingredients, muddler.base, distiller_data, player.get_effective_stat(Enums.Stat.LUCK))
	if result["error"] != "":
		_gui.show_alchemy_status(result["error"])
		return
	# One unit from each ingredient's smallest stack, so partial stacks get used up first.
	var stacks: Array[ItemInstance] = []
	for ing in ingredients:
		var stack := _smallest_stack(bag, ing)
		if stack == null:
			_gui.show_alchemy_status("You no longer have %s." % (ing as IngredientData).item_name)
			return
		stacks.append(stack)
	var frees_slot := stacks.any(func(s: ItemInstance) -> bool: return s.count == 1)
	if inventory.bag_space() == 0 and not frees_slot:
		_gui.show_alchemy_status("Your bag is full.")
		return
	for stack in stacks:
		inventory.consume_ingredient_unit(stack)
	var final_name := brew_name if brew_name != "" else String(result["auto_name"])
	var brewed := ItemInstance.brewed(Alchemy.template_for(result["delivery"]), result["effects"], result["uses"], result["price"], final_name)
	inventory.add_instance_to_bag(brewed)
	_gui.refresh_alchemy_panel(inventory.get_bag_instances())
	_gui.show_alchemy_status("Brewed %s." % final_name)


func _smallest_stack(bag: Array, ingredient: IngredientData) -> ItemInstance:
	var best: ItemInstance = null
	for inst in bag:
		if inst.base == ingredient and (best == null or inst.count < best.count):
			best = inst
	return best


# --- End-of-Act Town ---

func _on_town_requested() -> void:
	_gui.show_town_panel()


## Temple service: open the patron-ascension panel, sourced from the player's saint.
func _on_gui_town_temple_requested() -> void:
	if not current_event is EndActEvent:
		return
	var event := current_event as EndActEvent
	var cost := event.ascension_cost()
	var saint: PatronSaintData = player.get_patron()
	var saint_name: String = saint.display_name if saint != null else ""
	_gui.hide_town_panel()
	if event.has_ascended() or not player.can_ascend_patron():
		_gui.show_shrine_panel(saint_name, false, "", "", {}, cost, player.gold)
		return
	var next: BlessingData = player.get_next_tier()
	_gui.show_shrine_panel(saint_name, true, next.display_name, next.description, next.stat_modifiers, cost, player.gold)


func _on_gui_shrine_ascend_requested() -> void:
	_gui.hide_shrine_panel()
	if current_event is EndActEvent:
		var event := current_event as EndActEvent
		if not event.has_ascended() and player.can_ascend_patron() and player.spend_gold(event.ascension_cost()):
			player.ascend_patron()
			event.mark_ascended()
			_gui.update_player_gold(player.gold)
	_gui.show_town_panel()


func _on_gui_shrine_leave_requested() -> void:
	_gui.hide_shrine_panel()
	_gui.show_town_panel()


# --- Smith ---

## Weapons the Smith can upgrade: the equipped mainhand/offhand plus any bagged weapon, in a stable
## order so a row index from the panel resolves back to the same ItemInstance across a refresh.
func _upgradable_weapons() -> Array:
	var out: Array = []
	var inventory := player.get_inventory()
	for slot in [Enums.Slot.WEAPON, Enums.Slot.OFFHAND]:
		var equipped: ItemInstance = inventory.get_equipped_instance(slot)
		if equipped != null and equipped.base is WeaponData:
			out.append(equipped)
	for inst in inventory.get_bag_instances():
		if inst.base is WeaponData:
			out.append(inst)
	return out


## Smith service: open the weapon-upgrade picker, sourced from the player's weapons.
func _on_gui_town_smith_requested() -> void:
	if not current_event is EndActEvent:
		return
	_gui.hide_town_panel()
	_gui.show_smith_panel(_upgradable_weapons(), player.gold, SMITH_COST)


func _on_gui_smith_upgrade_requested(index: int) -> void:
	var weapons := _upgradable_weapons()
	if index < 0 or index >= weapons.size():
		return
	if not player.spend_gold(SMITH_COST):
		return
	var inst: ItemInstance = weapons[index]
	inst.smith(1)
	_gui.update_player_gold(player.gold)
	# Rebuild the list so the upgraded weapon's +N and affordability states refresh in place.
	_gui.refresh_smith_panel(_upgradable_weapons(), player.gold)


func _on_gui_smith_leave_requested() -> void:
	_gui.hide_smith_panel()
	_gui.show_town_panel()


# --- Trainer ---

## Trainer service: train individual weapon attacks up their authored tier chains. Shares the
## Smith's weapon list so a row index resolves the same way.
func _on_gui_town_trainer_requested() -> void:
	if not current_event is EndActEvent:
		return
	_gui.hide_town_panel()
	_gui.show_trainer_panel(_upgradable_weapons(), player.gold, TRAIN_COSTS)


## Trains one attack a tier. When every attack on the weapon has reached the next rarity, the
## weapon itself is promoted and draws one rider from that rarity's pool — riders accumulate, so
## a long-invested weapon carries several.
func _on_gui_trainer_train_requested(weapon_index: int, attack_index: int) -> void:
	var weapons := _upgradable_weapons()
	if weapon_index < 0 or weapon_index >= weapons.size():
		return
	var inst: ItemInstance = weapons[weapon_index]
	if attack_index < 0 or attack_index >= inst.base.attacks.size():
		return
	var chain: AttackChain = inst.base.attacks[attack_index]
	if not inst.can_train_attack(chain):
		return
	var current := inst.effective_attack(chain)
	var next := inst.next_attack_tier(chain)
	var cost := int(TRAIN_COSTS.get(chain.next_rarity(inst.attack_tier(chain)), 0))
	if not player.spend_gold(cost):
		return
	inst.train_attack(chain)
	_gui.show_trainer_status("%s becomes %s." % [current.display_name, next.display_name])
	_apply_weapon_promotion(inst)
	# The hand holds the old tier's AttackData until the moveset is rebuilt.
	player.refresh_slot_actions()
	_gui.update_player_gold(player.gold)
	_gui.refresh_trainer_panel(_upgradable_weapons(), player.gold)


## Promotes the weapon a rarity tier if all of its attacks have reached the next one, granting a
## rider from the new tier's pool. The pool may be empty (no rider authored at that rarity yet) —
## the promotion still stands, it just carries no rider.
func _apply_weapon_promotion(inst: ItemInstance) -> void:
	var promo := inst.pending_promotion_rarity()
	if promo < 0:
		return
	inst.set_rarity(promo as Enums.Rarity)
	var tier_name: String = Enums.RARITY_NAMES.get(promo, "")
	var rider: RiderData = _rider_pool.pick_of_rarity(promo as Enums.Rarity, _rng)
	if rider == null:
		_gui.show_trainer_status("%s ascends to %s!" % [inst.base.item_name, tier_name])
		return
	inst.add_rider(rider)
	_gui.show_trainer_status(
		"%s ascends to %s! Gained rider: %s." % [inst.base.item_name, tier_name, rider.rider_name]
	)


func _on_gui_trainer_leave_requested() -> void:
	_gui.hide_trainer_panel()
	_gui.show_town_panel()


func _on_gui_town_travel_requested() -> void:
	_gui.hide_town_panel()
	if current_event is EndActEvent:
		(current_event as EndActEvent).on_travel_onward()


func _on_combat_enemy_added(enemy: Enemy, slot: int, slot_count: int) -> void:
	enemy._status_bus = self
	enemy.position = _calculate_enemy_position(slot, slot_count)
	_scale_sprite_to_viewport(enemy.get_node("Sprite"))
	_gui.add_enemy_health_bar(enemy)
	enemy.status_applied.connect(func(d: StatusData) -> void:
		_gui.refresh_enemy_statuses(enemy, enemy.get_active_statuses())
		if d.fortifies:
			_gui.log_message("%s fortifies (%d armor)." % [enemy.enemy_name, int(enemy.get_fortify())])
			return
		_gui.log_message("%s is afflicted with %s." % [enemy.enemy_name, d.display_name]))
	enemy.status_ticked.connect(func(_d: StatusData, _t: int) -> void: _gui.refresh_enemy_statuses(enemy, enemy.get_active_statuses()))
	enemy.status_expired.connect(func(d: StatusData) -> void:
		_gui.refresh_enemy_statuses(enemy, enemy.get_active_statuses())
		_gui.log_message("%s wears off %s." % [d.display_name, enemy.enemy_name]))
	enemy.damaged.connect(func(amt: float, is_crit: bool, total: float) -> void:
		_gui.update_enemy_health_bar(enemy, enemy.health)
		# The floating number shows total damage dealt (pre-armor); the armor bar shows the soak.
		_gui.spawn_enemy_damage(enemy, total, is_crit)
		if is_crit and total > 0.0:
			_gui.log_message("Critical hit! %s takes %d damage." % [enemy.enemy_name, int(total)])
		if _friendly_fire:
			return
		enemy_damaged.emit({"enemy": enemy, "amount": amt}))
	enemy.armor_changed.connect(func(cur: float, mx: float) -> void:
		_gui.update_enemy_armor(enemy, cur, mx))
	enemy.armor_worn.connect(func(lost: int) -> void:
		_gui.log_message("%s's armor buckles (-%d max armor)." % [enemy.enemy_name, lost]))
	enemy.died.connect(func() -> void:
		_gui.remove_enemy_health_bar(enemy)
		_gui.log_message("%s is slain." % enemy.enemy_name)
		if _friendly_fire:
			return
		enemy_died.emit({"enemy": enemy})
		if player.mana_on_kill > 0.0:
			player.restore_mana(player.mana_on_kill))
	enemy.dodged.connect(func() -> void:
		_gui.log_message(("%s dodges!" if _friendly_fire else "%s dodges your attack!") % enemy.enemy_name))
	enemy.interrupted.connect(func(move: EnemyMoveData) -> void:
		_gui.log_message("%s's %s is broken — stunned!" % [enemy.enemy_name, move.move_name]))
	enemy.attack.connect(func(damage: float) -> void:
		enemy_attack_hit.emit({"enemy": enemy, "amount": damage}))
	# Refresh targeting candidates if we're mid-targeting for enemies
	if _targeting_action != "" and _targeting_attack != null:
		var mode := player.effective_target_mode(_targeting_attack)
		if mode == ActionData.TargetMode.SINGLE_ENEMY or mode == ActionData.TargetMode.ALL_ENEMIES:
			_targeting_candidates = _build_candidates(mode)
			_show_targeting_visuals()


func _on_combat_enemy_turn_started(enemy: Enemy) -> void:
	_acting_enemy = enemy
	enemy_turn_started.emit({"enemy": enemy})


func _on_combat_enemy_turn_ended(enemy: Enemy) -> void:
	_acting_enemy = null
	enemy_turn_ended.emit({"enemy": enemy})


func _on_combat_wave_started() -> void:
	combat_wave_started.emit({})
	_regrant_control_after_spawn()


## Deferred so the arrival logs after the fallen enemy's "is slain." line.
func _on_combat_reinforcement_arrived(enemy: Enemy) -> void:
	_gui.log_message.call_deferred("%s scurries in." % enemy.enemy_name)
	_regrant_control_after_spawn()


## Enemies that arrive mid player-turn (a new wave, or a reinforcement stepping in after the
## last visible enemy's death animation) must hand control back: action_resolved already
## fired into the momentarily-empty encounter and bailed via its guard, leaving the bar
## disabled from _confirm_targeting. Keyed off wave start / reinforcement (not raw enemy
## spawn) so a summoner adding minions during the enemy turn never re-grants control.
## An action still in flight re-grants on its own action_resolved instead.
func _regrant_control_after_spawn() -> void:
	if state == Enums.TurnState.PLAYER_TURN and _targeting_action == "" and not player.is_action_resolving():
		_refresh_action_bar()
		_gui.set_player_turn(true)


func _on_combat_wave_completed() -> void:
	combat_wave_completed.emit({})


func _on_combat_dialogue_trigger(_trigger_name: String, data: Dictionary) -> void:
	start_dialogue(data)


func _on_gui_dialogue_complete(terminal_node_id: String) -> void:
	state = _pre_dialogue_state
	if current_event is DialogueEvent:
		(current_event as DialogueEvent).on_dialogue_complete(terminal_node_id)
	elif current_event is SkillCheckEvent:
		(current_event as SkillCheckEvent).on_dialogue_complete()
	elif current_event is CombatEvent:
		var ce := current_event as CombatEvent
		var was_resolution := ce.phase == Event.Phase.RESOLUTION
		ce.on_dialogue_complete()
		if not was_resolution:
			_start_player_turn()
	else:
		_finish_event()


# --- Consumable Dispatch ---
# This path never calls execute_action() and never marks a hand used — turn does not end.
# In combat each belt item can be used once per player turn (ItemInstance.used_this_turn, reset in
# _start_player_turn); outside combat there is no limit. SPLASH and COAT work in combat only, and a
# use with no valid target spends nothing.

func _on_consumable_use_requested(index: int) -> void:
	if state in [Enums.TurnState.ENEMY_TURN, Enums.TurnState.GAME_OVER, Enums.TurnState.VICTORY]:
		return
	var inventory := player.get_inventory()
	var inst := inventory.get_consumable_instance_at(index)
	if inst == null:
		return
	if current_event is CombatEvent and inst.used_this_turn:
		_gui.log_message("%s has already been used this turn." % inst.display_name())
		return
	var data := inst.base as ConsumableData
	if data.delivery == ConsumableData.Delivery.COAT:
		_begin_coat(index)
		return
	var targets := _resolve_consumable_targets(data.delivery)
	if targets.is_empty():
		return
	var effects := inst.consumable_effects()
	inventory.use_consumable(index)
	for target in targets:
		Hit.resolve(effects, player, target)
	_emit_consumable_used(data)


func _emit_consumable_used(data: ConsumableData) -> void:
	player.consumable_used.emit(data)
	consumable_used.emit({"consumable": data})


func _resolve_consumable_targets(delivery: ConsumableData.Delivery) -> Array:
	match delivery:
		ConsumableData.Delivery.SPLASH:
			if not current_event is CombatEvent:
				return []
			return (current_event as CombatEvent)._enemies.filter(
				func(e: Enemy) -> bool: return not e.is_dead)
		ConsumableData.Delivery.COAT:
			return []
	return [player]


# --- Weapon Coats ---

## Held hands that can take a coat: each slot holding a WeaponData. Unarmed hands can't be coated.
## Array of {"hand": Enums.Slot, "name": String}.
func _coatable_hands() -> Array:
	var out: Array = []
	var inventory := player.get_inventory()
	for hand in [Enums.Slot.WEAPON, Enums.Slot.OFFHAND]:
		var weapon := inventory.get_equipped_instance(hand)
		if weapon != null and weapon.base is WeaponData:
			out.append({"hand": hand, "name": weapon.display_name()})
	return out


## Starts coating with the belt poison at `index`: one weapon is coated directly, two ask the player.
func _begin_coat(index: int) -> void:
	if not current_event is CombatEvent:
		return
	var hands := _coatable_hands()
	if hands.is_empty():
		_gui.log_message("You have no weapon to coat.")
		return
	if hands.size() == 1:
		_apply_coat(index, hands[0]["hand"])
		return
	_gui.show_coat_hand_picker(index, hands)


func _on_gui_coat_hand_chosen(index: int, hand: Enums.Slot) -> void:
	if not current_event is CombatEvent:
		return
	if state in [Enums.TurnState.ENEMY_TURN, Enums.TurnState.GAME_OVER, Enums.TurnState.VICTORY]:
		return
	_apply_coat(index, hand)


## Coats the weapon in `hand` with the belt poison at `index` (replacing any coat) and spends one use.
func _apply_coat(index: int, hand: Enums.Slot) -> void:
	var inventory := player.get_inventory()
	var inst := inventory.get_consumable_instance_at(index)
	var weapon := inventory.get_equipped_instance(hand)
	if inst == null or inst.used_this_turn or weapon == null or not weapon.base is WeaponData:
		return
	weapon.apply_coat(inst.brewed_effects, 1 + player.coat_hits_bonus())
	inventory.use_consumable(index)
	_gui.log_message("You coat your %s with %s." % [weapon.display_name(), inst.display_name()])
	_emit_consumable_used(inst.base as ConsumableData)


## The weapon instance whose coat rides this attack, or null. Unarmed and SELF attacks never carry one.
func _coated_weapon_for(attack_data: AttackData, hand: Enums.Slot) -> ItemInstance:
	if attack_data.unarmed or attack_data.target_mode == ActionData.TargetMode.SELF:
		return null
	var weapon := player.get_inventory().get_equipped_instance(hand)
	if weapon == null or not weapon.base is WeaponData or not weapon.has_coat():
		return null
	return weapon


## Applies a coat to one target the swing landed on. A requires_hp_loss coat effect lands only if the
## swing itself drew blood.
func _apply_coat_effects(coat_effects: Array, target: Node, crit_mult: float, ctx: Dictionary, hit: Hit) -> void:
	if target is Enemy and (target as Enemy).is_dead:
		return
	for e in coat_effects:
		if Hit.is_hp_gated(e) and not hit.drew_blood:
			continue
		(e as Effect).apply(player, target, crit_mult, ctx)


# --- Turn Flow ---

func _start_player_turn() -> void:
	state = Enums.TurnState.PLAYER_TURN
	round_number += 1
	if player.mana_regen > 0.0:
		player.restore_mana(player.mana_regen)
	player.begin_turn()
	player.get_inventory().reset_consumable_turn_flags()
	player_turn_started.emit({})
	print("[ROUND %d] === Player Turn ===" % round_number)
	if player.has_preventing_status():
		_gui.log_message("[Round %d] You are stunned! Turn skipped." % round_number)
		player.pass_turn()
		return
	_refresh_action_bar()
	_gui.set_player_turn(true)
	_gui.set_consumables_enabled(true)
	_gui.log_message("[Round %d] Your turn." % round_number)


func _on_player_turn_ended() -> void:
	if state != Enums.TurnState.PLAYER_TURN:
		return
	if not current_event is CombatEvent:
		return
	player_turn_ended.emit({})
	_run_enemy_turns()


func _run_enemy_turns() -> void:
	state = Enums.TurnState.ENEMY_TURN
	_gui.set_consumables_enabled(false)
	_gui.hide_coat_hand_picker()
	print("[ROUND %d] === Enemy Turn ===" % round_number)
	(current_event as CombatEvent).run_enemy_turns()


func _on_enemy_turns_complete() -> void:
	if state in [Enums.TurnState.DIALOGUE, Enums.TurnState.GAME_OVER, Enums.TurnState.VICTORY]:
		return
	_start_player_turn()


# --- Music ---

func _start_combat_music() -> void:
	if _combat_music == null:
		return
	$Music/BGM.stream = _combat_music
	$Music/BGM.play()


func _start_exploration_music() -> void:
	if _exploration_music == null:
		return
	if $Music/BGM.stream == _exploration_music and $Music/BGM.playing:
		return
	$Music/BGM.stream = _exploration_music
	$Music/BGM.play()


# --- End Conditions ---

func _on_player_died() -> void:
	print("[GAME] Player died — GAME OVER")
	_gui.log_message("You fall.")
	SaveManager.clear()
	_exit_event()
	_enter_game_over()


func _on_boss_defeated() -> void:
	# The act boss is the act's climax, not the end of the run: the boss event completes
	# like any combat and returns to the map, unlocking the end-of-act town. The run ends
	# only at an end-act node with no next act (see _advance_to_next_act).
	print("[GAME] Act boss defeated")


func quit_to_main() -> void:
	match game_state:
		Enums.GameState.DUNGEON:
			_exit_dungeon()
		Enums.GameState.WORLD_MAP:
			_exit_world_map()
		Enums.GameState.GAME_OVER:
			_exit_game_over()
		Enums.GameState.VICTORY:
			_exit_victory()
	_enter_main_menu()


# --- Helper Functions ---

## Turns an event's rewards dict into concrete rewards. Dict keys (all optional): `experience`,
## `gold`, `loot_pool` (res:// path to a LootPoolData), `blessings` (Array[BlessingData]), `tomes`
## (Array[TomeData]). A pool's XP/gold add to any fixed values; its rolled items and any fixed tomes
## become `items` (Array[ItemInstance]) so they share the reward screen and the bag-full rule.
## Gold has the player's gold_reward_multiplier applied.
func _resolve_rewards(r: Dictionary) -> Dictionary:
	var xp: int = int(r.get("experience", 0))
	var gold: int = int(r.get("gold", 0))
	var items: Array = []
	var pool_path: String = r.get("loot_pool", "")
	if pool_path != "":
		var pool := load(pool_path) as LootPoolData
		if pool == null:
			push_warning("[GAME] loot_pool '%s' is not a LootPoolData" % pool_path)
		else:
			# LCK hook: forwarded to LootPoolData.roll_rarity, unused until loot-quality math lands.
			var rolled := _loot_generator.roll_pool(pool, _rng, int(player.get_effective_stat(Enums.Stat.LUCK)))
			xp += int(rolled["experience"])
			gold += int(rolled["gold"])
			items.append_array(rolled["items"])
	for t in r.get("tomes", []):
		if t is TomeData:
			items.append(ItemInstance.wrap(t as TomeData))
	return {
		"experience": xp,
		"gold": roundi(gold * player.gold_reward_multiplier),
		"blessings": r.get("blessings", []),
		"items": items,
	}


## Grants the immediate parts of a resolved bundle (XP, gold, blessings). Items wait for the
## reward screen.
func _grant_rewards(bundle: Dictionary) -> void:
	var xp: int = bundle["experience"]
	var gold: int = bundle["gold"]
	if xp > 0:
		player.add_experience(xp)
	if gold > 0:
		player.add_gold(gold)
	if xp > 0 or gold > 0:
		_gui.log_message("Spoils: +%d XP, +%d gold." % [xp, gold])
	var blessings: Array = bundle["blessings"]
	for b in blessings:
		if b is BlessingData:
			player.add_blessing(b)
	print("[GAME] Rewards: %d XP, %d gold, %d blessings, %d items" % [xp, gold, blessings.size(), bundle["items"].size()])


# --- Reward Screen ---

func _on_gui_reward_claim_requested(index: int) -> void:
	if index < 0 or index >= _pending_loot.size():
		return
	if not player.get_inventory().add_instance_to_bag(_pending_loot[index]):
		return
	_pending_loot.remove_at(index)
	_refresh_reward_screen()


func _on_gui_reward_take_all_requested() -> void:
	var inventory := player.get_inventory()
	while not _pending_loot.is_empty() and inventory.add_instance_to_bag(_pending_loot[0]):
		_pending_loot.remove_at(0)
	_refresh_reward_screen()


func _on_gui_reward_discard_requested(bag_index: int) -> void:
	var dropped := player.get_inventory().discard_bag_at(bag_index)
	if dropped != null:
		_gui.log_message("You leave %s behind." % dropped.base.item_name)
	_refresh_reward_screen()


func _on_gui_reward_continue_requested() -> void:
	for inst in _pending_loot:
		_gui.log_message("You leave %s behind." % (inst as ItemInstance).base.item_name)
	_pending_loot.clear()
	_gui.hide_rewards()
	_continue_after_rewards()


func _refresh_reward_screen() -> void:
	var inventory := player.get_inventory()
	_gui.refresh_rewards(_pending_loot, inventory.get_bag_instances(), inventory.max_bag_size)


func _scale_sprite_to_viewport(sprite: AnimatedSprite2D) -> void:
	var texture := sprite.sprite_frames.get_frame_texture("idle", 0)
	var sprite_size := texture.get_size()
	var scale_factor: float = min(screen_size.x / sprite_size.x, screen_size.y / sprite_size.y)
	sprite.scale = Vector2(scale_factor, scale_factor)


func _calculate_enemy_position(index: int, total: int) -> Vector2:
	var spacing: int = int(screen_size.x * 0.15)
	var start_x := -spacing * (total - 1) / 2
	return Vector2(start_x + index * spacing, 0) + screen_center
