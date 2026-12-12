class_name LootEntry
extends Resource

## One weighted row in a LootPoolData. An ITEM row drops `item` (rarity and affixes rolled by
## LootGenerator). A RANDOM_TOME row ignores `item`: the pool's rarity roll picks a tome of that tier
## from every tome in resources/tomes/ (a tome's rarity is its spell's — SpellData.rarity).

enum Kind { ITEM, RANDOM_TOME }

@export var kind: Kind = Kind.ITEM
@export var item: EquipmentData = null
@export var weight: int = 1


## True when this row can be picked: positive weight, and an ITEM row needs an item.
func is_valid() -> bool:
	if weight <= 0:
		return false
	return kind == Kind.RANDOM_TOME or item != null
