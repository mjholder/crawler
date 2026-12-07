# Studded Set

**Added:** 2026-12-07
**Archetype:** Thief (Assassin)
**Theme:** Riveted leather for a fighter who lives by not getting hit. Even DEF and AGI on every piece. The legendaries all hang off the dodge: dodges build AGI and LCK through a fight, chain more easily, and can be answered with a counter, plus a stunning kick.
**Status:** Authored

## Pieces

| Slot  | Item name        | File stem          |
| :---- | :--------------- | :----------------- |
| Head  | Studded Cap      | `studded_cap`      |
| Torso | Studded Jerkin   | `studded_jerkin`   |
| Legs  | Studded Breeches | `studded_breeches` |
| Hands | Studded Bracers  | `studded_bracers`  |
| Feet  | Studded Boots    | `studded_boots`    |

Files: `resources/equipment/armor/studded/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier. No class starts in Studded (the Assassin still starts in the old untiered leather). The five Common pieces are stocked in `debug_shop.tres` for testing.

## Stats by Rarity

DEF and AGI are equal on every piece.

| Piece | Common | Rare | Epic | Legendary |
| :---- | ------ | ---- | ---- | --------- |
| Head  | 3      | 6    | 10   | 15        |
| Torso | 5      | 10   | 20   | 30        |
| Legs  | 3      | 6    | 10   | 20        |
| Hands | 2      | 4    | 8    | 10        |
| Feet  | 2      | 4    | 7    | 10        |

## Legendary Effects

| Piece | Kind    | Name            | Effect                                                              | Cooldown |
| :---- | :------ | :-------------- | :------------------------------------------------------------------ | -------- |
| Head  | Passive | Quickening      | Each successful dodge: +1 AGI for the rest of the fight              | —        |
| Torso | Passive | Unbroken Rhythm | Each dodge this round cuts the next dodge chance by a third, not half | —        |
| Legs  | Passive | Charmed Steps   | Each successful dodge: +1 LCK for the rest of the fight              | —        |
| Hands | Power   | Parry           | Until your next turn, each dodged attack is countered for 20 + AGI/2 | 3 turns  |
| Feet  | Power   | High Kick       | 5 + AGI/2 damage and 1 Stun                                          | 2 turns  |

## Implementation

- **Head / Quickening and Legs / Charmed Steps:** `riders/sets/studded/quickening.tres` and `charmed_steps.tres` (new `DodgeProcRider`). On a successful dodge, `Player.take_damage` applies each equipped rider's `effect` to the player.
  - The effects are `effects/buff_agi_1_combat.tres` and `buff_lck_1_combat.tres`: `BuffEffect` with amount 1 and `duration` -1. Re-applies sum, so the bonus grows by 1 per dodge and clears at combat end.
  - They use the new `BuffEffect.tag` override (`dodge_momentum_agi` / `_lck`). Without it, they'd merge into the shared `buff_agility` status, and a 1-turn Sidestep / Quickstep +50 would become permanent (-1 duration wins on merge).
  - Armor spawns no `Equipment` node, so item `proc_effects` never fire on armor. That's why this is a rider.
- **Torso / Unbroken Rhythm:** `riders/sets/studded/unbroken_rhythm.tres` (new `DodgeDecayRider`, `decay` 0.33).
  - `Player._roll_dodge` now computes `AGI% × (1 − decay)^streak`. The default decay is 0.5, the old halving.
  - With several riders the lowest decay wins. At AGI ≥ 100 the second dodge in a round goes from 50% to 67% (tested: 0.68 vs 0.51).
- **Hands / Parry:** `riders/sets/studded/parry.tres` (`PowerRider`) → `powers/parry.tres` (SELF, cooldown 3) → `effects/apply_parry.tres` → `effects/statuses/parry.tres`.
  - The status is steady (`expires_on_turn_start`, duration 1), so it covers the enemy turn.
  - Its new `StatusData.on_dodge_effect` (`effects/damage_20_plus_half_agi.tres`) is wired to the new `player_dodged(attacker)` bus signal and hits the attacker.
  - `Game` tracks `_acting_enemy` from `enemy_turn_started/ended`, and `_on_player_dodged` re-emits `Player.dodged` as `player_dodged(_acting_enemy)`.
  - See [[design.md]] — Dodges are a bus event that names the attacker.
- **Feet / High Kick:** `riders/sets/studded/high_kick.tres` (`PowerRider`) → `powers/high_kick.tres` (SINGLE_ENEMY, cooldown 2) → `effects/damage_5_plus_half_agi.tres` + the shared `apply_stun.tres`.
- Riders live in `resources/riders/sets/studded/`.

## Open Questions

- **Counter damage is rounded.** 20 + AGI/2 with an odd AGI rounds half up in `take_damage` (AGI 95 → 68).
- **The counter can't crit and isn't an "attack" for procs.** It applies a `DamageEffect` directly, so `player_attack_hit` doesn't fire and the crit multiplier is 1.
- **Quickening and Charmed Steps have no cap.** A long fight with high AGI could snowball. Watch it.
- **Unbroken Rhythm at AGI ≥ 100:** three dodges in a row are 100% → 67% → 45%, against 100% → 50% → 25% without it.
- **Parry needs AGI to matter.** A low-AGI wearer rarely dodges, so the power often does nothing.
- High Kick and Plate's Sucker Punch both stun. High Kick scales with AGI and Sucker Punch with STR.
- The names (Quickening, Unbroken Rhythm, Charmed Steps; Cap / Jerkin / Breeches / Bracers / Boots) are placeholders. The notes only named Parry and High Kick.
- Paper-doll sprites are the leather art, shared with the Assassin's starting leather.
- Should the Assassin start in Common Studded instead of the old leather (as Plate and Silk replaced the Warrior and Mage kits)?
- Prices are placeholders: base × 1 / 3 / 6 / 12, with bases 24 / 32 / 26 / 22 / 22.
