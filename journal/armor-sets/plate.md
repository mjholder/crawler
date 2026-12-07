# Plate Set

**Added:** 2026-12-06
**Archetype:** Warrior
**Theme:** The heaviest DEF of the Warrior sets, with STR only on the extremities. Its legendaries turn the armor itself into offense (Headbutt, Sucker Punch) or into more wall (Stand Firm, +30 CON).
**Status:** Authored

## Pieces

| Slot  | Item name         | File stem          |
| :---- | :---------------- | :----------------- |
| Head  | Plate Helm        | `plate_helm`       |
| Torso | Plate Breastplate | `plate_breastplate`|
| Legs  | Plate Greaves     | `plate_greaves`    |
| Hands | Plate Gauntlets   | `plate_gauntlets`  |
| Feet  | Plate Sabatons    | `plate_sabatons`   |

Files: `resources/equipment/armor/plate/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier.

These replace the five old untiered plate pieces (`plate_helm/chest/greaves/gauntlets/sabatons.tres`, now deleted). `warrior.tres`, `debug_shop.tres` and the archived Pyromancer/Templar classes point at the Common tier instead. The Warrior's starting kit changes as a result: the old gauntlets and sabatons gave +4 / +5 AGI, and the Common ones give DEF + STR.

## Stats by Rarity

### Common

| Piece | DEF | STR |
| :---- | --- | --- |
| Head  | 3   | 5   |
| Torso | 15  | 0   |
| Legs  | 9   | 0   |
| Hands | 4   | 3   |
| Feet  | 4   | 2   |

### Rare

| Piece | DEF | STR |
| :---- | --- | --- |
| Head  | 7   | 12  |
| Torso | 20  | 0   |
| Legs  | 12  | 0   |
| Hands | 8   | 4   |
| Feet  | 8   | 4   |

### Epic

| Piece | DEF | STR |
| :---- | --- | --- |
| Head  | 11  | 12  |
| Torso | 30  | 0   |
| Legs  | 18  | 0   |
| Hands | 14  | 6   |
| Feet  | 14  | 6   |

### Legendary

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  | 25  | 15  | 0   |
| Torso | 60  | 0   | 30  |
| Legs  | 30  | 0   | 0   |
| Hands | 25  | 10  | 0   |
| Feet  | 25  | 10  | 0   |

## Legendary Effects

| Piece | Kind    | Name         | Effect                                     | Cooldown |
| :---- | :------ | :----------- | :----------------------------------------- | -------- |
| Head  | Power   | Headbutt     | Damage equal to your current armor buffer  | 3        |
| Torso | Stat    | —            | +30 CON                                    | —        |
| Legs  | Power   | Stand Firm   | +30 armor until your next turn ("Bolster") | 3        |
| Hands | Offhand | Sucker Punch | 10 + STR damage, Stun                      | 3        |
| Feet  | Power   | Sidestep     | +50 AGI until your next turn               | 3        |

## Implementation

- **Head / Headbutt:** `powers/headbutt.tres` (single enemy) → `effects/damage_armor.tres` (`damage_expression = "armor"`). `armor` is a new `StatExprEval` variable that reads the node's current armor buffer. It's strongest at the top of your turn and combos with Stand Firm.
- **Torso:** CON 30 is a stat modifier on `plate_breastplate_legendary`.
- **Legs / Stand Firm:** `powers/stand_firm.tres` (SELF) → `effects/brace_30.tres`, a `BraceEffect` with amount 30. It raises armor and max armor until the next `refresh_armor`, so it covers the enemy's reply.
- **Hands / Sucker Punch:** `riders/sets/plate/sucker_punch.tres`, a new `OffhandAttackRider` → `attacks/sucker_punch.tres` (cooldown 3) → reuses `damage_10_plus_str` + `apply_stun`.
  - `Player._build_granted_offhand_attacks` adds it to the OFFHAND row after the offhand's own actions, so it sits beside the punch or the offhand item's moveset.
  - It also appears under a two-hander's locked offhand, and `_offhand_has_no_action` treats it as an action.
  - It's a weapon hit (`player_attack_hit`), so Half-Plate's Slugger imbue applies to it.
- **Feet / Sidestep:** `powers/sidestep.tres` (SELF) → `effects/buff_agi_50_1t.tres` (steady `BuffEffect`, 1 turn).
- Riders live in `resources/riders/sets/plate/`.

## Open Questions

- **Headbutt scales hard.** Full legendary plate puts the buffer around 170, so Headbutt opens a turn for ~170 damage before the target's armor. Consider a coefficient (e.g. `armor * 0.5`) after playtesting.
- "Sidestep" is a placeholder name. The raw notes left the feet power unnamed.
- With an offhand weapon equipped, Sucker Punch plays that weapon's attack animation. A punch animation would read better.
- Paper-doll sprites are the old plate art. Tiers don't look different.
- Prices are placeholders: base × 1 / 3 / 6 / 12, with the old plate prices as base.
