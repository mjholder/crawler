# Padded Set

**Added:** 2026-12-07
**Archetype:** Thief (Assassin)
**Theme:** Layered cloth for a cutthroat who wins on the big hit. Light DEF with AGI or LCK on each piece. The legendaries are a crit build: harder crits, crits that grow with every dodge, a dirty trick on every crit, and a cheap shot to soften a target.
**Status:** Authored

## Pieces

| Slot  | Item name       | File stem         |
| :---- | :-------------- | :---------------- |
| Head  | Padded Cap      | `padded_cap`      |
| Torso | Padded Doublet  | `padded_doublet`  |
| Legs  | Padded Trousers | `padded_trousers` |
| Hands | Padded Gloves   | `padded_gloves`   |
| Feet  | Padded Shoes    | `padded_shoes`    |

Files: `resources/equipment/armor/padded/<stem>_<rarity>.tres`. `base_rarity` is set on each file. There is no Uncommon tier. No class starts in Padded. The five Common pieces are stocked in `debug_shop.tres` for testing.

## Stats by Rarity

### Common

| Piece | DEF | AGI | LCK |
| :---- | --- | --- | --- |
| Head  | 1   | 0   | 5   |
| Torso | 3   | 10  | 0   |
| Legs  | 3   | 0   | 5   |
| Hands | 2   | 0   | 0   |
| Feet  | 1   | 5   | 0   |

### Rare

| Piece | DEF | AGI | LCK |
| :---- | --- | --- | --- |
| Head  | 3   | 0   | 8   |
| Torso | 8   | 15  | 0   |
| Legs  | 7   | 0   | 7   |
| Hands | 4   | 4   | 0   |
| Feet  | 3   | 6   | 0   |

### Epic

| Piece | DEF | AGI | LCK |
| :---- | --- | --- | --- |
| Head  | 6   | 0   | 15  |
| Torso | 15  | 20  | 0   |
| Legs  | 11  | 0   | 10  |
| Hands | 9   | 5   | 0   |
| Feet  | 9   | 10  | 0   |

### Legendary

| Piece | DEF | AGI | LCK |
| :---- | --- | --- | --- |
| Head  | 10  | 0   | 25  |
| Torso | 20  | 25  | 0   |
| Legs  | 15  | 45  | 15  |
| Hands | 15  | 10  | 0   |
| Feet  | 15  | 15  | 0   |

The legendary legs' AGI 45 is the legendary effect (+45 AGI on a piece that otherwise has none).

## Legendary Effects

| Piece | Kind    | Name         | Effect                                                              | Cooldown |
| :---- | :------ | :----------- | :------------------------------------------------------------------ | -------- |
| Head  | Passive | Deadly Aim   | +50% crit damage (crits deal 2.5× instead of 2×)                    | —        |
| Torso | Passive | Keen Edge    | Each dodge: +5% crit damage for the rest of the fight               | —        |
| Legs  | Stat    | —            | +45 AGI                                                             | —        |
| Hands | Passive | Dirty Tricks | Each crit on an enemy applies 1 random debuff                       | —        |
| Feet  | Power   | Low Blow     | Weaken (−10 STR and SPI) for 1 turn                                 | 2 turns  |

## Implementation

- **Head / Deadly Aim:** `riders/sets/padded/deadly_aim.tres` (new `CritDamageRider`, `bonus` 0.5).
  - `Player.get_crit_damage_bonus()` sums equipped riders and active statuses. `DamageEffect._roll_damage` multiplies by `crit_mult + bonus` on crits only.
  - Crit-doubled status stacks and buffs still use 2×.
- **Torso / Keen Edge:** `riders/sets/padded/keen_edge.tres` (`DodgeProcRider`) → `effects/apply_keen_edge.tres` → `effects/statuses/keen_edge.tres` (duration -1, new `crit_damage_add` 0.05 per stack). Each dodge adds a stack, and it clears at combat end.
- **Legs:** AGI 45 is a stat modifier on `padded_trousers_legendary`. No rider.
- **Hands / Dirty Tricks:** `riders/sets/padded/dirty_tricks.tres` (new `CritProcRider`).
  - The pool is `apply_poison`, `apply_bleed`, `apply_weaken` (3 stacks), `apply_blunted`, `apply_shatter`, the new `apply_vulnerable` and `apply_stun`.
  - `Game._apply_player_crit_procs` runs after each player attack, spell and power `Hit.resolve`. If the hit crit a living enemy, `Player.apply_crit_procs` applies one random pool effect to it, uncritted.
- **Feet / Low Blow:** `riders/sets/padded/low_blow.tres` (`PowerRider`) → `powers/low_blow.tres` (SINGLE_ENEMY, cooldown 2) → `effects/apply_weaken_1t.tres` (the existing Weaken at 1 stack; it decays one stack per turn, so 1 turn).
- See [[design.md]] — Crit damage bonuses add to the multiplier and only touch damage.

## Open Questions

- **Stun is in the random pool.** Crit chance is LCK %, and the full set gives +40 LCK. A high-LCK wearer could Stun often.
- **Keen Edge has no cap.** A long fight with a high-AGI wearer keeps adding +5% per dodge.
- **The damage preview doesn't show crits,** so the bonus is invisible until a crit lands.
- **Hyperfocus and AOE crits roll a debuff per enemy.** A Scale + Padded mix can spread debuffs across the room.
- **Low Blow is debuff-only.** It does no damage, and Weaken only lowers STR/SPI, which many enemies don't use.
- The names (Deadly Aim, Keen Edge, Dirty Tricks; Cap / Doublet / Trousers / Gloves / Shoes) are placeholders. The notes only named Low Blow.
- Paper-doll sprites are the leather art, shared with Studded and Scale. The Keen Edge icon reuses an existing sheet cell.
- Prices are placeholders: base × 1 / 3 / 6 / 12, with bases 20 / 28 / 24 / 20 / 20.
