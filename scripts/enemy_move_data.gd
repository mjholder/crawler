class_name EnemyMoveData
extends Resource

## ALLY hits the living enemy in the same fight whose `ally_tag` matches this move's `ally_tag`.
enum Target { PLAYER, SELF, ALLY }
## When a move only makes sense because of an ally (dazed by Joe's uppercut, ducking Boney's slap).
## ALLY_ALIVE: the ally tagged `condition_ally_tag` is still standing.
## STRUCK_BY_ALLY: that ally's friendly fire landed on this enemy (not dodged) since it last acted.
enum Condition { ALWAYS, ALLY_ALIVE, STRUCK_BY_ALLY }

@export var move_name: String = ""
@export var description: String = ""
@export var target: Target = Target.PLAYER
## Which ally an ALLY-target move hits (matches Enemy.ally_tag). Dead or absent ally = part skipped.
@export var ally_tag: StringName = &""
## PHYSICAL or SPELL. Spell moves can be absorbed by SpellAbsorbRider armor (see game.gd).
@export var move_type: Enums.MoveType = Enums.MoveType.PHYSICAL
@export var effects: Array[Resource] = []
## Wind-up: after this move, any HP loss before the enemy next acts interrupts it.
@export var interruptible: bool = false
## Applied to the enemy itself on interrupt (typically stun, so the follow-up turn is skipped).
@export var interrupt_status: StatusData = null
## Played in order after an interrupt (once the stun clears), then the pattern restarts at move 0.
@export var interrupt_moves: Array[Resource] = []
## Further parts of a multi-part move, resolved in order on the same turn (e.g. a sweep, then an
## uppercut on someone else). Only each part's move_name, target, ally_tag, move_type and effects are
## used — pattern-level fields (interruptible, follow_ups) on a part are ignored.
@export var follow_ups: Array[Resource] = []
## False = a lose-turn beat (dazed, spinning): the enemy plays no attack animation or swing SFX.
@export var animates: bool = true
## Gate for an ally-caused beat; when it fails, `fallback_move` is performed in this move's place.
@export var condition: Condition = Condition.ALWAYS
@export var condition_ally_tag: StringName = &""
## Played instead when `condition` fails (the pattern cursor advances as normal). Null = no swap.
@export var fallback_move: EnemyMoveData = null
@export var icon: Texture2D
@export var sound: AudioStream
