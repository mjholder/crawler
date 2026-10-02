class_name AttackData
extends ActionData

## Per-attack shape multiplier on the weapon's `power` term — the `coeff` var in damage expressions
## (`power * coeff + scale * scaling`). 1.0 = the weapon's flat power as-is. Authored here so a heavy
## move can hit harder than a jab without a bespoke effect. Buffs raise it at runtime, additively
## and/or multiplicatively (see Combatant.get_attack_coeff_add / _mult, PowerBuffEffect), which
## is the player-facing "buff my damage" lever. Defaults to 1.0 — most attacks never override it.
@export var power_coefficient: float = 1.0

## Power this attack gains per smith level (`upgrade_level`). The per-attack replacement for a
## global per-level constant: the smith bonus is `upgrade_level * upgrade_scale`, folded into this
## attack's `power` term before `coeff`. Lower it for multi-hit attacks so their bonus (applied
## once per hit, then ×coeff) doesn't compound. Default 2.0. See [[smithing]] and THE LAW in
## journal/ideas/weapon-anatomy-power-and-scaling.md (smithing only ever moves power).
@export var upgrade_scale: float = 2.0

# --- Training lineage (town Trainer) ---

## This tier's rarity. Marks where the attack sits on its authored upgrade path; the Trainer gates
## training on it (an attack may never exceed its weapon's rarity by more than one step) and the
## panels color the row by it. Training is the SHAPE axis — it swaps in a richer authored attack
## rather than writing numbers — so it does not violate THE LAW (smithing moves power, rarity moves
## scaling). See [[design.md]] and journal/ideas/weapon-anatomy-power-and-scaling.md.
@export var rarity: Enums.Rarity = Enums.Rarity.COMMON

## Shared id tying every tier of one attack together, mirroring PatronSaintData.lineage_id.
## ItemInstance keys its per-attack rank off this, so a trained rank survives the base weapon
## still referencing only the tier-0 attack.
@export var lineage_id: StringName = &""

## The authored next tier of this attack, or null when this is the final form ("Mastered").
## Typed `Resource` rather than `AttackData` to avoid the self-referencing class_name load cycle —
## the same convention `effects` and `EquipmentData.attacks` already use.
@export var next_tier: Resource = null  # AttackData
