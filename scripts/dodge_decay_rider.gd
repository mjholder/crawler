class_name DodgeDecayRider
extends RiderData

## Softens how much each successful dodge this round cuts the next dodge chance. By default every
## dodge halves it (`decay` 0.5); a wearer with this rider loses only `decay` of it per dodge
## (0.33 -> the chance keeps two thirds). With several riders the lowest decay wins. Read by
## Player._roll_dodge.

@export var decay: float = 0.33
