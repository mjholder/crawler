class_name LootPoolData
extends Resource

## A reusable reward table an event references from its rewards dict ("loot_pool": "res://...").
## Holds a set XP value, a gold range, an item-count range, weighted item entries, and rarity
## weights. Pure data + roll helpers; callers pass the RNG (no RNG state here). Item construction
## (rarity floor, tag/rider affixes) lives in LootGenerator.

@export var display_name: String = ""
@export var experience: int = 0
@export var gold_min: int = 0
@export var gold_max: int = 0
@export var item_count_min: int = 0
@export var item_count_max: int = 1
@export var entries: Array[LootEntry] = []
## Enums.Rarity (int) -> int weight. Missing tiers count as weight 0.
@export var rarity_weights: Dictionary = {0: 100}
## When true, a roll never yields the same base twice (rerolls, then gives up). Use for shop stock.
@export var unique_items: bool = false


func roll_gold(rng: RandomNumberGenerator) -> int:
	if gold_max <= gold_min:
		return gold_min
	return rng.randi_range(gold_min, gold_max)


func roll_item_count(rng: RandomNumberGenerator) -> int:
	if item_count_max <= item_count_min:
		return item_count_min
	var result := rng.randi_range(item_count_min, item_count_max)
	return maxi(result, 0)


## Weighted pick of one valid row (see LootEntry.is_valid). Null if the pool has none.
func pick_entry(rng: RandomNumberGenerator) -> LootEntry:
	var total := 0
	for entry in entries:
		if entry == null or not entry.is_valid():
			continue
		total += entry.weight
	if total <= 0:
		return null
	var roll := rng.randi_range(1, total)
	for entry in entries:
		if entry == null or not entry.is_valid():
			continue
		roll -= entry.weight
		if roll <= 0:
			return entry
	return null


## Weighted rarity roll. `luck` is the deferred LCK loot-quality hook (journal/ideas/luck-crit-loot-quality) — accepted but unused for now.
func roll_rarity(rng: RandomNumberGenerator, _luck: int = 0) -> Enums.Rarity:
	var total := 0
	for tier in Enums.Rarity.values():
		total += maxi(int(rarity_weights.get(tier, 0)), 0)
	if total <= 0:
		return Enums.Rarity.COMMON
	var roll := rng.randi_range(1, total)
	for tier in Enums.Rarity.values():
		var weight := maxi(int(rarity_weights.get(tier, 0)), 0)
		roll -= weight
		if roll <= 0:
			return tier as Enums.Rarity
	return Enums.Rarity.COMMON