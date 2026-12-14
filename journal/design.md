# Design Decisions

A log of significant design and architectural decisions, and the reasoning behind them.
Cross-reference daily logs with `See [[design.md]] — [[daily/YYYY-MM-DD]]` when a decision is made.

---

## Template entry

**Decision:** [What was decided]
**Date:** YYYY-MM-DD
**Daily:** [[daily/YYYY-MM-DD]]
**Context:** [What problem or question prompted this]
**Alternatives considered:** [What else was on the table]
**Rationale:** [Why this option]
**Trade-offs / risks:** [What this choice costs or risks]

---

<!-- Add entries below, newest first -->

## Alchemy: brewed potions and poisons; consumables become multi-use ItemInstances

**Decision:**
- **Data.** `AlchemyEffectData` is one alchemical property (polarity, `base_quality`, `base_uses`, effects). `IngredientData` (≤3 effects, `splash_catalyst`, `max_stack`) and `ApparatusData` (MUDDLER / DISTILLER, `quality`) extend `EquipmentData`. `ConsumableData` drops `target_mode`/`effects` for `delivery` (DRINK / COAT / SPLASH) + `alchemy_effects`.
- **Rules (`Alchemy`, pure static).** Up to 3 slots of distinct ingredient types. Every effect shared by ≥2 slotted ingredients goes in (3-of-a-kind = 2). All POSITIVE → DRINK, all NEGATIVE → COAT, NEGATIVE + Flash Powder → SPLASH. Mixed polarity, or a catalyst with a POSITIVE effect, blocks the Brew button with a warning (no ingredients lost). Every slotted ingredient is consumed.
- **Numbers.** Quality IS the magnitude: `floor(base_quality × muddler × (1 + LCK/200))`. Uses: `floor(base_uses × distiller × (1 + LCK/400))`, lowest across effects, no distiller = 0.5. Both min 1, and every number quality drives floors. Value: `floor(Σ ingredient prices × (muddler + distiller)/2)`, then the shop's normal multiplier. Authored ("premade") consumables are computed at Good/Good and LCK 50.
- **Quality reaches effects through `QualityEffect`,** a runtime wrapper that adds `quality` to the context. `StatExprEval` gains a `quality` variable, and `StatusEffect.stacks_from_quality` reads it for stacks. `Hit` looks through the wrapper for the `requires_hp_loss` gate.
- **The belt holds `ItemInstance`s.** `ItemInstance` carries `uses_remaining`/`max_uses`, `brewed_effects`, `custom_name`, `brewed_price`, an ingredient stack's `count`, and a weapon's `coat_effects`/`coat_hits`, and saves them all. The belt signal and base getters stay base-typed for back-compat (`get_consumable_instance_at` for the rest).
- **Using.** One use per belt item per player turn in combat (`used_this_turn`, reset at turn start and on event exit); unlimited outside combat; still never ends the turn. COAT and SPLASH are combat-only, and a use with no valid target spends nothing.
- **Coats.** The player picks the hand when both hold a weapon; unarmed attacks never carry a coat. A coat lasts `1 + Σ CoatHitsRider` attacks, applies to every target the swing lands on (not Blind-missed, not dodged), and spends one charge only if it landed on at least one target. It shares the attack's crit roll. A new coat replaces the old; coats persist between fights.
- **Brewing site.** Clicking a Muddler in the bag at a world-map rest or in the end-of-act town opens `AlchemyPanel`. The town event now sets `allows_inventory` (so gear can be swapped in town too). Ingredients stack in the bag, overflowing to new slots.
**Date:** 2026-12-13
**Daily:** [[daily/2026-12-13]]
**Context:** [[raw/alchemy-idea]]: a brewing mechanic for potions and poisons that also overhauls consumables. A little alchemy loot should go a long way (multi-use bottles, stacking ingredients), apparatus quality and LCK should drive strength, and poisons should be applied to weapons in battle.
**Alternatives considered:**
- (a) Quality as a unitless multiplier on authored numbers. Rejected: quality-as-magnitude reads directly in the UI ("Healing 31").
- (b) A separate ingredient pouch, or ingredients as one-per-slot bag items. Rejected for per-type stacks in the bag.
- (c) Apparatus as equip slots or a run upgrade. Rejected: they're owned bag items, and the panel picks among them.
- (d) Coat for N turns or the whole fight. Rejected for N hits.
- (e) An Alchemy town service button. Rejected for unlocking the town inventory.
- (f) Changing the belt signal to instances. Kept base-typed instead, mirroring `get_equipped` / `get_equipped_instance`, so callers migrated one at a time.
**Rationale:** Routing quality through the context keeps alchemy on the unified Effect pipeline. Any authored effect becomes brewable by reading `quality`, with no per-effect alchemy code. Holding uses, coats and stacks on `ItemInstance` reuses the runtime-state layer that already survives saves, equip moves and shops.
**Trade-offs / risks:**
- This supersedes the single-use semantics of "Consumable belt: single-use items dispatched outside the action registry" (below).
- Brewed payloads are snapshots: rebalancing an `AlchemyEffectData` doesn't reach bottles already in a save.
- With `base_uses = 1`, only Exquisite/Master Distillers add a second use; the real ingredient/effect table still has to be authored.
- Selling an ingredient stack sells the whole stack.

---

## Spell rarity lives on SpellData; loot and shops roll tomes by it

**Decision:**
- **Rarity source.** `SpellData.rarity` is the single source of truth for a spell's tier. `TomeData.item_rarity()` returns its spell's rarity, and `ItemInstance.wrap()` seeds an instance's rarity from `EquipmentData.item_rarity()` (which is `base_rarity` for everything else). So a tome is colored, displayed and saved at its spell's tier.
- **Random tomes in loot.** `LootEntry` gains `kind` (`ITEM` / `RANDOM_TOME`). For a random-tome row, the pool's rarity roll chooses *which* tome drops: `LootGenerator` buckets `resources/tomes/` by spell rarity. If a tier has no tomes, it steps down to the nearest lower tier, then up.
- **Rolled shop stock.** `ShopData.stock_pool` (an optional `LootPoolData`) is rolled by `game.gd` on each visit and passed as `rolled_stock` on top of the fixed `stock`. `LootPoolData.unique_items` stops duplicate bases in one roll.
- **Shops deal in `ItemInstance`s end to end:** `ShopEvent._stock`, `ShopPanel`, the GUI relays, buy via `add_instance_to_bag`, and sell via a new `Inventory.remove_instance_from_bag`. Rolled rarity and affixes survive buying and selling, and the rows and detail are rarity-colored.
**Date:** 2026-12-12
**Daily:** [[daily/2026-12-12]]
**Context:** Spells will get rarity tiers: pricier and more efficient, though the exact curve is still being brainstormed. Loot and shop tables have to respect spell rarity. Shops were fixed lists of bare `EquipmentData`, so they couldn't carry rolled rarity or affixes at all.
**Alternatives considered:**
- (a) Author rarity on each tome. That duplicates the spell's tier and can drift.
- (b) Named tome entries only, with odds from weights. This doesn't scale as the spell library grows, and ignores the rarity roll.
- (c) Tiered spell versions, like armor variants. Deferred until the spell design settles.
- (d) Per-rarity price multipliers. Not chosen this pass.
**Rationale:**
- **One source of truth.** Rarity on the spell also covers innate and class-granted spells, which never pass through a tome.
- **Random-tome rows** let a pool say "a spell of about this tier" without naming one. New tomes join pools automatically.
- **Shops reuse `LootPoolData`,** so one table format drives both drops and stock.
- **Instance-based shops** also fix a latent bug: selling removed the *first* bag item with the same base, so a smithed or rolled copy could vanish instead of the one clicked. The handler also paid before removing, even when the removal was refused.
**Trade-offs / risks:**
- **Metadata only.** Spell rarity doesn't yet change cost or power.
- **Thin library.** There is only one tome (Mending, Common), so every random-tome roll yields it for now.
- **Prices ignore rarity.** A rolled Rare weapon costs the same as a Common one, though armor variants carry their own prices.
- **Unsaved stock.** Rolled stock rerolls on every visit, including after save/load.
- **Folder-scan pool.** Random tomes come from a folder scan (`resources/tomes/`), so every tome there is eligible.

## Event loot comes from LootPoolData and a spoils screen

**Decision:** Events reference a reusable `LootPoolData` from their rewards dict (`"loot_pool": "res://resources/loot_pools/…tres"`). A pool holds a set `experience`, a `gold_min`/`gold_max` range, an `item_count_min`/`item_count_max` range, weighted `entries` (`LootEntry`: `item` + `weight`) and `rarity_weights`. `LootGenerator` (it owns a `RiderPool` and scans `resources/tags/`) rolls the pool into `ItemInstance`s:
- **Rarity:** rolled per item, with the base's `base_rarity` as a floor.
- **Armor variants:** armor authored as `_common` / `_rare` / `_epic` / `_legendary` siblings is swapped for the rolled tier's variant.
- **Affix ladder:** one tag-or-rider per tier from `AFFIX_FLOOR` (Rare) up to the item's rarity, so a Legendary carries a Rare, an Epic and a Legendary affix. Each rung draws from that tier's combined `TagData` + `RiderData` pool. It skips `weapon_only` affixes on non-weapons and anything already on the item. Empty rungs are skipped.
- **Consumables and tomes** never roll quality.

`game.gd` splits the old `_apply_rewards` in two:
- `_resolve_rewards` rolls the pool, adds any fixed `experience`/`gold`, applies `gold_reward_multiplier`, and folds fixed `tomes` into the item list.
- `_grant_rewards` pays XP, gold and blessings immediately.

Items go to a new code-built `RewardPanel`, which shows icon buttons with hover detail. Click claims an item into the bag, **Take all** claims until the bag is full, and **Drop** discards a bag item (bypassing the dungeon lock). **Continue** asks for confirmation if items remain, and anything unclaimed is lost. The rest of `_on_event_complete` (VICTORY, save, level-up, next event) now runs in `_continue_after_rewards()`, so the save never captures a half-claimed screen.
**Date:** 2026-12-12
**Daily:** [[daily/2026-12-12]]
**Context:** Fixed `rewards` dicts gave identical payouts every time, and the `"loot": {act, tier}` placeholder on combat events was never read ([[ideas/event-loot-pools]]). Rolled drops are also the missing consumer for rarity, tags and riders ([[ideas/equipment-tags-and-riders]]).
**Alternatives considered:**
- (a) Replace the rewards dict with the pool outright. That would break dialogue nodes and skill checks that pay fixed XP/gold, so instead pools are one optional key and fixed values add on top.
- (b) Auto-grant items with a log line. The user wanted to see and choose the drops, and to drop bag items to make room.
- (c) Exactly one affix at the rolled tier. The user wanted a ladder of one per tier.
- (d) Keep common stats on a rolled Epic armor piece. That would undercut the authored tier variants, so they are swapped in instead.
**Rationale:**
- **Pools are data.** Tuning act × tier rewards happens in `.tres` with no code, and every rewards dict (combat, skill-check, dialogue node) can point at one.
- **The affix ladder** makes each rarity step visibly richer, and it reuses the existing pool-metadata `rarity` on riders, now also on tags.
- **`weapon_only`** stops riders that act on the item's own attacks from landing inert on armor or rings.
- **The spoils screen** turns the bag limit into a decision instead of a silent loss.
**Trade-offs / risks:**
- **Few non-weapon affixes.** Only Radiant is eligible for armor and rings, so a rolled Legendary chest usually carries a single affix. This needs content.
- **Whetted** (an Uncommon rider) never rolls from loot while `AFFIX_FLOOR` is Rare.
- **LCK is a hook only.** `roll_rarity(rng, _luck)` ignores luck ([[ideas/luck-crit-loot-quality]]).
- **No mid-screen save.** Quitting while the spoils screen is up replays nothing, so the loot is simply gone.
- **Shared pool XP.** All events on a pool share its XP, so Skele Trickle went from 30 to 25 XP when it moved onto `act1_low`.
- **Variant swap is by filename.** The swap relies on the `_<rarity>.tres` filename convention.

## Unarmed attacks are an authored flag

**Decision:** `AttackData` gains `unarmed: bool` (default false). It's set on the empty-hand Punch, Plate's Sucker Punch, Scale's Sucker Punch and South Paw, and the Hands of Tork's One/Two. The new `UnarmedHitRider` (`effect: Effect`) adds its effect to every unarmed attack the wearer makes. `Game._on_player_attack_hit` builds the effect list once: the attack's effects, plus `Player.unarmed_hit_effects()` when the attack is unarmed. That list goes to `Hit.resolve` for each target.
**Date:** 2026-12-11
**Daily:** [[daily/2026-12-11]]
**Context:** The Spiked Gauntlets ([[armor-sets/spiked-gauntlets]]) say "unarmed attacks apply +1 Bleed". Until now the code only recognised the empty-hand Punch, by resource identity (`Player._UNARMED`), and the gauntlet-granted punches had no shared marker.
**Alternatives considered:** (a) Check `attack_data == _UNARMED`. That misses Tork's One/Two and the other gauntlet punches. (b) Apply the effect from a `player_attack_hit` bus subscription. That runs outside `Hit.resolve`, so no HP-gating, no crit doubling and no per-target miss handling. (c) A general attack-tag system. More than this needs.
**Rationale:** An authored flag lets any attack opt in from the content editor. Resolving the rider effects inside the same `Hit.resolve` call means the rider Bleed behaves exactly like a weapon's own Bleed (requires blood, doubles on a crit, skipped on a miss).
**Trade-offs / risks:** The flag is per-attack, so new gauntlet attacks must remember to set it. The tooltip and attack preview don't show rider effects yet. A mainhand-granted unarmed attack uses the main weapon's context, so that weapon's `StackBonusRider` adds stacks to the rider Bleed too.

## Armor wears down each time it breaks

**Decision:** Whenever a combatant's armor buffer goes from >0 to 0 in `_apply_defense`, max armor drops by 2 for the rest of the event. Player: each point goes to a random equipped armor-slot piece (HANDS/FEET/LEGS/TORSO/HEAD) that still has ≥2 DEF, so a piece never drops below 1. Wear is tracked per `ItemInstance` in `Player._armor_wear` and cleared in `reset_combat_state()` (on event exit). Enemy: its DEF counts as one piece (−2 per break, floor 1), and the wear is freed along with the enemy. Wear lowers `max_armor` right away and is subtracted in `refresh_armor()`. It does **not** lower the DEF stat, so the stat panel and DEF-scaled expressions don't change. New `armor_worn(lost)` signal on both, logged by `game.gd`.
**Date:** 2026-12-10
**Daily:** [[daily/2026-12-10]]
**Context:** Refilling the buffer to full every round (see "DEF is a refreshing per-round armor buffer" below) makes high-DEF builds stagnant. The same buffer soaks the same damage every round, and a long fight feels the same as a short one.
**Alternatives considered:** (a) Wear the DEF stat itself. That would also nerf DEF-scaled attacks and change the stat panel mid-fight. (b) Include offhand/rings in the pool of pieces. The user chose armor slots only.
**Rationale:** Breaking the buffer now has a lasting payoff, so sustained pressure erodes even heavy armor, and long fights escalate. Spreading wear over pieces keeps a hook open for future per-piece display or repair effects.
**Trade-offs / risks:** Big single hits that overflow the buffer and many small hits that just empty it wear the same amount. Brace/Bolster inflate the buffer, which makes a break less likely but doesn't add to what can wear. Gear swapped mid-event keeps its wear on the old instance (ignored while unequipped, cleared at event end). Wear isn't shown per piece yet. The only feedback is the shrinking bar and the log line.

## Reinforcements wait for the fallen enemy's death animation

**Decision:** Reverses the "spawn synchronously" part of "Reinforcements are a per-wave cap with a reserve" below. `CombatEvent._spawn_reinforcement` claims the next reserve scene immediately, bumps `_pending_reinforcements`, awaits the corpse's `death_finished`, hides it, and only then spawns the newcomer into its slot. `_on_enemy_died` won't clear the wave while any reinforcement is pending. `game._on_combat_reinforcement_arrived` now re-grants control through the same `_regrant_control_after_spawn()` helper as `_on_combat_wave_started`, skipped while `player.is_action_resolving()`.
**Date:** 2026-12-10
**Daily:** [[daily/2026-12-10]]
**Context:** In Rats and Skele Trickle the replacement popped in on top of a corpse that was still playing its death animation, which read badly.
**Alternatives considered:** (a) Keep the synchronous spawn but hide the newcomer until the animation ends. It would be targetable while invisible. (b) Pop from `_reserve` only after the animation. Two deaths in one hit (AoE) with one rat left in reserve would then see an empty reserve plus all-dead enemies and clear the wave early.
**Rationale:** The objection to waiting was the locked action bar when the target list is briefly empty (Skele Trickle has `max_active: 1`). The wave-start path already solved that by re-granting control on arrival, so reinforcements reuse it. Claiming the scene up front plus the pending counter keeps the wave-clear check correct.
**Trade-offs / risks:** During the animation the player can have no living target. With only one active enemy, the bar stays locked (including End Turn) until the newcomer arrives. A newcomer arriving after the enemy-turn snapshot no longer acts that round. Before, a kill during the player turn meant it always acted. A reinforcement that lands while the player is mid-targeting isn't added to the open candidate list until the next targeting.

## Ally-caused lose-turn beats are gated on their cause, with a fallback move

**Decision:** `EnemyMoveData` gains `condition` (`ALWAYS` / `ALLY_ALIVE` / `STRUCK_BY_ALLY`), `condition_ally_tag` and `fallback_move`. `Enemy.peek_next_move` swaps in the fallback when the condition fails, and the pattern cursor advances as normal. `STRUCK_BY_ALLY` reads `Enemy._struck_by`. `game._resolve_friendly_fire` fills it through `note_struck_by` when a hit isn't dodged. The set clears whenever the enemy acts or is stunned. `ALLY_ALIVE` uses an `Enemy.find_ally` Callable that `CombatEvent.add_enemy` wires to `find_enemy_by_tag`. Three Skeles: Boney's Dazed needs Joe's hit (falls back to Poke), Greg's Spinning needs Boney's Wide Slap (falls back to Slap), and Joe's Ducking needs Boney alive (falls back to Bop).
**Date:** 2026-12-09
**Daily:** [[daily/2026-12-09]]
**Context:** The scripted lose-turn beats (see "Enemy moves can be multi-part and target allies by tag" below) played even when their cause hadn't happened. Boney still got dazed after Joe died, after the player stunned Joe, or after Boney dodged the uppercut. Greg still spun with Boney dead, and Joe still ducked a dead Boney.
**Alternatives considered:** (a) Switch to stun from friendly fire. This was rejected earlier because it drifts from the authored table. (b) Gate every beat on "the ally is alive". That's simpler, but it misses a stunned attacker or a dodged hit.
**Rationale:** The table still plays exactly as written when everyone is standing and hits land. The beat only happens when the thing that causes it actually happened. "Struck since I last acted" covers both timings: Joe hits Boney earlier in the same round, and Boney hits Greg at the end of the previous round. The fallback keeps the pattern cursor in lockstep with the other skeles.
**Trade-offs / risks:** The fallback is one fixed move per beat resource. A beat that needs different fallbacks at different pattern positions would need separate resources. A hit fully soaked by armor still counts as struck (intended, since the slapstick still lands). `find_ally` is unset outside `CombatEvent`, so `ALLY_ALIVE` fails there and the fallback plays.

## World map node types are rolled per run from slot placeholders

**Decision:** Act maps stay hand-authored for positions and connections. Middle-row nodes become `MapSlotNode` placeholders with weights for dungeon, rest and shop, plus `floor_tags`. `WorldMap.generate(seed)` swaps each slot for a concrete node with the same name, then resolves every dungeon's floor. The run rolls a `run_seed`, and each act's map uses `hash([run_seed, current_act])`. The seed is saved in `RunSaveData` (now `VERSION = 3`). Continue re-instantiates the act map and regenerates it before applying node states.
**Date:** 2026-12-09
**Daily:** [[daily/2026-12-09]]
**Context:** Every run had the same node types, and two dungeons were pinned to fixed floors. Floors were rolled once in `WorldMap._ready()`, so a second run in the same session repeated the first run's dungeons. A new run after reaching act 2 also kept the act 2 map. Continue re-rolled dungeon contents.
**Alternatives considered:** (a) Fully procedural layout (rows, branching, computed positions). Deferred: it's bigger, and the map art and placement are still hand-tuned. (b) Only re-roll floors per run. That doesn't vary the route.
**Rationale:** Swapping in nodes with the same name keeps every `NodePath` working (`connected_nodes`, `initial_nodes`, saved states), so the save format only gains the seed. The map is regenerated from the seed rather than serialized, which keeps saves small. `FloorEventPool` sorts its lists so the same seed gives the same content regardless of `DirAccess` order.
**Trade-offs / risks:** Changing content files (adding a floor or event) between save and Continue changes what a seed generates. Node states are still restored by name, and pending dungeon configs are saved verbatim, so a run in progress isn't broken. Placement has one rule: a rest or shop never directly follows another of the same type. Act 1 and act 2 share the same slot weights.

## Enemy moves can be multi-part and target allies by tag

**Decision:** `EnemyMoveData` gains `follow_ups` (further `EnemyMoveData` parts resolved in order on the same turn), an `ALLY` target value with an `ally_tag`, and `animates`. `Enemy` gains `ally_tag` and `unique_name`. `EnemyPatternData` gains `loop_start`. `game._on_enemy_move_performed` resolves each part through `_resolve_enemy_move_part`. An `ALLY` part looks its target up with `CombatEvent.find_enemy_by_tag`. A dead or absent ally skips only that part.
**Date:** 2026-12-09
**Daily:** [[daily/2026-12-09]]
**Context:** In the Three Skeles encounter ([[raw/three-skeles-event]]), named skeles hit each other in scripted two-part moves, such as "Hellsweep the player, Uppercut Boney". The table also loops back to turn 3, not turn 1.
**Alternatives considered:** (a) A new `EnemyMovePart` resource class. That's cleaner in theory, but it adds another schema class and editor surface. (b) Targeting by slot index. That breaks when reinforcements or deaths shuffle slots. (c) Lose turns caused by stun from friendly fire. It reads more naturally, but it drifts from the authored table (Greg's Spin Kick lands before Joe acts) and does nothing when the attacker is dead.
**Rationale:** Reusing `EnemyMoveData` for parts means the existing schema, editor, `Hit.resolve` and spell-absorb paths all apply per part with no new class. Tags survive slot changes, and `unique_name` keeps "Greg" from reading "Greg 1". Lose turns are scripted `animates = false` steps, so the fight plays exactly as written.
**Trade-offs / risks:** Pattern-level fields on a follow-up (`interruptible`, nested `follow_ups`) are silently ignored. The fight exposed a latent hang: `Enemy.take_turn` returns early for a dead enemy without ending its turn. `CombatEvent._run_next_enemy_turn` now skips enemies that died earlier in the round. Friendly fire respects the target's armor, so Boney's 15 DEF soaks Joe's 5-damage Uppercut entirely unless the player has stripped it that round.

## Friendly fire doesn't fire the player's bus triggers

**Decision:** While an `ALLY` part resolves, `game._friendly_fire` is set. The enemy `damaged`/`died` handlers still update the HP bar, floating number and combat log. They skip the `enemy_damaged`/`enemy_died` bus emits and `mana_on_kill`.
**Date:** 2026-12-09
**Daily:** [[daily/2026-12-09]]
**Context:** On-damage and on-kill blessings, procs and mana-on-kill assume the player caused the hit.
**Alternatives considered:** (a) Treat friendly fire as normal, so the player profits from the chaos. (b) A damage-source field threaded through `take_damage`.
**Rationale:** A flag scoped to the synchronous `Hit.resolve` call is the smallest change. Deaths inside `take_damage` emit `died` synchronously, so the flag covers them.
**Trade-offs / risks:** A status applied by friendly fire that later ticks a DoT would not be flagged. No current friendly-fire move applies a status.

## Blind is a miss_chance status rolled before dodge

**Decision:** `StatusData.miss_chance` (0–1). `Combatant.get_miss_chance()` takes the highest active value, and `roll_miss()` rolls it. `game._on_player_attack_hit` rolls the miss per enemy target before `Hit.resolve`, so the target's dodge check (inside `take_damage`) never runs and its dodge streak doesn't decay. The miss logs "You miss X!". `statuses/blind.tres` is duration 1 with `miss_chance` 0.5. The player ticks statuses at end of turn, so it covers exactly the next player turn.
**Date:** 2026-12-09
**Daily:** [[daily/2026-12-09]]
**Context:** Boney's Poke applies Blind. The design calls for a 50% player miss chance rolled before the enemy's dodge. [[ideas/consecutive-attack-dodge-decay]] already anticipated that a blind miss must not decay dodge.
**Alternatives considered:** An LCK debuff, which needed no code but isn't Blind. A miss check inside `take_damage`, which would couple an attacker-side debuff to the defender.
**Rationale:** The miss belongs to the attacker, so it lives in the attacker's effect loop.
**Trade-offs / risks:** Only weapon attacks can miss; spells and powers always land. Enemies holding Blind are unaffected for now. The enemy move path doesn't roll it.

## Enemy Bolster is a turn-start-expiring armor status

**Decision:** The Lesser Skeleton's Bolster uses `BolsterEffect` with a new `statuses/bolster.tres`: `armor_refresh_add` 1 per stack, `duration` 1, and `expires_on_turn_start = true`. A cast on the enemy's turn adds 10 armor right away. The next round's `refresh_armor` then includes the +10, so the player faces 20 armor for one turn. The status drops at the start of the skeleton's next turn.
**Date:** 2026-12-08
**Daily:** [[daily/2026-12-08]]
**Context:** The Skele Trickle encounter wants a "Bolster 10" beat in the enemy's loop. Enemy armor refills at round start, so a plain `BraceEffect` is gone before the player swings. Enemies also tick statuses at the **end** of their own turn (`Enemy._process` → `_tick_statuses`), so Scale's `adaptive_scales` status (duration 1, normal tick) would expire before the refresh that reads it.
**Alternatives considered:** (a) Reuse `adaptive_scales` with duration 2. It works, but the enemy would show a Scale-set status name. (b) A DEF `BuffEffect` like Skeleton Guard. That also raises everything that scales with DEF. (c) Fortify. That lasts until used up, but the beat should be one round only.
**Rationale:** It needs no code. The existing `expires_on_turn_start` path (Parry, Slugger) already counts down at the bearer's turn start, which is exactly the window "through the player's next turn" needs.
**Trade-offs / risks:** The bolster status reuses the Adaptive Scales icon region on the status sheet until it gets its own. Re-applying an `expires_on_turn_start` status replaces it instead of stacking. That doesn't matter here, since the status expires before the next cast.

## Fortify is a status whose stacks are a lasting armor pool, separate from Bolster

**Decision:** New `StatusData.fortifies` flag. A fortifying status's **stacks are the armor pool**. `Combatant._absorb_fortify` drains it point for point inside `_apply_defense` (Player and Enemy), after the round armor buffer and before HP, and removes the status when it hits 0. `refresh_armor` doesn't touch it. Pierce goes past it like any armor. Authored as `statuses/fortify.tres` (`duration -1`, COMBAT persistence) + `apply_fortify_25.tres`.
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** The Hulking Skele's "bolster for 25" after a broken wind-up should stay until used up. The existing `BolsterEffect` (Scale's Adaptive Scales) is a round armor bump that's gone after one round.
**Alternatives considered:** (a) Enemy temp HP, mirroring `Player.temp_hp`. It works, but it's an HP layer that pierce doesn't bypass, and the encounter wanted armor. (b) Extend `BolsterEffect` to last. That would change Scale's tuned, one-round behavior. (c) A separate `fortify` float on each combatant. It would need its own UI, save state and clear-on-combat-end, all of which a status already gets.
**Rationale:** As a status, it gets the icon and stack count (the remaining armor), the tooltip, apply-adds-stacks, crit-doubles-stacks and end-of-combat clearing for free, and it works for the player and enemies with no extra wiring. Soaking after the round buffer means the round's own armor is spent first, so the lasting pool lasts as long as possible.
**Trade-offs / risks:** Bolster and Fortify are now two "extra armor" ideas. This is on purpose for now and may be unified later. A crit on a self-Fortify doubles the pool (25 → 50) under the crit-doubles-stacks rule. Fortify doesn't appear on the armor bar, only as the status icon.

## Reinforcements are a per-wave cap with a reserve

**Decision:** A wave can set `"max_active": N`. `CombatEvent` expands the wave's entries into an ordered spawn list, spawns the first N and holds the rest in `_reserve`. When an enemy dies and the reserve isn't empty, the next one spawns **synchronously** into the dead enemy's slot. `enemy_added` now carries `(enemy, slot, slot_count)` so `game.gd` positions by slot, not by `_enemies.size()`. Replaced corpses stay in `_enemies` and are hidden (not freed) when their death animation ends. The wave clears when everything is dead and the reserve is empty.
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** The Rats encounter: 6 rats, 3 on the field, each death immediately replaced. That's a stream of enemies, not a sequence of waves.
**Alternatives considered:** (a) Six one-rat waves. Waves only start when everything is dead, and `combat_wave_started` would fire six times. (b) Spawn after the death animation. The player's target list would briefly be empty, and `_on_player_action_resolved` bails in that window and leaves the action bar locked. (c) Free corpses on replacement. A multi-hit or AoE action can still hold a reference to the corpse, and freed nodes error on access.
**Rationale:** One wave key covers it and stays data-driven. Spawning synchronously means there's always a live target. Keeping slots explicit lets a newcomer take the dead enemy's place instead of drifting right.
**Trade-offs / risks:** Corpses build up in `_enemies` until the next wave (cheap, and every reader already filters `is_dead`). A reinforcement that arrives during the player's turn acts in that round's enemy phase; one that arrives mid enemy phase (e.g. reflect damage) waits until the next round. `combat_wave_started` doesn't fire for reinforcements.

## Enemy wind-ups are interruptible moves with a branch

**Decision:** `EnemyMoveData` gains `interruptible`, `interrupt_status` and `interrupt_moves`. After an interruptible move, any HP loss on the enemy before its next action (direct hits, DoT ticks, turn-start burn; armor/Fortify soak doesn't count) applies `interrupt_status` to itself (stun) and queues `interrupt_moves`. `peek_next_move` shows the branch, and the pattern restarts at move 0 after it. The interrupt resolves via `call_deferred` from `take_damage` (so a DoT tick can't change the status list during `_tick_statuses`), and also directly in `take_turn` after bursts. The same session moved dodge (`_roll_dodge`, the streak and `_dodge_decay`) into `Combatant`, so enemies dodge off a new `agility` export with the player's per-round halving.
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** The Hulking Skele's cycle (punch, swipe, wind-up → slam or stunned → enrage/fortify) needs a pattern that branches on what the player did. `EnemyPatternData` was a flat loop.
**Alternatives considered:** (a) A per-enemy script override of `_perform_action`. It goes against data-driven patterns and would need a new script for every boss-like enemy. (b) A general conditional/graph pattern format. It's more than one encounter needs. (c) Only direct hits interrupt. Leaving out DoT would make poison/bleed builds unable to answer the slam.
**Rationale:** It lives on the move, so a pattern author marks the wind-up and names the follow-up in one place. The existing stun (`prevents_action`, a decaying stack) handles the skipped turn, so nothing new is needed in the turn loop. `game.gd` stays unaware of enemy types.
**Trade-offs / risks:** Branches don't nest (an interruptible move inside a branch arms a new window, but its branch replaces the queue). The HUD telegraph shows the branch move during the stunned turn, not "Stunned". Enemy dodge has the same caveat as the player's: ungated statuses on a dodged attack still land.

## Crit damage bonuses add to the multiplier and only touch damage

**Decision:** Crit damage bonuses add to `Combatant.CRIT_MULTIPLIER` (2.0): `CritDamageRider.bonus` on gear and `StatusData.crit_damage_add` (per stack) on statuses, summed by `get_crit_damage_bonus()` (Player adds its riders). Only `DamageEffect._roll_damage` reads it, and only when `crit_mult > 1`. Status stacks and buffs keep using the raw `crit_mult`. Crit procs (`CritProcRider`) fire from `Game._apply_player_crit_procs` after each player `Hit.resolve` on a living enemy, for attacks, spells and powers alike, picking one random effect per rider.
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** The Padded set adds +50% crit damage, +5% per dodge, and a random debuff on each crit.
**Alternatives considered:** (a) Pass a bigger `crit_mult` into `Hit.resolve`. It would also raise crit status stacks (2.5 × 3 poison = 7) and BuffEffect amounts, which "crit damage" doesn't promise. (b) Multiplicative bonuses (2 × 1.5 = 3×). Bigger numbers, and the per-dodge +5% would compound. (c) Crit procs as a bus signal. No other reader needs it yet, and the three crit sites already sit in `Game`.
**Rationale:** Additive bonuses read the way the notes say them ("+50%" on a 200% crit is 250%). Keeping it in the damage path means the bonus can't leak into stacks, and enemies (who have no bonus) are unaffected. Rolling the debuff where the crit is rolled keeps it per enemy, so an AOE crit on three enemies rolls three times.
**Trade-offs / risks:** Stun is in the Padded pool, so a high-LCK wearer can lock enemies often. DoT ticks and uncritted effects never trigger procs. The damage preview stays non-crit, so it doesn't show the bonus.

## Statuses can widen targeting and carry armor into the next round

**Decision:** Three `StatusData` fields, all for the Scale set. `widens_to_all_enemies` (Hyperfocus) turns the player's SINGLE_ENEMY attacks and powers into ALL_ENEMIES. The one place that decides is `Player.effective_target_mode(action)`, which `Game` targets through and `Player._do_attack` checks. `armor_refresh_add` adds armor per stack at each `refresh_armor`; the new `BolsterEffect` (a `BraceEffect` subclass) adds armor now and applies such a status with stacks = amount, so a bonus granted on the enemy's turn lasts through the next enemy round. `outgoing_add_per_stack` makes `outgoing_attack_add` scale with stacks (Enrage). Two riders come with it: `AoeAttackProcRider` (effect on the wearer per all-enemies attack) and `MainhandAttackRider` (the mainhand twin of `OffhandAttackRider`).
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** Scale's legendaries need a power that makes "this round's attacks AOE", a torso reward for AOE attacks, a dodge bonus of 5 armor that outlasts the round, and a granted main-hand attack.
**Alternatives considered:** (a) Hyperfocus as a status `Game` checks while building candidates. It would split the rule from the AOE proc, which also needs to know. (b) The dodge armor as a steady DEF buff for 2 turns plus a brace. It needs no new code, but +5 DEF also raises everything that scales with DEF and merges with other DEF buffs. (c) Enrage via `BuffEffect`'s summed steady status. `outgoing_attack_add` isn't a stat, so that path doesn't reach it.
**Rationale:** One `effective_target_mode` keeps targeting, the AOE proc and any future reader in agreement. Putting the armor bonus on a named status (Adaptive Scales) leaves DEF and other statuses alone, and the normal end-of-turn tick gives exactly the lifetime the notes ask for: the refill after the dodge includes it, then it expires at the end of that player turn. Stack-scaling as a flag keeps Blunted's refresh-not-deepen behavior.
**Trade-offs / risks:** Widening covers powers on purpose, so it stays generic if something later grants more than one power use per round. Today Hyperfocus spends the only power use, so in practice it widens the two hand attacks. The action tooltip still shows the authored target, not the widened one. Enrage applies to every `DamageEffect` roll the player makes (spells, powers, Parry counters), not only weapon attacks.

## Lifecycle bus signals carry one Dictionary payload

**Decision:** Every `game.gd` lifecycle bus signal has the same signature, `signal X(payload: Dictionary)`. Every handler is `func(payload: Dictionary)` and reads only the keys it needs. Keys are named the same way across signals: `enemy` (any enemy reference, including the `player_dodged` attacker), `amount`, `attack`, `targets`, `event`, `consumable`, `power`. Signals with nothing to report emit `{}`. The full key table is a comment above the signal declarations in `game.gd`.
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** Godot does not drop extra signal arguments. Status `subscriptions`, blessing `subscriptions` and the equipment-proc fallback connect a handler to a signal chosen by name in data, so they can't know its arity. They used zero-argument lambdas, which errored on 13 of the 17 bus signals. Vampiric Pact and Ambush tier 3 (`enemy_died`) never healed.
**Alternatives considered:** (a) Keep typed signals and adapt at connect time with `callable.unbind(arg_count)`, looking the count up from `get_signal_list()`. It fixes the error, but every payload-reading handler still has to know each signal's positional args. (b) Hand-write a handler per signal, as the equipment procs partly did. It doesn't scale with new signals.
**Rationale:** One shape means any handler fits any bus signal, so a data-driven subscriber can't get the arity wrong. Shared key names (`enemy` everywhere) let a generic handler use the payload later, such as targeting the dead enemy, without per-signal code. Adding a key to a payload never breaks existing handlers.
**Trade-offs / risks:** Payload keys aren't type-checked; a typo is a runtime null or a missing-key error, not a parse error. The key table in `game.gd` is the contract. `CombatEvent`'s own `enemy_turn_started/ended` signals and `Player`'s signals are not bus signals and keep typed args.

## Dodges are a bus event that names the attacker

**Decision:** `Game` gains a `player_dodged(attacker: Enemy)` lifecycle signal. It re-emits `Player.dodged` with `_acting_enemy`, which it records on `enemy_turn_started` and clears on `enemy_turn_ended`. `StatusData.on_dodge_effect` (Parry) is wired to it like `on_hit_effect` and hits the attacker. Equipment procs get a matching `player_dodged` branch. Wearer-side dodge reactions on armor are riders instead: `DodgeProcRider` (apply an effect to the wearer on each dodge) and `DodgeDecayRider` (soften the per-dodge chance cut, default 0.5). `BuffEffect` gains an optional `tag` so a fight-long stacking buff doesn't merge with short buffs on the same stat.
**Date:** 2026-12-07
**Daily:** [[daily/2026-12-07]]
**Context:** The Studded set's legendaries all trigger on a dodge, and Parry needs to know *who* was dodged. `Player.take_damage` doesn't know its source, and `Player.dodged` carried nothing.
**Alternatives considered:** (a) Pass the source through `take_damage`. It touches every damage path and every `DamageEffect`. (b) Have `Game._on_player_dodged` check player statuses for Parry directly. It works, but hides a reusable trigger from content. (c) Put the head/legs buffs on `proc_effects`. Armor has no `Equipment` node, so those procs never subscribe.
**Rationale:** Enemies act one at a time, so the acting enemy is the attacker. Making the dodge a bus event lets statuses, blessings and weapon procs react to it the same way they react to hits. The buff tag fixes a real merge bug: a `-1` dodge buff merging into Sidestep's 1-turn +50 would have made the +50 permanent.
**Trade-offs / risks:** `_acting_enemy` is null outside an enemy turn, so a dodge then has no attacker (the Parry handler skips it). Generic zero-argument subscription handlers (status `subscriptions`, blessings, the equipment-proc fallback) error on any bus signal with arguments, `player_dodged` included. That is an existing bug, logged for later.

## Enemy moves carry a MoveType (physical or spell)

**Decision:** A new `Enums.MoveType { PHYSICAL, SPELL }` and `EnemyMoveData.move_type` (default PHYSICAL). Defenses can key on it. The first is `SpellAbsorbRider`: in `Game._on_enemy_move_performed`, a SPELL move aimed at the player rolls `Player.roll_spell_absorb()` (rider chances add, capped at 1). On success the whole move is negated: no damage, no statuses, no `enemy_attack_hit`, so no reflect or retaliation procs. The player restores MP equal to the move's rolled `DamageEffect` damage, crit included and before armor, through `DamageEffect.roll_amount`. A companion `ManaCapacityRider` adds `spi_multiplier` to `mana_modifier` in `Player._recalculate_max_mana`.
**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** The Steelweave robe's legendary is "25% chance to absorb enemy spell attack into MP", but enemies had no notion of a spell. Every move was just a list of effects.
**Alternatives considered:** (a) A `bool is_spell` on `EnemyMoveData`. The user chose an enum so more kinds can be added later. (b) Infer "spell" from the effects. Nothing in an effect says magic. (c) Let the hit land and also grant MP. The user chose to negate it.
**Rationale:** The enum lives in `Enums` rather than on `EnemyMoveData`, so `AttackData` and `SpellData` can adopt the same type later (for example a player-side "physical resist"). Absorbing in `game.gd` keeps it next to where enemy moves are resolved, and skipping `Hit.resolve` means a status-only spell is also absorbed (for 0 MP).
**Trade-offs / risks:** No enemy casts spells yet, so the robe is inert until spell moves are authored. Patternless enemy attacks (`Enemy.attack`) are always physical. Absorb is rolled before dodge, so a dodge-heavy caster loses nothing. Spell moves can still be dodged when not absorbed.

---

## Only attacks can be dodged

**Decision:** `Player.take_damage` rolls dodge only when `is_attack` is true. DoT ticks and self-inflicted costs always land. `DamageEffect.apply` marks a hit as a non-attack when source == target, so self-costs (Overcommit, Bloodlet) are also not scaled by Vulnerable.
**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** The Quilted set gives +40 AGI, and Bloodlet's 25 HP cost was being dodged about 40% of the time. The roll ran on every `take_damage` call, so poison and bleed ticks could be "dodged" too.
**Alternatives considered:** A separate `dodgeable` parameter on `take_damage`, which would keep DoT dodges. Rejected: there's no reason to dodge poison already in your veins, and `is_attack` already separates hits from ticks for Vulnerable and the reflect bank.
**Rationale:** Dodge is AGI's answer to incoming blows. A cost you pay yourself shouldn't be avoidable, or the cost isn't a cost.
**Trade-offs / risks:** High-AGI builds lose free DoT mitigation they had by accident.

---

## Armor can grant castable spells, status stacks and spell power

**Decision:** Three additions for the Silk set's legendaries:
- **Armor-granted innate spells join the castable list.** An `InnateSpellRider` on a non-hand item (armor, ring) adds its spell to `Player.get_castable_spells()`, so every hand holding a casting focus can cast it without a prep slot. Hand items keep their hand-local registration.
- **`StatusStackRider`** (`bonus_stacks`) is wearer-scoped. `Player.get_status_stack_bonus()` sums it across all equipped items, and `StatusEffect.apply` adds it to every status the player is the source of, on enemies or on self, before the crit multiply.
- **`SpellPowerRider`** (`flat_power`) adds to the `power` in `Player.spell_context_for`, so damage spells hit harder and heals and buffs don't change.

**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** The raw Silk notes give the robe an "innate spell" (Bolster, 25 MP), the hood "+1 to status effect stacks", and the gloves "attack spells gain flat +10 damage". `InnateSpellRider` only worked from a hand, and `StackBonusRider` only reached its own item's hits.
**Alternatives considered:** (a) Register an armor spell in the mainhand row whatever is held, the way Sucker Punch always sits in the offhand row. It's always available, but it would hand a non-caster a spell row. (b) Put Bolster in the Power row with an MP cost. That blurs powers, which are cooldown-only. (c) Reuse `StackBonusRider` on armor. A weapon carrying one would then count twice, through the context and through the wearer. (d) Limit the hood to enemy statuses, or to DoTs only. The user chose "everything, self too".
**Rationale:** The castable list is already how a focus exposes spells, so armor spells follow the existing caster rule. A separate wearer-scoped rider keeps the two stack levers distinct. Spell power rides the `power` variable that only damage spells read, so "attack spells" needs no spell tagging.
**Trade-offs / risks:** +1 stack on Stun is a 2-turn stun. An armor spell is invisible without a focus. `SpellPowerRider` affects any expression that reads `power`, so a future spell that uses `power` for something other than damage would also get the bonus.

---

## Armor can grant offhand attacks; expressions can read the armor buffer

**Decision:** Two small additions for the Plate set's legendaries:
- **`OffhandAttackRider`** (`attack: AttackData`): while its item is equipped in any slot, the attack joins the player's OFFHAND action row next to whatever the offhand already offers, including a two-hander's locked offhand. Collected through `ItemInstance.granted_offhand_attacks()` and registered by `Player._build_granted_offhand_attacks()` after the hand build. It spends the offhand action and uses its own `cooldown`.
- **`armor` expression variable:** `StatExprEval` exposes the node's current armor buffer, so a damage expression can scale with what's left of it (Headbutt = `armor`).

**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** The raw Plate notes list the gauntlets' Sucker Punch as an "Offhand" action, not a power, and Headbutt as "damage equal to current total armor".
**Alternatives considered:** (a) Make Sucker Punch a power. That needs no code, but it would compete with Headbutt, Stand Firm and Sidestep for the one power action per round. (b) Grant it only when the offhand is empty, as a better punch. Then a shield or dagger would hide it. (c) Have Headbutt read max armor (DEF). It wouldn't care whether the buffer had been chewed through, which loses the "hit them before they hit you" timing.
**Rationale:** The offhand row already has per-attack cooldowns, targeting and gating, so a rider that adds one more attack reuses all of it, mirroring `PowerRider`. Reading the live buffer gives Headbutt a decision: use it at full armor, or after Stand Firm.
**Trade-offs / risks:** A granted offhand attack has no owning offhand weapon, but `_weapon_slot_owning_attack` still maps it to OFFHAND. Weapon-anatomy vars would read the offhand weapon if one were equipped, so granted attacks should use stat-only expressions. With an offhand weapon equipped, its animation plays for the granted attack. Headbutt at full legendary plate is large (~170 before enemy armor); tune it in playtests.

---

## Armor reflect banks absorbed damage on the player; imbues are statuses with an on-hit effect

**Decision:** Three small mechanics, added for the Half-Plate set's legendary pieces:
- **Armor reflect** (`ArmorReflectRider.ratio`): `Player.take_damage` banks the armor-absorbed share of each *attack* (not DoT ticks) in `_reflectable_absorbed`. `Game` drains the bank on `enemy_attack_hit` and deals `round(absorbed × Σ ratio)` to that enemy as a normal hit, soaked by its armor.
- **Status resist** (`StatusResistRider`): `Player.apply_status` spends a per-combat charge to negate a status by tag and emits `status_resisted`.
- **Imbue:** a status with the new `StatusData.on_hit_effect` applies that effect to every target of the player's weapon hits while it's held. Slugger's imbue applies **Blunted**, using the new `StatusData.outgoing_attack_add`, a flat shift to the bearer's direct-hit damage before crit, floored at 0.

**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** The Half-Plate legendaries ask for "reflect 25% of armor damage", "resist 1 stun per fight" and "imbue attacks with −X for 2 turns". `take_damage` has no attacker parameter. Enemy damage is flat in move expressions, so the existing STR-based weaken doesn't reduce it.
**Alternatives considered:**
- An attacker parameter on `take_damage`. That touches every damage call site.
- Snapshotting `player.armor` around `Hit.resolve`. That misses the patternless `attack` path.
- A per-instance proc on armor for reflect. Procs can't see the absorbed amount.
- For Blunted, reusing weaken's −STR. That doesn't touch flat enemy damage.

**Rationale:** Both enemy attack paths already emit `enemy_attack_hit` with the attacker *after* the hit lands, so a bank drained there needs no signature changes. A flat outgoing modifier is the only lever that reaches authored flat enemy damage. Putting imbue on `StatusData` reuses the existing wire/unwire lifecycle, so it expires cleanly.
**Trade-offs / risks:**
- The bank is cleared at round start and on combat reset. A player-side effect that hits the player with armor between enemy attacks would be reflected to the next attacker.
- Reflect only fires on enemy *attacks* that land on the player. Enemy moves with no `DamageEffect` don't drain the bank until the next attack.
- `on_hit_effect` is player-only and weapon-hit-only (not spells or powers).
- `outgoing_attack_add` also applies to the player's own hits and self-damage if the player is ever Blunted.

## Stat buffs are steady X-for-Y-turns modifiers, not decaying stacks

**Decision:** `BuffEffect` no longer builds a `stack_decays` status. A stat buff is a flat `+X` to one stat for `duration` turns (default **1**; `-1` = until combat ends), and the amount holds steady the whole time. Turns count off at the start of the bearer's turn, so duration 1 covers the rest of the current turn and the opponent's reply. The new `StatusData.expires_on_turn_start` flag marks this: such statuses skip `_tick_statuses` and are counted down by `Combatant.expire_turn_start_statuses()` at turn start. Re-applying a buff on the same stat adds to the live amount and keeps the longer duration. A crit doubles the amount, not the duration. Existing buff content keeps its authored durations.
**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** Buffs ticked down like poison (N stacks = N turns, crit = double duration). A buff should read as "X potency for Y turns", and default to a burst for the round.
**Alternatives considered:** (a) Fixed one round with no duration field. This was tried first, then replaced by a duration defaulting to 1 so longer buffs stay authorable. (b) Count down at the end of the bearer's own turn. That is simpler, but defensive buffs (Flicker's AGI, Skeleton Guard's DEF) would wear off before the opponent ever attacks. (c) Re-applying refreshes instead of summing. That makes a second tonic in the same round wasted.
**Rationale:** Counting down at turn start makes "Y turns" mean the same thing for offensive and defensive buffs. Summing keeps re-application meaningful now that stacks don't extend duration.
**Trade-offs / risks:** Summing amounts across different-duration sources while keeping the longer duration means a short buff's bonus can ride on a long one's timer. `PowerBuffEffect` still uses the old decaying-stack model, so the two buff kinds behave differently until it is migrated too.

## Temporary HP is a combat-scoped pool between armor and health

**Decision:** The player has a `temp_hp` pool. Damage drains the armor buffer first, then temp HP, then health. Pierce and armor-bypassing DoT ticks skip armor but are still soaked by temp HP. Healing never restores it, it has no max, and it doesn't raise `max_health`. Repeat grants stack additively. It lasts until damage drains it or combat ends (`Player.reset_combat_state`). It is granted by `TempHpEffect` and is player-only for now. Signals: `temp_hp_changed` updates the HUD, which shows it as a `+N` suffix on the health label, and `temp_hp_absorbed` drives the combat log and the single gray "fully blocked" number.
**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** The Chain set's legendary torso power, Unyielding, is "20 temp HP". The first version used `BraceEffect` (+20 armor until the next round's refresh), but a one-round armor bump is a different promise from a shield that persists until it is broken.
**Alternatives considered:** (a) Keep BraceEffect. It wears off at round start and does nothing against pierce or bleed ticks. (b) A status with a stack counter. Statuses tick and decay, and damage would need a hook into them anyway. (c) Take the larger of current and new temp HP instead of stacking (the 5e rule). That is simpler to balance but makes a second cast mostly wasted.
**Rationale:** A separate field in the damage pipeline is the smallest thing that matches the rules. Putting it after armor keeps armor's per-round identity intact, and putting it before health means it soaks everything that would touch real HP.
**Trade-offs / risks:** Additive stacking with a 2-turn cooldown lets a long fight bank temp HP. Watch this in playtests and switch to max() if it gets out of hand. Enemies don't support it yet. It isn't saved, which is fine while it's combat-scoped.

## Power is a third action slot; `Player.Hand` becomes `ActionSlot`

**Decision:** The player gets a third independently gated per-round action, **Power**, next to the two hands. It is implemented as a third value of the per-slot action enum, now renamed from `Player.Hand` to `Player.ActionSlot { MAINHAND, OFFHAND, POWER }`. Registries, cooldowns, used flags (`_used_slots`), targeting and GUI rows are all keyed by it. Powers are a new `PowerData extends ActionData` with a flat authored `power` (resolved like spells, no stat term) and no mana cost. They are gated by one-per-round plus their own `cooldown`. They are granted by `BlessingData.powers` (so patron-saint tiers swap powers on ascension) and by a new `PowerRider` on equipped items (any slot or ring).
**Date:** 2026-12-06
**Daily:** [[daily/2026-12-06]]
**Context:** We wanted a signature-move layer that comes from who watches over you (blessings) and from exceptional gear, without crowding the hands' movesets.
**Alternatives considered:** (a) A parallel power system beside the hand registries. That would duplicate targeting, cooldowns and button gating. (b) Reusing AttackData/SpellData in the slot. Attacks with no owning weapon resolve through Fists, which is misleading. (c) Gating with charges per combat or mana. Cooldown already exists and is badged in the UI. Mana would blur powers into spells. (d) An authored `powers` field on `EquipmentData`. A rider keeps powers off commons, so THE LAW holds and generated loot can roll them.
**Rationale:** The action pipeline was already slot-shaped, so adding a value generalizes everything. The rename keeps the names honest once a non-hand slot exists. Flat content-carried potency matches the mana-as-capacity stance for spells.
**Trade-offs / risks:** Powers are keyed by `display_name` in the slot registry, so two sources granting the same-named power register once. Hand-only code keeps its hand naming (`_build_hand_actions`, the offhand animation path), so "slot" and "hand" now both appear in `player.gd`. A blessing granting powers triggers a full slot rebuild on add/remove.

---

## Content editor field tooltips are sourced from USER_GUIDE.md

**Decision:** Every form field in the content editor gets a `?` badge. Its hover text is the "In-game meaning" cell of the field's row in `tools/content_editor/docs/USER_GUIDE.md`, and clicking it opens the help drawer at that row. Fields are anchored by convention as `<section>/<field>`, with no HTML anchors in the markdown. Inherited fields resolve through the schema `extends` chain. `make guide-check` fails on any schema field without a row, and on any class-section row whose field no longer exists.
**Date:** 2026-10-11
**Daily:** [[daily/2026-10-11]]
**Context:** While editing, it was often unclear what a field did. The guide already had per-class field tables, but they had drifted: 115 fields were missing and 7 rows were stale.
**Alternatives considered:** (a) GDScript `##` doc comments on each `@export`, parsed by the sidecar. Godot's inspector would show them too, but the existing comments are dev-oriented and only about 50 of ~185 fields had one. (b) A separate `field_docs.json`, which would be a second copy prone to drifting from the guide.
**Rationale:** One place to write field docs, readable in Obsidian/GitHub as well as the editor. The tooltip and the full reference can never disagree, and the coverage check keeps the guide complete as exports change.
**Trade-offs / risks:** Adding or renaming an `@export` now also needs a guide row. The check catches this, but only when it is run (it is part of `make verify`). The parser relies on table shape: the first cell must be `` `field` ``, and the meaning column is found by its header (meaning / what it / effect on / notes).

---

## Attacks are composites of single-purpose effects; an action's effects resolve as one `Hit`

**Decision:** Every attack lists its damage and its statuses as separate effects (`power_damage` + `apply_bleed`, like `stab` = `power_damage` + `apply_poison`). Outcome-dependent effects no longer bundle their own damage. Instead, an action's whole `effects` list resolves against each target as a single package, `Hit.resolve(effects, source, target, crit_mult, context)` (`scripts/hit.gd`). It snapshots `target.health`, applies every ungated effect in authored order, computes the outcome (`hp_lost`, `drew_blood`), then applies the deferred gated effects (`StatusEffect` with `requires_hp_loss`) only if the hit drew blood. All four `game.gd` effect loops (player attack, cast, enemy move, consumable) call it. `GatedBleedEffect` was removed.
**Date:** 2026-10-11
**Daily:** [[daily/2026-10-11]]
**Context:** `slash_uncommon` and `rend` had a single effect, `apply_bleed` (a `GatedBleedEffect`), which secretly carried the full power-damage formula. Next to `slash` (`power_damage`), "Rending Slash" read as if it had dropped its damage and only bled. The gate had to be self-contained because it compared HP around *its own* `take_damage` call. Splitting the damage out needed the gate to see the hit as a whole.
**Alternatives considered:** (a) A per-target `hp_before_hit` key injected into the context by a `game.gd` helper, with the gate checked inside `StatusEffect.apply`. This depended on order (the bleed had to come after the damage) and spread hit bookkeeping across `game.gd`. (b) Keep `GatedBleedEffect` and only document it. That doesn't fix legibility.
**Rationale:** Resolving the package as one unit makes the gate independent of order, keeps `game.gd` thin (one call per target), and gives later outcome-based effects (on-kill, on-armor-break) an obvious home in the deferred pass. Because gated bleed now runs through plain `StatusEffect.apply`, it also picks up weapon stack-bonus and potency riders, which `GatedBleedEffect` ignored. Crit still doubles stacks.
**Trade-offs / risks:** `requires_hp_loss` only means something inside an action's `effects` list. Effects applied directly (DoT ticks, procs, status/blessing subscriptions) bypass `Hit` and so ignore the gate. `drew_blood` measures HP lost across *all* of the hit's ungated effects, not one particular damage effect. That is fine today, since no action carries two damage effects plus a gate.

---

## Content editor creation wizard — declarative step configs, prune-on-write, nested stack

**Decision:** The content editor's sidebar `+` (and a new `+ new` on every resource picker) opens a step-by-step **creation wizard** instead of writing a blank `.tres` and opening the full form. Each class's wizard is a declarative `WizardConfig` (`tools/content_editor/frontend/src/wizard/configs/`): ordered steps with `when` branch gates, `required` fields that block Next, and cross-field `validate` rules. Polymorphic families (Effects, Riders) start with a Type step. Classes without a hand-authored config get a schema-derived fallback (Identity → Basics → References → Advanced). Nothing is written until Finish. The payload keeps only fields on still-active steps (filtered by `FIELD_VISIBILITY`), drops untouched GDScript defaults, then runs the config's `prune`. Nested creation is a stack of wizard frames whose results are wired into the parent field.
**Date:** 2026-10-09
**Daily:** [[daily/2026-10-09]]
**Context:** The old flow (`window.prompt` for subclass + filename → blank file → full form) made it easy to miss key fields. Showing every field at once also allowed impossible combinations (e.g. `locked_offhand_attacks` on a one-hander, or a hand restriction on a two-hander), and `FIELD_VISIBILITY` only hid such fields without clearing values set earlier.
**Alternatives considered:** Fully schema-generic wizard (no per-class configs). Rejected because it can't express branching or invalid-combination rules. Hand-authored only, with other types keeping the old flow. Rejected because `+` would behave inconsistently.
**Rationale:** Configs are small data files beside `fieldVisibility.ts`, so adding or adjusting a wizard needs no UI work. Prune-on-write means a branch the author backs out of can't leave values on disk. The stack of frames (parents stay mounted but hidden) keeps in-progress drafts across nested detours. This also delivered the inline sub-resource card.
**Trade-offs / risks:** GDScript defaults are duplicated in the configs (`gdDefaults`) because the schema export doesn't carry them; if a script default changes, the config goes stale. The damage is limited to a value written explicitly instead of omitted, or a misleading starting value in the wizard. Child files created by nested wizards stay on disk if the root is cancelled (there's no delete endpoint). Hand-written step lists must be updated when fields are added; new fields are still editable in Form view but won't appear in the wizard until they are. `POST /resource/new` now accepts a body of initial fields so creation is a single write.

---

## Attack chains are an external per-rarity resource

**Decision:** An attack's Trainer upgrade path moves out of `AttackData` into a new `AttackChain`
resource holding **one `AttackData` slot per rarity** (`common` … `legendary`, gaps allowed).
Weapons reference chains, not attacks — `EquipmentData.attacks`, `WeaponData.as_offhand_attacks`
and `locked_offhand_attacks` are `Array[AttackChain]`, and an untrainable attack is a common-only
chain. `AttackData.rarity`, `lineage_id` and `next_tier` are removed: a tier's rarity *is* its slot.
`ItemInstance.attack_ranks` (lineage → steps) becomes `attack_tiers` (chain `resource_path` →
trained rarity). Supersedes the linked-chain *shape* of "Attack training is a third mutation axis"
below; the training mechanic (one-step-ahead cap, promote-on-full-training, rider draw) is unchanged.
**Date:** 2026-10-01
**Daily:** [[daily/2026-10-01]]
**Context:** The `next_tier` linked list only walked forward, scattered a chain's shape across
however many files pointed at each other, and made content-editor authoring clunky — hand-wiring
`next_tier` pointers and stamping a matching `lineage_id` on every tier. See
[[ideas/attack-lineage-external-structure]].
**Alternatives considered:** (a) Keep weapons on tier-0 `AttackData` with a registry mapping it to
its chain — no weapon edits, but a hidden global lookup and two ways to reach a chain. (b) Let
weapon arrays hold *either* `AttackData` or `AttackChain` — minimal migration, but every consumer
and the editor picker branch on type. (c) `tiers: Array[AttackData]` with an explicit per-tier
`rarity` — flexible ordering, but rarity must be kept consistent by hand.
**Rationale:** Per-rarity slots make the chain's shape visible in one file and walkable in both
directions, and the editor can show it as five rarity-coloured rows with no cross-file id stamping.
Chains-only keeps one uniform path through `Player._resolve_attack` / `ItemInstance` / the Trainer.
The original reason to reject this — "every existing `attacks` array would need rewriting" — was a
one-time migration of 10 weapons (17 chains). Keying `attack_tiers` by chain path matches how tags
and riders already serialize, and still never mutates the shared base `WeaponData`. Storing the
trained *rarity* (not a step count) means a save that outlives re-authored content resolves via
`AttackChain.resolve()` to the nearest lower filled slot instead of walking off the end.
**Trade-offs / risks:** Every attack now needs a chain file, even untrainable ones — a small
authoring tax (the `create-weapon` skill and editor builder cover it). Chains must be standalone
`.tres` files (inline sub-resources have no stable `resource_path` to key saves by). Renaming or
moving a chain file orphans that chain's trained tier in existing saves (it falls back to
untrained) — the same exposure tags/riders already have. Pre-change saves' `attack_ranks` are
ignored (load as untrained).

## Attack training is a third mutation axis: shape

**Decision:** The town Trainer upgrades *individual attacks* along authored tier chains, adding a
third mutation axis alongside smithing and rarity. `AttackData` gains `rarity`, `lineage_id`, and
`next_tier` (a linked chain of hand-authored resources, one per rarity step). `ItemInstance` gains
`attack_ranks: Dictionary` (lineage_id → steps trained) and resolves the fought-with attack via
`effective_attack()`. An attack may never sit more than **one rarity step above its weapon**; when
*every* attack in `base.attacks` reaches the next tier, the weapon itself is promoted to that rarity
and draws one rider from the matching `RiderPool`. Riders accumulate. `Enums.Rarity` gains a fifth
tier, `LEGENDARY`.
**Date:** 2026-08-08
**Daily:** [[daily/2026-08-08]]
**Context:** The Smith moves one item-wide number (`upgrade_level` → power) and rarity moves another
(scaling). Neither lets a player invest in *a specific move* — the thing they actually have opinions
about. We wanted a gold sink that makes a favorite weapon feel personally developed, and a reason to
care about a weapon beyond its raw numbers.
**Alternatives considered:** (a) Procedural per-attack scalars (a `training_level` multiplying the
attack's coefficient) — cheap to build, but it only makes numbers bigger and can't express "the bleed
version of this attack." (b) Rolling a rider per *attack* rather than per weapon — richer, but it
needs per-attack rider storage and makes `stack_bonus()`/`potency_bonus()` attack-aware, splitting
the single read point `weapon_context_for` relies on. (c) A `PatronSaintData`-style parent resource
holding an ordered tier array — but then a weapon must reference the path object rather than the
attack, and every existing `attacks` array would need rewriting.
**Rationale:** THE LAW says smithing moves power and rarity moves scaling. Training moves *neither*:
it swaps in a richer authored attack, so the numbers stay hand-tuned rather than multiplied. Its
aggregate reward — weapon promotion — routes through the *existing* rarity→scaling table, so the law
holds unchanged. The linked-chain shape (`next_tier` on the attack itself) means weapons keep
referencing only their tier-0 attacks and no existing content needs editing; defaults leave every
current attack Common and untrainable. Keying ranks by `lineage_id` rather than resource path keeps
the shared base resource immutable — critical, since one `WeaponData` backs every instance of that
weapon. The "one step ahead" cap is what converts a pile of individual purchases into a goal: you
must bring *all* attacks up to promote the weapon.
**Trade-offs / risks:** Every tier is hand-authored content, so the system is inert until someone
writes the `.tres` chains — only the battle axe's three attacks have Uncommon tiers so far. An empty
rider pool at some rarity means a promotion silently grants no rider (null-safe, but invisible);
Uncommon/Epic/Legendary pools each got one rider to cover this. `pending_promotion_rarity()` counts
only `base.attacks`, so offhand-only movesets don't gate promotion — deliberate, to keep the
"N / M attacks trained" readout unambiguous. See [[ideas/weapon-anatomy-power-and-scaling]].

---

## Rider rarity is pool metadata, not a runtime activation gate

**Decision:** A rider's rarity stops being a runtime gate and becomes generation-time pool metadata.
`RiderData.min_rarity` (the "only apply when the item's rarity meets it" gate) is renamed to
`rarity`, and `ItemInstance.effective_riders()` no longer compares it against the instance's rarity —
every rider on an instance applies. Which riders land on an instance is decided at generation time by
drawing from the rarity-matched pool: new `RiderPool` scans `resources/riders/`, buckets riders by
`rarity`, and offers `pool_for(rarity)` / `pick_of_rarity(rarity, rng)`.
**Date:** 2026-08-08
**Daily:** [[daily/2026-08-08]]
**Context:** The gate model (Phase 20) enforced richness by filtering at read time — a `RARE` rider sat
on the instance but stayed inert until the item's rarity climbed. That made rarity do two jobs (a
scaling axis *and* a rider on/off switch), forced `base_rarity` to be picked to "unlock" baked riders,
and let a designer silently ship an inert rider by mis-setting `base_rarity` below `min_rarity`. We
want rarity to *select* what an item draws, then get out of the way.
**Alternatives considered:** (a) Keep the gate and layer pools on top — but then rarity gates twice
(pool membership *and* activation) with no added expressiveness. (b) Drop rarity from riders entirely
and pool by hand-authored lists — loses the natural "richer behavior at higher rarity" curve and adds
a second registry to maintain.
**Rationale:** One axis, one job. Rarity picks the pool; the pool decides the rider; the rider always
applies once attached. `base_rarity` goes back to meaning only "scaling tier," and a baked rider can
never be silently inert. Seeded (`default_riders`) and rolled riders stay indistinguishable
downstream, so THE LAW (smithing→power, rarity→scaling) is untouched. See
[[ideas/equipment-tags-and-riders]].
**Trade-offs / risks:** No loot generator consumes `RiderPool` yet (loot rolling is still unbuilt),
so the pool is capability-ahead-of-caller. The old gate's belt-and-suspenders safety (a stray
high-rarity rider on a low item was inert) is gone — attaching a rider now always applies it, so
attachment sites must respect the pool rather than lean on a downstream gate.

## DoT riders split into two orthogonal levers: stacks (longer) vs potency (harder)

**Date:** 2026-08-04
**Daily:** [[daily/2026-08-04]]

**Decision:** The rider family gains a second STACK-policy lever. `StackBonusRider` (`bonus_stacks`)
keeps its meaning — add to a status's applied **stack count** — and `PotencyRider` (`potency_bonus`,
new subclass) adds flat **per-stack tick damage** instead. A persistent `StatusInstance.potency` field
carries it (seeded at apply time from `ItemInstance.potency_bonus()` via the weapon context, since the
context is gone by tick time); `DamageEffect`/`BurstDamageEffect.apply_tick` add it per stack before the
stack multiply. Potency is **not** crit-scaled (crit deepens stacks, not the edge), and on re-application
the strongest potency wins rather than summing.

**Context:** On a `stack_decays` DoT (poison) the single `stacks` number does double duty — it is both
the **lifetime** (`turns_remaining = stacks`, drains 1/turn) and the **per-tick multiplier**
(`tick = expr × stacks`). So `StackBonusRider`'s +1 raised the first tick *and* added a turn, and read
in play as "potency" as much as "duration." There was no way to author a DoT that hits harder without
also lasting longer (or vice-versa). See [[ideas/equipment-tags-and-riders]].

**Alternatives considered:** (a) Redefine tick damage as flat (`expr`, not `expr × stacks`) and add a
separate potency multiplier — cleaner in isolation but discards the deliberate ramp-down (3/2/1) baked
into every existing DoT and its authored content. (b) Keep one lever and just rename it — doesn't give
designers the second axis the split is for. (c) Sum potency across re-applications — rejected as a
runaway multiplier on a stacking DoT; "strongest edge in the wound" (max) is bounded and intuitive.

**Rationale:** Two orthogonal levers make the rare-gear choice interesting rather than dominated (the
recurring goal in [[ideas/equipment-tags-and-riders]]): "bites deeper" vs "festers longer" are now
distinct, authorable properties. Threading potency onto the instance (not recomputing from the weapon)
mirrors how stacks already persist, and keeping it off the crit path preserves the "a lucky strike
deepens stacks" interaction as stacks' alone.

**Trade-offs / risks:** `StatusInstance` grows a serialized field (`potency`); legacy saves default it to
0 (inert), which is correct. The attack **preview** still doesn't surface DoT tick damage, so a
PotencyRider's effect isn't visible in the tooltip yet (only its non-effect on duration is now honest) —
tracked as a legibility follow-up. Potency currently rides only statuses applied through a weapon's
*attack* effects; proc-applied statuses pass no context and are unaffected (same scope limit as stacks).

## Equipment may bake fixed tags/riders + a base rarity (fixed / named magic items)

**Date:** 2026-08-04
**Daily:** [[daily/2026-08-04]]

**Decision:** `EquipmentData` gains three authoring-time fields — `base_rarity` (Enums.Rarity),
`default_tags: Array[TagData]`, `default_riders: Array[RiderData]` — that let a specific piece of
gear ship with baked-in payload. `ItemInstance.wrap()` (the fresh-item factory) seeds them onto the
new instance: `rarity = base.base_rarity`, `tags`/`riders` = duplicated base defaults. Seeding lives
**only** in `wrap()`, never in `_init()` or `from_dict()`, so a reloaded save is authoritative and
seeding never double-applies. `base_rarity` exists because riders are rarity-gated
(`effective_riders()`): a baked `RARE` rider on a `COMMON`-floor item would be inert, so a fixed
magic item must also declare the rarity that unlocks its riders.

**Context:** Tags (Phase 17) and riders (Phase 18) compose onto `ItemInstance` at runtime, but the
only way to attach them was `add_tag`/`add_rider` in code (no callers), and there is no loot
generation yet. So there was no authoring path to a concrete magic weapon — the content tooling
could define tag/rider *payloads* but nothing could *wear* them. See
[[ideas/equipment-tags-and-riders]].

**Alternatives considered:** (a) Wait for loot generation and keep attachment purely rolled — leaves
designers unable to hand-place a signature item for an encounter/shop now. (b) A separate
"unique item" resource wrapping a base + payload — more indirection than the composition model needs;
the base .tres *is* the identity. (c) Seed in `_init()` — rejected because `from_dict()` builds via
`ItemInstance.new()` and then loads saved tags/riders, which would double-seed.

**Rationale:** Seeded tags/riders are indistinguishable from rolled ones downstream — they compose at
read time and the rider rarity gate is unchanged — so THE LAW (smithing→power, rarity→scaling,
tags→both) survives intact. It's the minimum surface that unblocks authoring real magic items today,
and it degrades gracefully into the future loot system (a roll just seeds the same fields a base can).

**Trade-offs / risks:** A designer can set `base_rarity` below a baked rider's `min_rarity` and get a
silently inert rider (documented in the MCP authoring notes,
`tools/content_editor/docs/mcp-authoring.md`; a cross-check lint is a possible future guard). Baked defaults only reach *fresh* items — a base edited after an item is in a
save won't retroactively gain the new default (correct, and consistent with "rolled once", but worth
knowing).

## Pierce is a percentage split, not a flat armor reduction

**Date:** 2026-07-23
**Daily:** [[daily/2026-07-23]]

**Decision:** `pierce` is reinterpreted as a **0–1 ratio** rather than a flat armor-ignore
amount. `_apply_defense(amount, pierce)` (identical on Player and Enemy) now splits the hit into
two streams: `to_hp = floor(amount * clamp(pierce, 0, 1))` goes straight to HP and never touches
the armor buffer; the remainder hits armor normally and overflows to HP if the buffer is spent.
Armor drains only by what it absorbs. The hit is **rounded to a whole number in `take_damage`
before the split** (after the incoming-damage multiplier), so the shown damage and the HP/armor
breakdown always agree — a 14-damage hit at 50% reads as 7 to HP / 7 to armor, not 6/8 off a
fractional 13.8. `DamageEffect.pierce_expression` (and the same field on `ChainDamageEffect` /
`GatedBleedEffect`) is now authored in quarters — `0.5` is the default for a piercing attack,
`1.0` ignores armor entirely.

**Context:** Flat pierce (`effective_armor = max(armor - pierce, 0)`) was backwards — it only paid
out on hits already near-overflowing the buffer (pierce 5 vs 20 armor on a 10-damage hit = zero
HP damage), and never auto-scaled across acts, the same failure the DEF refreshing-ward rework
was meant to avoid. See [[ideas/pierce-as-percentage-split]].

**Alternatives considered:** Percentage *mitigation* on DEF (rejected earlier for the ward rework);
a dedicated numeric `pierce_ratio: float` field (rejected to avoid a `schema.json` regen and a
rename cascade — the expression String stays, reinterpreted as a ratio and clamped on use).

**Rationale:** A ratio makes pierce a strict upgrade that can never lower total damage vs. an
unarmored target, matters *most* against a fat buffer (the opposite of the old behaviour), and
auto-scales across acts. Reads cleanly as Frost's "cold reaches the bone" signature.

**Trade-offs / risks:** Truncation (`floor`) creates a soft per-tier damage threshold — a flurry
of 1-damage hits gets no pierce at all — so low-damage multi-hit weapons shouldn't carry low
pierce tiers (authoring consideration, not a bug). Existing `lunge.tres` migrated from the flat
`"strength * 0.3"` to `"0.5"`; a sidecar linter warns on out-of-`[0,1]` numeric pierce literals.

## Defense is equipment-derived, not a character attribute

**Date:** 2026-07-22
**Daily:** [[daily/2026-07-22]]

**Decision:** `defense` is no longer one of the character attributes a class assigns.
The `@export var defense` field is removed from `PlayerClassData`; `Player.defense` base
value defaults to 0 and is not copied from the class. Defense now comes **entirely from
equipment** — armor pieces' `stat_modifiers` (`{ Enums.Stat.DEFENSE: X }`), stacked via
`get_effective_stat`. The `Enums.Stat.DEFENSE = 1` slot and the armor-buffer mechanic
(`_apply_defense`, `max_armor`, `brace_effect`) are **kept unchanged** — only defense's
*source* moved from class to gear. The character-creation panel now lists the 5 real
attributes (STR/CON/AGI/SPI/LCK) and omits defense.

Landed alongside the base-10 stat rebase (all classes 10 across, primary +15/+6,
2 secondaries +5/+3) — see [[ideas/attribute-distribution-leveling]] and
[[detailed/character.md]].

**Context:** The 6-stat model conflated defense (a mitigation pool sourced from armor)
with the 5 build-defining attributes. The base-10 rebalance was the moment to fix it:
defense reads more like max HP / max mana (derived) than like STR/AGI (chosen).

**Alternatives considered:**
- *Remove `DEFENSE` from the `Enums.Stat` enum entirely.* Rejected — renumbering the
  enum breaks `growth_rates` int keys, equipment/effect `stat_modifiers` int keys (armor
  uses `{ 1: X }`), and serialized saves. High blast radius for no gain; the slot is
  harmless kept.
- *Keep defense as a class attribute but zero it everywhere.* Rejected — leaves a
  meaningless field on the class resource and in the creation UI, exactly the confusion
  we're removing.

**Trade-offs / risks:** Low-defense classes now have literally 0 mitigation until they
equip armor — intended (mitigation is a thing you gear/spend for, not a class freebie),
but it makes early unarmored fights swingier. The `Player.defense` base field is
retained (defaults 0) only for the armor mechanic and save compat.

## Statuses unify on stacks; `stack_policy` removed

**Date:** 2026-07-21
**Daily:** [[daily/2026-07-21]]

**Decision:** Every status is stack-based. The `StatusData.stack_policy` field and its
`StackPolicy { REFRESH, STACK, MAX_DURATION }` enum are **removed**. `stacks` is the single
intensity lever for all statuses; re-applying always bumps the one instance's stack count, and a
crit doubles the *stacks applied* (uniformly, at the call site — a 3-burn attack applies 6 on crit;
the per-tick damage is never separately doubled). What a stack *means* is set entirely by the two
existing cool-down flags:
- `stack_decays = true` → lifetime **is** the stack count (drains one/turn): poison, vulnerable,
  and now the former REFRESH statuses stun, regen, haste, weaken. A crit that doubles stacks
  therefore doubles their **duration** (a crit stun lasts two turns; a crit buff lasts twice as long).
- `stack_decays = false` → lifetime is `duration` (or `-1` = until combat end); stacks scale
  per-tick strength (bleed). `burst_on_turn_start` (burn) discharges the whole pool at turn start.

The four former-REFRESH statuses migrated to `stack_decays`; their appliers grant stacks equal to
their old duration (stun 1, regen/haste/weaken 3), so default behavior is unchanged and only crits
now extend them.

**Context:** Building LUCK crits raised the question of whether a crit should double status
*duration* (incl. stuns). The original crit design said "strict: double STACK stacks only, never
duration." The cleaner answer is that duration and intensity are the same lever — stacks — so a
crit doubles stacks and each status's cool-down style decides whether that reads as more damage or
more turns. Three policies for one concept was redundant (MAX_DURATION was never used).

**Alternatives considered:**
- *Keep policies; add a `duration_mult` to `apply_status` so crits scale REFRESH/MAX_DURATION
  duration.* Rejected — two parallel crit levers (stacks vs duration) and a policy the crit path
  has to special-case. More surface, same result.
- *Keep the enum but collapse to STACK only.* Rejected — a one-value enum is noise; removing the
  field is the honest end state.

**Rationale:** One lever (stacks), one crit rule (×2 stacks), per-status cool-down behavior via
flags that already existed. Uniform, legible, and it makes "crit buffs" and crit-extended control
fall out for free. Matches the "stacks drive effectiveness for every status" principle.

**Trade-offs / risks:** Re-applying a buff/stun now *extends* it (adds stacks) instead of refreshing
to a fixed duration — intended, but a behavior change for anything that leaned on REFRESH capping.
`duration` is dead data on `stack_decays` statuses (kept non-`-1` so the tick loop still decrements);
authors must know stacks, not `duration`, drive those lifetimes. The content-editor schema still
lists `stack_policy` until `make schema` is re-run (tooling only).

## Combat log = spawn-per-message floating instances, not a reused label or scrolling box

**Date:** 2026-07-18
**Daily:** [[daily/2026-07-18]]

**Decision:** The combat log announces narrative events (dodges, status apply/expire, deaths)
as **individually spawned, self-freeing `CombatMessage` instances** that each play the authored
float-up-and-fade animation and `queue_free()` on `animation_finished`. The `CombatLog` node is a
thin spawner: `push(text)` enqueues, a staggered `_drain()` spawns one message per line, and
consecutive spawns are spaced so a multi-event turn forms a readable rising column. Floating
**damage numbers** are explicitly a separate, later system.

**Alternatives considered:**
- *One reused `Label` + a queue* (play, wait for `animation_finished`, then show the next). Simple,
  but only one message on screen at a time; a burst either serializes slowly or clobbers.
- *A scrolling `RichTextLabel`* (the half-finished original — `_combat_log` was typed `RichTextLabel`
  on a `Control` and `log_message` called `append_text`, both broken). A log wall, not the
  float-and-fade banner the animation was authored for.

**Rationale:** Spawning independent instances lets multiple messages coexist and stagger without any
one blocking the next — the same pattern floating damage numbers will use. It reuses the exact
authored animation the designer liked, extracted into `combat_message.tscn`.

**Pacing:** `_gap_for` prefers a named `advance_marker` read off the `CombatMessageFloat` timeline
(`Animation.get_marker_time`, Godot 4.3+) so spacing tracks the animation; it falls back to the
`spawn_gap` export otherwise (tuned to 0.83s).

**Capture point / suppression:** `game.gd` (already the Player/Enemy signal broker) logs at the
existing status closures and death handlers, so no new signals were needed. Because
`Combatant.clear_combat_statuses()` fires the *same* `status_expired` signal on the end-of-fight
mass sweep as a natural mid-fight expiry, a `_clearing_combat_statuses` flag +
`is_clearing_combat_statuses()` lets the log suppress the end-of-fight burst without touching the
signal shape.

**Trade-offs / risks:** A long-lived float (~3s) means several messages share the air on a busy turn;
the lever is a shorter animation or an earlier `advance` marker, not code. The `spawn_gap` fallback
is a magic number that can drift from the animation length if no marker is authored.

---

## Burn = single-turn start-of-turn burst (not a lingering DoT)

**Date:** 2026-07-13
**Daily:** [[daily/2026-07-13]]

**Decision:** Burn is a **one-round burst that discharges its whole stack pool at the start of
the bearer's turn, before it acts** — the opposite of poison's slow drain. Applying N burn = N
stacks; on the bearer's next turn start the pool empties as a countdown (N, N-1, … 1 damage,
one hit per step with a short delay so the health bar visibly steps down), then the status is
removed. Total scales triangularly (3 stacks → 6, 5 → 15), which is burn's "scales big" identity.

Mechanism:
- New data flag `StatusData.burst_on_turn_start`. Burst statuses are **excluded** from the
  per-turn `_tick_statuses()` cadence.
- New async `Combatant.resolve_turn_start_bursts()` walks `instance.stacks` down, reusing the
  existing `DamageEffect.apply_tick` (which already deals `base × stacks`) — so `burn.tres` stays
  a plain `DamageEffect` at `damage_expression = "1"` (raw stack countdown). A delay of
  `BURST_STEP_DELAY` (0.3s) separates hits; `status_ticked` fires each step so the UI stack
  number counts down 3 → 2 → 1.
- `Enemy.take_turn()` `await`s the burst before `_perform_action()`; `Player.begin_turn()` fires
  it too (so enemy-inflicted burn on the player also bursts). A `_is_burst_bearer_defeated()`
  hook (overridden by Player/Enemy via `is_dead`) stops a burst from hitting a corpse.

**Context:** Burn had been implemented as a flat `DamageEffect` ("6" for `duration` turns), which
made it a weaker, longer-lasting poison — no distinct identity. The user wanted the felt
difference: poison lingers and ramps down across turns; burn detonates all at once, up front.

**Alternatives considered:** The earlier plan (this entry supersedes the Fire note below, dated
2026-07-09) had burn as a `BurstDamageEffect` scaling by `turns_remaining`, i.e. 3/2/1 spread
across three *separate* turns. That is still a lingering DoT, just front-loaded — not the
single-turn detonation the user asked for. `BurstDamageEffect` is now unused by burn.

**Trade-offs / risks:** Burn resolution is async (timed), so `take_turn()`/`begin_turn()` now
yield mid-call; the turn loop relies on the existing one-shot `turn_ended` wiring to advance,
which is unchanged. Burst damage still routes through `take_damage`, so the armor buffer can
absorb small per-step hits (consistent with poison). Only burn moves to start-of-turn; poison
and other DoTs keep their end-of-turn ramp.

## Elemental & martial status-verb systems (hybrid: bus subscriptions + per-verb plumbing)

**Date:** 2026-07-09
**Daily:** [[daily/2026-07-09]]

**Decision:** Land the *systems* for the two top [[ideas/elemental-signature-identities]] entries — elemental signatures
(Poison/Fire/Lightning/Frost) and martial verbs (Bleed/Shatter/Brace) — as plumbing only, ready
for `.tres` authoring next. No content authored yet; every new field/behavior defaults to a
no-op, so in-game behavior is unchanged until resources exist. Each mechanism uses the tool that
fits it (**hybrid**), rather than forcing everything through one channel:

- **Status `subscriptions` (bus).** `StatusData.subscriptions: Dictionary` (signal-name → Effect),
  wired to the `game.gd` lifecycle bus on `apply_status` and disconnected on removal / combat-end
  clear / expiry — mirroring `BlessingData.subscriptions` and reusing the `Subscription` helper.
  The bus ref is injected into `Combatant._status_bus` (Player at `set_player`, Enemy at
  `_on_combat_enemy_added`). This is the forward-looking foundation for *reactive* statuses
  (on-damaged, on-kill); none of the six verbs below centrally need it, but it's the requested
  home for future status content and keeps statuses consistent with procs/blessings.
- **Fire — burst DoT** via a new `Effect.apply_tick(source, target, instance)` hook (defaults to
  `apply`, so existing tick effects are untouched). `_tick_statuses` calls it with the owning
  `StatusInstance`; `BurstDamageEffect` reads `instance.turns_remaining` (tick fires *before* the
  decrement, so a `duration:3` burn sees 3→2→1).
- **Frost — armor pierce.** `take_damage(amount, pierce)` / `_apply_defense(amount, pierce)` on
  Player and Enemy; `DamageEffect` gains `pierce_expression`. *(Superseded 2026-07-23: pierce is
  now a 0–1 ratio split, not a flat `armor - pierce` reduction — see "Pierce is a percentage
  split" below.)*
- **Lightning — chain.** `ChainDamageEffect` reaches the array-adjacent enemy via
  `target.get_parent().get_children()` (siblings under `CombatEvent/$Enemies`).
- **Bleed — gated application.** ~~`GatedBleedEffect` deals damage, compares `target.health`
  before/after, and applies its status only if HP actually dropped. Self-contained.~~
  *Superseded 2026-10-11:* the gate is now `StatusEffect.requires_hp_loss`, evaluated by the
  `Hit` package — see "Attacks are composites of single-purpose effects" above.
- **Shatter — suppress refresh.** `StatusData.suppresses_armor_refresh`; a guard at the top of
  both `refresh_armor()` bodies covers all three call sites at once.
- **Brace — one-round armor bump.** `BraceEffect` raises `max_armor` and adds to `armor` directly
  (clamped), resetting naturally on the next `refresh_armor`.

**Context:** The status-clear groundwork (2026-07-08) unblocked authoring a wave of status verbs.
The open question was *how effects receive combat context* they don't get from `apply(source,
target)` — Fire needs its own `turns_remaining`, Lightning needs the roster. The user's steer was
to lean on the existing lifecycle signal bus (as procs/blessings already do) rather than widen the
`Effect.apply` contract.

**Alternatives considered:**

- **Widen `Effect.apply(source, target, context)`.** Rejected: churns every effect subclass and
  call site, and changes a documented contract, to serve two narrow needs.
- **Route everything through the bus (bus-first).** Rejected for these six: the global bus fires
  once per round regardless of bearer, so a bus-driven Fire tick desyncs enemy-borne burns from
  their own countdown; and instant attack-effect logic (Bleed's gated hit, Lightning's roster
  reach, Brace) has no natural signal to subscribe to. Kept the bus where it fits (reactive
  statuses) and used the fitting mechanism elsewhere.
- **Skip the subscription capability entirely.** Rejected: reactive statuses are coming, and the
  bus pattern already exists for procs/blessings; building the status counterpart now keeps the
  three consistent and gives authors a ready channel.

**Trade-offs / risks:** The one place this refines the bus steer is Fire's `apply_tick` — a
per-bearer tick belongs on the bearer's own tick loop, not a global signal. Adds four small
`Effect` subclasses and two `StatusData` fields; the subscription infra ships unused by these
verbs (justified as foundation). Save/load wires subscriptions on `apply_status_save_array`, but
`StatusInstance.source` is null post-load, so a reactive effect that reads its source stats sees
zeros — acceptable while authored reactive statuses target the bearer.

---

## Combat-inflicted statuses clear at combat end

**Date:** 2026-07-08
**Daily:** [[daily/2026-07-08]]

**Decision:** `StatusData` gains a `persistence: enum { COMBAT, PERSISTENT }` field (default
`COMBAT`). When any combat ends, the player's `COMBAT`-persistence statuses are swept from
`_active_statuses`; `PERSISTENT` ones survive. The sweep is a new `Combatant.clear_combat_statuses()`,
called from `CombatEvent._on_exit()` — the single choke point every combat exit (victory and
player-death) already funnels through to tear down enemy health bars. Enemies need no sweep;
their nodes are freed with the event. The sweep emits `status_expired` per removed instance (so
the HUD status row clears) and recalcs stats once, but deliberately does **not** fire `on_expire`
— a forced clear is not a natural expiry, and firing arbitrary expire effects into a just-ended
combat is a footgun; this mirrors the existing full-clear paths (`apply_status_save_array`,
`player.reset_run_state`).

**Context:** Combat-inflicted statuses (poison, bleed, burn, stun, buffs) leaked past the fight
that applied them — enemies escaped the bug for free (freed at teardown) but the player's
`_active_statuses` was never swept, so e.g. a lingering poison kept ticking into the next event.
Groundwork for a wave of upcoming status work (Bleed, burst-Burn, Shatter/Brace, elemental
signatures — see [[ideas/elemental-signature-identities]]), all of which need a clean rule for what survives a fight.

**Alternatives considered:**

- **(a) Blanket clear all statuses at combat end.** Rejected: strips legitimate run-permanent
  statuses granted by gear/backgrounds (meant to persist through non-combat events too).
- **(b) Key the clear off `duration == -1`.** Rejected: conflates two independent axes. A planned
  combat status (Bleed) is *also* `duration: -1` (never ticks down) yet must clear at combat end.
  "Does it tick down" and "does it survive combat" are different questions; persistence must be
  explicit and independent of duration.
- **(c) The idea doc's `source: { COMBAT, EQUIPMENT }` naming.** Rejected: `StatusInstance`
  already has an unrelated `source: Node` (the applying node), so `instance.data.source` beside
  `instance.source` is a readability trap; and `EQUIPMENT` under-describes background/blessing
  sources. `persistence`/`PERSISTENT` names the behavioral property and avoids both.

**Trade-offs / risks:** `on_expire` not firing on the forced clear means a status relying on an
expire effect for cleanup won't get it at combat end — acceptable, as combat statuses currently
carry no `on_expire`, and combat-end teardown already resets the relevant context.

---

## DEF is a refreshing per-round armor buffer; AGI dodge decays within a round

> **Extended (2026-12-10)** by "Armor wears down each time it breaks" (above). Each time the buffer breaks, max armor drops by 2 for the rest of the event.

**Decision:** Replace the flat-percentage defense and dodge formulas (below, 2026-05-19 —
now **superseded**) on both `Player` and `Enemy`.

- **DEF → armor buffer.** `_apply_defense()` no longer scales damage by `1 - DEF/100`.
  Instead each combatant carries an `armor` buffer (`max_armor` = effective DEF) that
  absorbs incoming damage before HP; only the overflow bleeds through. The buffer refreshes
  to full at the **start of each round** — `player.begin_turn()` for the player;
  `CombatEvent._on_round_started()` (subscribed to `game.player_turn_started`) for every
  living enemy, since enemies take damage during the player's turn. Immunity is impossible
  by construction: a single hit larger than the remaining buffer pierces straight to HP, no
  matter how high DEF climbs. The old 1-damage floor is gone — a fully-absorbed hit deals 0
  and produces no hurt flash/SFX (`armor_absorbed` fires a combat-log line instead).
- **AGI → decaying dodge.** `_roll_dodge()` still reads dodge chance as `AGI/100`, but that
  chance halves once per successful dodge already made **this round** (`_dodge_streak`,
  reset in `begin_turn()`). Only a *successful* dodge decays it, so an unrelated miss (a
  future blind/accuracy debuff) won't. Stops a high-AGI build variance-dodging an entire
  multi-attack round.

New signals: `Player.armor_changed` / `Player.armor_absorbed`, `Enemy.armor_changed`, drawn
by the GUI (`update_player_armor`, `update_enemy_armor`; a `PlayerArmorBar` and an `Armor`
overlay sprite on the enemy `HealthBar`). `armor` / `max_armor` / `_dodge_streak` are
transient combat state and are **not** saved.

**Date:** 2026-07-07
**Daily:** [[daily/2026-07-07]]
**Context:** The flat-percentage formula was legible but degenerate at the ceiling — every
DEF point is a flat 1% with no soft cap, so DEF 100 = literal immunity, and the planned
Sentinel is explicitly a DEF-stacking class. Dodge had a parallel problem: uncapped flat
chance let a high-AGI build occasionally no-sell a whole multi-attack round through variance,
undercutting the 5–8-turn attrition pacing. See [[ideas/def-refreshing-ward]] — "DEF as refreshing ward"
(2026-07-06) and "Consecutive-attack dodge decay" (2026-07-05).
**Alternatives considered:** Keep percentage but hand out less DEF in loot (holds the average
down but not the Sentinel's ceiling — tuning, not structure). A diminishing-returns curve
(soft cap but illegible — already shelved once). For dodge, a hard cap on chance (blunter,
less legible than per-round decay).
**Rationale:** The armor buffer soft-gates structurally instead of by tuning, stays
board-game legible ("50 armor eats 50 damage a round, then I bleed"), and auto-scales across
acts for free (a fixed buffer is huge vs Act 1 numbers, a rounding error vs Act 3 nukes).
It also makes DEF and AGI *complementary* rather than redundant: armor soaks flurries of
small hits and is weak to one big nuke; dodge is strong vs few big hits and decays under
flurries — two near-opposite enemy-design axes. Applied to enemies too for symmetry and to
give the same legible model to the whole combat surface.
**Trade-offs / risks:** If the buffer ever exceeds a round's *total* incoming, chip is fully
nullified for that round — immunity in a new coat. Self-correcting: multi-enemy rounds stack
past the buffer and the act scale-down erodes it, but base armor must stay modest enough to
*blunt* attrition, not erase it. Enemies have no clean per-round hook of their own, so their
refresh is driven externally from `CombatEvent`. Gear/enemy DEF values tuned for the old
percentage will need a balance pass.

---

## Per-hand weapon restriction, offhand moveset, and animated offhand weapons

**Decision:** Weapons declare where they may be equipped via `WeaponData.hand_restriction`
(`Enums.HandRestriction` — `MAINHAND_ONLY` / `OFFHAND_ONLY` / `EITHER`, default `MAINHAND_ONLY`).
The inventory routes equips accordingly: forced slots equip directly; an `EITHER` weapon opens a
**hand-selection interaction** in `InventoryPanel` that mirrors combat targeting — the WEAPON and
OFFHAND slot buttons highlight, `←/→` cycle the choice, `Space`/`Enter` (or clicking a slot)
confirm, `Esc` cancels — and the item is only removed from the bag on confirm, so cancelling never
loses it. A weapon sitting in the offhand uses a new `WeaponData.as_offhand_attacks` moveset if it
defines one, otherwise its normal `attacks`; the override is applied in `_build_hand_actions()`. The
old `WeaponData.offhand_attacks` is **renamed `locked_offhand_attacks`** (it means "what the *locked*
offhand does while THIS two-hander is in the mainhand", not "what this weapon does in the offhand").
Offhand weapons now **animate**: `_setup_equipment` wires an OFFHAND `Weapon` scene node the same way
as the mainhand but flips it (`node.scale.x = -1`) to mirror the mainhand animation, driven by new
`offhand_attack_performed` / `offhand_cast_performed` signals (kept separate so a hand only animates
on its own actions); `_do_attack`/`_do_cast` defer the offhand hit until the offhand weapon's
`hit_landed` / cast-finished, via parallel `_offhand_*` in-flight state. A cosmetic mirrored
`OffhandLayer` was added to the paper doll.
**Date:** 2026-07-03
**Daily:** [[daily/2026-07-03]]
**Context:** A weapon was hard-bound to the mainhand by `EquipmentData.slot`; there was no way to
author an off-hand-capable weapon nor for the player to choose a hand. Scoped in [[ideas/per-hand-weapon-restriction]]
("Per-Hand Weapon Restriction + Offhand Moveset"). This also retired the v1 limitation that only the
mainhand weapon animated (see the dual-action-combat entry below).
**Alternatives considered:**
- *Reuse `EquipmentData.slot` and add an `EITHER` sentinel slot* — rejected; the slot enum maps to
  concrete equipped slots, and a weapon still needs a concrete destination. A separate
  `hand_restriction` keeps slot meaning intact and defaults every existing weapon to `MAINHAND_ONLY`.
- *A modal popup / ConfirmationDialog for hand choice* — rejected in favour of reusing the existing
  keyboard target-selection UX (highlight + `←/→` cycle + confirm/cancel) the user already knows;
  it's consistent and needs no new scene.
- *Remove the item from the bag up-front (as the immediate-equip path does)* — rejected; deferring
  removal to confirm makes cancel/close a no-op that can't lose the item.
- *One shared `attack_performed` signal, filter by hand in the weapon node* — rejected; separate
  `offhand_*` signals mean each weapon node only reacts to its own hand with no per-node filtering.
- *Put `hand_restriction` on `EquipmentData`* — kept on `WeaponData` per the idea; non-weapon
  off-slot items (focuses) still route by their authored `slot`.
**Rationale:** `hand_restriction` on `WeaponData` with a `MAINHAND_ONLY` default is a zero-content-
change migration. The moveset override is a two-line branch in the existing `_build_hand_actions()`.
Mirroring by flipping the root `Weapon` node (not `_sprite`, which `_scale_sprite_to_viewport()`
overwrites) reuses the entire mainhand animation with no new art. The offhand animation path is a
structural parallel of the mainhand path, so `_do_attack`/`_do_cast` stay symmetric.
**Trade-offs / risks:** The offhand path duplicates the mainhand in-flight state and handlers rather
than fully generalizing per-hand — accepted for clarity over a larger refactor. `_rebuild_innate_
spell_names()` still only reads the mainhand weapon, so `get_castable_spells()` name-resolution
ignores an offhand weapon's innate spells (the offhand hand still registers them directly). The
hand-selection `_unhandled_input` coexists with `game.gd`'s; it's safe because game.gd's targeting
block is inactive outside `PLAYER_TURN` and the panel consumes its keys, with a `visibility_changed`
guard that cancels a dangling selection if the panel closes.

## Dual-action combat: per-hand action gating, explicit turn end, focus-granted casting

**Decision:** The player turn splits into two independently-gated action slots — **mainhand** (WEAPON slot) and **offhand** (OFFHAND slot). `Player` replaces its single `_actions` registry with per-hand registries (`_hand_actions[Hand]`, plus `_hand_attacks`/`_hand_spells` source lists) and `_mainhand_used`/`_offhand_used` flags reset by `begin_turn()`. `execute_action(hand, name)` no longer ends the turn: it runs the action and sets `_action_resolving`; `_process` clears that on resolve, marks the hand used, and emits `action_resolved(hand)`. **The turn ends only via the explicit `end_turn()`** (End Turn button or stun `pass_turn()`), which is now the sole place `_tick_statuses()` + `turn_ended` fire. A hand's action set is derived in `_rebuild_hand_actions()` from the item it holds: its `attacks`, plus the prepared repertoire iff the item is a **focus** (`grants_casting`), else a weapon's `innate_spells`; an empty hand falls back to a shared unarmed `Punch`. A two-handed weapon locks the offhand but supplies its supporting action(s) via `offhand_attacks`. Data model: `attacks` + `grants_casting` promoted from `WeaponData` to `EquipmentData`; `offhand_attacks` added to `WeaponData`. v1 keeps offhand actions **non-animating** (only the mainhand WEAPON scene animates).
**Date:** 2026-07-02
**Daily:** [[daily/2026-07-02]]
**Context:** Combat gave one action per turn — `execute_action` set `_turn_pending` and `_process` emitted `turn_ended` the moment it resolved, so turns were one click. [[ideas/dual-action-combat]] ("Dual-Action Combat", 2026-06-30) spec'd two per-hand slots as the player-side counterpart to enemy attack patterns. Spellcasting was an ungated free action independent of equipment; the user asked to fold it into the hand system so it, too, costs a hand.
**Alternatives considered:**
- *One flat action registry keyed by name, with a parallel hand map* — smaller diff, but a mainhand and offhand sharing an action name (two "Punch"es) collide in one dict. Rejected for per-hand registries, which make collisions impossible and hand-gating natural.
- *Auto-end the turn when both hands are spent* — fewer clicks, but the user chose **explicit End Turn always** (turn never auto-ends) for full control and to allow declining a hand.
- *Casting stays a baseline ungated action; a focus only adds a second casting hand* — rejected: the user wanted **no focus, no casting**, unifying casting into the same per-hand economy as attacks.
- *Two-handed weapon forfeits the offhand entirely* — rejected as too costly on action economy; a two-hander instead grants a supporting `offhand_attacks` action.
- *Animate offhand weapons now* — deferred to v2; `_do_attack`/`_do_cast` and the equipment signal wiring hardcode the mainhand WEAPON scene, so a second animating node is a larger change. v1 offhand actions (Brace/cantrip/punch) resolve without animation.
**Rationale:** `_turn_pending` conflated "an action is resolving, block input" with "end the turn on resolve"; splitting it into `_action_resolving` (gating) + explicit `end_turn()` is the enabler for everything else. Deriving each hand's actions from the equipped item in one `_rebuild_hand_actions()` (called on equip/unequip and spell-prep changes, never per turn) keeps a single source of truth and lets `game.gd`/`gui.gd` read per-hand attack/spell lists without re-deriving the focus rule. Casting reuses the existing prepared-repertoire + `get_castable_spells()` machinery; a focus is just `grants_casting = true` (set on `pyre_scepter`/`oak_staff`), so no new item content is needed. SELF Brace and the unarmed punch ride the existing `AttackData`/Effect pipeline with zero new plumbing. Mid-turn hand state never needs saving — `SaveManager.write` only runs after combat.
**Trade-offs / risks:** The CombatHUD scene must define `MainhandActions`/`OffhandActions`/`EndTurnButton` under `ActionMenu`; until then `gui.gd` auto-creates fallback nodes (usable but unstyled). The post-killing-blow window is racy — a mainhand kill can flip the event to RESOLUTION via `await death_finished` while `_process` still emits `action_resolved`, so `_on_player_action_resolved` guards on `PLAYER_TURN` **and** living enemies. Offhand weapons with their own swing animation are unsupported until v2 generalizes `_do_attack`/`_do_cast` per hand. A hand with an innate-spell weapon that isn't a focus still casts that innate spell (weapon channels its own), so "no focus, no casting" applies to the prepared repertoire, not weapon-innate spells.

## Enemy action patterns: data-driven optional move sequence over the `_perform_action` hook

**Decision:** Enemies gain an optional, looping **fixed-sequence** move pattern. New `EnemyMoveData` (name, description, `Target` enum `PLAYER`/`SELF`, `effects: Array[Effect]`, icon, sound) and `EnemyPatternData` (`moves: Array[EnemyMoveData]`) resources. `Enemy` carries an optional `pattern` export and a per-instance `_pattern_index` cursor; `_emit_attack()` is made pattern-aware — with a pattern it emits `move_performed(move)` and advances the cursor (wrapping), otherwise it keeps the legacy `attack(attack_damage)` behavior. Effect resolution lives in `game._on_enemy_move_performed()` (via a `CombatEvent.enemy_move_performed` relay), mirroring `_on_player_attack_hit`: it applies each effect with `source = enemy`, `target = player` (or the enemy itself for `SELF` moves).
**Date:** 2026-07-01
**Daily:** [[daily/2026-07-01]]
**Context:** Every enemy had exactly one hardcoded behavior via `_perform_action()`; there was no turn-to-turn variety and no way for an enemy to apply a status/self-buff/heal — only flat damage. [[ideas/enemy-attack-patterns]] ("Enemy Attack Patterns", 2026-06-30) spec'd a fixed sequence as the enemy-side counterpart to dual-action combat, chosen over weighted/reactive selection because a fixed order makes honest telegraphing trivial (peek the cursor).
**Alternatives considered:**
- *Reuse `AttackData` as the move type* (literal reading of ideas.md) — zero new class, but its `TargetMode` (`SINGLE_ENEMY`/`ALL_ENEMIES`) reads backwards from the enemy's side. Rejected for a dedicated `EnemyMoveData` with enemy-centric `PLAYER`/`SELF` targeting, which also future-proofs enemy authoring.
- *Weighted / reactive (HP- or player-state-driven) selection* — more organic but harder to telegraph honestly; deferred to a later extension per ideas.md.
- *Enemy applies effects directly* — enemies hold no player reference (`take_turn()` takes no args), so the game owns resolution exactly as it does for the player.
**Rationale:** `_emit_attack()` is the single emission seam for **both** the base enemy and animation-gated ones — Skeleton's `.tscn` fires `_emit_attack` from an animation method track at the hit frame — so routing patterns through it means animated enemies need **no code change**; attaching a `pattern` just works. The system is **additive**: subclasses needing code-driven behavior (boss phases, conditional AI) still override `_perform_action()`. `enemy_attack_hit` is re-emitted for damage-bearing player moves so equipment retaliation procs keep firing; damage still flows through `player.take_damage` (DEF mitigation + HP bar) and drives `player_damaged` procs. Registered in the content-editor schema, so patterns are MCP-authorable.

**Follow-up (2026-07-01) — no explicit telegraph HUD.** The pattern system was originally framed around telegraphing the *next* move on the HUD (`peek_next_move()` was added for it). That HUD is **dropped, not deferred**: patterns are meant to be learned through play — the wind-up animation and applied status icons are the telegraph, per the **Combat Feel & Pacing** principle ("the player learns what those states mean through experience"). `peek_next_move()` stays as a code-only accessor (tests/debug); no UI consumes it. Fixed-over-weighted remains the v1 choice on its own merits (simpler, learnable, authorable), independent of the dropped "peek is free" argument.
**Trade-offs / risks:** Enemies expose only `DEFENSE` as a base stat (`_get_base_stat`); STR/CON/etc. evaluate to 0 in `StatExprEval`, so move `DamageEffect` expressions must use literals or `max_health`/`health`, not `strength`-style terms — a real enemy stat block is future work. Per-move `sound` is authorable but not yet wired into animation-gated enemies (they keep their own sfx).

## End-of-act transition: shrine becomes an "EndAct" town that swaps the world map

**Decision:** The terminal `ShrineMapNode` is renamed to `EndActMapNode` (event `ShrineEvent` → `EndActEvent`) and reframed as an end-of-act **town hub**. Reaching it opens a `TownPanel` whose services are **Temple** (the existing `ShrinePanel` ascension) and **Travel Onward**. Travelling onward swaps the live `WorldMap` scene for the node's `next_act_scene` (a new act), or — when that export is empty — wins the run. **Run-ending victory moves off the boss** onto the final act's end-act node.
**Date:** 2026-06-27
**Daily:** [[daily/2026-06-27]]
**Context:** The run is designed as three acts ([[ideas/run-structure-and-act-progression]]) but the code had one hand-authored map and no act machinery; the shrine sat as an unreachable terminal node after the boss, which itself hard-ended the run on `_on_boss_defeated`. We wanted the end of an act to actually load the next act, and the shrine to grow into the planned town hub.
**Alternatives considered:**
- *One big map with act "regions"* — no scene swap, but can't reset node graphs per act and bloats a single hand-authored scene. Rejected.
- *Data-driven `ActData` resource selecting a generic map* — more uniform, but each act's graph (positions/connections/node types) is hand-authored, so a reusable parametric map needs procedural generation we don't have. Deferred.
- *Keep boss = victory* — leaves the town unreachable and blocks multi-act. Rejected; victory now belongs to the end-act node.
**Rationale:** `EndActMapNode` keeps mirroring `ShopMapNode` (bypasses the floor pool) and gains `next_act_scene: PackedScene`. `EndActEvent` stays in `RUNNING` while the town is open and emits `town_requested`; `game.gd` shows `TownPanel`, routes **Temple** to the unchanged `ShrinePanel` (ascension now applied **live** during the visit, not at event resolution, so the player can keep using the town), and **Travel Onward** calls `EndActEvent.on_travel_onward()`. The single return-to-map point `game.gd._on_dungeon_complete()` branches: an `EndActMapNode` routes to `_advance_to_next_act()`, which `GUI.swap_world_map(next_act_scene)` (frees the old map, instantiates the next named `WorldMap` so save paths stay valid, its `_ready()` rebuilds the floor pool + resets) or `_enter_victory()` when there is no next act. Save tracks `current_act` + `active_act_scene_path` so Continue rebuilds the correct act map before `apply_state_dict`; `RunSaveData.VERSION` → 2.
**Trade-offs / risks:** A scene can't `ext_resource` itself, so the placeholder act 2 is a standalone copy (`world_map_act2.tscn`) rather than a literal self-loop; real acts are authored later. The act boss now plays its `on_victory` dialogue but no longer ends the run, which may read oddly until per-act bosses get their own flavor. `swap_world_map` must detach the old node synchronously (not just `queue_free`) or the new map gets auto-renamed and saved paths break. Town services beyond Temple/Travel (shops, blacksmith) are stubbed for later. New `class_name`s need a `godot --import` pass before headless `--check-only` recognizes them.

## Shrine ascension: hand-placed checkpoint + gold tithe (Phase 2)

**Decision:** Patron-saint tier ascension is delivered by a generic `ShrineEvent` reached through a hand-placed `ShrineMapNode`, where the player pays a gold tithe to `ascend_patron()` (replace, never stack) or leaves keeping gold and tier.
**Date:** 2026-06-21
**Daily:** [[daily/2026-06-21]]
**Context:** Phase 1 shipped saints at tier 1 with `ascend_patron()`/`_patron_tier_index` already in place but no in-world trigger. Phase 2 needed the event, the choice UI, and a way for shrines to appear — the original spec ([[ideas/character-creation-layers]]) also wanted an "act" concept the codebase lacks.
**Alternatives considered:**
- *Shrine as a random `FloorEventPool` slot* (like combat/rest) — data-driven placement, but unpredictable and would force an "act"/depth concept to decide which tier/when. Rejected for now.
- *Per-saint authored shrine resources* — custom flavor per saint, but multiplies content authoring; rejected in favor of one generic shrine.
- *Decline grants gold; ascend is free* (journal's original framing) — rejected by the user in favor of "ascend costs gold, decline keeps gold," which reads as a clearer dark-bargain.
**Rationale:** `ShrineMapNode` mirrors `ShopMapNode` — it carries `shrine_scene` + `ascension_cost` and bypasses the floor pool, so no "act" machinery is needed; each shrine just advances one tier via the existing `ascend_patron()`. It is placed as a **between-acts checkpoint** (act-1 end nodes funnel through it into the boss), leaving room to grow into a hub later. `ShrineEvent` reads the active saint at runtime through new public `Player` accessors (`get_patron`/`can_ascend_patron`/`get_active_tier`/`get_next_tier`) and emits `shrine_requested(...)`; `game.gd` shows `ShrinePanel` and routes the choice back via `on_shrine_choice(ascend)`. Replace-not-stack is inherent — `ascend_patron()` does `remove_blessing(current) → add_blessing(next)`. Ascension persists through the existing `_patron_tier_index` save field.
**Trade-offs / risks:** Placement and `ascension_cost` are hand-authored per node (no auto-scaling by act yet). Using placeholder rest-node art. No-patron / final-tier players get a "silent" shrine (Leave only) rather than an alternative reward. New `class_name` scripts require a `godot --import` pass before headless `--check-only` recognizes them.

## Three-layer character identity: Class + Background + Patron Saint

**Date:** 2026-06-07
**Daily:** [[daily/2026-06-07]]
**Context:** Character creation only picked a class. `journal/ideas.md` (2026-05-30) proposed a three-part build identity — Class (*what you can do*), Background (*who you were*), Patron Saint (*what watches over you*) — to deepen build variety and theme. Needed data shapes, player integration, content-editor authoring, and a hand-built creation UI.
**Alternatives considered:**
- *Patron saint as `lineage_id` only* (journal's original) — no wrapper; reconstruct a saint by grouping loose `BlessingData` by string id. Rejected: the selection UI and content editor would have to group by string, and there's no home for the saint's own name/description distinct from tier 1.
- *Background passive as pure explicit fields* — can't express conditional/proc passives. *Background passive as pure `subscriptions`* — economy multipliers (gold reward, shop price) don't fit the signal bus; they're read at specific call sites.
- *3-column single-screen creation UI* — shows all picks at once for synergy reasoning, but the user chose a wizard for a simpler per-step flow.
**Rationale:** `PatronSaintData` is a wrapper resource (`display_name`/`description`/`icon` + `tiers: Array[BlessingData]` of length 3) **and** `BlessingData` gains a `lineage_id: StringName`. The wrapper is one pickable/editable unit and makes ascension trivial (`saint.tiers[n]`); `lineage_id` lets the runtime identify the active saint tier and future-proofs branching evolutions. `BackgroundData` is a hybrid: `stat_modifiers` (signed — drawbacks allowed) + an optional `passive: BlessingData` (reuses the verified `add_blessing`/`get_effective_stat` path) for behavioral effects, plus explicit `starting_gold` and `gold_reward_multiplier`/`shop_buy_multiplier`/`shop_sell_multiplier` floats read by `game.gd._apply_rewards` and `shop_event.gd`. `Player.initialize()` gained optional `background`/`patron` params (default `null` → back-compatible); `_setup_background`/`_setup_patron` mirror `_setup_starting_blessings`. The creation UI is a hand-built 4-step wizard (Class → Background → Saint → Confirm) that resizes with the viewport. Both new resources are pure schema-driven in the content editor (no React code).
**Trade-offs / risks:** A saint's `lineage_id` and each tier's `lineage_id` must be kept in sync (the create-saint skill does this). Background has two stat-shift surfaces (its own `stat_modifiers` + its passive's). Saint *tiers* live in `resources/patron_saints/tiers/` and background passives in `resources/backgrounds/passives/`, kept out of the general blessing pool so unique saint shapes can't leak into random rewards. **Shrine ascension is deferred to Phase 2** — it needs a new event type and an "act" concept the codebase lacks; Phase 1 ships saints at tier 1 (fully playable) with `_patron_tier_index` and `ascend_patron()` already in place. The sample Saint of Ambush expresses its tiers via `stat_modifiers` + a tier-3 heal-on-kill subscription; the "first attack deals Nx damage" proc described in ideas.md needs a new effect type (future work).

## Authored dungeon floors with polymorphic slot system

**Date:** 2026-05-23
**Daily:** [[daily/2026-05-23]]
**Context:** `DungeonMapNode.generate_event_configs()` previously picked events randomly from per-type JSON directories — no authoring control over floor shape, pacing, or the sequence of event types. The miniboss was also appended inside the depth loop, producing N−1 minibosses per dungeon (latent bug).
**Alternatives considered:** Three separate floor types (ScriptedFloor, WeightedFloor, HybridFloor) — rejected because you can't mix modes per-slot; would also produce three sidebar entries where one suffices. GDScript subclass hierarchy for slot types — attempted but abandoned because Godot's headless `--script` mode doesn't propagate `class_name` registrations between scripts compiled on-demand, causing cascading "base class not found" errors.
**Rationale:** Single `FloorSlot` resource with a `type` enum (FIXED / RANDOM_TYPE / WEIGHTED) and all fields on the same class. Each slot in a `DungeonFloorData` array can independently be any of the three modes. Assignment to world-map nodes at run-start via `FloorEventPool` + seeded `RandomNumberGenerator` on `WorldMap`; DungeonMapNode accepts a specific `floor` override OR `floor_tags` for filtered random selection. Resolves to a cached `_resolved_event_configs` array once per world-map load, then `generate_event_configs()` just returns it — no changes to `game.gd`'s sequencing machinery.
**Trade-offs / risks:** All three slot modes' fields are always visible in the editor (slightly noisy); FIXED-only used fields are wasted space. GDScript headless compilation ordering constrains how resource scripts may reference each other — custom classes used as typed Array elements must be in the same script as the array or use untyped `Array` + annotations.json entry. BossMapNode is untouched — it still loads a single event directly; can be migrated to a 1-slot floor later.

---

## Events exposed in content editor via .tres-wraps-JSON wrappers

**Date:** 2026-05-22
**Daily:** [[daily/2026-05-22]]
**Context:** Event JSON files (`resources/events/*/`) were invisible in the content editor. They can't go through the schema-driven ResourceForm because their data structure is in JSON, not `.tres`. Need a path into the sidebar without rewriting the event runtime (which loads by JSON path strings from `DungeonMapNode` and friends).
**Alternatives considered:**
- Convert event JSON to pure `.tres` Resource subclasses — type-safe but requires runtime changes everywhere JSON paths are used (`DungeonMapNode.combat_json_dir`, etc.) and more Godot-side boilerplate.
- Expose events via a separate "Events" tab with direct JSON listing from the sidecar — simpler but doesn't get the schema-driven sidebar, `.tres` watcher, or where-used index.
**Rationale:** Same pattern already validated by DialogueData v2: a thin `.tres` wrapper holds `display_name` + `event_path`. Runtime stays unchanged (DungeonMapNode reads the JSON path directly). The wrapper integrates with the schema-driven sidebar and opens a custom EventEditor view per type.
**Trade-offs / risks:** The `.tres` and `.json` files can drift if someone edits the JSON externally — accepted. Display name on the wrapper is purely editor-side metadata, not visible in-game.

---

## Dialogue storage: DialogueData .tres wraps JSON tree

**Date:** 2026-05-22
**Daily:** [[daily/2026-05-22]]
**Context:** Building a content editor graph view for dialogues. Dialogues are JSON files; the content editor is schema-driven from `.tres` Resources. Needed a way to list dialogues in the sidebar, persist graph layout (node x/y positions), and integrate with the schema system — without rewriting the entire dialogue runtime.
**Alternatives considered:**
1. Convert dialogues fully to Godot Resources (`DialogueData` with `Array[DialogueNode]`). Full schema integration. But Godot Resources aren't great for sparse graphs with string-id cross-references; would need separate files per node or complex inline structures.
2. Pure JSON editor — a standalone editor route that reads/writes JSON directly, no .tres involvement. Simpler but doesn't integrate with the sidebar type list, `+` creation button, or where-used index.
3. **Hybrid (chosen):** `DialogueData.tres` holds metadata (`display_name`, `dialogue_path`, `node_positions_json`) and points at the existing JSON. The schema system sees a normal resource class; the content editor detects `DialogueData` and swaps in a custom React Flow graph view instead of the generic form.
**Rationale:** Hybrid keeps the runtime untouched — `DialoguePanel` still parses JSON directly, and `DialogueEvent` falls back to `data["dialogue"]` if `dialogue_data` is null. Graph layout persists on the .tres without touching the dialogue contract. The custom editor view is the only frontend special-case; all sidebar/creation/listing machinery works for free.
**Trade-offs / risks:** `DialogueData` is the only content type with a custom editor view (others use the generic `ResourceForm`). A new contributor might not expect this. The mapping is in `App.tsx` and is obvious. Dialogue JSON is also the only content type not round-tripped through `io_read/io_write.gd` — the sidecar reads/writes it directly with `fs.readFileSync/writeFileSync`.

---

## Flat-percentage defense and dodge formulas

**Date:** 2026-05-19
**Daily:** [[daily/2026-05-19]]

> **Superseded (2026-07-07)** by "DEF is a refreshing per-round armor buffer; AGI dodge
> decays within a round" (above). DEF is no longer a percentage — it's an armor buffer that
> absorbs damage before HP and refreshes each round; dodge chance now decays per successful
> dodge within a round. The legibility goal below still holds; only the formulas changed.

**Decision:** `DEF` and `AGI` are both direct percentages. `DEF = 50` means 50% damage resistance. `AGI = 15` means 15% dodge chance. No scaling constants.

```
_apply_defense: damage * (1.0 - clamp(DEF / 100.0, 0, 1))  — floor 1 (player), 0 (enemy)
_roll_dodge:    randf() < clamp(AGI / 100.0, 0, 1)
```

**Context:** The prior formula (`DEF / (DEF + 100)`) was a diminishing-returns curve — not legible without a graph. Players couldn't reason about what their DEF stat actually meant. The dodge formula used a separate `DODGE_AGI_FACTOR` constant for the same reason. See [[ideas-archive.md]] — "Defense & Dodge Formula" (2026-05-15).

**Alternatives considered:** Diminishing-returns formula (`DEF / (DEF + SCALING)`) — already implemented and shelved. Offers a natural soft-cap without explicit clamping, but the relationship between stat and outcome is opaque.

**Rationale:** The player should be able to look at their stat sheet and immediately know their effective protection: "50 DEF, I take half damage. 15 AGI, I dodge 15% of attacks." The formula stays constant across the run — tier progression is expressed through gear values, not formula complexity.

**Trade-offs / risks:** Linear scaling means high-DEF builds can reach immunity at DEF 100. Gear values calibrated for the old formula will need retuning — default 50 DEF is now 50% resistance vs ~33% under the old formula.

---

## Run-state reset pattern

**Date:** 2026-05-08
**Daily:** [[daily/2026-05-08]]

**Decision:** Per-run teardown lives in two explicit reset methods — `Player.reset_run_state()` and `Game._reset_run_state()` — called at the top of every "begin a run" entry point (`_on_character_created`, `_on_continue_requested`). `initialize()` and `apply_save_dict()` both delegate to `reset_run_state()` rather than maintaining their own teardown blocks.

**Context:** After the spell system landed, starting a new run after a death produced zero spells. Root cause: `_on_player_died` → `_exit_event()` sets `_dungeon_locked = true`; `_enter_game_over()` skips `_exit_dungeon()`, so the lock survives through Main Menu into the next `initialize()`, where `_inventory.equip()` silently returns early. Three other latent leaks were co-present: health label showed negative HP on lethal hits; `prep_slots` wasn't reset so `_prepared_spells` stayed size 0 after a clear; `Game.round_number` and stale enemy HUD bars were never cleaned between runs.

**Alternatives considered:**
- `_inventory.set_dungeon_locked(false)` at the top of `initialize()` — fixes the immediate symptom in one line but leaves the other leaks, and leaves duplicate teardown in `initialize` vs `apply_save_dict`.
- Reset on `_enter_game_over()` / `_enter_victory()` — would clear state at the right time but means entering a terminal state has a side-effect of resetting the entity, which is surprising. Better to reset at the *start* of a new run than the *end* of the old one.

**Rationale:** A single-owner contract is easier to audit than teardown scattered across three methods. `reset_run_state()` is also the right seam for future testing — any test that needs a "clean player" calls one method. The refactor *removed* code (duplicate blocks in `initialize` and `apply_save_dict`) rather than adding it.

**Trade-offs / risks:** `reset_run_state()` is now public on `Player`, which means callers outside `initialize` could invoke it mid-run. Acceptable — it's a deliberate API, not an internal detail. No observed risks on the Continue path: `reset_run_state()` unlocks the inventory, then `apply_save_dict` re-equips from save data (which bypasses the lock), then `_on_continue_requested` re-locks when re-entering a dungeon.

---

## Spell casting system — foundation design

**Date:** 2026-05-08
**Daily:** [[daily/2026-05-08]]

**Decision:** Spells are `SpellData` resources (mirrors `AttackData`), registered as player actions and routed through the existing targeting machinery and `execute_action` path. All casts — including cantrips — end the turn. Mana mirrors health: `max_mana = effective_SPI × mana_modifier + class_mana_bonus`, recalculated at every `_recalculate_max_health` call site. `spell_cost_multiplier: float = 1.0` on `EquipmentData` is applied multiplicatively across all equipped pieces at cast time. A new `OFFHAND` slot (value 6, appended to avoid integer drift on existing `.tres` files) is added but no two-handed lock is wired yet.

**Scope for this pass:** mana resource, `SpellData`, OFFHAND slot, prep slots (mirrors consumable belt pattern), innate weapon spells (registered on weapon equip alongside attacks), `spell_cost_multiplier`, mage armor via `BlessingData.stat_modifiers`. Tomes / learn UI / class affinity loot tags / two-handed offhand lock / spell animations are deferred.

**Alternatives considered:**
- Cantrips as free actions (separate dispatch, no turn end): rejected — violates the `execute_action`-as-single-turn-end invariant documented in [[design.md]]; adds a branch that has to be maintained across all casting contexts.
- `spell_cost_multiplier` as a derived stat via `Enums.Stat`: considered, but spell cost is not a character stat — it's a scaling coefficient that belongs on item data and is only relevant at cast time. Keeping it on `EquipmentData` is correct scope.
- Separate `SpellRegistry` node for the spell roster: rejected — the player already owns an analogous `Inventory` with consumable belt patterns. Keeping spell state on `Player` maintains the scoped-ownership principle.

**Rationale:** Reusing `execute_action` / targeting / `Effect.apply` means spell casting inherits all existing infrastructure (targeting indicators, turn sequencing, effect pipeline, save/load hooks) with minimal new code. The consumable-belt → prep-slot isomorphism means the UI pattern and dungeon-lock enforcement are already proven.

**Trade-offs / risks:** `_actions` is a flat namespace; attack and spell names must be globally unique within a run (enforced by `push_warning` at registration). The prep UI in `InventoryPanel` is dynamic (no scene node) — layout is functional but unpolished; needs scene-level positioning once visuals are designed.

---

## Save / Load system

**Date:** 2026-05-05
**Daily:** [[daily/2026-05-05]]

**Decision:** Single-slot auto-save to `user://save.tres` (`RunSaveData extends Resource`). Save fires after every event completion (after rewards are applied). Permadeath: save is cleared on death and on victory. Players can start a New Run (with confirmation if a save exists) or Continue from the main menu.

**Alternatives considered:**
- JSON (`user://save.json`): simpler to inspect but loses static typing and schema drift protection; doesn't fit the Resource-heavy codebase.
- Regenerating dungeon event configs on load: cheaper but unsafe — `DungeonMapNode.generate_event_configs()` uses `randi()` and is non-deterministic. Scene paths + data dicts are stored in the save instead.
- Mid-event saves: deferred to a later pass. The save-on-event-complete design makes this out of scope for v1.

**Rationale:** Resource-based save is consistent with how all authored data (`EquipmentData`, `BlessingData`, etc.) is already handled. Serialisation delegates to the entities themselves (`Player.to_save_dict` / `apply_save_dict`, `Inventory.to_save_dict` / `apply_save_dict`) honouring the "Player owns everything about itself" principle from the 2026-05-02 design session.

**Trade-offs / risks:**
- `StatusInstance.source` (Node ref) cannot be serialised. It is null after load; `StatExprEval` falls back to zeros for source stats. Safe for all authored flat-expression statuses.
- World map node identity is by NodePath relative to the WorldMap node. If the `.tscn` graph is edited between sessions, stale paths log a warning; the save is not automatically invalidated (silent data loss risk if a node is renamed).
- Save schema version is `RunSaveData.VERSION = 1`; mismatches discard the file.

---

## Effect System v2: lifecycle signal bus, statuses, blessings, and equipment procs

**Date:** 2026-05-02
**Daily:** [[daily/2026-05-02]]

**Decision:** Expand the Effect pipeline along three axes without changing the core `Effect.apply(source, target)` contract:

1. **Lifecycle signal bus on `game.gd`.** `game.gd` publishes a comprehensive set of lifecycle signals covering every game-state and turn-state transition: `player_turn_started`, `player_turn_ended`, `enemy_turn_started(enemy)`, `enemy_turn_ended(enemy)`, `event_started(event)`, `event_completed(event)`, `combat_wave_started`, `combat_wave_completed`, `player_attack_hit(attack_data, targets)` (re-emit), `enemy_attack_hit(enemy, damage)` (re-emit), `player_damaged(amount)`, `enemy_damaged(enemy, amount)`, `enemy_died(enemy)`, `consumable_used(data)`. Statuses, blessings, and equipment procs subscribe to whichever signals they need; nothing else owns its own tick loop.

2. **`Combatant` base / mixin.** Extract `_active_buffs`, `_active_statuses`, `apply_buff`, `apply_status`, `remove_status`, `_tick_statuses`, `get_effective_stat`, and the buff/status signals into a shared `Combatant` base (or composition node — to be decided at implementation time; prefer the lower-churn option). Player and Enemy each connect their own status tick to the appropriate `*_turn_ended(self)` signal from the bus. Enemy gains full parity — `BuffEffect` against an enemy stops being a no-op.

3. **Status as a tagged, Effect-driven entity.** A new `StatusData` resource holds:
   - `tag: StringName` — e.g. `"poison"`, `"bleed"`, `"stun"`, `"regen"`, `"burn"`
   - `display_name: String`, `icon: Texture2D`
   - `duration: int` — turns; `-1` = never ticks down (does **not** by itself imply run-permanence — see `persistence`)
   - `stat_modifiers: Dictionary` — optional flat stat layer while active
   - `prevents_action: bool` — combatant skips its turn
   - `on_apply: Effect`, `on_tick: Effect`, `on_expire: Effect` — any may be null
   - `stack_policy: enum { REFRESH, STACK, MAX_DURATION }` — default `REFRESH` *(superseded 2026-07-21 — removed; all statuses are stack-based, see "Statuses unify on stacks" above)*
   - `persistence: enum { COMBAT, PERSISTENT }` — default `COMBAT`; whether the status survives a fight (added 2026-07-08, see "Combat-inflicted statuses clear at combat end" above)
   - `suppresses_armor_refresh: bool` — default `false`; while any active status has this set, the bearer's `refresh_armor()` is skipped (Shatter). Added 2026-07-09, see "Elemental & martial status-verb systems" above
   - `subscriptions: Dictionary` — signal-name → Effect, wired to the lifecycle bus on apply and disconnected on removal/clear, mirroring `BlessingData.subscriptions`. For *reactive* statuses; per-turn ticks stay on `on_tick`. Added 2026-07-09

   New `StatusEffect extends Effect` applies a `StatusData` via `target.apply_status(data, source)`. The existing `BuffEffect` becomes a thin wrapper that constructs an inline `StatusData` carrying only `stat_modifiers` and `duration`, so all existing `.tres` files load unchanged.

4. **Run-long blessings live on `Player`.** A new `_blessings: Array[BlessingData]` array on Player, summed into `get_effective_stat()` alongside equipment and active statuses. `BlessingData extends Resource` carries `display_name`, `description`, `icon`, optional `stat_modifiers`, and an optional `subscriptions: Dictionary[StringName, Effect]` mapping bus signal name → Effect to fire when that signal fires. `Player.add_blessing(data)` wires its subscriptions to `game.gd` lifecycle signals; `remove_blessing(data)` disconnects them. Blessings are never ticked. Acquired via `event.rewards.blessings: Array[BlessingData]` (extends the existing reward dict shape) and via `PlayerClassData.starting_blessings`.

5. **Equipment passives — four kinds, all on `EquipmentData`.**
   - `stat_modifiers: Dictionary` — already exists, unchanged.
   - `on_equip_effects: Array[Resource]` / `on_unequip_effects: Array[Resource]` — fired by `Equipment._on_equipped()` / `_on_unequipped()` (currently empty extension hooks, `equipment.gd:42-47`).
   - `proc_effects: Array[ProcDef]` — `ProcDef` holds `trigger: StringName` (a bus signal name), `chance_expression: String` (default `"1.0"`), and `effect: Effect`. On equip, the Equipment node subscribes to `game.gd` for each proc's trigger; the handler rolls the chance and calls `effect.apply(player, target_from_signal_payload)`.
   - `conditional_modifiers: Array[ConditionalModifier]` — `{stat, amount_expression, guard_expression}`. `Player.get_effective_stat()` evaluates each guard via `StatExprEval` per call; if true, the amount is summed in. Per-call cost is bounded by `StatExprEval`'s compile cache.

**Context:** The current Effect pipeline handles one-shot active application (damage, heal, flat-N-turn buff) but is inert for reactive gameplay. Enemies have no buff system — `BuffEffect` against an enemy silently no-ops. There is no concept of named statuses with rich behaviour (Poison ticks per turn, Stun skips a turn, Bleed procs on hit). Equipment cannot react to combat events. There is no run-state layer for permanent boons. Addressing each gap in isolation would invent separate tick loops and subscription mechanisms, producing several uncoordinated event systems. Unifying around a single lifecycle signal bus on `game.gd` lets every reactive system share one pattern: subscribe to a signal, run an Effect.

**Alternatives considered:**

- **(a) Extend `_active_buffs` schema in-place** with `on_tick_callable`, `prevents_action`, etc. Rejected: leaves enemies without parity, doesn't unify equipment procs or blessings, and `Array[Dictionary]` grows unwieldy. `StatusData` as a Resource is authorable in `.tres` files.
- **(b) Per-system signal bus** (Player has its own, Enemy its own, equipment its own). Rejected: every new feature must wire into N buses; cross-system rules ("blessing X buffs whenever an enemy is poisoned") are impossible without bridges.
- **(c) Hardcoded status enum** with behaviour in code. Rejected — per established direction, the Effect pipeline is preferred over enum dispatch (see effect-pipeline entry, 2026-04-27).
- **(d) `RunState` node sibling to `DialogueConsequences`** for blessings. Rejected: Player owns "everything about itself" so save/load has one authoritative source (user decision, 2026-05-02).
- **(e) Autoload event-bus singleton.** Rejected: `game.gd` is already the orchestrator; a parallel autoload duplicates that role and violates the established "game.gd is the brain" invariant.

**Rationale:** The lifecycle signal bus is the load-bearing idea — once it exists, statuses, blessings, equipment procs, and future reactive systems all collapse into the same pattern: a Resource naming a signal and carrying an Effect. New reactive content is authored entirely in `.tres` files. A `Combatant` base eliminates the Player/Enemy asymmetry. `StatusData` cleanly absorbs existing `_active_buffs` semantics (flat-stat-for-N-turns is `StatusData` with only `stat_modifiers`) while also expressing Poison (`on_tick = DamageEffect`), Stun (`prevents_action = true`), and Regen (`on_tick = HealEffect`). Blessings on Player keep run-state authoritative on the entity that survives the run; the `subscriptions` dict makes reactive blessings a one-line authoring task. Equipment proc/conditional types reuse `StatExprEval` for chance rolls and guards, consistent with all other formula evaluation.

**Implementation phases (deferred — see [[daily/2026-05-02]]):**

1. Lifecycle signal bus on `game.gd` — declare signals, emit at existing transition points; add `Subscription` helper (`scripts/subscription.gd`). Behaviour-neutral.
2. `Combatant` base/mixin — extract from Player; Enemy adopts. Verify combat unchanged.
3. `StatusData` + `StatusEffect` — author MVP statuses (poison, bleed, stun, regen); convert `BuffEffect` to wrapper; fix `_recalculate_max_health()` omission; replace `buff_applied`/`buff_expired` with `status_applied`/`status_expired`.
4. Status HUD — icon row with duration counters; `prevents_action` wired into turn loop.
5. Equipment passives — all four kinds on `EquipmentData`; subscription wiring in `Equipment`.
6. Blessings — `BlessingData`; `Player.add_blessing`/`remove_blessing`; `event.rewards.blessings`; `PlayerClassData.starting_blessings`.
7. Save/load shape — verify `_active_statuses` and `_blessings` as `Resource` arrays serialise cleanly.

**Trade-offs / risks:**

- **Signal-bus surface area.** Many signals; each must emit at the right point. Mitigation: `game.gd` emits only (never consumes its own bus); subscribers own connect/disconnect. Document the full contract in the `game.gd` header.
- **Subscription leaks.** Every status/blessing/proc holds a `game.gd` connection. Must disconnect on removal/expiry/unequip. Mitigation: `Subscription` helper (signal + callable pair); removal is mechanical.
- **Stack semantics require per-status authoring.** Default `REFRESH` is correct for most cases; `STACK` (e.g. Bleed) must not crash the HUD. Mitigation: cap *visible* stack count in HUD; logic stays uncapped. *(Superseded 2026-07-21 — policies removed; every status is stack-based, cool-down set by `stack_decays`/`burst_on_turn_start`.)*
- **`apply_buff` doc/code drift.** `character.md:530` claims `apply_buff` emits `stats_changed`; actual `player.gd:399` does not call `_recalculate_max_health()` — CON buffs do not update max HP until next equip change. Fix in phase 3.
- **Conditional modifier per-frame cost.** Bounded by `StatExprEval` compile cache; dirty-flag optimisation available later if needed.
- **Phase ordering is strict.** Each phase must land independently and pass existing combat (Skeleton, SkeletonLord) before the next begins. Do not interleave.

---

## AnimationPlayer as the single animation driver; AnimatedSprite2D as a passive renderer

**Date:** 2026-05-01

**Decision:** `AnimationPlayer` is the single timeline driver for every animated entity. `AnimatedSprite2D` holds sprite frames but is never called from script — instead, `AnimationPlayer` clips drive it via method tracks (`Sprite.play("idle")` etc.). Scripts hold one `_anim_player` reference, call `_anim_player.play(clip_name)`, and react to `animation_finished(name)`.

**Context:** Animation was split across two systems: `AnimatedSprite2D` drove idle/hit/death directly from script; `AnimationPlayer` drove the attack via a method track. This meant two separate `animation_finished` handlers per entity and no way to layer additional effects (modulate, scale, hitstop, screen shake, pauses) without more ad-hoc code. Adding a longer post-death pause, a scale punch on impact, or a frame-timed SFX cue required the timeline model that `AnimationPlayer` provides.

**Alternatives considered:** (a) Keep the hybrid — cheap but blocks every effect the user wants to add. (b) Fully drive `AnimatedSprite2D.frame` via property tracks rather than calling `Sprite.play()` — more precise frame control but defeats the SpriteFrames speed/duration authoring already in place.

**Rationale:** The attack clip already used this pattern (method track → `Sprite.play()`). Extending it to idle/hit/death is uniform and low-risk. Scripts become thinner: one connection, one handler, one call site. Clip length in `AnimationPlayer` becomes the truth source for timing — a post-death pause is a timeline extension, not a code timer. Layered effects (scale, modulate, screen-shake method calls) can be added per-clip in the Godot editor without touching script.

**Trade-offs / risks:** Per-weapon attack durations are now baked into `weapon.tscn`'s `AnimationLibrary` (currently a single 0.2s clip). If different weapons need different swing timings, the path is a `WeaponData.animation_library: AnimationLibrary` field that `Weapon._ready()` assigns — out of scope for now but the design supports it cleanly.

---

## Effect pipeline: composable, data-driven attack effects via Expression formulas

**Daily:** [[daily/2026-04-27]]

**Decision:** Attack effects are modelled as a `Effect` base `Resource` with a virtual `apply(source, target)` method, subclassed per behaviour (currently only `DamageEffect`). Each `AttackData` carries an `effects: Array[Resource]` that is iterated by `game.gd` across all resolved targets. `DamageEffect` stores a `damage_expression: String` (e.g. `"strength * 0.5"`) evaluated at runtime using Godot's `Expression` class against the source's six stats as named variables. The array is typed `Array[Resource]` rather than `Array[Effect]` throughout.
**Date:** 2026-04-27
**Context:** The previous attack flow was hardcoded — `game.gd._on_player_attack_action` hit the first living enemy for a flat damage value computed inside `player._calculate_damage()`. Introducing per-weapon attack moves (Slash, Cleave, future status effects) required a data-driven pipeline where the formula and behaviour could be authored in `.tres` files without touching GDScript.
**Alternatives considered:** (a) Hardcode damage branches as an enum on `AttackData` (`DAMAGE_FLAT`, `DAMAGE_STR_HALF`, etc.) — rejected: every new formula requires a code change and a new enum value; Expression removes that ceiling. (b) `Array[Effect]` typed export — rejected: Godot's `.tres` serializer can represent `Array[Resource]` unambiguously, but `Array[Effect]` with a custom class_name type produces ambiguous text serialization and can lose sub-resource references when the script is reloaded before the resource. `Array[Resource]` with explicit `as Effect` casts at call sites avoids this entirely. (c) Subclass per attack formula (`SlashEffect`, `CleaveEffect`) instead of an expression string — rejected as over-engineering; Expression handles arbitrary stat combinations at authoring time with no extra code.
**Rationale:** `Effect.apply(source, target)` is the smallest possible contract — two nodes, no return value. It lets `DamageEffect`, future `StatusEffect`, `HealEffect`, etc. live in separate files without any changes to the pipeline in `game.gd` (which just iterates `attack_data.effects` and calls `apply`). `Expression` compilation is cached on the `DamageEffect` instance and only re-runs if the string changes, so there's no per-frame cost. Binding stats by name (`["strength", "defense", ...]`) rather than by position makes formulas self-documenting for authors.
**Trade-offs / risks:** `Array[Resource]` is less type-safe at the GDScript level — a mis-authored `.tres` that puts a non-Effect resource in the array will fail silently (the `as Effect` cast returns null, and `apply` is never called). A `push_warning` in the loop would catch this, but hasn't been added yet. `Expression` evaluates GDScript-like syntax; inputs are author-controlled `.tres` files (not player input), so there is no injection risk, but a malformed expression string produces a silent 0.0 damage via the `has_execute_failed()` guard. To add a new effect type: create a new script extending `Effect`, override `apply()`, and assign the new `.tres` in any `AttackData.effects` array — no changes needed to `game.gd`, `AttackData`, or the turn loop.

---

## Consumable belt: single-use items dispatched outside the action registry

**Daily:** [[daily/2026-04-20]]

**Decision:** Consumables are a new `ConsumableData` subclass of `EquipmentData`, stored on `Inventory` in a variable-size `_consumable_belt: Array` (index-based, may contain nulls) alongside — but separate from — the existing bag. Unequipped consumables share the main `_bag` with weapons, armor, and rings; the belt is the "equipped" projection. Belt size is driven by `PlayerClassData.starting_consumable_slots`; `Inventory.set_belt_size(n)` supports runtime resize (spilling overflow to the bag) and emits `belt_size_changed` for the UI. Single-use semantics: activation destroys the item, leaving the slot empty until re-equipped outside combat. Four MVP effect types — `HEAL_FLAT`, `HEAL_PERCENT`, `DAMAGE_ALL`, `STAT_BUFF`. Activation is routed by a new `gui.consumable_use_requested(index)` signal into a new `game.gd._on_consumable_use_requested(index)` dispatcher, which validates state ∉ {ENEMY_TURN, GAME_OVER, VICTORY}, applies the effect via a per-branch match (`player.heal`, `player.apply_buff`, `CombatEvent.apply_consumable_damage`), calls `Inventory.consume(index)`, and emits `player.consumable_used` for log/SFX. The dispatcher **deliberately does not go through `player.execute_action()` and never sets `_turn_pending` or emits `turn_ended`** — that way the player can drink a potion or throw a bomb without surrendering the turn to enemies. Combat UI adds a `ConsumableBelt` HBoxContainer inside `ActionMenu` with one button per belt slot, rebuilt from `Inventory.consumable_belt_changed` / `belt_size_changed`. Usage is permitted during `PLAYER_TURN`, `NO_TURN`, and `DIALOGUE`; `game.gd` flips a new `gui.set_consumables_enabled()` independently of `set_player_turn()` so the belt stays active outside the strict player turn. Buffs from `STAT_BUFF` effects are tracked on Player as `_active_buffs: Array[{stat, amount, turns_remaining}]`, tick down once per player turn (just before `turn_ended.emit()`), and are summed into `get_effective_stat()` alongside equipment modifiers.
**Date:** 2026-04-20
**Context:** The game had no mid-combat utility options. Every player action today ends the turn; there was no way to spend a resource to heal, buff, or AoE without forfeiting initiative. The combat loop needed a "quick slot" channel for disposable items, and the equipment/inventory infrastructure was the natural place to host it. Yesterday's daily log closed with "Plan consumables system" — this design is the answer.
**Alternatives considered:** (a) Add an `ends_turn: bool` parameter to `register_action()` / `execute_action()` and register consumables as non-turn-ending actions — rejected: muddies the action registry's single invariant ("actions end turns") and risks future actions being mis-tagged. (b) Special-case the consumable branch inside `execute_action()` to skip `_turn_pending` — rejected: breaks the explicit CLAUDE.md rule "`execute_action()` is the single point that emits `turn_ended`" and scatters turn-ending logic. (c) Separate consumable pouch with its own bag — rejected: duplicates bag-management code and storage rules (capacity, spillover) with no gameplay benefit. (d) Multi-charge or stackable consumables — rejected for MVP: single-use keeps loadout decisions sharp (one slot = one use = one careful choice), and stacking can be layered in later via a per-item `charges` field without re-architecting. (e) `ConsumableBelt` as a standalone HUD overlay (always visible, outside `CombatHUD`) — deferred: fine idea given that usage is allowed outside combat, but scoping it inside `CombatHUD` for MVP keeps the HUD tree change minimal. Flagged as an open question in [[detailed/gui-design.md]]. (f) Per-consumable `combat_only: bool` flag to disable buttons when context doesn't match — deferred: MVP no-ops `DAMAGE_ALL` outside combat rather than hiding the button; we can tighten later if players find it confusing.
**Rationale:** Dispatching from `game.gd` rather than the action registry preserves the "one source of `turn_ended`" invariant verbatim — no registry changes, no new flags, no risk of a future action forgetting to declare itself turn-ending. The belt mirrors the existing ring pattern (index-based fixed-size array with nullable entries, auto-fill equip helper, emit-on-change signal) so `Inventory` code and `InventoryPanel` UI extend by analogy. Single-use semantics match typical roguelike potion conventions and avoid the bookkeeping of charge counters or per-slot stacks. Routing `DAMAGE_ALL` through `CombatEvent.apply_consumable_damage()` respects the "Player doesn't reach into enemies" rule — Player only emits `consumable_used`; combat-aware damage application lives with the event that owns enemies. Buff tracking on Player (rather than on consumables as nodes) keeps the `EquipmentData → Equipment node` distinction clean: consumables are pure data, consumed once, never leaving an `Equipment` scene on the tree.
**Trade-offs / risks:** Empty belt slots take persistent HUD space (mitigated: greyed buttons are a legible "you spent this, loadout is thinner now" signal). `DAMAGE_ALL` used outside combat silently no-ops — acceptable MVP behaviour, not error-state; documented. Buff stacking is rudimentary (plain additive, no caps, no diminishing returns) and may allow unintended optimization if buff consumables become plentiful — flagged as tuning concern, not a design one. `ConsumableBelt` lives inside `CombatHUD`, so the "usable anywhere except enemy turn / game-over" decision is partially undermined — players can't press the belt on the world map until the overlay question is resolved. Save/load must eventually serialize `_active_buffs` alongside `_consumable_belt`; out of scope for this pass but noted.

**Update (2026-04-29):** The hardcoded `EffectType` enum and `_apply_consumable_effect` match block have been replaced with the unified `Effect` pipeline already used by attacks. `ConsumableData` now carries `effects: Array[Resource]` and a `target_mode: TargetMode` (SELF / ALL_ENEMIES) in place of the scalar fields. `game.gd._apply_consumable_effect` iterates effects exactly as `_on_player_attack_performed` does; `_resolve_consumable_targets` handles the SELF / ALL_ENEMIES split. `CombatEvent.apply_consumable_damage` was deleted — `DamageEffect` (flat expression `"40"`) applied per-enemy achieves the same result. New subclasses: `HealEffect` (expression evaluated against target, with `max_health`/`health` vars) and `BuffEffect` (stat + amount expression + duration). The non-turn-ending invariant is fully preserved — the dispatcher path is unchanged above `_apply_consumable_effect`.

---

## Rewards follow player choice, not event identity

**Daily:** [[daily/2026-04-19]]

**Decision:** `DialogueEvent` and `SkillCheckEvent` no longer declare rewards at the event level. Dialogue rewards live on **terminal nodes** (empty `choices`) of the dialogue tree as an optional `rewards: { experience, gold }` dict; `DialoguePanel` now emits `dialogue_complete(terminal_node_id: String)`, and `DialogueEvent.on_dialogue_complete(terminal_node_id)` populates the inherited `rewards` field from that node before `_advance_phase()`. SkillCheckEvent replaces its flat `rewards` with `rewards_on_success` / `rewards_on_failure`; `_on_resolution()` picks the right dict based on `_success` at its first line, so rewards are set even when no result dialogue fires. No event-level fallback — paths without declared rewards grant nothing. `game._apply_rewards()` is untouched; it still reads `current_event.rewards` at `_on_event_complete()`.
**Date:** 2026-04-19
**Context:** Every branch through a dialogue tree, and every outcome of a skill check, paid out the same flat reward. The branching itself was meaningful for flavor (flags, consequences) but not for progression, which undermines the point of giving the player a choice.
**Alternatives considered:** (a) Extend the existing `DialogueConsequences` dispatcher with a `give_experience` action and fire rewards via node `consequence` blocks — rejected because nodes currently support only one consequence, and authors frequently want to pair a flag with a reward at the same path end. (b) Keep an event-level default `rewards` as a fallback when no terminal node specifies one — rejected to avoid two sources of truth; every rewarding path must declare itself. (c) Accumulate rewards along the path (sum of every visited node) — rejected as too easy to author accidentally imbalanced outcomes; only the chosen path-end pays.
**Rationale:** Terminal-node `rewards` reuses the event's inherited `rewards: Dictionary` field, so `game._apply_rewards()` and the event phase machine need no changes — the only new information is "which terminal node did the player stop on," and `DialoguePanel` already tracks `_current_node_id`. For SkillCheckEvent, setting `rewards` at the top of `_on_resolution()` keeps reward selection co-located with the rest of the per-outcome branching (which dialogue path to show) and handles the "no result dialogue" case without a second code path. Skill-check flavor dialogues intentionally ignore any terminal-node `rewards` — the skill check owns its reward domain.
**Trade-offs / risks:** Signal signature change on `dialogue_complete` ripples through `dialogue_panel.gd`, `gui.gd`, and `game.gd` — SkillCheckEvent and CombatEvent branches now receive a `terminal_node_id` they don't consume (harmless but asymmetric). Authors must remember to add `rewards` explicitly; forgetting yields a silent zero-reward path rather than a default. Mid-tree `consequence` side effects (e.g. `give_gold`) still fire and stack with terminal-node rewards, which is intentional but must be accounted for when tuning economy.

---

## Game-end system: VICTORY state + BossEvent intercepts at the event layer

**Daily:** [[daily/2026-04-17]]

**Decision:** Game over and victory are two distinct terminal flows. **Game over** is triggered by `player.died` in any event; `game.gd._on_player_died()` sets `state = GAME_OVER`, calls a new shared helper `_teardown_current_event()` to clean up whatever event was active, then calls `gui.show_game_over()`. **Victory** is triggered by an explicit new event subclass `BossEvent extends CombatEvent`, placed on a new `NodeType.BOSS` world-map node. BossEvent overrides `_advance_phase()` so that when all enemies die it emits a dedicated `boss_defeated` signal instead of transitioning to RESOLUTION/COMPLETE; `event_complete` is intentionally never emitted on boss victory. `game.gd._on_boss_defeated()` sets `state = VICTORY`, applies rewards off the event, tears it down, nulls all dungeon-progress state (skipping `_on_dungeon_complete` entirely), shows the level-up panel if points are pending (so the player can allocate the final earned points), then shows the victory panel. Both GameOverPanel and VictoryPanel emit a unified `main_menu_requested` intent that `gui.gd` re-emits as the existing `quit_to_main_requested`, routing to `game.quit_to_main()`. A shared `_teardown_current_event()` extracted from `_on_event_complete()` is called by the normal completion path, the death path, and the victory path so cleanup stays symmetric across all three terminations.
**Date:** 2026-04-17
**Context:** The game had no terminal states. `player.died` set `state = GAME_OVER` but no UI responded and gameplay hung. Finishing every world-map node just looped back to the map. Two things were needed: a loss flow, and an explicit win flow. The user specifically did not want the win to be detected programmatically ("is this the last event?") — it should be a deliberate design decision per-map, marked by an explicit node type and event type.
**Alternatives considered:** (a) Flag on CombatEvent data (`is_final_boss: bool`) reusing the existing combat scene — rejected for mixing terminal-flow concerns inside CombatEvent and making the win path implicit in JSON. (b) Standalone `BossEvent extends Event` that reimplements combat — rejected for duplicating enemy-spawn and turn-resolution logic. (c) Intercepting victory at `_finish_event()` with a `state == VICTORY` guard — rejected because it smears terminal logic across two functions and still routes through `_on_dungeon_complete → world_map_on_dungeon_complete`, which incorrectly marks the node COMPLETED and re-shows the map. (d) Flag on WorldMapNode (`is_boss_node: bool`) — rejected for muddying the `node_type` contract with a parallel boolean.
**Rationale:** BossEvent as a `CombatEvent` subclass is the cheapest possible structural change — all enemy, HUD, music, and per-event signal wiring is inherited for free via the existing `event is CombatEvent` branch in `start_event()`. Only one extra connection is needed (`boss_defeated` on an `event is BossEvent` check). A dedicated terminal signal at the event layer (rather than overloading `event_complete`) keeps victory handling in one dedicated function, skips the reward-→-level-up-→-next-event pipeline that doesn't apply when the run is over, and avoids the wrong-semantics problem of `_on_dungeon_complete` re-showing the map. A new `NodeType.BOSS` mirrors the existing SHOP/REST handling in `world_map_node.gd` exactly — `_build_boss_config()` alongside `_build_rest_config()` and `_build_shop_config()`. Unified `main_menu_requested` → `quit_to_main_requested` preserves the one-intent-one-destination principle; both panels ask game.gd to do the same thing, so they feed the same signal. The shared `_teardown_current_event()` helper is the load-bearing refactor — it fixes the "GAME_OVER does nothing" bug, makes the death flow symmetric with normal completion, and gives victory a clean path to reuse existing disconnect logic without duplication.
**Trade-offs / risks:** BossEvent deliberately does not emit `event_complete` on win, which is a minor reinterpretation of the event contract — previously, every event emitted `event_complete` when done. The contract is now "events emit `event_complete` OR a dedicated terminal signal when done." Documented in [[detailed/event-system.md]]. Multiple BOSS nodes on one map are mechanically allowed but any `boss_defeated` ends the run; if future design wants a mid-run boss-tier encounter that doesn't terminate, that will require a distinct subclass. `quit_to_main()` currently does not reset player state (HP/XP/gold/inventory) — relevant when starting a new run after death/victory. Not resolved here; flagged in the plan as an implementation-time check (`_on_character_created` may already do enough on a fresh character create).

---

## Shop transactions route through game.gd, not the panel or the event

**Daily:** [[daily/2026-04-14]]

**Decision:** For the upcoming `ShopEvent` / `ShopPanel`, all validation and state mutation for buy/sell transactions live in `game.gd`. `ShopPanel` emits intent signals (`buy_requested`, `sell_requested`, `leave_requested`) with only an `EquipmentData` payload; `GUI` re-emits them; `game.gd` reads `player.gold`, validates price and bag capacity, calls `player.spend_gold` / `player.add_gold`, mutates the bag via `inventory.add_to_bag` / `remove_from_bag`, and tells `ShopEvent` what happened via `on_buy(item)` / `on_sell(item)` so it can update its `_stock`. `ShopPanel` holds no references to `Player`, `Inventory`, or `ShopEvent`.
**Date:** 2026-04-14
**Context:** Designing the shop node type. The natural shortcut was to pass `player` and `shop_event` into `shop_panel.setup()` so the panel could compute prices, check the bag, and mutate state directly. This would have violated the "Passive GUI" rule (2026-03-12) and the "`game.gd` is the sole class that holds a `var player` reference" rule (2026-03-01).
**Alternatives considered:** (a) Panel holds direct refs to player/event and performs transactions; (b) `ShopEvent` holds the player reference and `game.gd` just routes signals; (c) a transaction service class.
**Rationale:** This matches the established `SkillCheckEvent` pattern — "`game.gd` is the only place `player.get_effective_stat()` is called… the event never holds a player reference." Keeping all policy (enough gold? bag full?) in `game.gd` means the shop behaves exactly like every other event: event requests a UI, UI emits intents, game.gd decides, game.gd tells the event the result. No new architectural patterns.
**Trade-offs / risks:** `game.gd` grows another handler set (`_on_gui_shop_buy_requested`, etc.) and has to explicitly pass state through on every refresh (stock, bag, gold, `bag_full: bool`) rather than the panel reading from live references. Accepted — explicit data flow is easier to trace than implicit reference-based reactivity, and the pattern is already established for every other panel.

---

## UI Architecture — Passive GUI with Intent-Based API

**Daily:** [[daily/2026-03-12]]

**Decision:** Use a single CanvasLayer as the top-level UI node, with sections (CombatUI, PauseMenu, MainMenu, etc.) as children. A `gui.gd` script exposes an intent-based API. `game.gd` drives all UI changes via direct method calls.
**Date:** 2026-03-12
**Context:** Starting to build out the UI layer. Needed to establish how game state and input connect to the display before writing any UI code.
**Alternatives considered:**
- Signal-driven (game emits, GUI connects) — rejected because the GUI would need to interpret signals and make display decisions, leaking intent into what should be a passive layer.
- Autoload UI manager singleton — unnecessary indirection at this project scale.
**Rationale:** The GUI has no independent existence — it is a direct output of game state. `game.gd` is the brain; the GUI is its display. Direct method calls reflect that coupling honestly. Signals are reserved for genuinely loosely coupled systems (e.g., `player.damaged` → `gui.update_health()`, wired by `game.gd`).
**API design:** Methods are intent-based, not imperative. `game.gd` calls `gui.handle_esc()`, not `gui.show_section("pause")`. The GUI owns the *how* — which sections to toggle, transitions, etc. `game.gd` owns the *when* — input capture and game state decisions.
**Trade-offs / risks:** `game.gd` holds a direct reference to the GUI, creating a hard dependency. Acceptable given the GUI's role as a direct output of game state.

---

## POV Sprite Export Resolution

**Daily:** [[daily/2026-03-08]]

**Decision:** All player POV sprites (weapons, hands) are exported at 480x270 to match the internal pixel art reference resolution.
**Date:** 2026-03-08
**Context:** The game runs at 1920x1080 or higher, but we needed a fixed export size for POV sprites so that Godot's upscaling preserves the retro pixel art aesthetic. Tested 480x270 in-engine and confirmed it looks correct.
**Alternatives considered:** No formal alternatives evaluated — 480x270 was tested directly and accepted on visual merit.
**Rationale:** Exporting at 480x270 captures the sprite at the exact scale it should appear from the player's POV. Upscaling from this resolution to the display resolution produces the desired pixel art look without additional filtering or engine tricks.
**Trade-offs / risks:** If the reference resolution ever changes, all POV sprites need to be re-exported. Low risk in practice because assets are rendered from 3D models, so re-rendering at a new size is straightforward.

---

## Signal-based attacks and player reference isolation

**Daily:** [[daily/2026-03-01]]

**Decision:** Player and Enemy both emit `attacked(damage: float)` signals when they act rather than calling `take_damage()` directly on a target reference. `game.gd` is the sole class that holds a `var player` reference. Events expose `receive_player_attack(damage)` for routing player damage to the appropriate enemy, and emit `player_attacked(damage)` for routing enemy damage back to `game.gd`. `Event.start()` takes no arguments — events no longer receive a player reference at all.
**Date:** 2026-03-01
**Context:** The original design passed target nodes across ownership boundaries: `enemy._perform_action(target: Node)` called `target.take_damage()` directly via duck typing, `player._do_attack(target: Node)` did the same, and `event.start(player: Player)` spread the player reference into the event layer. This created tight coupling and violated the principle that `game.gd` should be the sole owner of the player.
**Alternatives considered:** Typed `Combatant` base class with a shared `deal_damage(target: Combatant)` method; keeping direct calls but enforcing typed parameters; a central event bus.
**Rationale:** Godot best practices strongly favour loose coupling via signals. Neither combatant needs to know what it's hitting — the event layer owns target selection for player attacks, and `game.gd` owns damage application to the player. This makes both Player and Enemy independently testable and keeps all player-touching code in one place.
**Trade-offs / risks:** Adding a new action type that needs to target something specific (e.g. a heal targeting a specific ally) requires extending the signal/routing pattern rather than passing a direct reference. `execute_action()` no longer accepts a target parameter, so action callables must pull context from signals or event state rather than receiving it directly.

---

## Visual style — pixel art rendered from 3D models

**Daily:** [[daily/2026-03-01]]

**Decision:** Sprites are produced by rendering 3D models into pixel art frames rather than hand-drawn pixel art or ASCII art. Each enemy and character is modelled, rigged, posed, and exported as a spritesheet per state (idle, attack, hurt, death).
**Date:** 2026-03-01
**Context:** Needed to commit to a visual style before building the UI and enemy display systems. ASCII art was the implicit placeholder; pixel art from 3D renders was explored as an alternative.
**Alternatives considered:** ASCII art (terminal-style); hand-drawn pixel art; full 3D in-engine rendering.
**Rationale:** Pixel art from 3D renders gives consistent proportions and lighting across all characters without requiring hand-drawing skill for every asset. The skeleton enemy was the first asset produced under this approach and confirmed the style is achievable and looks good. It also sets a replicable pipeline for future enemies.
**Trade-offs / risks:** Asset production requires a 3D modelling and rigging step before any in-game sprite exists. Pipeline (model → rig → pose → render → import) needs to stay consistent across all characters or visual coherence breaks. Sprite resolution and palette should be standardised early.

## Scoped state ownership — enemies belong to events, player belongs to game.gd

**Daily:** [[daily/2026-02-22]]

**Decision:** The player reference lives on game.gd and persists across all events. Enemy references live on the event that spawned them and are gone when the event ends. Events receive the player as an argument on `start(player)` for the duration of the encounter.
**Date:** 2026-02-22
**Context:** game.gd previously held both player and enemy references. Enemies are transient (encounter-scoped); centralising them in game.gd means teardown has to happen there too, and game.gd accumulates knowledge it shouldn't need.
**Alternatives considered:** All participants owned by game.gd; all participants owned by the event (including player).
**Rationale:** Ownership follows logical lifetime. The player persists across a full run — save state, stats, inventory all live there. Enemies exist for one encounter. Keeping enemies on the event means signal wiring, wave tracking, and teardown are all self-contained; when the event is freed, all of that goes with it cleanly. game.gd stays thin.
**Trade-offs / risks:** Events need to communicate outcomes back to game.gd (loot gained, XP earned, player health after combat) through the `event_complete` signal payload or a result object rather than game.gd reading state directly. That contract needs to be defined consistently across event types.

---

## Event state machine with virtual phase hooks

**Daily:** [[daily/2026-02-22]]

**Decision:** Events are implemented as a base `Event` class with a fixed phase enum (`SETUP → RUNNING → RESOLUTION → COMPLETE`) and virtual hooks (`_on_setup()`, `_on_running()`, `_on_resolution()`) that subclasses override. The base class owns phase transition logic and emits `event_complete` when done; game.gd waits for that signal without ever inspecting phase state directly.
**Date:** 2026-02-22
**Context:** Event types need to be independently complex (e.g. a combat event with pre-fight dialogue, multiple enemy waves, and a post-fight loot phase) without that complexity leaking into game.gd or requiring architectural changes later.
**Alternatives considered:** Base class with a single virtual `load(game)` method; signal-driven event bus; flat match statement in game.gd per event type.
**Rationale:** A fixed phase scaffold on the base class means all events speak the same language to game.gd, while subclasses have full freedom inside each phase hook. A `CombatEvent` can loop back through `RUNNING` for additional waves internally — game.gd never knows or cares. New event types are a new file with no changes to the host.
**Trade-offs / risks:** The fixed phase order may not fit every event type naturally. Phases that don't apply to a subclass just get empty overrides, which is fine, but if events need radically different flow the base enum may need revisiting.

---

## Explicit participant setup over scene-tree auto-collection

**Daily:** [[daily/2026-02-22]]

**Decision:** Player is set via `set_player()` and enemies are loaded via `load_combat_event()` rather than auto-discovered from scene children in `_ready()`.
**Date:** 2026-02-22
**Context:** Auto-collecting from the scene tree works for a static test scene but breaks down when participants come from save data, procedural dungeon generation, or event-driven encounter loading.
**Alternatives considered:** `@onready` node path references; scanning `get_children()` at startup.
**Rationale:** `set_player()` can be called at startup or after loading a save with no code change. Event classes call `load_*_event()` to hand off their participant data when an encounter begins — game.gd stays passive and reacts rather than pulling. Signal connections happen at the point participants are registered, keeping setup and teardown co-located.
**Trade-offs / risks:** `_ready()` no longer auto-starts anything; callers must explicitly call `set_player` and a `load_*_event` function before the game loop runs. Need to guard against calling turn-flow functions before a player is set.

---

## Player action registry

**Daily:** [[daily/2026-02-22]]

**Decision:** Player actions are stored as a `Dictionary` of `Callable`s and executed via `execute_action(name, target)`.
**Date:** 2026-02-22
**Context:** Player turns need to support multiple actions (attack, spells, items, etc.) without game.gd needing to know about specific methods, and without a growing match/switch block.
**Alternatives considered:** Match statement in game.gd dispatching to named methods; abstract virtual methods per action type; direct method calls from UI.
**Rationale:** A dictionary of callables means new actions are one `register_action()` call — no changes needed in game.gd or the Player class itself. `execute_action` is the single point that emits `turn_ended`, so the turn signal fires exactly once per action regardless of what the action does.
**Trade-offs / risks:** Action names are plain strings — no compile-time safety. Typos will silently do nothing (the `has()` check guards against crashes). Consider defining action name constants if the list grows large.

---

## Enemy AI via override hook

**Daily:** [[daily/2026-02-22]]

**Decision:** Enemy decision-making lives entirely in `_perform_action(target)`, which subclasses override to implement different behaviours.
**Date:** 2026-02-22
**Context:** Different enemy types need different AI without the game manager needing to know the difference between them.
**Alternatives considered:** Strategy pattern (inject an AI object); match on enemy type in game.gd; signal-based action requests.
**Rationale:** GDScript inheritance and virtual method override is the simplest path. game.gd calls `enemy.take_turn(player)` uniformly for every enemy — each type handles its own logic internally. A goblin, a boss, and a passive creature are all just `Enemy` nodes to the game manager.
**Trade-offs / risks:** Deep inheritance trees get hard to manage. If behaviours need to be composed (e.g. an enemy that sometimes charges, sometimes heals), a strategy/component approach may be needed later.

## Signal-based UI/logic separation

**Daily:** [[daily/2026-02-22]]

**Decision:** Player and Enemy emit signals for game events; UI and game manager connect to those signals externally.
**Date:** 2026-02-22
**Context:** Needed an architecture for keeping visual feedback (health bars, combat log) decoupled from game logic (turn order, win/lose conditions).
**Alternatives considered:** Having Player/Enemy directly call UI methods; using a central event bus.
**Rationale:** Signals are Godot's native observer pattern. Emitters don't need references to the UI or game manager — they just fire and let receivers react. All connections live in one place (game.gd), making data flow easy to trace.
**Trade-offs / risks:** Signal connections need to be managed carefully to avoid dangling connections when nodes are freed (use `connect` with `CONNECT_ONE_SHOT` or disconnect on death where needed).
