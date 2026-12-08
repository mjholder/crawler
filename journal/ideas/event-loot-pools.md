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

## Remaining
- Design and build the pool resource, the roll, and delivery
- Read `loot` in `CombatEvent._on_setup` / `game._apply_rewards`
- Author pools for Act 1 low/mid/high
