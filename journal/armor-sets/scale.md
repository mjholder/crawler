# Scale Set

**Added:** 2026-12-07
**Archetype:** Thief (Assassin)
**Theme:** Lapped scales for a skirmisher who works the whole room. More DEF than Studded and less AGI. The legendaries are about breadth and dirty tricks: a power that turns every attack into a sweep, a torso that rewards sweeping, armor that grows from dodges, and a cheap shot from each hand.
**Status:** Authored

## Pieces

| Slot  | Item name       | File stem         |
| :---- | :-------------- | :---------------- |
| Head  | Scale Helm      | `scale_helm`      |
| Torso | Scale Hauberk   | `scale_hauberk`   |
| Legs  | Scale Greaves   | `scale_greaves`   |
| Hands | Scale Gauntlets | `scale_gauntlets` |
| Feet  | Scale Boots     | `scale_boots`     |

Files: `resources/equipment/armor/scale/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier. No class starts in Scale. The five Common pieces are stocked in `debug_shop.tres` for testing.

## Stats by Rarity

### Common

| Piece | DEF | AGI |
| :---- | --- | --- |
| Head  | 4   | 1   |
| Torso | 8   | 4   |
| Legs  | 5   | 3   |
| Hands | 4   | 1   |
| Feet  | 4   | 1   |

### Rare

| Piece | DEF | AGI |
| :---- | --- | --- |
| Head  | 7   | 3   |
| Torso | 12  | 8   |
| Legs  | 9   | 5   |
| Hands | 6   | 2   |
| Feet  | 6   | 2   |

### Epic

| Piece | DEF | AGI |
| :---- | --- | --- |
| Head  | 12  | 9   |
| Torso | 22  | 18  |
| Legs  | 14  | 9   |
| Hands | 10  | 7   |
| Feet  | 10  | 7   |

### Legendary

| Piece | DEF | AGI |
| :---- | --- | --- |
| Head  | 17  | 14  |
| Torso | 35  | 25  |
| Legs  | 20  | 16  |
| Hands | 14  | 10  |
| Feet  | 14  | 10  |

## Legendary Effects

| Piece | Kind     | Name            | Effect                                                                 | Cooldown |
| :---- | :------- | :-------------- | :--------------------------------------------------------------------- | -------- |
| Head  | Power    | Hyperfocus      | This turn, single-target attacks and powers hit all enemies            | 2 turns  |
| Torso | Passive  | Frenzy          | Each attack that hits all enemies: +1 Enrage (+1 attack damage, stacks) for the fight | — |
| Legs  | Passive  | Adaptive Scales | Each dodge: +5 armor now and +5 at the next refill (through the next enemy round) | — |
| Hands | Offhand  | South Paw       | 5 + AGI/2 damage and 1 Stun                                            | 3 turns  |
| Hands | Mainhand | Sucker Punch    | 10 + AGI/2 damage and Shatter for 1 turn                               | 3 turns  |
| Feet  | Power    | Flank           | +40 AGI until your next turn                                           | 3 turns  |

## Implementation

- **Head / Hyperfocus:** `riders/sets/scale/hyperfocus.tres` (`PowerRider`) → `powers/hyperfocus.tres` (SELF, cooldown 2) → `effects/apply_hyperfocus.tres` → `effects/statuses/hyperfocus.tres`.
  - The status has the new `widens_to_all_enemies` flag and duration 1 with the normal end-of-turn tick, so it covers only this turn.
  - `Player.effective_target_mode(action)` turns a SINGLE_ENEMY `AttackData` or `PowerData` into ALL_ENEMIES while it's up. `Game._active_target_mode` targets through it. Spells and SELF actions are never widened.
- **Torso / Frenzy:** `riders/sets/scale/frenzy.tres` (new `AoeAttackProcRider`) → `effects/apply_enrage.tres` → `effects/statuses/enrage.tres`.
  - `Player._do_attack` applies the rider's effect once per attack whose effective target is ALL_ENEMIES, so natural AOE attacks (Cleave) count as well as Hyperfocused ones.
  - Enrage is duration -1 (cleared at combat end) with `outgoing_attack_add` 1 and the new `outgoing_add_per_stack`, so each stack adds +1 damage.
- **Legs / Adaptive Scales:** `riders/sets/scale/adaptive_scales.tres` (`DodgeProcRider`) → `effects/bolster_5_adaptive.tres` (new `BolsterEffect`, "5") → `effects/statuses/adaptive_scales.tres`.
  - `BolsterEffect` braces for 5 right away, then applies the status with 5 stacks. The status has the new `armor_refresh_add` 1 (per stack), so the player's next `refresh_armor` is DEF + 5.
  - The status has duration 1 and ticks at the end of the player's turn. It's gone before the following refill, but the buffer keeps the +5 through the enemy round in between.
  - Two dodges in a round give +10 now and +10 at the refill. DEF itself is never touched.
- **Hands:** the legendary gauntlets carry two riders.
  - `riders/sets/scale/south_paw.tres` (`OffhandAttackRider`) → `attacks/south_paw.tres` → the shared `damage_5_plus_half_agi` + `apply_stun`.
  - `riders/sets/scale/sucker_punch.tres` (new `MainhandAttackRider`) → `attacks/scale_sucker_punch.tres` → `damage_10_plus_half_agi` + `apply_shatter_1t` (`statuses/shatter_1t.tres`, tag `shatter`, duration 1).
  - `Player._build_granted_mainhand_attacks` adds the attack to the MAINHAND row after the main weapon's moveset.
- **Feet / Flank:** `riders/sets/scale/flank.tres` (`PowerRider`) → `powers/flank.tres` (SELF, cooldown 3) → `effects/buff_agi_40_1t.tres`. Sidestep at 40.
- See [[design.md]] — Statuses can widen targeting and carry armor into the next round.

## Open Questions

- **Power widening is future-proofing.** In play, Hyperfocus spends the power slot so both hand attacks that turn are AOE. Widening also covers single-target powers on purpose, so it works if something later grants more than one power use per round. Today it never applies.
- **The tooltip doesn't show widening.** A Hyperfocused attack button still says "Single enemy", though the targeting overlay marks every enemy.
- **Enrage has no cap**, and it adds to every `DamageEffect` roll the player makes (spells, powers, the Studded Parry counter), not only weapon attacks.
- **Status-stack riders add Enrage stacks.** Wearing a Chain or Silk status-stack piece makes each AOE attack +2.
- **Hyperfocus spreads riders' statuses too.** A Hyperfocused Sucker Punch or South Paw Shatters or Stuns the whole room.
- **Sucker Punch name.** Plate's offhand Sucker Punch (10 + STR, Stun) and this mainhand one (10 + AGI/2, Shatter) share a display name. Both are hand pieces, so they can't be worn together.
- The names (Frenzy, Adaptive Scales; Helm / Hauberk / Greaves / Gauntlets / Boots) are placeholders. The notes named Hyperfocus, South Paw, Sucker Punch and Flank.
- Paper-doll sprites are the leather art, shared with Studded and the Assassin's starting leather. The status icons reuse existing sheet cells.
- Prices are placeholders: base × 1 / 3 / 6 / 12, with bases 28 / 36 / 30 / 24 / 24.
