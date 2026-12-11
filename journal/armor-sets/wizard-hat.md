# Wizard Hat

**Added:** 2026-12-11
**Archetype:** Caster (Wizard)
**Theme:** A single wizard headpiece. Light DEF, heavy SPI (the spec's "INT" maps to `Stat.SPIRIT`). The Legendary is a named hat for a roaming caster, with AGI/CON and a luck spell.
**Status:** Authored

## Pieces

| Slot | Item name | File stem |
| :--- | :-------- | :-------- |
| Head | Wizard Hat (Legendary: Balimund's Travel Hat) | `wizard_hat` |

Files live in `resources/equipment/armor/wizard/wizard_hat_<rarity>.tres`, one per rarity.

## Stats by Rarity

| Rarity    | DEF | SPI | AGI | CON | Price |
| :-------- | --- | --- | --- | --- | ----- |
| Common    | 2   | 10  |     |     | 30    |
| Rare      | 5   | 15  |     |     | 90    |
| Epic      | 10  | 20  |     |     | 180   |
| Legendary | 20  | 30  | 15  | 15  | 360   |

There is no Uncommon tier. All four tiers are stocked in `debug_shop.tres` (Pete's Wares). No class starts with them. Source notes: `journal/raw/wizard-hat.md`.

## Legendary Effects

| Piece | Kind | Name | Effect | Cooldown |
| :---- | :--- | :--- | :----- | -------- |
| Head  | Innate spell | Traveler's Luck | +50 LCK for 1 turn, self-target, 20 MP | 3 turns |

## Implementation

- Innate spell rider: `resources/riders/sets/wizard/travelers_luck.tres` (`InnateSpellRider`, baked into the Legendary's `default_riders`, same pattern as Silk's Bolster)
- Spell: `resources/spells/travelers_luck.tres` (`SpellData`, `target_mode = SELF`, `mana_cost = 20`, `cooldown = 3`; modelled on Flicker)
- Leaf effect: `resources/effects/buff_lck_50_1t.tres` (`BuffEffect`, `stat = LUCK`, `amount_expression = "50"`, `duration = 1`)
- Art: reuses `assets/sprites/paper_doll/helmet_wizard.png` (shared with Quilted, Silk, Steelweave heads)
- No code changes. The hat uses existing `EquipmentData` fields and riders only.

## Open Questions

- Innate spells from non-hand items join `get_castable_spells()`, so Traveler's Luck needs a focus (casting) hand. Is that right for a "travel hat", or should it be a `PowerRider` (no mana, POWER slot) instead?
- Prices are placeholders that mirror the Spiked Gauntlets tiers.
- There's no dedicated hat sprite, and the tiers look identical.
