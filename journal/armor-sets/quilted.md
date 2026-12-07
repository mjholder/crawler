# Quilted Set

**Added:** 2026-12-06
**Archetype:** Caster (Wizard)
**Theme:** A sturdier caster set. DEF with SPI on the head, legs and hands, and CON on the torso and feet. Its legendaries trade resources: mana for temporary HP, HP for mana, plus a luck power and AGI on the lower body.
**Status:** Authored

## Pieces

| Slot  | Item name        | File stem          |
| :---- | :--------------- | :----------------- |
| Head  | Quilted Cap      | `quilted_cap`      |
| Torso | Quilted Gambeson | `quilted_gambeson` |
| Legs  | Quilted Trousers | `quilted_trousers` |
| Hands | Quilted Mitts    | `quilted_mitts`    |
| Feet  | Quilted Boots    | `quilted_boots`    |

Files: `resources/equipment/armor/quilted/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier. No class starts in Quilted. The five Common pieces are stocked in `debug_shop.tres` for testing.

## Stats by Rarity

### Common

| Piece | DEF | SPI | CON |
| :---- | --- | --- | --- |
| Head  | 2   | 4   | 0   |
| Torso | 4   | 0   | 4   |
| Legs  | 2   | 0   | 0   |
| Hands | 2   | 2   | 0   |
| Feet  | 2   | 0   | 2   |

### Rare

| Piece | DEF | SPI | CON |
| :---- | --- | --- | --- |
| Head  | 4   | 5   | 0   |
| Torso | 10  | 0   | 10  |
| Legs  | 5   | 5   | 0   |
| Hands | 3   | 5   | 0   |
| Feet  | 3   | 0   | 5   |

### Epic

| Piece | DEF | SPI | CON |
| :---- | --- | --- | --- |
| Head  | 8   | 15  | 0   |
| Torso | 16  | 0   | 18  |
| Legs  | 12  | 12  | 0   |
| Hands | 5   | 8   | 0   |
| Feet  | 5   | 0   | 8   |

### Legendary

| Piece | DEF | SPI | CON | AGI |
| :---- | --- | --- | --- | --- |
| Head  | 12  | 20  | 0   | 0   |
| Torso | 24  | 0   | 30  | 0   |
| Legs  | 18  | 16  | 0   | 20  |
| Hands | 11  | 12  | 0   | 0   |
| Feet  | 11  | 0   | 12  | 20  |

## Legendary Effects

| Piece | Kind         | Name        | Effect                                   | Cost / Cooldown  |
| :---- | :----------- | :---------- | :--------------------------------------- | ---------------- |
| Head  | Power        | Lucky Break | +25 LCK until your next turn             | 1 turn           |
| Torso | Innate spell | Padding     | +25 temporary HP                         | 25 MP, 2 turns   |
| Legs  | Stat         | —           | +20 AGI                                  | —                |
| Hands | Innate spell | Bloodlet    | Lose 25 HP (ignores armor), restore 50 MP | 0 MP, 2 turns    |
| Feet  | Stat         | —           | +20 AGI                                  | —                |

## Implementation

- **Head / Lucky Break:** `riders/sets/quilted/lucky_break.tres` (`PowerRider`) → `powers/lucky_break.tres` (SELF, cooldown 1) → `effects/buff_lck_25_1t.tres`.
- **Torso / Padding:** `riders/sets/quilted/padding.tres` (`InnateSpellRider`) → `spells/padding.tres` (SELF, 25 MP, cooldown 2) → `effects/temp_hp_25.tres`. Like Silk's Bolster, it joins the castable list and any focus hand can cast it.
- **Legs / Feet:** AGI 20 is a stat modifier on `quilted_trousers_legendary` and `quilted_boots_legendary`.
- **Hands / Bloodlet:** `riders/sets/quilted/bloodlet.tres` (`InnateSpellRider`) → `spells/bloodlet.tres` (SELF, 0 MP, cooldown 2).
  - The effects are `effects/self_damage_25_true.tres` (pierce 1), then `effects/restore_mana_50.tres`, which uses the new `ManaRestoreEffect`. Mana is capped at max.
  - Temp HP soaks the HP cost, the same as Overcommit's. Casting Padding then Bloodlet is an intended synergy: 25 MP → 25 temp HP → 50 MP.
  - The cost comes first, so a lethal Bloodlet kills you before any mana comes back.
- **Self-damage can't be dodged.** Before this, `Player.take_damage` rolled dodge on every call. With +40 AGI from the set, Bloodlet's cost was dodged about 40% of the time. `DamageEffect.apply` now passes `is_attack = false` when source == target, and dodge only rolls for attacks. This also stops DoT ticks being dodged. See [[design.md]] — Only attacks can be dodged.
- Riders live in `resources/riders/sets/quilted/`.

## Open Questions

- **The Padding → Bloodlet loop** nets +25 MP every 2 turns for no real HP. That was chosen as synergy, but watch it in long fights.
- **Lucky Break has a cooldown of 1**, so it's up every other turn. Is that the intent, or should it be 0?
- **Armor spell cooldowns are per hand.** With a focus in each hand, Padding or Bloodlet can be cast once from each hand before both cool down.
- The names (Lucky Break, Padding, Bloodlet, Cap / Gambeson / Trousers / Mitts / Boots) are placeholders. The notes didn't give any.
- Paper-doll sprites are the wizard art, shared with Silk.
- Prices are placeholders: base × 1 / 3 / 6 / 12, with the Silk bases.
