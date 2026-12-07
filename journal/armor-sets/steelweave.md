# Steelweave Set

**Added:** 2026-12-06
**Archetype:** Caster (Wizard)
**Theme:** A battle-mage set: cloth woven with steel. Heavy DEF with SPI, and the most armor of the caster sets. Its legendaries are about mana as a resource: a deeper pool, a chance to drink enemy spells, and two expensive spells (a big AOE and an armor shell).
**Status:** Authored

## Pieces

| Slot  | Item name           | File stem             |
| :---- | :------------------ | :-------------------- |
| Head  | Steelweave Cowl     | `steelweave_cowl`     |
| Torso | Steelweave Robe     | `steelweave_robe`     |
| Legs  | Steelweave Leggings | `steelweave_leggings` |
| Hands | Steelweave Gloves   | `steelweave_gloves`   |
| Feet  | Steelweave Boots    | `steelweave_boots`    |

Files: `resources/equipment/armor/steelweave/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier. No class starts in Steelweave. The five Common pieces are stocked in `debug_shop.tres` for testing.

## Stats by Rarity

### Common

| Piece | DEF | SPI |
| :---- | --- | --- |
| Head  | 3   | 5   |
| Torso | 8   | 8   |
| Legs  | 5   | 2   |
| Hands | 2   | 0   |
| Feet  | 2   | 0   |

### Rare

| Piece | DEF | SPI |
| :---- | --- | --- |
| Head  | 5   | 8   |
| Torso | 13  | 12  |
| Legs  | 9   | 6   |
| Hands | 4   | 2   |
| Feet  | 4   | 2   |

### Epic

| Piece | DEF | SPI |
| :---- | --- | --- |
| Head  | 10  | 12  |
| Torso | 20  | 18  |
| Legs  | 13  | 10  |
| Hands | 6   | 5   |
| Feet  | 6   | 5   |

### Legendary

| Piece | DEF | SPI | CON |
| :---- | --- | --- | --- |
| Head  | 16  | 15  | 0   |
| Torso | 30  | 25  | 0   |
| Legs  | 20  | 15  | 50  |
| Hands | 12  | 8   | 0   |
| Feet  | 12  | 8   | 0   |

## Legendary Effects

| Piece | Kind         | Name           | Effect                                                         | Cost / Cooldown |
| :---- | :----------- | :------------- | :------------------------------------------------------------- | --------------- |
| Head  | Passive      | Deep Reservoir | Max MP +0.5 × SPI                                              | —               |
| Torso | Passive      | Spellsink      | 25% chance to absorb an enemy spell: no effect, MP = its damage | —               |
| Legs  | Stat         | —              | +50 CON                                                        | —               |
| Hands | Innate spell | Steel Tempest  | 80 damage to every enemy                                       | 60 MP, 1 turn   |
| Feet  | Innate spell | Ironweave      | +40 armor until your next turn                                 | 30 MP, 1 turn   |

## Implementation

- **Head / Deep Reservoir:** `riders/sets/steelweave/deep_reservoir.tres` (new `ManaCapacityRider`, `spi_multiplier` 0.5). `Player._recalculate_max_mana` now computes `SPI × (mana_modifier + Σ spi_multiplier)`, so the default SPI × 2 becomes SPI × 2.5. Equip and unequip already trigger the recalc.
- **Torso / Spellsink:** `riders/sets/steelweave/spellsink.tres` (new `SpellAbsorbRider`, `chance` 0.25).
  - Enemies needed a move type, so there is a new `Enums.MoveType { PHYSICAL, SPELL }` on `EnemyMoveData.move_type` (default PHYSICAL).
  - `Game._on_enemy_move_performed` rolls `Player.roll_spell_absorb()` for SPELL moves aimed at the player. On success, `_absorb_spell_move` sums the move's `DamageEffect` rolls (`DamageEffect.roll_amount`, crit included, before armor), restores that much MP (capped), and skips the move entirely: no damage, no statuses, no `enemy_attack_hit`.
  - See [[design.md]] — Enemy moves carry a MoveType.
- **Legs:** CON 50 is a stat modifier on `steelweave_leggings_legendary`.
- **Hands / Steel Tempest:** `riders/sets/steelweave/steel_tempest.tres` (`InnateSpellRider`) → `spells/steel_tempest.tres` (ALL_ENEMIES, power 80, 60 MP, cooldown 1) → the shared `effects/power_damage.tres`. Because it reads `power`, Silk's Spellweave (+10) and power buffs also raise it.
- **Feet / Ironweave:** `riders/sets/steelweave/ironweave.tres` (`InnateSpellRider`) → `spells/ironweave.tres` (SELF, 30 MP, cooldown 1) → `effects/brace_40.tres`. It's Silk's Bolster at 40 armor for 30 MP.
- Both armor spells join the castable list, so any focus hand can cast them.
- Riders live in `resources/riders/sets/steelweave/`.

## Open Questions

- **No enemy casts spells yet.** Spellsink is inert until spell moves (`move_type = SPELL`) are authored. Patternless enemies always attack physically.
- **Absorb order:** absorb rolls before dodge. A status-only spell is absorbed for 0 MP. Is that right?
- **Stacking:** absorb chances from several items add up (capped at 100%). Only one item has the rider today.
- **Steel Tempest** is 80 damage to every enemy on a 1-turn cooldown. With full MP at SPI × 2.5 it can be cast every other turn for several turns. Watch it in multi-enemy fights.
- **+50 CON** on the legs is much larger than any other set's legendary stat bonus.
- Ironweave and Silk's Bolster overlap; wearing both pieces gives two similar shells.
- The names (Deep Reservoir, Spellsink, Steel Tempest, Ironweave, Cowl / Robe / Leggings / Gloves / Boots) are placeholders. The notes didn't give any.
- Paper-doll sprites are the wizard art, shared with Silk and Quilted.
- Prices are placeholders: base × 1 / 3 / 6 / 12, with bases 30 / 36 / 30 / 28 / 26.
