class_name Inventory
extends Node

# --- Signals ---
signal slot_changed(slot: Enums.Slot, new_data: EquipmentData, old_data: EquipmentData)
signal ring_changed(index: int, new_data: EquipmentData, old_data: EquipmentData)
signal bag_changed()
signal consumable_belt_changed(index: int, new_data: ConsumableData, old_data: ConsumableData)
signal belt_size_changed(new_size: int)

# --- Config ---
@export var max_bag_size: int = 15
@export var max_rings: int = 2
@export var belt_size: int = 2

# --- State ---
# Equipped/ring slots AND the bag all hold ItemInstance (base ref + upgrade_level + rarity + tags)
# so runtime investment (smithing, rarity, tags) survives across a run, round-trips through saves,
# and is preserved when an item moves between a slot and the bag. Signals and
# get_equipped()/get_all_equipped()/get_bag() still expose bases for back-compat; composition sites
# and the smithy use the *_instance() getters. Fresh loot/purchases enter via add_to_bag(base),
# which wraps a default instance; moving an equipped item to the bag keeps its existing instance.
var _equipped: Dictionary = {}       # Enums.Slot -> ItemInstance
var _rings: Array = []               # Array of ItemInstance or null, length = max_rings
var _consumable_belt: Array = []     # Array of ItemInstance or null, length = belt_size
var _bag: Array = []                 # Array of ItemInstance
var _dungeon_locked: bool = false    # true while inside a dungeon; blocks equip/unequip/remove_from_bag
var _slot_locks: Dictionary = {}    # Enums.Slot -> bool; e.g. OFFHAND locked by a two-handed weapon


func _ready() -> void:
	_rings.resize(max_rings)
	_rings.fill(null)
	_consumable_belt.resize(belt_size)
	_consumable_belt.fill(null)


# --- Dungeon Lock ---

func set_dungeon_locked(locked: bool) -> void:
	_dungeon_locked = locked


func is_dungeon_locked() -> bool:
	return _dungeon_locked


# --- Slot Lock API ---

func lock_slot(slot: Enums.Slot) -> void:
	_slot_locks[slot] = true


func unlock_slot(slot: Enums.Slot) -> void:
	_slot_locks.erase(slot)


func is_slot_locked(slot: Enums.Slot) -> bool:
	return _slot_locks.get(slot, false)


# --- Named Slot API ---

func equip(slot: Enums.Slot, data: EquipmentData) -> void:
	if _dungeon_locked:
		return
	if is_slot_locked(slot):
		return
	var old: ItemInstance = _equipped.get(slot, null)
	if old != null:
		_add_instance_to_bag(old)
	_equipped[slot] = ItemInstance.wrap(data)
	slot_changed.emit(slot, data, old.base if old != null else null)


## Equips an EXISTING instance (from the bag), preserving its upgrade_level/rarity/tags — the
## instance-aware counterpart to equip(). Used by the inventory UI so smithed/rolled weapons keep
## their investment when re-equipped. Bags the displaced instance intact.
func equip_instance(slot: Enums.Slot, inst: ItemInstance) -> void:
	if _dungeon_locked or inst == null:
		return
	if is_slot_locked(slot):
		return
	var old: ItemInstance = _equipped.get(slot, null)
	if old != null:
		_add_instance_to_bag(old)
	_equipped[slot] = inst
	slot_changed.emit(slot, inst.base, old.base if old != null else null)


func unequip(slot: Enums.Slot) -> void:
	if _dungeon_locked:
		return
	if not _equipped.has(slot):
		return
	var old: ItemInstance = _equipped[slot]
	_equipped.erase(slot)
	_add_instance_to_bag(old)
	slot_changed.emit(slot, null, old.base)


func get_equipped(slot: Enums.Slot) -> EquipmentData:
	var inst: ItemInstance = _equipped.get(slot, null)
	return inst.base if inst != null else null


## The full ItemInstance in a slot (base + upgrade_level + rarity + tags) — for composition sites
## that need effective power/scaling/modifiers rather than just the base data.
func get_equipped_instance(slot: Enums.Slot) -> ItemInstance:
	return _equipped.get(slot, null)


# --- Ring API ---

func equip_ring(data: EquipmentData) -> bool:
	if _dungeon_locked:
		return false
	for i in range(_rings.size()):
		if _rings[i] == null:
			_rings[i] = ItemInstance.wrap(data)
			ring_changed.emit(i, data, null)
			return true
	return false


## Equips an EXISTING ring instance (from the bag) into the first free ring slot, preserving its
## rarity/tags. Re-bags the instance and returns false if every ring slot is full, so the item is
## never lost. Instance-aware counterpart to equip_ring().
func equip_ring_instance(inst: ItemInstance) -> bool:
	if _dungeon_locked or inst == null:
		return false
	for i in range(_rings.size()):
		if _rings[i] == null:
			_rings[i] = inst
			ring_changed.emit(i, inst.base, null)
			return true
	_add_instance_to_bag(inst)
	return false


func equip_ring_at(index: int, data: EquipmentData) -> void:
	if _dungeon_locked:
		return
	if index < 0 or index >= _rings.size():
		return
	var old: ItemInstance = _rings[index]
	_rings[index] = ItemInstance.wrap(data)
	if old != null:
		_add_instance_to_bag(old)
	ring_changed.emit(index, data, old.base if old != null else null)


func unequip_ring(index: int) -> void:
	if _dungeon_locked:
		return
	if index < 0 or index >= _rings.size() or _rings[index] == null:
		return
	var old: ItemInstance = _rings[index]
	_rings[index] = null
	_add_instance_to_bag(old)
	ring_changed.emit(index, null, old.base)


## Ring bases for display (parallels get_equipped). Length = max_rings, null for empty slots.
func get_rings() -> Array:
	var out: Array = []
	for inst in _rings:
		out.append(inst.base if inst != null else null)
	return out


# --- Consumable Belt API ---
# The belt holds ItemInstances (uses remaining, brewed payload, custom name). The signal and the
# base getters (get_consumable_at / get_consumable_belt) still expose bases for back-compat, like
# get_equipped(); callers needing uses or effects use the *_instance getters.

func equip_consumable(data: ConsumableData) -> bool:
	return equip_consumable_instance(ItemInstance.wrap(data))


## Equips an existing consumable instance (from the bag) into the first free belt slot, keeping its
## remaining uses. Re-bags it and returns false when the belt is full, so it is never lost.
func equip_consumable_instance(inst: ItemInstance) -> bool:
	if _dungeon_locked or inst == null:
		return false
	for i in range(_consumable_belt.size()):
		if _consumable_belt[i] == null:
			_consumable_belt[i] = inst
			consumable_belt_changed.emit(i, inst.base, null)
			return true
	_add_instance_to_bag(inst)
	return false


func equip_consumable_at(index: int, data: ConsumableData) -> void:
	if _dungeon_locked:
		return
	if index < 0 or index >= _consumable_belt.size():
		return
	var old: ItemInstance = _consumable_belt[index]
	if old != null:
		_add_instance_to_bag(old)
	_consumable_belt[index] = ItemInstance.wrap(data)
	consumable_belt_changed.emit(index, data, old.base if old != null else null)


func unequip_consumable(index: int) -> void:
	if _dungeon_locked:
		return
	if index < 0 or index >= _consumable_belt.size() or _consumable_belt[index] == null:
		return
	var old: ItemInstance = _consumable_belt[index]
	_consumable_belt[index] = null
	_add_instance_to_bag(old)
	consumable_belt_changed.emit(index, null, old.base)


## Spends one use of the belt item at `index` (bypasses the dungeon lock — using always works).
## Marks it used this turn; the slot empties when its last use is spent. Returns the instance
## (null when the slot is empty).
func use_consumable(index: int) -> ItemInstance:
	if index < 0 or index >= _consumable_belt.size():
		return null
	var inst: ItemInstance = _consumable_belt[index]
	if inst == null:
		return null
	inst.uses_remaining -= 1
	inst.used_this_turn = true
	if inst.uses_remaining <= 0:
		_consumable_belt[index] = null
		consumable_belt_changed.emit(index, null, inst.base)
	else:
		consumable_belt_changed.emit(index, inst.base, inst.base)
	return inst


## Clears every belt item's once-per-turn flag (start of each player turn).
func reset_consumable_turn_flags() -> void:
	for inst in _consumable_belt:
		if inst != null:
			inst.used_this_turn = false


func get_consumable_at(index: int) -> ConsumableData:
	var inst := get_consumable_instance_at(index)
	return inst.base as ConsumableData if inst != null else null


func get_consumable_instance_at(index: int) -> ItemInstance:
	if index < 0 or index >= _consumable_belt.size():
		return null
	return _consumable_belt[index]


## Belt bases (null for empty slots), for display back-compat.
func get_consumable_belt() -> Array:
	var out: Array = []
	for inst in _consumable_belt:
		out.append(inst.base if inst != null else null)
	return out


func set_belt_size(n: int) -> void:
	var old_size := _consumable_belt.size()
	if n == old_size:
		return
	if n < old_size:
		for i in range(n, old_size):
			if _consumable_belt[i] != null:
				_add_instance_to_bag(_consumable_belt[i])
	_consumable_belt.resize(n)
	belt_size_changed.emit(n)


func place_consumable_on_belt(index: int, data: ConsumableData) -> ConsumableData:
	# Bypasses dungeon lock — item is in-hand from pickup, not coming from the bag.
	# Returns the displaced item's base (or null if slot was empty).
	if index < 0 or index >= _consumable_belt.size():
		return data
	var displaced: ItemInstance = _consumable_belt[index]
	_consumable_belt[index] = ItemInstance.wrap(data)
	consumable_belt_changed.emit(index, data, displaced.base if displaced != null else null)
	return displaced.base as ConsumableData if displaced != null else null


# --- Bag API ---

## Adds a fresh item to the bag from its base data — the loot/purchase/starting-item path. Wraps a
## default instance (upgrade_level 0, base rarity/tags), so callers keep passing bases.
func add_to_bag(data: EquipmentData) -> bool:
	if data == null:
		return false
	return _add_instance_to_bag(ItemInstance.wrap(data))


## Adds an EXISTING instance to the bag, preserving its runtime state (smithing/rarity/tags). Used
## when an equipped item is displaced or unequipped, so investment isn't reset to a fresh wrap.
func _add_instance_to_bag(inst: ItemInstance) -> bool:
	if inst == null:
		return false
	if inst.base is IngredientData:
		return _add_ingredient(inst)
	if _bag.size() >= max_bag_size:
		return false
	_bag.append(inst)
	bag_changed.emit()
	return true


## Ingredient stacking: tops up existing stacks of the same ingredient to max_stack, then opens new
## slots. On a partial fit returns false and leaves the remainder in `inst.count`, so a reward or
## purchase can be retried with what's left.
func _add_ingredient(inst: ItemInstance) -> bool:
	var ing := inst.base as IngredientData
	var cap := maxi(ing.max_stack, 1)
	var changed := false
	for existing in _bag:
		if inst.count <= 0:
			break
		if existing.base != ing or existing.count >= cap:
			continue
		var moved := mini(cap - existing.count, inst.count)
		existing.count += moved
		inst.count -= moved
		changed = true
	while inst.count > 0 and _bag.size() < max_bag_size:
		var moved := mini(cap, inst.count)
		var stack := ItemInstance.wrap(ing)
		stack.count = moved
		_bag.append(stack)
		inst.count -= moved
		changed = true
	if changed:
		bag_changed.emit()
	return inst.count <= 0


## True when the bag can take all of `inst`: a free slot, or (for an ingredient) enough room on
## existing stacks of the same ingredient.
func can_accept(inst: ItemInstance) -> bool:
	if inst == null:
		return false
	if _bag.size() < max_bag_size:
		return true
	if not inst.base is IngredientData:
		return false
	var cap := maxi((inst.base as IngredientData).max_stack, 1)
	var room := 0
	for existing in _bag:
		if existing.base == inst.base:
			room += maxi(cap - existing.count, 0)
	return room >= inst.count


## Removes one unit from an ingredient stack in the bag (brewing). Removes the stack at zero.
## Ignores the dungeon lock. False when `inst` is not in the bag.
func consume_ingredient_unit(inst: ItemInstance) -> bool:
	var index := _bag.find(inst)
	if index == -1:
		return false
	inst.count -= 1
	if inst.count <= 0:
		_bag.remove_at(index)
	bag_changed.emit()
	return true


## Public entry for adding an already-built instance (rolled loot carrying rarity/tags/riders) to
## the bag. Ignores the dungeon lock — receiving loot is not equipping. False if the bag is full.
func add_instance_to_bag(inst: ItemInstance) -> bool:
	return _add_instance_to_bag(inst)


## Removes and returns the bag instance at `index` (null if out of range). Deliberately ignores the
## dungeon lock: dropping an item to make room on the reward screen is not an equip action.
func discard_bag_at(index: int) -> ItemInstance:
	if index < 0 or index >= _bag.size():
		return null
	var inst: ItemInstance = _bag[index]
	_bag.remove_at(index)
	bag_changed.emit()
	return inst


## Removes this exact instance from the bag (the shop sell path — instance identity, so selling a
## smithed/rolled copy never takes a different copy of the same base). Respects the dungeon lock.
func remove_instance_from_bag(inst: ItemInstance) -> bool:
	if _dungeon_locked or inst == null:
		return false
	var index := _bag.find(inst)
	if index == -1:
		return false
	_bag.remove_at(index)
	bag_changed.emit()
	return true


## Removes the first bag instance backed by `data` and returns it (null if absent), so callers can
## re-equip the SAME instance and keep its investment. Takes a base for back-compat with UI/shop.
func remove_from_bag(data: EquipmentData) -> ItemInstance:
	if _dungeon_locked:
		return null
	var index := -1
	for i in _bag.size():
		if _bag[i].base == data:
			index = i
			break
	if index == -1:
		return null
	var inst: ItemInstance = _bag[index]
	_bag.remove_at(index)
	bag_changed.emit()
	return inst


func is_bag_full() -> bool:
	return _bag.size() >= max_bag_size


## Free bag slots remaining.
func bag_space() -> int:
	return maxi(max_bag_size - _bag.size(), 0)


## Bag contents as bases, for display/shop/UI back-compat (parallels get_equipped()).
func get_bag() -> Array[EquipmentData]:
	var out: Array[EquipmentData] = []
	for inst in _bag:
		out.append(inst.base)
	return out


## Bag contents as full instances (base + upgrade_level + rarity + tags), for the smithy and any
## composition site that needs runtime state rather than just the base.
func get_bag_instances() -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for inst in _bag:
		out.append(inst)
	return out


# --- Save / Load ---

func to_save_dict() -> Dictionary:
	# Equipped/ring slots AND the bag serialize the full instance (base path + upgrade_level +
	# rarity + tags). Legacy saves stored bare paths (bag) or plain strings (equipped/rings) —
	# apply_save_dict still reads those (see _instance_from_save).
	var equipped: Dictionary = {}
	for slot in _equipped:
		equipped[slot as int] = _equipped[slot].to_dict()
	var rings: Array = []
	for ring in _rings:
		rings.append(ring.to_dict() if ring != null else {})
	var belt: Array = []
	for inst in _consumable_belt:
		belt.append(inst.to_dict() if inst != null else {})
	var bag: Array = []
	for inst in _bag:
		bag.append(inst.to_dict())
	return {
		"belt_size": _consumable_belt.size(),
		"max_rings": _rings.size(),
		"max_bag_size": max_bag_size,
		"equipped": equipped,
		"rings": rings,
		"consumable_belt": belt,
		"bag": bag,
	}


func apply_save_dict(d: Dictionary) -> void:
	_equipped.clear()
	_rings.fill(null)
	_consumable_belt.fill(null)
	_bag.clear()
	var saved_belt: int = d.get("belt_size", _consumable_belt.size())
	_consumable_belt.resize(saved_belt)
	_consumable_belt.fill(null)
	var saved_rings: int = d.get("max_rings", _rings.size())
	_rings.resize(saved_rings)
	_rings.fill(null)
	for slot_int in d["equipped"]:
		var inst := _instance_from_save(d["equipped"][slot_int])
		if inst != null:
			_equipped[slot_int] = inst
			slot_changed.emit(slot_int, inst.base, null)
	for i in d["rings"].size():
		if i >= _rings.size():
			continue
		var inst := _instance_from_save(d["rings"][i])
		if inst != null:
			_rings[i] = inst
			ring_changed.emit(i, inst.base, null)
	# New saves store belt instances as dicts; legacy saves stored bare paths ("" = empty slot).
	for i in d["consumable_belt"].size():
		if i >= _consumable_belt.size():
			continue
		var inst := _instance_from_save(d["consumable_belt"][i])
		if inst != null and inst.base is ConsumableData:
			_consumable_belt[i] = inst
			consumable_belt_changed.emit(i, inst.base, null)
	# New saves store each bag item as an instance dict; legacy saves stored bare base paths.
	# _instance_from_save handles both (dict -> from_dict, string -> fresh wrap, empty -> null).
	for entry in d["bag"]:
		var inst := _instance_from_save(entry)
		if inst != null:
			_bag.append(inst)
	# Legacy saves stored tomes separately as bare paths; tomes are now bag items (TomeData extends
	# EquipmentData), so fold any old "tomes" list into the bag as fresh instances.
	for path in d.get("tomes", []):
		var inst := _instance_from_save(path)
		if inst != null:
			_bag.append(inst)
	if not _bag.is_empty():
		bag_changed.emit()


# Rebuilds an equipped/ring ItemInstance from its saved form. New saves store a dict
# (ItemInstance.to_dict); legacy saves stored a bare resource-path string — wrap those as a
# default instance. Empty string / missing base yields null (empty slot).
func _instance_from_save(entry) -> ItemInstance:
	if entry is Dictionary:
		return ItemInstance.from_dict(entry)
	if entry is String:
		if (entry as String).is_empty():
			return null
		var data := load(entry) as EquipmentData
		return ItemInstance.wrap(data) if data != null else null
	return null


# --- Utility ---

func clear() -> void:
	_equipped.clear()
	_rings.fill(null)
	_consumable_belt.fill(null)
	_bag.clear()
	_slot_locks.clear()


func get_all_equipped() -> Array[EquipmentData]:
	# Excludes consumables — they grant active effects, not passive stat modifiers
	var result: Array[EquipmentData] = []
	for inst in _equipped.values():
		result.append(inst.base)
	for ring in _rings:
		if ring != null:
			result.append(ring.base)
	return result


## Every equipped ItemInstance (worn slots + rings), for composition sites that fold effective
## modifiers (get_effective_stat). Excludes consumables, mirroring get_all_equipped().
func get_all_equipped_instances() -> Array[ItemInstance]:
	var result: Array[ItemInstance] = []
	for inst in _equipped.values():
		result.append(inst)
	for ring in _rings:
		if ring != null:
			result.append(ring)
	return result
