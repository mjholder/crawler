class_name ApparatusData
extends EquipmentData

## Alchemy gear. Owned in the bag (never equipped). A Muddler is required to brew and scales effect
## quality; a Distiller is optional and scales uses. Authored as fixed tiers:
## Basic 0.75, Good 1.0, Exquisite 1.5, Master 2.0.

enum Kind { MUDDLER, DISTILLER }

@export var kind: Kind = Kind.MUDDLER
@export var quality: float = 1.0