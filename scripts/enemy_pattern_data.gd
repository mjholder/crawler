class_name EnemyPatternData
extends Resource

@export var pattern_name: String = ""
@export var description: String = ""
@export var moves: Array[Resource] = []
## Move index the pattern returns to after its last move (0 = repeat from the top). Lets a pattern
## open with a one-time intro, e.g. loop_start 2 plays moves 0-1 once, then cycles 2..end.
@export var loop_start: int = 0
