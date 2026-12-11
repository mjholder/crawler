# Spiked Gauntlets

**Added:** 2026-12-11
**Archetype:** Warrior
**Theme:** A single hand piece, not a full set. It makes fists bleed. Its legendary, the Hands of Tork, turns both hands into weapons: each hand gets its own punch.
**Status:** Authored

## Pieces

| Slot  | Item name                         | File stem          |
| :---- | :-------------------------------- | :----------------- |
| Hands | Spiked Gauntlets / Hands of Tork  | `spiked_gauntlets` |

Files: `resources/equipment/armor/spiked/spiked_gauntlets_<rarity>.tres`. There is no Uncommon tier. All four tiers are stocked in `debug_shop.tres` (Pete's Wares). No class starts with them. Source notes: `journal/raw/spike-gauntlets.md`.

## Stats by Rarity

| Rarity    | DEF | STR | Price |
| :-------- | --- | --- | ----- |
| Common    | 8   | 10  | 30    |
| Rare      | 12  | 15  | 90    |
| Epic      | 16  | 20  | 180   |
| Legendary | 24  | 30  | 360   |

## Effects

| Tier      | Kind     | Name            | Effect                                       | Cooldown |
| :-------- | :------- | :-------------- | :------------------------------------------- | -------- |
| C / R / E | Passive  | Spiked Knuckles | Unarmed attacks apply 1 Bleed                | —        |
| Legendary | Passive  | Tork's Spikes   | Unarmed attacks apply 2 Bleed (+1 over the base tiers) | — |
| Legendary | Mainhand | One             | 10 + STR/2 damage, unarmed                   | 2 turns  |
| Legendary | Offhand  | Two             | 10 + STR/2 damage, unarmed                   | 2 turns  |

**Unarmed attacks** are the `AttackData` resources with the new `unarmed` flag set:
- the empty-hand Punch (`equipment/weapons/unarmed_strike.tres`)
- Plate's Sucker Punch (`attacks/sucker_punch.tres`)
- Scale's Sucker Punch and South Paw (`attacks/scale_sucker_punch.tres`, `attacks/south_paw.tres`)
- Tork's One and Two

Since Plate and Scale gauntlets share the hands slot with these, today their attacks can only bleed if something else grants an `UnarmedHitRider`.

## Implementation

- **`AttackData.unarmed`** (bool, default false) is an authored flag. It replaces checking for the `Player._UNARMED` resource identity, so any future attack can opt in.
- **`UnarmedHitRider`** (`scripts/unarmed_hit_rider.gd`, `effect: Effect`) has the usual collection chain: `ItemInstance.unarmed_hit_effects()` → `Player.unarmed_hit_effects()`.
- **Hook:** `Game._on_player_attack_hit` builds the hit's effect list once: the attack's own effects, plus the riders' effects when the attack is `unarmed`. That list goes to `Hit.resolve` for each target.
  - The extra Bleed is HP-gated (`apply_bleed` has `requires_hp_loss`).
  - A crit doubles its stacks.
  - A miss applies nothing.
- **C / R / E** bake `riders/sets/spiked/spiked_knuckles.tres` (→ `effects/apply_bleed.tres`).
- **Legendary** bakes three riders:
  - `riders/sets/spiked/tork_bleed.tres` (`UnarmedHitRider` → `effects/apply_bleed_2.tres`)
  - `riders/sets/spiked/tork_one.tres` (`MainhandAttackRider` → `attacks/tork_one.tres`)
  - `riders/sets/spiked/tork_two.tres` (`OffhandAttackRider` → `attacks/tork_two.tres`)

  Both attacks use the new `effects/damage_10_plus_half_str.tres` (`10 + strength / 2`).
- Paper-doll art is the plate `arms_left.png` / `arms_right.png`.
- See [[design.md]]: Unarmed attacks are an authored flag.

## Open Questions

- **Legibility:** the attack tooltip and preview don't show the rider Bleed on Punch, One, Two and the others. This ties into the player-legibility priority.
- **Weapon context on granted attacks:** a mainhand-granted unarmed attack (One, Scale's Sucker Punch) resolves through the equipped main weapon's context. A weapon `StackBonusRider` therefore adds Bleed stacks to it. This already happens for every granted attack.
- **Placeholders:** the passive names (Spiked Knuckles, Tork's Spikes) and the prices, which copy Plate's gauntlets. The notes only named the Hands of Tork and the One / Two attacks.
- **Sprites:** there is no spiked art yet.
