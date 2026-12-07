class_name StatusStackRider
extends RiderData

## Adds flat stacks to EVERY status the wearer is the source of — on enemies or on themselves, from
## attacks, spells, powers or procs. Where StackBonusRider is weapon-scoped (only that item's own
## hits, via the weapon context), this one is wearer-scoped: Player.get_status_stack_bonus() sums it
## across all equipped items and StatusEffect.apply folds it in before the crit multiply. On a
## stack-decaying status (stun, poison) +1 stack is +1 turn; steady buffs ignore stacks entirely.

@export var bonus_stacks: int = 1
