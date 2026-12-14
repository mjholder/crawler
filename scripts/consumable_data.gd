class_name ConsumableData
extends EquipmentData

## A belt item: a potion (DRINK, applied to self), a weapon poison (COAT, applied to a held weapon
## during combat), or a splash poison (SPLASH, hits all enemies). Its strength comes from its
## alchemical effects. Authored consumables are "premade": brewed at Good apparatus and LCK 50
## (see Alchemy). Brewed consumables are ItemInstances over a template ConsumableData whose
## quality/uses were rolled at brew time.

enum Delivery { DRINK, COAT, SPLASH }

@export var delivery: Delivery = Delivery.DRINK
@export var alchemy_effects: Array[AlchemyEffectData] = []
@export var use_sfx: AudioStream
var is_consumable: bool = true