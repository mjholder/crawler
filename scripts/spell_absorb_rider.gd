class_name SpellAbsorbRider
extends RiderData

## `chance` (0–1) that an enemy move typed SPELL (EnemyMoveData.move_type) is absorbed: the whole
## move is negated and the wearer restores MP equal to its rolled damage. Physical moves are never
## absorbed. Resolved in game.gd `_on_enemy_move_performed`; chances from several items add, capped at 1.

@export var chance: float = 0.25
