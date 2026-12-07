class_name AoeAttackProcRider
extends RiderData

## Applies `effect` to the wearer (as both source and target) each time they make an attack that
## hits all enemies — a natural ALL_ENEMIES attack or one widened by Hyperfocus. Once per attack,
## not per target. Fired by Player._do_attack.

@export var effect: Effect = null
