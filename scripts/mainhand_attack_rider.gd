class_name MainhandAttackRider
extends RiderData

## Grants an extra attack in the player's MAINHAND action row while the item carrying this rider is
## equipped, in any slot. The mainhand mirror of OffhandAttackRider: it sits alongside the main
## weapon's moveset (or the unarmed strike) and spends the mainhand action when used. Gated by the
## attack's own ActionData.cooldown. Collected by Player._rebuild_slot_actions via
## ItemInstance.granted_mainhand_attacks().

@export var attack: AttackData = null
