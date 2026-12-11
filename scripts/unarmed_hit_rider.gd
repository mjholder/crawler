class_name UnarmedHitRider
extends RiderData

## Each unarmed attack (AttackData.unarmed) the wearer makes also applies `effect` to every target it
## hits, resolved alongside the attack's own effects — so an HP-gated status (Bleed) needs the hit to
## draw blood, and a crit doubles its stacks. Collected via ItemInstance.unarmed_hit_effects() ->
## Player.unarmed_hit_effects(); applied in Game._on_player_attack_hit.

@export var effect: Effect = null
