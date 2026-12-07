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

# --- Stats ---
@export var enemy_name: String = "Enemy"
@export var max_health: float = 30.0
@export var attack_damage: float = 5.0
@export var experience_value: int = 10
@export var defense: float = 0.0
## Crit chance as a percent (LCK/100). 0 = never crits; author per-enemy to grant crits.
@export var luck: float = 0.0

# --- Behavior ---
@export var pattern: EnemyPatternData = null

# --- State ---
var health: float
# Per-round armor buffer: absorbs incoming damage before HP. Refreshed to effective DEF each
# round by CombatEvent (enemies take damage during the player's turn, so refresh at round start).
var armor: float = 0.0
var max_armor: float = 0.0
var is_dead: bool = false
var _turn_pending: bool = false
var _death_finished_emitted: bool = false
var _pattern_index: int = 0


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
	if has_preventing_status():
		print("[ENEMY] %s is stunned! Turn skipped." % enemy_name)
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
	if pattern == null or pattern.moves.is_empty():
		return null
	return pattern.moves[_pattern_index] as EnemyMoveData


func _emit_attack() -> void:
	var move := peek_next_move()
	if move == null:
		# Patternless attack: apply Blunted here, since this path skips DamageEffect.
		attack.emit(maxf(attack_damage + get_outgoing_attack_add(), 0.0))
		return
	move_performed.emit(move)
	_pattern_index = (_pattern_index + 1) % pattern.moves.size()


# --- Combat ---

func take_damage(amount: float, pierce: float = 0.0, bypass_armor: bool = false, is_attack: bool = true, is_crit: bool = false) -> void:
	if is_dead:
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
	armor -= absorbed
	if absorbed > 0.0:
		armor_changed.emit(armor, max_armor)
	return to_hp + (remainder - absorbed)


## Refills the armor buffer to the current effective DEF (plus status armor_refresh_add). Called at each round start.
## Shatter: skipped while a suppressing status is active, so the buffer stays depleted.
func refresh_armor() -> void:
	if has_armor_refresh_suppressed():
		return
	max_armor = get_effective_stat(Enums.Stat.DEFENSE) + get_armor_refresh_add()
	armor = max_armor
	armor_changed.emit(armor, max_armor)


func _is_burst_bearer_defeated() -> bool:
	return is_dead


func _get_base_stat(stat: Enums.Stat) -> float:
	match stat:
		Enums.Stat.DEFENSE: return defense
		Enums.Stat.LUCK: return luck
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
