class_name ArmorReflectRider
extends RiderData

## While the item carrying this rider is equipped, `ratio` of the damage the player's armor buffer
## absorbs from an enemy attack is dealt back to that attacker as a normal hit (soaked by its own
## armor). Several reflect riders sum their ratios. Read by Player.get_armor_reflect_ratio; the
## reflect itself is resolved in game.gd on enemy_attack_hit.

@export var ratio: float = 0.25
