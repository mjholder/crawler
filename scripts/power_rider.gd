class_name PowerRider
extends RiderData

## Grants a power (PowerData) while the item carrying this rider is equipped, in any slot or ring.
## Powers fill the player's dedicated Power action slot rather than a hand, so this rider gives a
## high-tier item a new action without displacing its hand moveset. Collected by
## Player._build_power_actions via ItemInstance.granted_powers().

@export var power: PowerData = null
