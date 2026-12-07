class_name SpellPowerRider
extends RiderData

## Adds a flat amount to the `power` of every spell the wearer casts (Player.spell_context_for).
## Only damage spells read `power` in their expressions, so heals and buffs are untouched — this is
## the "attack spells deal +N" lever. Flat, like the other spell-power buffs; SPI still doesn't scale
## spell damage (journal/ideas/mana-as-capacity.md).

@export var flat_power: float = 10.0
