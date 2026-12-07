class_name ManaCapacityRider
extends RiderData

## Raises the wearer's max MP by `spi_multiplier` × effective SPI — it adds straight onto
## Player.mana_modifier in `_recalculate_max_mana`, so 0.5 turns the default SPI×2 into SPI×2.5.
## Capacity, not power: SPI still doesn't scale spell damage (journal/ideas/mana-as-capacity.md).

@export var spi_multiplier: float = 0.5
