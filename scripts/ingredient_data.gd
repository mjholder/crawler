class_name IngredientData
extends EquipmentData

## An alchemy ingredient. Lives in the bag as a stacking ItemInstance (ItemInstance.count, capped at
## max_stack per bag slot). Carries up to 3 alchemical effects; a splash catalyst (Flash Powder)
## carries none and turns a negative brew into a throwable that hits all enemies.

@export var alchemy_effects: Array[AlchemyEffectData] = []
## When true this ingredient is a catalyst: a brew of only NEGATIVE effects becomes a SPLASH poison.
## Brewing it with any POSITIVE effect is blocked.
@export var splash_catalyst: bool = false
## Most units one bag slot holds; overflow opens a new slot.
@export var max_stack: int = 4