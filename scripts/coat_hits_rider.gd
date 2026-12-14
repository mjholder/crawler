class_name CoatHitsRider
extends RiderData

## Adds hits to every weapon coat (alchemy poison) the wearer applies. A coat lasts
## 1 + Σ bonus_hits attacks. Collected via ItemInstance.coat_hits_bonus() -> Player.coat_hits_bonus().

@export var bonus_hits: int = 1