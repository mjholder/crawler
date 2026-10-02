class_name AttackChain
extends Resource

## One attack's authored upgrade path (town Trainer): one AttackData per rarity tier. Weapons
## reference chains, never bare attacks, so a chain is the unit a weapon's moveset is built from.
## Most chains fill only `common` (an untrainable attack); trainable ones fill higher slots too.
## Empty slots are allowed — training jumps to the next filled one. The slot an attack sits in IS
## its rarity, so AttackData carries no rarity of its own. Walkable in both directions, unlike the
## linked `next_tier` pointers this replaced.
## See [[design.md]] — Attack chains are an external per-rarity resource.

@export var common: AttackData = null
@export var uncommon: AttackData = null
@export var rare: AttackData = null
@export var epic: AttackData = null
@export var legendary: AttackData = null


## The attack authored in the slot for `rarity`, or null when that slot is empty or out of range.
func tier(rarity: int) -> AttackData:
	match rarity:
		Enums.Rarity.COMMON: return common
		Enums.Rarity.UNCOMMON: return uncommon
		Enums.Rarity.RARE: return rare
		Enums.Rarity.EPIC: return epic
		Enums.Rarity.LEGENDARY: return legendary
	return null


## The lowest filled slot — the form a fresh weapon fights with. -1 when the chain is empty.
func base_rarity() -> int:
	return next_rarity(int(Enums.Rarity.COMMON) - 1)


## The nearest filled slot strictly above `after`, or -1 when none remains (fully mastered).
func next_rarity(after: int) -> int:
	for r in range(after + 1, int(Enums.Rarity.LEGENDARY) + 1):
		if tier(r) != null:
			return r
	return -1


## The nearest filled slot strictly below `before`, or -1 when none exists.
func prev_rarity(before: int) -> int:
	for r in range(mini(before - 1, int(Enums.Rarity.LEGENDARY)), int(Enums.Rarity.COMMON) - 1, -1):
		if tier(r) != null:
			return r
	return -1


## The highest filled slot at or below `rarity`. Tolerates a saved tier whose slot has since been
## emptied by re-authoring; falls back to the base form if nothing sits at or below it.
func resolve(rarity: int) -> AttackData:
	var found := tier(rarity)
	if found != null:
		return found
	var below := prev_rarity(rarity)
	if below != -1:
		return tier(below)
	var base := base_rarity()
	return tier(base) if base != -1 else null


## True when there is anything to train into — more than one filled slot.
func is_trainable() -> bool:
	var base := base_rarity()
	return base != -1 and next_rarity(base) != -1
