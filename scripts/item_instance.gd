class_name ItemInstance
extends RefCounted

## Runtime wrapper around an EquipmentData base. The base `.tres` is authored and shared; the
## instance carries the per-item runtime state that must NOT live on disk per item: smithing
## `upgrade_level`, `rarity`, and rolled `tags`. Effective numbers are composed at read time so
## saves stay small and base rebalances still reach items already in a save.
##
## THE LAW (journal/ideas/weapon-anatomy-power-and-scaling.md): smithing (`upgrade_level`) only
## ever moves `power`; rarity only ever moves `scaling`. Smithing's power move is applied per-attack
## (scaled by AttackData.upgrade_scale) rather than folded into flat effective_power, so a multi-hit
## attack can carry a smaller scale. Tags may move both, via power_delta /
## scaling_delta, and are the only path that adds new stat_modifiers / procs / conditionals on
## top of the base. Enforced here — the one place effective numbers are composed.

# --- Tuning tables (the two axes the law separates) ---
## Scaling-coefficient bonus per rarity tier. Rarity is the scaling-only mutation path.
const RARITY_SCALING := {
	Enums.Rarity.COMMON: 0.0,
	Enums.Rarity.UNCOMMON: 0.1,
	Enums.Rarity.RARE: 0.2,
	Enums.Rarity.EPIC: 0.3,
	Enums.Rarity.LEGENDARY: 0.4,
}

var base: EquipmentData = null
var upgrade_level: int = 0
var rarity: Enums.Rarity = Enums.Rarity.COMMON
var tags: Array = []  # Array[TagData]
## Binary behaviors (RiderData). Composed at read time like tags. Which riders an instance carries is
## decided at generation time by drawing from the rarity-matched pool (RiderPool); every rider on the
## instance applies — rarity is metadata on the rider, not a runtime gate.
var riders: Array = []  # Array[RiderData]
## Town-Trainer progress: the rarity tier each AttackChain has been trained to. Keyed by the chain's
## resource_path (the same way tags and riders serialize) so the shared base weapon keeps
## referencing only its chains — training must never mutate the base, which every instance of that
## weapon shares. An absent key means the chain's base tier (untrained).
var attack_tiers: Dictionary = {}  # String chain resource_path -> int (Enums.Rarity)


func _init(base_data: EquipmentData = null) -> void:
	base = base_data


## Convenience factory for a FRESH item. Seeds any baked defaults the base declares (base_rarity,
## default_tags, default_riders) — the fixed / named magic-item path. Seeding lives here, not in
## _init, so from_dict() (which rebuilds from a save via ItemInstance.new) stays authoritative and
## never double-applies. Duplicates the arrays so instance mutation can't write back onto the base.
static func wrap(base_data: EquipmentData) -> ItemInstance:
	var inst := ItemInstance.new(base_data)
	if base_data != null:
		inst.rarity = base_data.item_rarity()
		inst.tags = base_data.default_tags.duplicate()
		inst.riders = base_data.default_riders.duplicate()
	return inst


# --- Weapon anatomy (composed) ---

func base_power() -> float:
	return (base as WeaponData).power if base is WeaponData else 0.0


func base_scaling() -> float:
	return (base as WeaponData).scaling if base is WeaponData else 0.0


func scaling_stat() -> Enums.Stat:
	return (base as WeaponData).scaling_stat if base is WeaponData else Enums.Stat.STRENGTH


## The attack-independent power: base + Σ tag.power_delta. Smithing does NOT fold in here — its
## bonus is scaled per-attack (AttackData.upgrade_scale) and added at the hit, via smith_power_bonus().
func effective_power() -> float:
	var total := base_power()
	for tag in tags:
		total += tag.power_delta
	return total


## Smithing's power contribution for one attack: upgrade_level × that attack's upgrade_scale. The
## power-only mutation path (THE LAW), now applied per-attack — the caller folds this into the `power`
## var for the specific attack being resolved (see Player.weapon_context_for).
func smith_power_bonus(per_attack_scale: float) -> float:
	return float(upgrade_level) * per_attack_scale


## scaling = base + rarity (scaling-only) + Σ tag.scaling_delta.
func effective_scaling() -> float:
	var total := base_scaling() + float(RARITY_SCALING.get(rarity, 0.0))
	for tag in tags:
		total += tag.scaling_delta
	return total


# --- Passive modifiers (base + tags) ---

## Base stat_modifiers with every tag's stat_modifiers summed on top.
func effective_stat_modifiers() -> Dictionary:
	var out: Dictionary = base.stat_modifiers.duplicate() if base != null else {}
	for tag in tags:
		for stat in tag.stat_modifiers:
			out[stat] = out.get(stat, 0.0) + tag.stat_modifiers[stat]
	return out


## Base proc_effects concatenated with every tag's proc_effects.
func effective_proc_effects() -> Array:
	var out: Array = []
	if base != null:
		out.append_array(base.proc_effects)
	for tag in tags:
		out.append_array(tag.proc_effects)
	return out


## Base conditional_modifiers concatenated with every tag's conditional_modifiers.
func effective_conditional_modifiers() -> Array:
	var out: Array = []
	if base != null:
		out.append_array(base.conditional_modifiers)
	for tag in tags:
		out.append_array(tag.conditional_modifiers)
	return out


# --- Riders (composed behavior) ---

## Every non-null rider on this instance. Riders are selected by rarity at generation time
## (RiderPool), so there is no runtime rarity check here — the single read point downstream
## (stack_bonus, potency_bonus, granted_innate_spells) all funnel through this accessor.
func effective_riders() -> Array:
	var out: Array = []
	for rider in riders:
		if rider != null:
			out.append(rider)
	return out


## Total flat stacks added to STACK-policy statuses this item's attacks apply (Σ StackBonusRider) —
## more turns / a longer ramp. Orthogonal to potency_bonus (which raises per-tick damage instead).
func stack_bonus() -> int:
	var total := 0
	for rider in effective_riders():
		if rider is StackBonusRider:
			total += (rider as StackBonusRider).bonus_stacks
	return total


## Total flat per-stack tick bonus PotencyRiders add to STACK-policy statuses this item's attacks
## apply (Σ PotencyRider) — harder ticks, same duration. Orthogonal to stack_bonus.
func potency_bonus() -> int:
	var total := 0
	for rider in effective_riders():
		if rider is PotencyRider:
			total += (rider as PotencyRider).potency_bonus
	return total


## Flat stacks this item adds to every status its wearer applies (Σ StatusStackRider). Wearer-scoped,
## unlike stack_bonus(), which only reaches this item's own hits.
func status_stack_bonus() -> int:
	var total := 0
	for rider in effective_riders():
		if rider is StatusStackRider:
			total += (rider as StatusStackRider).bonus_stacks
	return total


## Flat power this item adds to every spell its wearer casts (Σ SpellPowerRider).
func spell_power_bonus() -> float:
	var total := 0.0
	for rider in effective_riders():
		if rider is SpellPowerRider:
			total += (rider as SpellPowerRider).flat_power
	return total


## Extra max-MP multiplier on SPI this item grants its wearer (Σ ManaCapacityRider).
func mana_capacity_bonus() -> float:
	var total := 0.0
	for rider in effective_riders():
		if rider is ManaCapacityRider:
			total += (rider as ManaCapacityRider).spi_multiplier
	return total


## Chance (0–1) this item absorbs an enemy SPELL move (Σ SpellAbsorbRider).
func spell_absorb_chance() -> float:
	var total := 0.0
	for rider in effective_riders():
		if rider is SpellAbsorbRider:
			total += (rider as SpellAbsorbRider).chance
	return total


## Lowest per-dodge chance decay among this item's DodgeDecayRiders, or -1.0 when it has none.
func dodge_decay() -> float:
	var lowest := -1.0
	for rider in effective_riders():
		if rider is DodgeDecayRider:
			var d := (rider as DodgeDecayRider).decay
			lowest = d if lowest < 0.0 else minf(lowest, d)
	return lowest


## Effects to apply to the wearer on each successful dodge (from DodgeProcRider).
func dodge_effects() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is DodgeProcRider and (rider as DodgeProcRider).effect != null:
			out.append((rider as DodgeProcRider).effect)
	return out


## Added to the wearer's crit damage multiplier (from CritDamageRider).
func crit_damage_bonus() -> float:
	var total := 0.0
	for rider in effective_riders():
		if rider is CritDamageRider:
			total += (rider as CritDamageRider).bonus
	return total


## One effect pool per CritProcRider; each crit on an enemy applies one random effect from each.
func crit_proc_pools() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is CritProcRider and not (rider as CritProcRider).effects.is_empty():
			out.append((rider as CritProcRider).effects)
	return out


## Effects applied to the wearer on each attack that hits all enemies (from AoeAttackProcRider).
func aoe_attack_effects() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is AoeAttackProcRider and (rider as AoeAttackProcRider).effect != null:
			out.append((rider as AoeAttackProcRider).effect)
	return out


## Effects added to each unarmed attack's hit, per target (from UnarmedHitRider).
func unarmed_hit_effects() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is UnarmedHitRider and (rider as UnarmedHitRider).effect != null:
			out.append((rider as UnarmedHitRider).effect)
	return out


## Spells granted directly to the item's hand, bypassing prep slots (from InnateSpellRider).
func granted_innate_spells() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is InnateSpellRider:
			var spell := (rider as InnateSpellRider).spell
			if spell != null:
				out.append(spell)
	return out


## Powers granted to the player's Power action slot while this item is equipped (from PowerRider).
func granted_powers() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is PowerRider:
			var power := (rider as PowerRider).power
			if power != null:
				out.append(power)
	return out


func granted_offhand_attacks() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is OffhandAttackRider:
			var atk := (rider as OffhandAttackRider).attack
			if atk != null:
				out.append(atk)
	return out


func granted_mainhand_attacks() -> Array:
	var out: Array = []
	for rider in effective_riders():
		if rider is MainhandAttackRider:
			var atk := (rider as MainhandAttackRider).attack
			if atk != null:
				out.append(atk)
	return out


# --- Attack training (town Trainer) ---

## The rarity tier `chain` has been trained to on this instance — its base tier when untrained.
func attack_tier(chain: AttackChain) -> int:
	if chain == null:
		return -1
	return int(attack_tiers.get(chain.resource_path, chain.base_rarity()))


## The attack this instance actually fights with from `chain`. Resolves through
## AttackChain.resolve(), so a saved tier whose slot was re-authored away degrades to the nearest
## lower form rather than returning null.
func effective_attack(chain: AttackChain) -> AttackData:
	if chain == null:
		return null
	return chain.resolve(attack_tier(chain))


## The authored tier `chain` would be trained into, or null when it is fully mastered.
func next_attack_tier(chain: AttackChain) -> AttackData:
	if chain == null:
		return null
	return chain.tier(chain.next_rarity(attack_tier(chain)))


## True when `chain` has a filled slot above its current tier AND that slot stays within one rarity
## step of the weapon's own rarity — the Trainer's core rule. Gating on the next filled slot (rather
## than assuming one step == one tier) keeps a chain with gaps honest.
func can_train_attack(chain: AttackChain) -> bool:
	if chain == null:
		return false
	var next := chain.next_rarity(attack_tier(chain))
	return next != -1 and next <= int(rarity) + 1


## Trains `chain` one filled slot up. Callers gate on can_train_attack() first.
func train_attack(chain: AttackChain) -> void:
	if chain == null:
		return
	var next := chain.next_rarity(attack_tier(chain))
	if next == -1:
		return
	attack_tiers[chain.resource_path] = next


## The rarity every chain in the weapon's primary moveset has now reached, when that is strictly
## above this item's own rarity — i.e. the tier this weapon is ready to be promoted into. Returns
## -1 when the moveset is empty or any attack still lags behind.
##
## Only `base.attacks` counts. Offhand movesets still resolve upgraded when they share a chain,
## but leaving them out keeps the "N / M attacks trained" readout unambiguous.
func pending_promotion_rarity() -> int:
	if base == null or base.attacks.is_empty():
		return -1
	var lowest := -1
	for chain in base.attacks:
		var tier := attack_tier(chain)
		if tier == -1:
			return -1
		if lowest == -1 or tier < lowest:
			lowest = tier
	return lowest if lowest > int(rarity) else -1


## How many of the weapon's primary attacks have reached `tier` — drives the Trainer's promotion
## progress readout ("Uncommon: 2 / 3 attacks trained").
func attacks_at_rarity(tier: int) -> int:
	if base == null:
		return 0
	var count := 0
	for chain in base.attacks:
		if attack_tier(chain) >= tier:
			count += 1
	return count


# --- Mutation API (code / debug entry points — no loot roll, no UI this pass) ---

func add_tag(tag) -> void:
	if tag != null:
		tags.append(tag)


func add_rider(rider) -> void:
	if rider != null:
		riders.append(rider)


## Smithing: power only. Raises the upgrade level; each level adds AttackData.upgrade_scale power
## per attack at hit time (see smith_power_bonus / Player.weapon_context_for).
func smith(levels: int = 1) -> void:
	upgrade_level += levels


## Rarity: scaling only. Sets the tier (RARITY_SCALING coefficient bonus).
func set_rarity(new_rarity: Enums.Rarity) -> void:
	rarity = new_rarity


# --- Serialization ---

func to_dict() -> Dictionary:
	var tag_paths: Array[String] = []
	for tag in tags:
		if tag != null and tag.resource_path != "":
			tag_paths.append(tag.resource_path)
	var rider_paths: Array[String] = []
	for rider in riders:
		if rider != null and rider.resource_path != "":
			rider_paths.append(rider.resource_path)
	return {
		"base": base.resource_path if base != null else "",
		"upgrade_level": upgrade_level,
		"rarity": int(rarity),
		"tags": tag_paths,
		"riders": rider_paths,
		"attack_tiers": attack_tiers.duplicate(),
	}


## Rebuilds an instance from to_dict() output. Returns null if the base path no longer loads.
static func from_dict(d: Dictionary) -> ItemInstance:
	var base_path: String = d.get("base", "")
	if base_path.is_empty():
		return null
	var base_data := load(base_path) as EquipmentData
	if base_data == null:
		return null
	var inst := ItemInstance.new(base_data)
	inst.upgrade_level = int(d.get("upgrade_level", 0))
	inst.rarity = int(d.get("rarity", Enums.Rarity.COMMON)) as Enums.Rarity
	for tag_path in d.get("tags", []):
		var tag := load(tag_path)
		if tag != null:
			inst.tags.append(tag)
	# Legacy saves predate riders and have no "riders" key — .get() defaults to empty.
	for rider_path in d.get("riders", []):
		var rider := load(rider_path)
		if rider != null:
			inst.riders.append(rider)
	# Saves predating AttackChain have no "attack_tiers" key (their old lineage-keyed
	# "attack_ranks" is ignored) — .get() defaults to empty, i.e. untrained.
	var saved_tiers: Dictionary = d.get("attack_tiers", {})
	for chain_path in saved_tiers:
		inst.attack_tiers[String(chain_path)] = int(saved_tiers[chain_path])
	return inst
