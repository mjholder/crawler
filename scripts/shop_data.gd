class_name ShopData
extends Resource

@export var shop_name: String = ""
@export var stock: Array[EquipmentData] = []
@export var buy_price_multiplier: float = 1.0
@export var sell_price_multiplier: float = 0.5
## Optional table rolled on every visit for extra stock on top of `stock` (rarity, affixes and
## "random tome" entries included). Only its items are used — the pool's XP/gold are ignored. Set
## the pool's `unique_items` to avoid duplicate stock.
@export var stock_pool: LootPoolData = null
