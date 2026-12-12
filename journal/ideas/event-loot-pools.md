# Event Loot Pools — Act × Tier Reward Tables

**Added:** 2026-12-07
**Summary:** Weighted loot-pool resources keyed by act and difficulty tier, so events get random but controlled rewards. Events already carry `loot` metadata as a placeholder.

## Notes
Events need rewards that are random but controlled by difficulty, instead of fixed `rewards` dicts. A harder fight (like the Hulking Skele, "Act 1 high tier") should draw from a better pool than a trash fight.

Placeholder in place now: combat event JSON carries `"loot": {"act": 1, "tier": "high"}`. Nothing reads it yet. The fixed `rewards` (XP/gold) still pay out through `game._apply_rewards`. The real system should read `loot` and replace or augment `rewards`.

Open questions:
- **Shape:** a `LootPoolData` resource (weighted entries + gold/XP ranges + roll count) per act × tier (`act1_low/mid/high`, …)?
- **Contents:** equipment (`Inventory.add_to_bag`, respecting `max_bag_size`), consumables, tomes, gold/XP ranges. Blessings probably stay authored, not rolled.
- **Delivery:** auto-grant with combat log lines vs. a pick-1-of-N reward screen. The pool data should support both.
- **LCK hook:** loot quality (rarity rolls) is the deferred half of [[ideas/luck-crit-loot-quality]].
- **Event gating:** combat events in `resources/events/combat/` currently enter every floor's random rotation. Act/tier metadata could also drive which events a floor can pick.

## Shipped
- 2026-12-07: `loot` metadata on `resources/events/combat/hulking_skele.json` (first consumer-to-be). See [[daily/2026-12-07]].
- 2026-12-12: the system. See [[design.md]] (Event loot comes from LootPoolData and a spoils screen) and [[daily/2026-12-12]].
  - **Data and rolling:** `LootPoolData` + `LootEntry` resources, and `LootGenerator`, which handles the rarity roll, the armor tier-variant swap, and the Rare→Legendary affix ladder over tags and riders. `TagData` gains `rarity` + `weapon_only`, and `RiderData` gains `weapon_only`.
  - **Game flow:** the `game.gd` rewards split is `_resolve_rewards` / `_grant_rewards` / `_continue_after_rewards`.
  - **Spoils screen:** the `RewardPanel` has icon buttons, hover detail, claim, take-all, drop-from-bag, and loses unclaimed items on Continue.
  - **Content:** four Act 1 pools (`resources/loot_pools/act1_low|mid|high|boss.tres`). Every combat and boss event moved off fixed XP/gold onto a pool, and the `loot` placeholder was removed.
  - **Answers to the open questions:**
    - Delivery is a spoils screen, and blessings stay authored.
    - Pools are one optional `loot_pool` key in any rewards dict, with fixed values added on top.
    - LCK is plumbed into `roll_rarity(rng, _luck)` but unused.

- 2026-12-12 (later): spell rarity and shops.
  - `SpellData.rarity`, with tomes deriving their rarity from their spell.
  - `LootEntry.kind = RANDOM_TOME`: the rarity roll picks the tome tier, with a fallback to the nearest tier.
  - `LootPoolData.unique_items`.
  - `ShopData.stock_pool`, rolled per visit. Shops now deal in `ItemInstance`s with rarity-colored rows and detail.
  - Content: random-tome rows in the mid, high and boss pools, and the `shop_pete_rolled` pool on Pete's Wares.
  - See [[design.md]] (Spell rarity lives on SpellData).

## Remaining
- What spell rarity does to mana cost and efficiency, which waits on the spell brainstorm. Author `rarity` on the existing spells once that's decided.
- More tomes. Only Tome of Mending exists, so random-tome rolls always give it.
- Rarity-aware shop pricing, so rolled Rare and higher items cost more.
- Decide whether rolled shop stock should persist per shop node or across save/load.
- Playtest and tune the pool odds, gold ranges and item counts.
- **Non-weapon affix content.** Only Radiant can roll onto armor or rings, so most rolled armor and rings carry one affix or none.
- Decide whether `AFFIX_FLOOR` should drop to Uncommon (Whetted is the only Uncommon rider and never rolls today).
- Wire the LCK loot-quality math ([[ideas/luck-crit-loot-quality]]).
- **Content-editor picker.** `loot_pool` is a plain text field on the combat form. Skill-check and dialogue forms don't expose it yet, though the game reads it there.
- Act/tier gating of which events a floor can pick, still open from the notes above.
- Icons. Only the battle axe has an `icon.png`; everything else falls back to its sprite frame, paper doll, or name.
