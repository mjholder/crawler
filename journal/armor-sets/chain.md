# Chain Set

**Added:** 2026-12-06
**Archetype:** Warrior
**Theme:** Heavy mail. CON comes from the head and torso, STR from the hands and feet. The legendary pieces add three Power-slot actions.
**Status:** Authored

## Pieces

| Slot  | Item name       | File stem         |
| :---- | :-------------- | :---------------- |
| Head  | Chain Coif      | `chain_coif`      |
| Torso | Chain Hauberk   | `chain_hauberk`   |
| Legs  | Chain Chausses  | `chain_chausses`  |
| Hands | Chain Gauntlets | `chain_gauntlets` |
| Feet  | Chain Boots     | `chain_boots`     |

Files: `resources/equipment/armor/chain/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier.

## Stats by Rarity

### Common

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  | 1   | 0   | 10  |
| Torso | 6   | 0   | 0   |
| Legs  | 4   | 0   | 0   |
| Hands | 2   | 5   | 0   |
| Feet  | 2   | 5   | 0   |

### Rare

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  | 7   | 0   | 12  |
| Torso | 10  | 0   | 4   |
| Legs  | 10  | 0   | 0   |
| Hands | 6   | 8   | 0   |
| Feet  | 6   | 8   | 0   |

### Epic

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  | 10  | 0   | 16  |
| Torso | 18  | 0   | 8   |
| Legs  | 16  | 0   | 0   |
| Hands | 8   | 12  | 0   |
| Feet  | 8   | 12  | 0   |

### Legendary

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  | 15  | 0   | 20  |
| Torso | 25  | 0   | 15  |
| Legs  | 20  | 0   | 0   |
| Hands | 15  | 20  | 0   |
| Feet  | 15  | 20  | 0   |

## Legendary Effects

| Piece | Kind    | Name       | Effect                                   | Cooldown |
| :---- | :------ | :--------- | :--------------------------------------- | -------- |
| Head  | Passive | Tightening Links | +1 stack to status effects you apply | —        |
| Torso | Power   | Unyielding | 20 temp HP                               | 2        |
| Legs  | Stat    | —          | +25 LCK                                  | —        |
| Hands | Power   | Overcommit | Lose 10 HP, gain +25 STR for 1 turn      | 2        |
| Feet  | Power   | Shoe Knife | 10 + STR damage, apply 2 Bleed           | 2        |

## Implementation

- **Head / Tightening Links:** `riders/sets/chain/status_stacks.tres`, a `StatusStackRider` (`bonus_stacks = 1`). It is wearer-scoped, so it adds +1 stack to every status the player applies, on enemies or on self, from any action. On Stun or poison that is +1 turn. Same mechanic as the Silk hood; see [[armor-sets/silk]].
- **Torso / Unyielding:** `resources/powers/unyielding.tres` (SELF) → `effects/temp_hp_20.tres`. A `TempHpEffect` adds 20 temporary HP, which soaks damage after armor and before health, can't be healed back, and lasts until it's broken or combat ends. Recasts stack. See [[design.md]] — Temporary HP.
- **Hands / Overcommit:** `resources/powers/overcommit.tres` (SELF) → `effects/self_damage_10_true.tres` (`pierce_expression = "1"`, so the 10 damage skips armor) + `effects/buff_str_25_1t.tres` (decays when the player's turn ends). The self-damage skips armor but is soaked by temp HP, so Unyielding → Overcommit is an intentional combo. Being a normal hit, it can also be dodged, crit (doubling both the damage and the buff's duration), and scaled by vulnerable or ward. That's accepted as-is.
- **Feet / Shoe Knife:** `resources/powers/shoe_knife.tres` (single enemy) → `effects/damage_10_plus_str.tres` + `effects/apply_bleed_2.tres` (needs the hit to cause HP loss, like every bleed). Unlike other powers it scales with STR, because its damage expression reads `strength` directly.
- **Legs:** the +25 LCK is a stat modifier on `chain_chausses_legendary`.
- Powers and the head passive attach through riders in `resources/riders/sets/chain/`, which the legendary files list in `default_riders`.

## Open Questions

- **Tightening Links duplicates the Silk hood's Lingering Weave.** Wearing both legendary helms isn't possible (same slot), but a ring rider could stack with either one later.
- Shoe Knife is the first power that scales with a stat. Is that intended, or should it be flat like the others?
- Paper-doll sprites are borrowed from plate. The set needs chain art.
- Prices are placeholders: base × 1 / 3 / 6 / 12 for Common / Rare / Epic / Legendary.
