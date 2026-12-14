class_name LootGenerator
extends RefCounted

## Turns a LootPoolData into concrete rewards: XP, gold, and rolled ItemInstances. Rolled quality is
## rarity plus an affix ladder — one tag-or-rider per tier from AFFIX_FLOOR up to the item's rarity
## (a Legendary carries a Rare, an Epic, and a Legendary affix). Affixes are drawn from a combined
## pool of TagData (scanned from resources/tags/) and RiderData (RiderPool) bucketed by `rarity`.
##
## Mirrors RiderPool / FloorEventPool: build() once, then query. No RNG state — callers pass one.

const TAG_DIR := "res://resources/tags/"
const TOME_DIR := "res://resources/tomes/"
## Attempts per item slot to find a not-yet-rolled base when the pool has unique_items set.
const UNIQUE_REROLLS := 8
## Lowest tier that grants an affix. Uncommon items get only the rarity scaling bump.
const AFFIX_FLOOR := Enums.Rarity.RARE

var _rider_pool := RiderPool.new()
var _tags_by_rarity: Dictionary = {}  # Enums.Rarity → Array[TagData]
var _tomes_by_rarity: Dictionary = {}  # Enums.Rarity → Array[TomeData], keyed by the spell's rarity


func build() -> void:
	_rider_pool.build()
	_tags_by_rarity.clear()
	var dir := DirAccess.open(TAG_DIR)
	if dir == null:
		push_warning("[LootGenerator] Could not open %s" % TAG_DIR)
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.ends_with(".tres"):
			var t := load(TAG_DIR + file)
			if t is TagData:
				var tag := t as TagData
				if not _tags_by_rarity.has(tag.rarity):
					_tags_by_rarity[tag.rarity] = []
				_tags_by_rarity[tag.rarity].append(tag)
		file = dir.get_next()
	_tomes_by_rarity = _scan_tomes()
	# DirAccess order isn't guaranteed; sort so a seeded RNG rolls the same affixes every load.
	for rarity in _tags_by_rarity:
		_tags_by_rarity[rarity].sort_custom(_by_path)
	for rarity in _tomes_by_rarity:
		_tomes_by_rarity[rarity].sort_custom(_by_path)


func _scan_tomes() -> Dictionary:
	var out: Dictionary = {}
	var dir := DirAccess.open(TOME_DIR)
	if dir == null:
		push_warning("[LootGenerator] Could not open %s" % TOME_DIR)
		return out
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if file.ends_with(".tres"):
			var t := load(TOME_DIR + file)
			if t is TomeData:
				var tome := t as TomeData
				var rarity := tome.item_rarity()
				if not out.has(rarity):
					out[rarity] = []
				out[rarity].append(tome)
		file = dir.get_next()
	return out


func _by_path(a: Resource, b: Resource) -> bool:
	return a.resource_path < b.resource_path


## Rolls a whole pool. Returns {"experience": int, "gold": int, "items": Array[ItemInstance]}.
## Gold is the raw roll — the caller applies the player's gold_reward_multiplier.
## `luck` is forwarded to the deferred LCK hook (LootPoolData.roll_rarity).
func roll_pool(pool: LootPoolData, rng: RandomNumberGenerator, luck: int = 0) -> Dictionary:
	var items: Array[ItemInstance] = []
	if pool == null:
		return {"experience": 0, "gold": 0, "items": items}
	var count := pool.roll_item_count(rng)
	var taken: Array = []  # bases already rolled, for unique_items
	for i in count:
		var inst := _roll_entry(pool, rng, luck)
		var tries := 0
		while pool.unique_items and inst != null and taken.has(inst.base) and tries < UNIQUE_REROLLS:
			inst = _roll_entry(pool, rng, luck)
			tries += 1
		if inst == null or (pool.unique_items and taken.has(inst.base)):
			continue
		taken.append(inst.base)
		items.append(inst)
	return {"experience": pool.experience, "gold": pool.roll_gold(rng), "items": items}


## One pick from the pool: an ITEM row is built at a rolled rarity; a RANDOM_TOME row uses the rolled
## rarity to choose which tome drops. Null if nothing could be picked.
func _roll_entry(pool: LootPoolData, rng: RandomNumberGenerator, luck: int) -> ItemInstance:
	var entry := pool.pick_entry(rng)
	if entry == null:
		return null
	var rarity := pool.roll_rarity(rng, luck)
	if entry.kind == LootEntry.Kind.RANDOM_TOME:
		var tome := pick_tome(rarity, rng)
		return ItemInstance.wrap(tome) if tome != null else null
	return make_item(entry.item, rarity, rng)


## A tome whose spell is of `rarity`. If that tier has no tomes, steps down to the nearest lower tier,
## then up to the nearest higher one, so a sparse spell library still drops something. Null if there
## are no tomes at all.
func pick_tome(rarity: Enums.Rarity, rng: RandomNumberGenerator) -> TomeData:
	var order: Array[int] = []
	for tier in range(int(rarity), -1, -1):
		order.append(tier)
	for tier in range(int(rarity) + 1, Enums.Rarity.size()):
		order.append(tier)
	for tier in order:
		var options: Array = _tomes_by_rarity.get(tier, [])
		if not options.is_empty():
			return options[rng.randi() % options.size()]
	return null


## Builds one ItemInstance from `base` at the rolled rarity (never below base.base_rarity), then
## climbs the affix ladder. Consumables, tomes and alchemy items (ingredients, apparatus) don't roll
## quality — they keep their base rarity. Apparatus quality comes from its authored tier instead.
## Bases authored as per-rarity variants are swapped for the rolled tier's variant first.
func make_item(base: EquipmentData, rolled: Enums.Rarity, rng: RandomNumberGenerator) -> ItemInstance:
	if base is ConsumableData or base is TomeData or base is IngredientData or base is ApparatusData:
		return ItemInstance.wrap(base)
	base = _variant_for(base, rolled)
	var inst := ItemInstance.wrap(base)
	var rarity := maxi(int(base.base_rarity), int(rolled))
	inst.set_rarity(rarity as Enums.Rarity)
	for tier in range(int(AFFIX_FLOOR), rarity + 1):
		var affix := pick_affix(tier as Enums.Rarity, inst, rng)
		if affix is TagData:
			inst.add_tag(affix)
		elif affix is RiderData:
			inst.add_rider(affix)
	return inst


## One affix (TagData or RiderData) from the given tier's combined pool that can legally go on
## `inst`: weapon_only affixes skip non-weapons, and nothing the item already carries is repeated.
## Null when the tier has nothing eligible (that rung of the ladder is simply skipped).
func pick_affix(tier: Enums.Rarity, inst: ItemInstance, rng: RandomNumberGenerator) -> Resource:
	var is_weapon := inst.base is WeaponData
	var options: Array = []
	var candidates: Array = []
	candidates.append_array(_tags_by_rarity.get(tier, []))
	candidates.append_array(_rider_pool.pool_for(tier))
	for c in candidates:
		if c == null:
			continue
		if c.weapon_only and not is_weapon:
			continue
		# Type-guarded: wrap() leaves tags/riders as typed arrays, and has() on the wrong type errors.
		if c is TagData and inst.tags.has(c):
			continue
		if c is RiderData and inst.riders.has(c):
			continue
		options.append(c)
	if options.is_empty():
		return null
	return options[rng.randi() % options.size()]

## Armor ships as authored per-rarity variants (chain_boots_common / _rare / _epic / _legendary.tres)
## whose stats grow with the tier. When `base` follows that naming, swap in the sibling for `rolled`,
## or the nearest lower tier that exists — there are no _uncommon files, so an Uncommon roll keeps
## the common base (and gets only the rarity scaling bump). Unvaried bases are returned unchanged.
func _variant_for(base: EquipmentData, rolled: Enums.Rarity) -> EquipmentData:
	var own_suffix := "_%s.tres" % _rarity_slug(base.base_rarity)
	if not base.resource_path.ends_with(own_suffix):
		return base
	var stem := base.resource_path.trim_suffix(own_suffix)
	for tier in range(int(rolled), int(base.base_rarity), -1):
		var candidate := "%s_%s.tres" % [stem, _rarity_slug(tier)]
		if not ResourceLoader.exists(candidate):
			continue
		var variant := load(candidate) as EquipmentData
		if variant != null:
			return variant
	return base


func _rarity_slug(rarity: int) -> String:
	return String(Enums.Rarity.keys()[rarity]).to_lower()
