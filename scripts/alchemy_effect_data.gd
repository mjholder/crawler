class_name AlchemyEffectData
extends Resource

## One alchemical property an ingredient can carry (Healing, Venom, ...). Two slotted ingredients
## sharing the same AlchemyEffectData put it into the brew. `base_quality` IS the magnitude (25 =
## 25 HP); the brewed number is `floor(base_quality * muddler * (1 + LCK/200))`, min 1. Effects
## read it through the `quality` expression variable (StatExprEval) or StatusEffect.stacks_from_quality.

enum Polarity { POSITIVE, NEGATIVE }

@export var display_name: String = ""
@export var description: String = ""
@export var icon: Texture2D = null
## POSITIVE brews are drunk (self). NEGATIVE brews are weapon coats, or splash throwables with a catalyst.
@export var polarity: Polarity = Polarity.POSITIVE
## The magnitude before apparatus/LCK scaling (HP healed, stacks applied, stat amount, ...).
@export var base_quality: float = 1.0
## Swigs/applications before apparatus/LCK scaling.
@export var base_uses: int = 1
## Effects applied per use, each resolved with context {"quality": <brewed quality>}.
@export var effects: Array[Resource] = []


## Effect Quality = Base Quality * Muddler Quality * (1 + LCK/200), floored, min 1.
func compute_quality(muddler_quality: float, luck: float) -> int:
	return maxi(1, floori(base_quality * muddler_quality * (1.0 + luck / 200.0)))


## Effect Uses = Base Uses * Distiller Quality * (1 + LCK/400), floored, min 1.
func compute_uses(distiller_quality: float, luck: float) -> int:
	return maxi(1, floori(float(base_uses) * distiller_quality * (1.0 + luck / 400.0)))