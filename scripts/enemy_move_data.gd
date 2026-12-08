class_name EnemyMoveData
extends Resource

enum Target { PLAYER, SELF }

@export var move_name: String = ""
@export var description: String = ""
@export var target: Target = Target.PLAYER
## PHYSICAL or SPELL. Spell moves can be absorbed by SpellAbsorbRider armor (see game.gd).
@export var move_type: Enums.MoveType = Enums.MoveType.PHYSICAL
@export var effects: Array[Resource] = []
## Wind-up: after this move, any HP loss before the enemy next acts interrupts it.
@export var interruptible: bool = false
## Applied to the enemy itself on interrupt (typically stun, so the follow-up turn is skipped).
@export var interrupt_status: StatusData = null
## Played in order after an interrupt (once the stun clears), then the pattern restarts at move 0.
@export var interrupt_moves: Array[Resource] = []
@export var icon: Texture2D
@export var sound: AudioStream
