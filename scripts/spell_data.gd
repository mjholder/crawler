class_name SpellData
extends ActionData

@export var mana_cost: float = 0.0
## Flat authored spell power — the caster-side counterpart to WeaponData.power. Spells flow through
## the same uniform damage form as weapons (`power * coeff + scale * scaling`), but with no stat term
## (scale/scaling resolve to 0), so a spell's damage is this flat number, carried by the spell itself.
## SPI gates mana, not spell damage — see journal/ideas/mana-as-capacity.md.
@export var power: float = 0.0
## Rarity tier of the spell. The single source of truth for a spell's rarity: a TomeData teaching
## this spell takes its rarity from here (TomeData.item_rarity), which drives loot "random tome"
## rolls, shop/reward-screen colors, and the bag. What rarity does to cost/efficiency is not
## designed yet — this is metadata only for now.
@export var rarity: Enums.Rarity = Enums.Rarity.COMMON
