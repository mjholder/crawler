class_name CritProcRider
extends RiderData

## Each time the wearer crits a living enemy (attack, spell or power), one effect is picked at
## random from `effects` and applied to that enemy, uncritted. Once per enemy crit. Fired by
## Game._apply_player_crit_procs via Player.apply_crit_procs.

@export var effects: Array[Effect] = []
