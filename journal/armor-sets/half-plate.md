# Half-Plate Set

**Added:** 2026-12-06
**Archetype:** Warrior
**Theme:** Heavier DEF than Chain, with STR instead of CON. Its legendary pieces punish attackers (reflect, Blunted) and break enemy armor (Boot).
**Status:** Authored

## Pieces

| Slot  | Item name            | File stem              |
| :---- | :------------------- | :--------------------- |
| Head  | Half-Plate Helm      | `half_plate_helm`      |
| Torso | Half-Plate Cuirass   | `half_plate_cuirass`   |
| Legs  | Half-Plate Tassets   | `half_plate_tassets`   |
| Hands | Half-Plate Gauntlets | `half_plate_gauntlets` |
| Feet  | Half-Plate Sabatons  | `half_plate_sabatons`  |

Files: `resources/equipment/armor/half_plate/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier.

## Stats by Rarity

### Common

| Piece | DEF | STR |
| :---- | --- | --- |
| Head  | 2   | 7   |
| Torso | 8   | 0   |
| Legs  | 6   | 0   |
| Hands | 2   | 4   |
| Feet  | 2   | 4   |

### Rare

| Piece | DEF | STR |
| :---- | --- | --- |
| Head  | 5   | 11  |
| Torso | 15  | 3   |
| Legs  | 10  | 2   |
| Hands | 5   | 6   |
| Feet  | 5   | 6   |

### Epic

| Piece | DEF | STR |
| :---- | --- | --- |
| Head  | 10  | 16  |
| Torso | 25  | 5   |
| Legs  | 15  | 5   |
| Hands | 10  | 9   |
| Feet  | 10  | 9   |

### Legendary

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  | 15  | 20  | 0   |
| Torso | 40  | 8   | 0   |
| Legs  | 20  | 23  | 15  |
| Hands | 15  | 15  | 0   |
| Feet  | 15  | 15  | 0   |

The legendary legs' STR 23 / CON 15 already include the +15 STR / +15 CON legendary bonus.

## Legendary Effects

| Piece | Kind    | Name        | Effect                                                                                 | Cooldown |
| :---- | :------ | :---------- | :------------------------------------------------------------------------------------- | -------- |
| Head  | Passive | Steady Head | Resist the first Stun each fight (`StatusResistRider`)                                 | —        |
| Torso | Passive | Bulwark     | 25% of armor-absorbed attack damage is dealt back to the attacker (`ArmorReflectRider`) | —        |
| Legs  | Stat    | —           | +15 STR, +15 CON                                                                       | —        |
| Hands | Power   | Slugger     | For 2 turns, your weapon hits apply Blunted (−10 attack damage for 2 turns)            | 2        |
| Feet  | Power   | Boot        | 15 + STR damage, Shatter for 1 turn                                                     | 3        |

## Implementation

- **Head / Steady Head:** `riders/sets/half_plate/stun_resist.tres`, a `StatusResistRider` (`status_tag = stun`, 1 charge). `Player.apply_status` spends a charge and negates the status, emitting `status_resisted`. Charges reset in `reset_combat_state`.
- **Torso / Bulwark:** `riders/sets/half_plate/bulwark_reflect.tres`, an `ArmorReflectRider` (`ratio = 0.25`).
  - `Player.take_damage` banks armor-absorbed attack damage; DoT ticks aren't banked.
  - On `enemy_attack_hit`, `Game._on_enemy_attack_hit_reflect` drains the bank and hits the attacker for `round(absorbed × ratio)`.
  - The reflect is a normal hit, so the attacker's armor soaks it. Temp HP and pierce don't count, only what armor absorbed.
- **Legs:** stat modifiers on `half_plate_tassets_legendary`.
- **Hands / Slugger:** `powers/slugger.tres` (SELF) → `effects/apply_slugger.tres` → `effects/statuses/slugger.tres`.
  - The status is a steady 2-turn buff whose new `on_hit_effect` (`apply_blunted`) fires on every `player_attack_hit` target.
  - `statuses/blunted.tres` uses the new `outgoing_attack_add = -10`, duration 2, so it covers 2 enemy attacks.
  - Re-applying Blunted refreshes its duration and doesn't deepen it.
  - Blunted is applied in `DamageEffect._roll_damage` before crit, floored at 0. Enemies without a pattern apply it in `Enemy._emit_attack`.
- **Feet / Boot:** `powers/boot.tres` (single enemy, cooldown 3) → `effects/damage_15_plus_str.tres` + `effects/apply_shatter.tres`.
  - `statuses/shatter.tres` has `suppresses_armor_refresh` and duration 2. Status ticks run at the end of the bearer's turn, so 2 is what blocks exactly the next round's armor refresh, which is "1 turn" in play.
- Riders live in `resources/riders/sets/half_plate/`.

## Open Questions

- Paper-doll sprites are borrowed from plate. The set needs half-plate art.
- Status icons for Shatter, Blunted and Slugger reuse the vulnerable, weaken and haste regions of the status sheet.
- Prices are placeholders: base × 1 / 3 / 6 / 12 for Common / Rare / Epic / Legendary.
- Slugger only imbues weapon attacks (`player_attack_hit`), not spells or powers. Is that intended?
- Boot is a second STR-scaling power, after Shoe Knife.
