class_name Enemy
extends Combatant

# --- Signals ---
## `amount` is the HP-pool damage (drives the floating number); `total_amount` is the full hit
## before armor absorption (drives the combat log, which reports damage dealt, not just HP lost).
signal damaged(amount: float, is_crit: bool, total_amount: float)
signal died
signal death_finished
signal turn_ended
signal attack(damage: float)
signal move_performed(move: EnemyMoveData)
## Per-round armor buffer (DEF-derived) changed — current/maximum. UI listens to draw it.
signal armor_changed(current: float, maximum: float)
## The armor buffer was broken (drained to 0) and wore `lost` points off max armor for the event.
signal armor_worn(lost: int)
## An attack missed this enemy on an AGI dodge roll.
signal dodged
## An interruptible move (wind-up) was broken by HP loss — the enemy is stunned and branches.
signal interrupted(move: EnemyMoveData)

# --- Stats ---
@export var enemy_name: String = "Enemy"
@export var max_health: float = 30.0
@export var attack_damage: float = 5.0
@export var experience_value: int = 10
@export var defense: float = 0.0
## Crit chance as a percent (LCK/100). 0 = never crits; author per-enemy to grant crits.
@export var luck: float = 0.0
## Dodge chance as a percent (AGI/100), decaying per successful dodge each round like the player's.
@export var agility: float = 0.0
## Identity other enemies' ALLY-target moves look up (EnemyMoveData.ally_tag). Empty = untargetable by allies.
@export var ally_tag: StringName = &""
## Named characters (Greg, Joe…) keep their name as-is instead of getting a " N" suffix on spawn.
@export var unique_name: bool = false

# --- Behavior ---
@export var pattern: EnemyPatternData = null

const ARMOR_BREAK_WEAR := 2

# --- State ---
var health: float
# Per-round armor buffer: absorbs incoming damage before HP. Refreshed to effective DEF each
# round by CombatEvent (enemies take damage during the player's turn, so refresh at round start).
var armor: float = 0.0
var max_armor: float = 0.0
# DEF points worn off max armor by buffer breaks this event (floor 1 DEF). Enemies are freed
# with their event, so this never needs resetting.
var _armor_wear: float = 0.0
var is_dead: bool = false
var _turn_pending: bool = false
var _death_finished_emitted: bool = false
var _pattern_index: int = 0
# The interruptible move performed last turn, while its window (until this enemy next acts) is open.
var _winding_up: EnemyMoveData = null
# HP loss landed during the window; resolved at a safe point (see _resolve_interrupt).
var _interrupt_pending: bool = false
# Interrupt branch moves still to play before the pattern restarts at move 0.
var _branch_queue: Array = []
# Ally tags whose friendly fire landed on this enemy since it last acted (STRUCK_BY_ALLY moves).
var _struck_by: Dictionary[StringName, bool] = {}
## Set by CombatEvent: tag -> living ally Enemy or null. Lets ALLY_ALIVE moves check who's standing.
var find_ally: Callable = Callable()


func _ready() -> void:
	_on_ready()


# --- Turn ---

func take_turn() -> void:
	if is_dead:
		return
	# Last round's buffs (e.g. a guard's DEF) wear off before it acts again.
	expire_turn_start_statuses()
	# Burn discharges before the enemy acts. Awaiting yields control back to the turn loop;
	# the one-shot turn_ended connection stays wired and _process still ends the turn.
	await resolve_turn_start_bursts()
	if is_dead:
		# Died to the burn burst — let _process emit turn_ended so the turn loop advances.
		_turn_pending = true
		return
	# A burn burst counts toward breaking a wind-up; the window closes once the enemy acts.
	_resolve_interrupt()
	_winding_up = null
	if has_preventing_status():
		print("[ENEMY] %s is stunned! Turn skipped." % enemy_name)
		_struck_by.clear()  # the stun swallows whatever beat the hit would have caused
		_turn_pending = true
		return
	_turn_pending = true
	_perform_action()


func _process(_delta: float) -> void:
	if _turn_pending and _is_turn_complete():
		_turn_pending = false
		_tick_statuses()
		turn_ended.emit()


func _is_turn_complete() -> bool:
	return true


func _perform_action() -> void:
	_begin_attack()
	_emit_attack()


func _begin_attack() -> void:
	print("[ENEMY] %s attacks for %.0f damage" % [enemy_name, attack_damage])


## The move this enemy will perform on its current turn, or null when it has no
## pattern. Peeking does not advance the cursor — the move is consumed by
## _emit_attack(). Used for telegraphing the upcoming move on the HUD.
func peek_next_move() -> EnemyMoveData:
	if not _branch_queue.is_empty():
		return _apply_condition(_branch_queue.front() as EnemyMoveData)
	if pattern == null or pattern.moves.is_empty():
		return null
	return _apply_condition(pattern.moves[_pattern_index] as EnemyMoveData)


## Records that an ally's friendly-fire part landed on this enemy (game.gd, after a non-dodged hit).
func note_struck_by(tag: StringName) -> void:
	if tag != &"":
		_struck_by[tag] = true


## An ally-caused beat whose cause didn't happen (Joe dead, Boney's slap dodged) swaps to its fallback.
func _apply_condition(move: EnemyMoveData) -> EnemyMoveData:
	if move == null or move.fallback_move == null or _condition_met(move):
		return move
	return move.fallback_move


func _condition_met(move: EnemyMoveData) -> bool:
	match move.condition:
		EnemyMoveData.Condition.ALLY_ALIVE:
			return find_ally.is_valid() and find_ally.call(move.condition_ally_tag) != null
		EnemyMoveData.Condition.STRUCK_BY_ALLY:
			return _struck_by.has(move.condition_ally_tag)
	return true


func _emit_attack() -> void:
	var move := peek_next_move()
	if move == null:
		# Patternless attack: apply Blunted here, since this path skips DamageEffect.
		attack.emit(maxf(attack_damage + get_outgoing_attack_add(), 0.0))
		return
	_struck_by.clear()
	move_performed.emit(move)
	if not _branch_queue.is_empty():
		_branch_queue.pop_front()
		if _branch_queue.is_empty():
			_pattern_index = 0  # interrupt branch done — the cycle starts over
	else:
		_pattern_index += 1
		if _pattern_index >= pattern.moves.size():
			_pattern_index = clampi(pattern.loop_start, 0, pattern.moves.size() - 1)
	if move.interruptible:
		_winding_up = move


## Breaks an open wind-up: applies the move's interrupt status (stun) and queues its branch moves.
## No-op unless HP loss flagged it. Deferred from take_damage so a DoT tick can't mutate the status
## list mid-iteration; take_turn also calls it directly so a turn-start burn breaks it in time.
func _resolve_interrupt() -> void:
	if not _interrupt_pending:
		return
	_interrupt_pending = false
	var move := _winding_up
	_winding_up = null
	if move == null or is_dead:
		return
	print("[ENEMY] %s's %s is interrupted!" % [enemy_name, move.move_name])
	if move.interrupt_status != null:
		apply_status(move.interrupt_status, self)
	_branch_queue = move.interrupt_moves.duplicate()
	interrupted.emit(move)


# --- Combat ---

func take_damage(amount: float, pierce: float = 0.0, bypass_armor: bool = false, is_attack: bool = true, is_crit: bool = false) -> void:
	if is_dead:
		return
	# Only attacks can be dodged; DoT ticks and self-inflicted costs always land.
	if is_attack and _roll_dodge():
		print("[ENEMY] %s dodged!" % enemy_name)
		dodged.emit()
		return
	# Vulnerable/ward scales the incoming hit before armor soaks it — DoT ticks pass is_attack=false.
	if is_attack:
		amount *= get_incoming_attack_multiplier()
	# Commit the hit to a whole number before the pierce split so the shown damage and the
	# HP/armor breakdown agree (e.g. 14 at 50% pierce reads as 7 to HP, 7 to armor).
	amount = roundf(amount)
	var net_amount: float = amount if bypass_armor else _apply_defense(amount, pierce)
	net_amount = roundf(net_amount)  # HP is integral — round the applied delta, not the raw math
	health -= net_amount
	# Any HP loss during a wind-up's window breaks it (armor/Fortify soak doesn't count).
	if net_amount > 0.0 and _winding_up != null and not _interrupt_pending:
		_interrupt_pending = true
		_resolve_interrupt.call_deferred()
	print("  %s HP: %.0f / %.0f" % [enemy_name, health, max_health])
	damaged.emit(net_amount, is_crit, roundf(amount))
	_on_damaged(net_amount)
	if health <= 0.0:
		_die()


## The armor buffer soaks incoming damage before HP; only the overflow bleeds through.
## `pierce` is a 0–1 ratio: that share of the hit goes straight to HP and never touches the
## buffer; the remainder hits armor normally and overflows if the buffer is spent. Armor drains
## only by what it absorbs, so pierce is a strict upgrade — it can never reduce total HP damage.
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
	# Fortify (a persistent armor pool) soaks whatever the round buffer couldn't, before HP.
	absorbed += _absorb_fortify(remainder - absorbed)
	return to_hp + (remainder - absorbed)


## Refills the armor buffer to the current effective DEF, less this event's armor wear (plus status
## armor_refresh_add). Called at each round start.
## Shatter: skipped while a suppressing status is active, so the buffer stays depleted.
func refresh_armor() -> void:
	if has_armor_refresh_suppressed():
		return
	var def := get_effective_stat(Enums.Stat.DEFENSE)
	max_armor = maxf(def - _armor_wear, minf(def, 1.0)) + get_armor_refresh_add()
	armor = max_armor
	armor_changed.emit(armor, max_armor)


## Buffer broken: wear up to ARMOR_BREAK_WEAR points off max armor, keeping at least 1 DEF.
## An enemy's DEF counts as a single armor piece. Lowers max_armor right away.
func _wear_armor() -> void:
	var lost := clampi(int(get_effective_stat(Enums.Stat.DEFENSE) - _armor_wear) - 1, 0, ARMOR_BREAK_WEAR)
	if lost == 0:
		return
	_armor_wear += lost
	max_armor = maxf(max_armor - lost, armor)
	armor_changed.emit(armor, max_armor)
	armor_worn.emit(lost)


func _is_burst_bearer_defeated() -> bool:
	return is_dead


func _get_base_stat(stat: Enums.Stat) -> float:
	match stat:
		Enums.Stat.DEFENSE: return defense
		Enums.Stat.LUCK: return luck
		Enums.Stat.AGILITY: return agility
	return 0.0


func _die() -> void:
	print("  [ENEMY] %s died!" % enemy_name)
	is_dead = true
	_on_death()
	died.emit()
	if _death_is_immediate():
		_emit_death_finished()


func _death_is_immediate() -> bool:
	return true


func _emit_death_finished() -> void:
	if _death_finished_emitted:
		return
	_death_finished_emitted = true
	death_finished.emit()


# --- Extension Hooks ---

func _on_ready() -> void:
	max_health = roundf(max_health)  # keep HP integral so "shown 0 == dead" holds
	health = max_health
	refresh_armor()  # full armor before the player can hit it on the spawn turn



func _on_damaged(_amount: float) -> void:
	pass


func _on_death() -> void:
	pass
