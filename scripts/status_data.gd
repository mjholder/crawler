class_name StatusData
extends Resource

enum Persistence { COMBAT, PERSISTENT }

@export var tag: StringName = &""
@export var display_name: String = ""
@export var icon: Texture2D = null
@export var duration: int = 3
@export var stat_modifiers: Dictionary = {}
# Damage buffs on the uniform form `(power + Σ power_add) * coeff + scale * scaling`, where
# `coeff = (base_K + Σ coefficient_add) * Π coefficient_mult`. power_add is a FLAT bonus added to
# the base power (independent of weapon power); coefficient_add/_mult are the additive/multiplicative
# levers on the coefficient (so coeff is the multiplicative power lever). 0.0 and 1.0 are the no-op
# identities. See Combatant.get_power_add / get_attack_coeff_add / _mult and PowerBuffEffect.
@export var power_add: float = 0.0
@export var coefficient_add: float = 0.0
@export var coefficient_mult: float = 1.0
@export var prevents_action: bool = false
@export var on_apply: Resource = null
@export var on_tick: Resource = null
@export var on_expire: Resource = null

# Every status is stack-based: re-applying bumps a single instance's `stacks` (the one intensity
# lever), and a crit doubles the granted stacks. What stacks *mean* is set by the two flags below.
#
# stack_decays — classic-poison cool-down: each tick consumes one stack and the status expires
# when stacks reach 0, so its LIFETIME is the stack count (3 stacks -> 3 turns). DoTs ramp their
# damage DOWN as the pool drains (3/2/1); control/buff statuses (stun, haste) just live one turn
# per stack, so a crit that doubles stacks doubles their duration. When false, lifetime is driven
# by `duration` and stacks only scale per-tick effect strength (bleed = sustained per-stack damage).
@export var stack_decays: bool = false

# Burst (Fire's signature): when true, the whole stack pool discharges as a single-turn
# countdown at the START of the bearer's turn (via Combatant.resolve_turn_start_bursts) —
# on_tick fires once per stack for stacks, stacks-1, ... 1, then the status is removed. This
# replaces the per-turn _tick_statuses cadence: a burst is a one-round burst, not a lingering
# DoT. Contrast stack_decays (poison), which drains ONE stack per turn across many turns.
@export var burst_on_turn_start: bool = false

# Steady buff (stat buffs' signature): strength stays fixed while `duration` counts down at the
# START of the bearer's turn (via Combatant.expire_turn_start_statuses) instead of at turn end, so
# duration 1 covers the rest of this turn and the opponent's reply — a DEF/AGI buff still guards.
# Re-applying REPLACES the live instance's data instead of bumping stacks (the applier, BuffEffect,
# folds the old amount into the new data so same-stat buffs sum) and keeps the longer remaining
# duration. `stack_decays` is ignored; duration -1 never expires.
@export var expires_on_turn_start: bool = false

@export var persistence: Persistence = Persistence.COMBAT

# Shatter: while any active status has this set, the bearer's refresh_armor() is skipped,
# so the per-round armor buffer is not refilled (checked in Player/Enemy.refresh_armor).
@export var suppresses_armor_refresh: bool = false

# Vulnerable/ward: multiplies incoming ATTACK damage while active (DoT ticks are unaffected —
# they pass is_attack=false to take_damage). 1.0 = no change, 1.5 = +50% taken, 0.5 = warded.
@export var incoming_attack_multiplier: float = 1.0

# Blunted: flat amount added to the bearer's outgoing direct-hit damage (DamageEffect rolls, before
# the crit multiply, floored at 0). Negative = blunted (-10 = every hit deals 10 less). DoT ticks
# are unaffected. Lives on the instance, not per stack, so re-applying refreshes rather than deepens.
@export var outgoing_attack_add: float = 0.0

# Enrage: when true, outgoing_attack_add is multiplied by the instance's stacks instead, so each
# re-application deepens the bonus (+1 per stack) rather than just refreshing it.
@export var outgoing_add_per_stack: bool = false

# Adaptive Scales: armor added to max armor at each refresh_armor, per stack. Pair with a normal
# (end-of-turn) duration so a bonus granted on the enemy's turn lands in the next round's buffer.
@export var armor_refresh_add: float = 0.0

# Fortify: the instance's stacks ARE a persistent armor pool. It soaks the non-pierce share of a hit
# after the per-round buffer, isn't refilled or reset by refresh_armor, and is drained stack-for-
# point until empty (then removed). Author with duration -1 and stack_decays off; re-applying adds.
@export var fortifies: bool = false

# Hyperfocus: while active, the bearer's SINGLE_ENEMY attacks and powers hit every enemy instead
# (Player.effective_target_mode). Spells are unaffected.
@export var widens_to_all_enemies: bool = false

# Blind: 0–1 chance each of the bearer's weapon attacks misses a target outright. Rolled before the
# target's dodge, so a miss never decays the target's dodge chance. The highest active value wins.
@export var miss_chance: float = 0.0

# Keen Edge: added to the bearer's crit damage multiplier, per stack (0.05 = +5%, so a 2× crit
# becomes 2.05×). Damage only — crit-doubled status stacks are unaffected. See DamageEffect.
@export var crit_damage_add: float = 0.0

# Imbue: while active on the PLAYER, every weapon hit (player_attack_hit) applies this Effect to
# each struck target, with the bearer as source. Wired/unwired alongside `subscriptions`.
@export var on_hit_effect: Resource = null

# Imbue (self): while active on the PLAYER, every weapon hit (player_attack_hit) applies this Effect
# to the BEARER once per struck target (Batter: +Bolster per enemy hit). Wired alongside on_hit_effect.
@export var on_hit_self_effect: Resource = null

# Parry: while active on the PLAYER, every successful dodge (player_dodged) applies this Effect to
# the enemy whose attack was dodged, with the bearer as source. Wired/unwired alongside `subscriptions`.
@export var on_dodge_effect: Resource = null

# Signal-name (StringName) -> Effect. Wired to the game.gd lifecycle bus when the status is
# applied and disconnected when it is removed/cleared (mirrors BlessingData.subscriptions).
# Handlers fire effect.apply(source, bearer). Use for reactive statuses (e.g. retaliate
# on player_damaged); per-turn ticks belong on on_tick, not here.
@export var subscriptions: Dictionary = {}
