class_name CritDamageRider
extends RiderData

## Adds `bonus` to the wearer's crit damage multiplier (base Combatant.CRIT_MULTIPLIER 2.0), so a
## 0.5 rider makes crits deal 2.5× damage. Damage only: crit-doubled status stacks are unaffected.
## Several riders add together. Read by Player.get_crit_damage_bonus via ItemInstance.

@export var bonus: float = 0.5
