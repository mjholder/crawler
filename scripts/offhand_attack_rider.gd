class_name OffhandAttackRider
extends RiderData

## Grants an extra attack in the player's OFFHAND action row while the item carrying this rider is
## equipped, in any slot. It sits alongside whatever the offhand itself offers (its own moveset,
## the unarmed punch, or a two-hander's locked-offhand actions) and spends the offhand action when
## used. Gated by the attack's own ActionData.cooldown. Collected by Player._rebuild_slot_actions
## via ItemInstance.granted_offhand_attacks().

@export var attack: AttackData = null
