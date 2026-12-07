class_name DodgeProcRider
extends RiderData

## Applies `effect` to the wearer (as both source and target) on every successful dodge. Pair it
## with a duration -1 BuffEffect for a stat that builds up over a fight. Fired by Player.take_damage.

@export var effect: Effect = null
