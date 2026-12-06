class_name PowerData
extends ActionData

## A power: the action that fills the player's third per-round action slot (Player.ActionSlot.POWER),
## alongside the two hands. Powers are granted, not equipped into a hand — by a blessing
## (BlessingData.powers, including patron saint tiers) or by a rare+ item's PowerRider. One power
## per round, each gated by its own ActionData.cooldown; no mana cost.
##
## Like SpellData, a power carries flat authored potency: damage flows through the uniform form
## `power * coeff + scale * scaling` with no stat term (scale/scaling resolve to 0), so a power's
## damage is this flat number. The content carries the strength, not the character's stats.
@export var power: float = 0.0
