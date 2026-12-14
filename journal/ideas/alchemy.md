# Alchemy — Brewed Potions and Poisons

**Added:** 2026-12-13
**Summary:** Brew multi-use potions (drink), weapon poisons (coat) and splash poisons (throw) from stacking ingredients, with Muddler/Distiller quality and LCK driving strength and uses. Replaces single-use consumables.

## Notes
Source note: [[raw/alchemy-idea]]. Rules and rationale: [[design.md]] — Alchemy (2026-12-13).

- Ingredients carry up to 3 `AlchemyEffectData`s. Every effect shared by 2+ slotted ingredients (distinct types, max 3 slots) goes into the brew.
- Quality = `floor(base_quality × muddler × (1 + LCK/200))` and is the magnitude itself. Uses = `floor(base_uses × distiller × (1 + LCK/400))`, lowest across effects, no distiller = 0.5. Both min 1.
- All positive → potion. All negative → weapon coat. Negative + Flash Powder → splash poison. Mixed → blocked with a warning.
- One use per belt item per combat turn; any number of different items per turn; unlimited outside combat.
- Coats last 1 + Σ `CoatHitsRider` attacks, hit every target the swing lands on, persist between fights; the player picks the hand.
- Brew at world-map rests and in town by clicking a Muddler in the bag.
- Value = Σ ingredient prices × (muddler + distiller)/2; used bottles can't be sold.

## Open / next
- **Author the real ingredient + effect table** (only placeholders exist: `[Test]` Bloodroot / Nightcap / Sunleaf, plus Flash Powder).
- Place apparatus (`resources/alchemy/apparatus/`, placeholder prices 50/100/200/400) and ingredients into loot pools, shop stock, and a background's `starting_items`.
- `base_uses` tuning: with `base_uses = 1` only Exquisite/Master Distillers add a second use.
- Icons for ingredients, apparatus and brewed bottles.
- Playtest the full loop (see [[daily/2026-12-13]]).

## Shipped
- 2026-12-13: the system and placeholder content. See [[daily/2026-12-13]].
