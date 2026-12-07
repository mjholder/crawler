class_name StatusResistRider
extends RiderData

## While the item carrying this rider is equipped, the first `charges_per_combat` applications of
## the status tagged `status_tag` on the player each combat are negated. Charges from several riders
## on the same tag sum. Checked in Player.apply_status; spent charges reset in reset_combat_state.

@export var status_tag: StringName = &"stun"
@export var charges_per_combat: int = 1
