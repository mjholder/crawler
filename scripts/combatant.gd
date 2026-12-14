class_name Combatant
extends Node2D

# --- Status Signals ---
signal status_applied(data: StatusData)
signal status_ticked(data: StatusData, turns_remaining: int)
signal status_expired(data: StatusData)

# Seconds between each hit of a turn-start burst (burn), so the countdown reads as three
# distinct drops on the health bar rather than one instant drop.
const BURST_STEP_DELAY := 0.3

# Share of the dodge chance each successful dodge this round removes (halving). Player lowers it
# with DodgeDecayRider via a _dodge_decay() override.
const DEFAULT_DODGE_DECAY := 0.5

# A critical hit doubles the whole hit: 2x damage AND 2x applied stacks (STACK-policy only).
# Single source of truth so saints/backgrounds can bend it later.
const CRIT_MULTIPLIER := 2.0

# --- Status State ---
var _active_statuses: Array[StatusInstance] = []

# Successful dodges so far this round; each one cuts the dodge chance (see _roll_dodge).
var _dodge_streak: int = 0

# True only while clear_combat_statuses() is sweeping the board at end of combat. Lets
# listeners tell a forced end-of-fight clear from a natural mid-fight expiry (both emit
# status_expired) so the combat log doesn't spam "wears off" when a fight resolves.
var _clearing_combat_statuses: bool = false

# The game.gd lifecycle bus, injected by whoever owns this combatant (Player at set_player,
# Enemy at _on_combat_enemy_added). Used to wire StatusData.subscriptions; null = no wiring.
var _status_bus: Node = null


func get_effective_stat(stat: Enums.Stat) -> float:
	var base: float = _get_base_stat(stat)
	var bonus: float = 0.0
	for instance in _active_statuses:
		if instance.data.stat_modifiers.has(stat):
			bonus += instance.data.stat_modifiers[stat]
	return base + bonus


## Flat additive power buff from active statuses (0.0 = none). Folded into the `power` var that
## Player.weapon_context_for / spell_context_for hand each hit, so the term resolves as
## (base_power + this) * coeff + scale * scaling. Independent of weapon power (a flat +N), unlike
## coefficient_add which scales the coefficient. The additive half of the buffable power lever.
func get_power_add() -> float:
	var total: float = 0.0
	for instance in _active_statuses:
		total += instance.data.power_add
	return total


## Flat bonus to outgoing direct-hit damage from active statuses (negative = blunted). Read by
## DamageEffect._roll_damage on the hit's source. Per-stack statuses (enrage) scale by stacks.
func get_outgoing_attack_add() -> float:
	var total: float = 0.0
	for instance in _active_statuses:
		var add: float = instance.data.outgoing_attack_add
		if instance.data.outgoing_add_per_stack:
			add *= instance.stacks
		total += add
	return total


## Added to CRIT_MULTIPLIER on this combatant's critical direct hits (DamageEffect only; crit
## status stacks still use the raw multiplier). Player adds CritDamageRider bonuses on top.
func get_crit_damage_bonus() -> float:
	var total: float = 0.0
	for instance in _active_statuses:
		total += instance.data.crit_damage_add * instance.stacks
	return total


## Armor added to max armor at each refresh_armor from active statuses (per stack).
func get_armor_refresh_add() -> float:
	var total: float = 0.0
	for instance in _active_statuses:
		total += instance.data.armor_refresh_add * instance.stacks
	return total


## Remaining Fortify armor: the summed stacks of every fortifying status (0.0 = none).
func get_fortify() -> float:
	var total: float = 0.0
	for instance in _active_statuses:
		if instance.data.fortifies:
			total += instance.stacks
	return total


## Soaks up to `amount` from Fortify pools (stacks drained point-for-point) and returns what was
## absorbed. A pool drained to 0 is removed like a natural expiry. Called by _apply_defense after
## the per-round armor buffer has taken its share, so the persistent pool lasts longer.
func _absorb_fortify(amount: float) -> float:
	var absorbed: float = 0.0
	var emptied: Array[StringName] = []
	for instance in _active_statuses:
		if amount - absorbed <= 0.0:
			break
		if not instance.data.fortifies or instance.stacks <= 0:
			continue
		var take := mini(instance.stacks, int(ceilf(amount - absorbed)))
		instance.stacks -= take
		absorbed += take
		if instance.stacks <= 0:
			emptied.append(instance.data.tag)
		else:
			status_ticked.emit(instance.data, instance.stacks)
	for tag in emptied:
		remove_status(tag)
	return minf(absorbed, amount)


## Additive attack-coefficient buff from active statuses (0.0 = none). Folded into the `coeff`
## that Player.weapon_context_for hands each hit: coeff = (base_K + this) * get_attack_coeff_mult().
func get_attack_coeff_add() -> float:
	var total: float = 0.0
	for instance in _active_statuses:
		total += instance.data.coefficient_add
	return total


## Multiplicative attack-coefficient buff from active statuses (1.0 = none). Product of every
## active status's `coefficient_mult`; combined with the additive pool and the attack's base K.
func get_attack_coeff_mult() -> float:
	var factor: float = 1.0
	for instance in _active_statuses:
		factor *= instance.data.coefficient_mult
	return factor


## Crit chance is effective LUCK as a percent (LCK 45 -> 45%). Linear, no hidden constant —
## the crit % literally is the luck number. Enemies with no LUCK never crit (chance 0).
func roll_crit() -> bool:
	return randf() < get_effective_stat(Enums.Stat.LUCK) / 100.0


## Dodge chance is (effective AGI as a percent) cut by the decay once per successful dodge
## already made this round — halved by default, so a high-AGI build can't variance-dodge an entire
## multi-attack round. Only a *successful* dodge decays the chance; the streak resets at round start.
## Shared by Player and Enemy; only attacks roll it (DoT ticks and self-costs always land).
func _roll_dodge() -> bool:
	var eff_agi := get_effective_stat(Enums.Stat.AGILITY)
	var chance := minf(eff_agi / 100.0, 1.0) * pow(1.0 - _dodge_decay(), _dodge_streak)
	if randf() < chance:
		_dodge_streak += 1
		return true
	return false


## Round start: restore the full dodge chance.
func reset_dodge_streak() -> void:
	_dodge_streak = 0


## Per-dodge chance decay. Player overrides to let a DodgeDecayRider lower it.
func _dodge_decay() -> float:
	return DEFAULT_DODGE_DECAY


## `stacks` is how many stacks this application grants (a crit doubles it at the call site). One
## instance per tag: re-applying bumps that instance's intensity rather than adding a parallel one.
## A stack-decaying status's lifetime IS its stack count (3 stacks -> 3 turns); others live for
## `duration` and let stacks scale per-tick strength. A 3-stack burn lands as one instance at 3.
func apply_status(data: StatusData, source: Node, stacks: int = 1, potency: int = 0) -> void:
	if data == null:
		return
	var grant: int = maxi(stacks, 1)
	for instance in _active_statuses:
		if instance.data.tag == data.tag:
			# Steady buffs swap in the new data (the applier has already folded in the old amount)
			# and stay a single stack — the strength lives in stat_modifiers, not stacks. The longer
			# of the two durations wins (-1 = permanent beats any count).
			if data.expires_on_turn_start:
				instance.data = data
				if instance.turns_remaining == -1 or data.duration == -1:
					instance.turns_remaining = -1
				else:
					instance.turns_remaining = maxi(instance.turns_remaining, data.duration)
				if not data.stat_modifiers.is_empty():
					_on_stat_modifiers_changed()
				status_applied.emit(data)
				return
			instance.stacks += grant
			# Potency is a per-application intensity, not a pool: keep the strongest edge that hit,
			# rather than summing (two poison weapons shouldn't stack per-tick damage without limit).
			instance.potency = maxi(instance.potency, potency)
			# Decaying statuses are drained by ticks, so their lifetime tracks the stack count;
			# others refresh their fixed duration.
			instance.turns_remaining = instance.stacks if data.stack_decays else data.duration
			if not data.stat_modifiers.is_empty():
				_on_stat_modifiers_changed()
			status_applied.emit(data)
			return
	var entry := StatusInstance.new()
	entry.data = data
	entry.stacks = grant
	entry.potency = potency
	# A stack-decaying status lives one tick per stack (fresh = stacks); others use `duration`.
	entry.turns_remaining = entry.stacks if data.stack_decays else data.duration
	entry.source = source
	_active_statuses.append(entry)
	_wire_status_subscriptions(entry)
	if data.on_apply != null:
		(data.on_apply as Effect).apply(source, self)
	if not data.stat_modifiers.is_empty():
		_on_stat_modifiers_changed()
	status_applied.emit(data)


func remove_status(tag: StringName) -> void:
	for instance in _active_statuses:
		if instance.data.tag == tag:
			_active_statuses.erase(instance)
			_unwire_status_subscriptions(instance)
			if instance.data.on_expire != null:
				(instance.data.on_expire as Effect).apply(instance.source, self)
			if not instance.data.stat_modifiers.is_empty():
				_on_stat_modifiers_changed()
			status_expired.emit(instance.data)
			return


func clear_combat_statuses() -> void:
	# Sweep combat-inflicted statuses (poison, bleed, burn, buffs) when a fight ends;
	# PERSISTENT statuses (gear/background-granted) survive across the run. on_expire is
	# deliberately not fired — a forced clear is not a natural expiry.
	var cleared: Array[StatusInstance] = []
	for instance in _active_statuses:
		if instance.data.persistence == StatusData.Persistence.COMBAT:
			cleared.append(instance)
	if cleared.is_empty():
		return
	_clearing_combat_statuses = true
	var stats_changed := false
	for instance in cleared:
		_active_statuses.erase(instance)
		_unwire_status_subscriptions(instance)
		if not instance.data.stat_modifiers.is_empty():
			stats_changed = true
		status_expired.emit(instance.data)
	_clearing_combat_statuses = false
	if stats_changed:
		_on_stat_modifiers_changed()


func is_clearing_combat_statuses() -> bool:
	return _clearing_combat_statuses


func has_preventing_status() -> bool:
	for instance in _active_statuses:
		if instance.data.prevents_action:
			return true
	return false


## Product of all active statuses' incoming attack multipliers (vulnerable/ward). 1.0 = none.
## Flat per instance — stacks extend a status's timer, not its multiplier.
func get_incoming_attack_multiplier() -> float:
	var mult := 1.0
	for instance in _active_statuses:
		mult *= instance.data.incoming_attack_multiplier
	return mult


## Blind: the bearer's highest active miss chance (0–1). Statuses don't stack it.
func get_miss_chance() -> float:
	var chance := 0.0
	for instance in _active_statuses:
		chance = maxf(chance, instance.data.miss_chance)
	return clampf(chance, 0.0, 1.0)


## One miss roll for one target of one attack. Rolled by the attacker before the target's dodge.
func roll_miss() -> bool:
	return randf() < get_miss_chance()


## Hyperfocus: true while any active status widens single-target actions to all enemies.
func has_widened_targeting() -> bool:
	for instance in _active_statuses:
		if instance.data.widens_to_all_enemies:
			return true
	return false


## Shatter: true while any active status suppresses the per-round armor refresh.
func has_armor_refresh_suppressed() -> bool:
	for instance in _active_statuses:
		if instance.data.suppresses_armor_refresh:
			return true
	return false


func _tick_statuses() -> void:
	var expired: Array = []
	for instance in _active_statuses:
		# Burst statuses (burn) discharge at turn start via resolve_turn_start_bursts and are
		# gone before this runs; skip so a burst never also ticks at end of turn.
		if instance.data.burst_on_turn_start:
			continue
		# Steady buffs count down at the start of the bearer's turn instead (expire_turn_start_statuses).
		if instance.data.expires_on_turn_start:
			continue
		if instance.data.on_tick != null:
			(instance.data.on_tick as Effect).apply_tick(instance.source, self, instance)
		# Stack-decaying statuses drain one stack per tick (kept in lockstep with
		# turns_remaining), so the next tick's damage is one stack lower.
		if instance.data.stack_decays:
			instance.stacks -= 1
		if instance.data.duration == -1:
			continue
		instance.turns_remaining -= 1
		if instance.turns_remaining <= 0:
			expired.append(instance)
		else:
			status_ticked.emit(instance.data, instance.turns_remaining)
	for instance in expired:
		_active_statuses.erase(instance)
		_unwire_status_subscriptions(instance)
		if instance.data.on_expire != null:
			(instance.data.on_expire as Effect).apply(instance.source, self)
		if not instance.data.stat_modifiers.is_empty():
			_on_stat_modifiers_changed()
		status_expired.emit(instance.data)


## Count down every steady buff (stat buffs) at the start of the bearer's turn and drop the ones
## that run out. Runs before the armor refresh so an expiring DEF buff doesn't seed the new
## round's armor buffer.
func expire_turn_start_statuses() -> void:
	var expired: Array[StatusInstance] = []
	for instance in _active_statuses:
		if not instance.data.expires_on_turn_start or instance.turns_remaining == -1:
			continue
		instance.turns_remaining -= 1
		if instance.turns_remaining <= 0:
			expired.append(instance)
		else:
			status_ticked.emit(instance.data, instance.turns_remaining)
	if expired.is_empty():
		return
	var stats_changed := false
	for instance in expired:
		_active_statuses.erase(instance)
		_unwire_status_subscriptions(instance)
		if instance.data.on_expire != null:
			(instance.data.on_expire as Effect).apply(instance.source, self)
		if not instance.data.stat_modifiers.is_empty():
			stats_changed = true
		status_expired.emit(instance.data)
	if stats_changed:
		_on_stat_modifiers_changed()


## Discharge every burst status (burn) at the start of the bearer's turn, before it acts.
## Each burst empties its whole stack pool as a countdown: on_tick fires for stacks,
## stacks-1, ... 1 (a plain DamageEffect at "1" deals base * stacks = the current count),
## with a delay between hits so the drops are visible, then the status is removed. Async:
## callers `await` it so the burst resolves before the turn's action.
func resolve_turn_start_bursts() -> void:
	var bursts: Array[StatusInstance] = []
	for instance in _active_statuses:
		if instance.data.burst_on_turn_start:
			bursts.append(instance)
	for instance in bursts:
		var effect := instance.data.on_tick as Effect
		while instance.stacks > 0:
			if effect != null:
				effect.apply_tick(instance.source, self, instance)
			status_ticked.emit(instance.data, instance.stacks)
			instance.stacks -= 1
			if _is_burst_bearer_defeated():
				break
			if instance.stacks > 0:
				await get_tree().create_timer(BURST_STEP_DELAY).timeout
		_active_statuses.erase(instance)
		_unwire_status_subscriptions(instance)
		if instance.data.on_expire != null:
			(instance.data.on_expire as Effect).apply(instance.source, self)
		if not instance.data.stat_modifiers.is_empty():
			_on_stat_modifiers_changed()
		status_expired.emit(instance.data)


## True once the bearer is dead, so a burst stops hitting a corpse. Overridden by
## Player/Enemy (both expose `is_dead`); the base class never dies.
func _is_burst_bearer_defeated() -> bool:
	return false


func get_active_statuses() -> Array:
	return _active_statuses


func to_status_save_array() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for instance in _active_statuses:
		if instance.data == null or instance.data.resource_path.is_empty():
			continue
		result.append({"data_path": instance.data.resource_path, "turns_remaining": instance.turns_remaining, "stacks": instance.stacks})
	return result


func apply_status_save_array(arr: Array) -> void:
	_active_statuses.clear()
	for entry in arr:
		var data := load(entry["data_path"]) as StatusData
		if data == null:
			push_warning("[Combatant] Could not load StatusData: %s" % entry["data_path"])
			continue
		var instance := StatusInstance.new()
		instance.data = data
		instance.turns_remaining = entry["turns_remaining"]
		instance.stacks = entry.get("stacks", 1)
		_active_statuses.append(instance)
		_wire_status_subscriptions(instance)
	if not _active_statuses.is_empty():
		_on_stat_modifiers_changed()


# --- Status Subscriptions ---

## Wire a status's `subscriptions` (signal-name -> Effect) to the lifecycle bus, mirroring
## the blessing pattern (player.gd add_blessing). Handlers fire effect.apply(source, bearer).
## No-op when no bus is injected or the status declares no subscriptions.
func _wire_status_subscriptions(instance: StatusInstance) -> void:
	var on_hit := instance.data.on_hit_effect as Effect
	var on_hit_self := instance.data.on_hit_self_effect as Effect
	var on_dodge := instance.data.on_dodge_effect as Effect
	if _status_bus == null or (instance.data.subscriptions.is_empty() and on_hit == null and on_hit_self == null and on_dodge == null):
		return
	var sub := Subscription.new()
	var bearer := self
	var src := instance.source
	for trigger in instance.data.subscriptions:
		var effect := instance.data.subscriptions[trigger] as Effect
		if effect == null:
			continue
		sub.add(Signal(_status_bus, trigger), func(_payload: Dictionary) -> void: effect.apply(src, bearer))
	# Imbue: the player's weapon hits carry the effect onto each struck target.
	if on_hit != null and bearer is Player and _status_bus.has_signal(&"player_attack_hit"):
		sub.add(Signal(_status_bus, &"player_attack_hit"), func(payload: Dictionary) -> void:
			for t in payload["targets"]:
				on_hit.apply(bearer, t))
	# Imbue (self): each struck target grants the bearer the effect once (Batter's Bolster per hit).
	if on_hit_self != null and bearer is Player and _status_bus.has_signal(&"player_attack_hit"):
		sub.add(Signal(_status_bus, &"player_attack_hit"), func(payload: Dictionary) -> void:
			for _t in payload["targets"]:
				on_hit_self.apply(bearer, bearer))
	# Parry: a dodged attack's attacker takes the effect.
	if on_dodge != null and bearer is Player and _status_bus.has_signal(&"player_dodged"):
		sub.add(Signal(_status_bus, &"player_dodged"), func(payload: Dictionary) -> void:
			var attacker := payload.get("enemy") as Enemy
			if attacker != null and not attacker.is_dead:
				on_dodge.apply(bearer, attacker))
	instance._subscription = sub


func _unwire_status_subscriptions(instance: StatusInstance) -> void:
	if instance._subscription != null:
		instance._subscription.clear_all()
		instance._subscription = null


func _on_stat_modifiers_changed() -> void:
	pass


func _get_base_stat(_stat: Enums.Stat) -> float:
	return 0.0
