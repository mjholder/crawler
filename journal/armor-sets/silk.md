# Silk Set

**Added:** 2026-12-06
**Archetype:** Caster (Wizard)
**Theme:** Light DEF with SPI on the upper body and LCK on the lower. Its legendaries feed the caster loop: longer statuses, a free Bolster spell, harder-hitting attack spells and a dodge power.
**Status:** Authored

## Pieces

| Slot  | Item name     | File stem       |
| :---- | :------------ | :-------------- |
| Head  | Silk Hood     | `silk_hood`     |
| Torso | Silk Robe     | `silk_robe`     |
| Legs  | Silk Leggings | `silk_leggings` |
| Hands | Silk Gloves   | `silk_gloves`   |
| Feet  | Silk Slippers | `silk_slippers` |

Files: `resources/equipment/armor/silk/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier.

These replace the five old untiered mage pieces (Mage Hood, Apprentice Robes, Arcane Legwraps, Arcane Gloves, Arcane Boots in `armor/mage/`, now deleted). `mage.tres` and the archived Hexer/Pyromancer classes point at the Common tier instead. The Mage's starting kit changes as a result: the old pieces cut spell costs (×0.8 robes, ×0.95 legwraps, ×0.9 gloves, about ×0.68 together), and Silk has no cost reduction.

## Stats by Rarity

### Common

| Piece | DEF | SPI | LCK |
| :---- | --- | --- | --- |
| Head  | 1   | 10  | 0   |
| Torso | 3   | 10  | 0   |
| Legs  | 2   | 0   | 0   |
| Hands | 1   | 5   | 0   |
| Feet  | 1   | 0   | 5   |

### Rare

| Piece | DEF | SPI | LCK |
| :---- | --- | --- | --- |
| Head  | 3   | 14  | 0   |
| Torso | 8   | 14  | 0   |
| Legs  | 5   | 0   | 8   |
| Hands | 2   | 7   | 0   |
| Feet  | 2   | 0   | 7   |

### Epic

| Piece | DEF | SPI | LCK |
| :---- | --- | --- | --- |
| Head  | 6   | 20  | 0   |
| Torso | 15  | 20  | 0   |
| Legs  | 11  | 0   | 15  |
| Hands | 4   | 10  | 0   |
| Feet  | 4   | 0   | 10  |

### Legendary

| Piece | DEF | SPI | LCK | CON |
| :---- | --- | --- | --- | --- |
| Head  | 10  | 30  | 0   | 0   |
| Torso | 20  | 30  | 0   | 0   |
| Legs  | 15  | 0   | 20  | 20  |
| Hands | 10  | 15  | 0   | 0   |
| Feet  | 10  | 0   | 15  | 0   |

## Legendary Effects

| Piece | Kind         | Name            | Effect                                           | Cost / Cooldown |
| :---- | :----------- | :-------------- | :----------------------------------------------- | --------------- |
| Head  | Passive      | Lingering Weave | +1 stack on every status you apply               | —               |
| Torso | Innate spell | Bolster         | +50 armor until your next turn                   | 25 MP           |
| Legs  | Stat         | —               | +20 CON                                          | —               |
| Hands | Passive      | Spellweave      | Attack spells deal +10 damage                    | —               |
| Feet  | Power        | Quickstep       | +40 AGI until your next turn                     | 3 turns         |

## Implementation

- **Head / Lingering Weave:** `riders/sets/silk/status_stacks.tres`, a new `StatusStackRider` (`bonus_stacks = 1`).
  - `Player.get_status_stack_bonus()` sums it across everything equipped. `StatusEffect.apply` adds it when the source has that method, before the crit multiply.
  - It covers every status the player is the source of: on enemies and on self, from attacks, spells, powers and procs. Statuses enemies apply get nothing.
  - On a stack-decaying status (Stun, poison), +1 stack is +1 turn. Steady `BuffEffect` buffs ignore stacks.
  - It is separate from the weapon-scoped `StackBonusRider`, so a weapon's rider is never counted twice.
- **Torso / Bolster:** `riders/sets/silk/bolster.tres` (`InnateSpellRider`) → `spells/bolster.tres` (SELF, 25 MP) → `effects/brace_50.tres`.
  - Innate spells on non-hand items now join `Player.get_castable_spells()`, so any hand holding a casting focus shows them. They don't use a prep slot.
  - Hand items keep their old hand-local behavior.
- **Legs:** CON 20 is a stat modifier on `silk_leggings_legendary`.
- **Hands / Spellweave:** `riders/sets/silk/spell_power.tres`, a new `SpellPowerRider` (`flat_power = 10`). `Player.spell_context_for` adds the equipped total to `power`. Only damage spells read `power`, so heals and buffs are unaffected, and the attack preview shows the bonus.
- **Feet / Quickstep:** `powers/quickstep.tres` (SELF, cooldown 3) → `effects/buff_agi_40_1t.tres`.
- Riders live in `resources/riders/sets/silk/`.

## Open Questions

- **+1 stack on Stun makes a 2-turn stun.** Combined with Sucker Punch or any stun spell, that may be too strong.
- **The Mage lost its spell-cost cuts.** Starting MP pressure is higher now. Check the opening fights.
- Bolster needs a focus. A caster with no `grants_casting` item can't cast it.
- Paper-doll sprites are the old wizard art. Tiers don't look different.
- Prices are placeholders: base × 1 / 3 / 6 / 12, with the old mage prices as base.
- Quickstep (+40 AGI) and Plate's Sidestep (+50 AGI) are near duplicates.
