# Architecture Map

A Mermaid-rendered snapshot of how the crawler's code fits together. This file answers **what** is connected to **what** — for the **why** behind each decision, see [[design.md]].

This doc is hand-maintained. When a class is added/renamed, a signal is rewired, or the turn/event flow changes, update the relevant diagram below. Don't regenerate the whole file — scoped edits keep it auditable. See `CLAUDE.md` § Architecture map for the maintenance contract.

Render in any Mermaid-aware viewer: GitHub, VS Code ("Markdown Preview Mermaid Support"), Obsidian.

---

## 1. High-level architecture

`Game` is the hub. It owns the `Player` for the whole run, loads one `Event` at a time, and drives the passive `GUI` via direct method calls. The `GUI` emits intent signals back up; `Game` decides what they mean. Only `game.gd` holds `var player` — events reach the player *through* `Game`, never directly. See [[detailed/game-flow.md]] and [[detailed/gui-design.md]].

```mermaid
flowchart TD
    Game["Game<br/>turn state machine"]
    Player["Player"]
    Inventory["Inventory"]
    Equipment["Equipment / Weapon<br/>(runtime nodes)"]
    Event["Event<br/>(abstract)"]
    GUI["GUI"]
    WorldMap["WorldMap"]
    WMN["WorldMapNode<br/>subclasses"]
    DC["DialogueConsequences"]
    Enemy["Enemy subclasses<br/>(owned by Event)"]
    SM["SaveManager<br/>(static)"]
    RSD["RunSaveData<br/>(Resource)"]

    Game -->|owns| Player
    Game -->|owns| DC
    Game -->|loads / frees| Event
    Game -->|drives| GUI
    Player -->|owns| Inventory
    Player -.->|spawns child on equip| Equipment
    GUI -->|"contains; swap_world_map(scene, seed)"| WorldMap
    WorldMap -->|contains| WMN
    WorldMap -->|"generate(seed): MapSlotNode → Dungeon/Rest/Shop"| WMN
    WorldMap -->|"resolves floors in generate(seed)"| FEP["FloorEventPool<br/>(runtime helper)"]
    FEP -->|scans| DFD["DungeonFloorData<br/>resources/dungeon_floors/"]
    Event -->|spawns / frees| Enemy
    Game -->|write / clear| SM
    Game -->|"roll_pool(pool, rng)"| LG["LootGenerator<br/>(runtime helper)"]
    LG -->|reads| LPD["LootPoolData<br/>resources/loot_pools/"]
    LG -->|"affixes by rarity"| RP["RiderPool + TagData<br/>resources/riders/, tags/"]
    SM -->|save / load| RSD

    GUI -. "attack_requested<br/>node_selected<br/>continue_requested<br/>reward_*_requested<br/>..." .-> Game
    Player -. "turn_ended / damaged<br/>died / leveled_up<br/>temp_hp_changed / armor_worn<br/>status_resisted / ..." .-> Game
    Event -. event_complete .-> Game
    Enemy -. "damaged / died / death_finished<br/>turn_ended / attack / armor_changed<br/>armor_worn / dodged / interrupted" .-> Game
    Inventory -. "slot_changed<br/>bag_changed / ..." .-> GUI

    classDef hub fill:#ffeaa7,stroke:#333,stroke-width:2px
    class Game hub
```

---

## 2. Event class hierarchy

All events inherit `Event` and walk the phase enum `SETUP → RUNNING → RESOLUTION → COMPLETE`. See [[detailed/event-system.md]]. Each emits `event_complete` when done and `Game` reads `event.rewards` off the corpse before freeing it. `BossEvent` emits `boss_defeated` on the last wave, but as of the end-of-act work this is just an act climax — the boss completes through the normal post-event flow and returns to the map. Run-ending **VICTORY** now belongs to the end-of-act node (an `EndActMapNode` whose `next_act_scene` is empty), not the boss.

```mermaid
classDiagram
    class Event {
        <<abstract>>
        +Phase phase
        +Dictionary rewards
        +initialize(data)
        +start()
        #_on_enter(game)
        #_on_exit(game)
        #_advance_phase()
        +signal event_complete
    }
    class CombatEvent {
        +signal enemy_added(enemy, slot, slot_count)
        +signal reinforcement_arrived
        +signal player_attacked
        +signal enemy_turns_complete
        +signal dialogue_trigger_fired
        +signal enemy_turn_started
        +signal enemy_turn_ended
        +signal wave_started
        +signal wave_completed
    }
    class BossEvent {
        +signal boss_defeated
        #_advance_phase() override
    }
    class DialogueData {
        +String display_name
        +String dialogue_path
        +String node_positions_json
    }
    class DialogueEvent {
        +DialogueData dialogue_data
        +signal dialogue_requested
    }
    DialogueData --o DialogueEvent : optional ref
    class SkillCheckEvent {
        +String _threshold_expression
        +signal skill_check_requested(stat, label, threshold_expression)
        +signal dialogue_requested
    }
    class DialogueLoader {
        <<static utility>>
        +load_dict(path) Dictionary
    }
    DialogueLoader ..o DialogueEvent : used by
    DialogueLoader ..o SkillCheckEvent : used by
    DialogueLoader ..o CombatEvent : used by
    class RestEvent {
        +String heal_expression
        +signal rest_requested
        +get_heal_amount(target)
    }
    class ShopEvent {
        +Array~ItemInstance~ _stock
        +signal shop_requested
        +signal stock_changed
    }
    class EndActEvent {
        +int _cost
        +signal town_requested
        +ascension_cost()
        +on_travel_onward()
    }

    Event <|-- CombatEvent
    CombatEvent <|-- BossEvent
    Event <|-- DialogueEvent
    Event <|-- SkillCheckEvent
    Event <|-- RestEvent
    Event <|-- ShopEvent
    Event <|-- EndActEvent

    class CombatEventData {
        <<editor Resource>>
        +String display_name
        +String event_path
    }
    class BossEventData {
        <<editor Resource>>
        +String display_name
        +String event_path
    }
    class DialogueEventData {
        <<editor Resource>>
        +String display_name
        +String event_path
    }
    class SkillCheckEventData {
        <<editor Resource>>
        +String display_name
        +String event_path
    }
    class RestEventData {
        <<editor Resource>>
        +String display_name
        +String event_path
    }

    CombatEventData ..> CombatEvent : event_path → JSON
    BossEventData ..> BossEvent : event_path → JSON
    DialogueEventData ..> DialogueEvent : event_path → JSON
    SkillCheckEventData ..> SkillCheckEvent : event_path → JSON
    RestEventData ..> RestEvent : event_path → JSON

    class DungeonFloorData {
        <<editor Resource>>
        +String display_name
        +int tags
        +Array~FloorSlot~ slots
    }
    class FloorSlot {
        <<editor Resource>>
        +SlotType type
        +Resource event
        +Enums.EventType event_type
        +Array~WeightedEntry~ entries
    }
    class WeightedEntry {
        <<editor Resource>>
        +Resource event
        +Enums.EventType event_type
        +int weight
    }

    DungeonFloorData o-- FloorSlot : slots
    FloorSlot o-- WeightedEntry : entries (WEIGHTED type only)
    FloorSlot ..> CombatEventData : event (FIXED type)
    FloorSlot ..> BossEventData : event (FIXED type)
```

**Wave slots and reinforcements.** `CombatEvent` tags every spawn with a slot (`_slot_of`) and emits `enemy_added(enemy, slot, slot_count)`, which `game._on_combat_enemy_added` uses for the on-screen position. A wave with `"max_active": N` spawns only the first N of its expanded enemy list and keeps the rest in `_reserve`. `_on_enemy_died(fallen)` claims the next reserve scene (`_pending_reinforcements` += 1), awaits the corpse's `death_finished`, hides it, then spawns the newcomer into the fallen enemy's slot (`reinforcement_arrived` → a deferred log line plus `_regrant_control_after_spawn()`, no bus signal). The corpse stays in `_enemies`. The wave only clears once every enemy is dead, the reserve is empty, and no reinforcement is pending. See [[design.md]] — Reinforcements are a per-wave cap with a reserve.

---

## 3. Turn & signal flow

Three flows that cover the combat loop end-to-end. See [[detailed/game-flow.md]] and [[detailed/enemy-system.md]]. The **player turn** is **multi-action**: three independently-gated action slots (`Player.ActionSlot` — `MAINHAND` = WEAPON slot, `OFFHAND` = OFFHAND slot, `POWER` = every power granted by blessings and `PowerRider`s). Each action marks its slot used and emits `action_resolved(action_slot)` — it does **not** end the turn. Powers have no weapon scene: `_do_power` emits `power_hit` immediately and `Game._on_player_power_hit` resolves it like a cast (flat `power_context_for`), also emitting `player_power_used` on the bus. The mainhand action is still gated by the weapon's animation (its `attack_hit`/`cast_hit` waits for the sprite); offhand actions resolve immediately (v1, non-animating). The turn ends only when the player presses **End Turn** (`end_turn_requested` → `Player.end_turn()` → `turn_ended`), which is also where statuses tick. The **enemy turn** runs one enemy at a time from a queue `CombatEvent` maintains. **Event completion** is the single exit point — `Game._on_event_complete` resolves and grants rewards, frees the event, and (when items rolled) holds on the `RewardPanel` spoils screen before `_continue_after_rewards()` saves and moves on.

`game.gd` also emits a **lifecycle signal bus** at each transition — `player_turn_started/ended`, `enemy_turn_started/ended`, `event_started/completed`, `combat_wave_started/completed`, `player_attack_hit`, `enemy_attack_hit`, `player_damaged/healed`, `enemy_damaged/died`, `consumable_used`, `player_power_used`, `player_dodged`. Every bus signal takes a single `payload: Dictionary` (keys such as `enemy`, `amount`, `attack`, `targets`, `event`; the table is above the declarations in `game.gd`), so any handler fits any signal. These are omitted from the flow below to keep it readable; they fire in parallel with the sequence shown. Statuses, blessings, and equipment procs will subscribe to them in later phases.

```mermaid
sequenceDiagram
    actor User
    participant GUI
    participant Game
    participant Player
    participant Weapon
    participant Enemy
    participant Event as CombatEvent

    rect rgb(230, 245, 255)
    note over User,Weapon: Player turn — mainhand attack (dual-action)
    Game->>Player: begin_turn()  (reset _used_slots; POWER spent if no powers)
    User->>GUI: click action button (action_slot)
    GUI->>Game: attack_requested(action_slot, name)
    Game->>Game: enter targeting state (remember action_slot)
    User->>GUI: click same button (confirm)
    GUI->>Game: attack_requested(action_slot, name)
    Game->>Player: set_pending_attack_payload(AttackData, targets)  (or _spell_ / _power_payload)
    Game->>Player: execute_action(action_slot, name)
    Player-->>Weapon: attack_performed / offhand_attack_performed(AttackData, targets)  (per hand)
    Weapon->>Weapon: play "attack" anim  (offhand weapon mirrored via scale.x = -1)
    Game->>Game: apply effects to each target
    Weapon-->>Player: animation_finished
    Player-->>Game: action_resolved(action_slot)  (slot marked used; turn NOT ended)
    Game->>GUI: refresh bar — used slot disabled, other slots live
    end

    rect rgb(220, 235, 255)
    note over User,Player: Player turn — end turn (explicit)
    User->>GUI: click End Turn
    GUI->>Game: end_turn_requested
    Game->>Player: end_turn()  (offhand / power may be unused)
    Player->>Player: _tick_statuses()
    Player-->>Game: turn_ended
    Game->>Game: state = ENEMY_TURN
    end

    rect rgb(255, 240, 230)
    note over Game,Enemy: Enemy turn
    Game->>Enemy: take_turn()
    Enemy->>Enemy: await resolve_turn_start_bursts()  (burn: N,N-1,…1 before acting)
    Enemy->>Enemy: _resolve_interrupt() (broken wind-up → stun + branch), close wind-up window
    Enemy->>Enemy: _perform_action() → _emit_attack()  (branch queue first, then pattern)
    alt has EnemyPatternData
        Enemy-->>Game: move_performed(move)  (via CombatEvent)
        loop move + each follow_up part
        Game->>Player: effect.apply(enemy, player)  (SELF → enemy)
        Player-->>GUI: damaged(amount, is_crit)
        opt target ALLY (friendly fire)
        Game->>Event: find_enemy_by_tag(ally_tag)  (dead/absent → skip part)
        Game->>Enemy: Hit.resolve on ally  (_friendly_fire: no enemy_damaged/enemy_died bus)
        end
        end
    else no pattern (legacy)
        Enemy-->>Game: attack(damage)
        Game->>Player: take_damage(damage)
        Player-->>GUI: damaged(amount, is_crit)
    end
    Enemy-->>Game: turn_ended
    Game->>Game: state = PLAYER_TURN
    end

    rect rgb(235, 255, 235)
    note over Event,Game: Event completion
    Event->>Enemy: await death_finished (all dying enemies)
    Event->>Event: _advance_phase (all enemies dead)
    Event-->>Game: event_complete
    Game->>Game: _resolve_rewards(event.rewards) (rolls loot_pool via LootGenerator)
    Game->>Player: _grant_rewards (XP / gold / blessings)
    Game->>Event: _on_exit / queue_free
    opt rolled items
        Game->>GUI: show_rewards(xp, gold, loot, bag)
        GUI-->>Game: reward_claim / take_all / discard_requested
        Game->>Player: inventory.add_instance_to_bag / discard_bag_at
        GUI-->>Game: reward_continue_requested (unclaimed lost)
    end
    Game->>Game: _continue_after_rewards → SaveManager.write(self)
    end
```

---

## 4. Equipment / inventory data model

Equipment is data-driven. See [[detailed/character.md]]. `EquipmentData` is a `Resource` with a `scene: PackedScene` field; on equip, the `Inventory` hands the data to `Game` which instantiates the scene as a child of the `Player`. The runtime node (`Equipment` or `Weapon`) reads its visuals and audio back off the data. `ConsumableData` shares the `EquipmentData` base for the common fields (name, description, sprite, price) even though consumables aren't worn.

Phase 5 added equipment passives: `on_equip_effects` / `on_unequip_effects` (fired by Player on equip/unequip for any item), `proc_effects` (`Array[ProcDef]`, wired to the game lifecycle bus by the scene-backed Equipment node on equip), and `conditional_modifiers` (`Array[ConditionalModifier]`, evaluated in `Player.get_effective_stat` with a re-entrancy guard). See [[design.md]] — Effect System v2.

Phase 6 added `BlessingData` — run-long permanent boons held on `Player._blessings`. `add_blessing` / `remove_blessing` wire/unwire the blessing's `subscriptions` (signal name → Effect, applied to the player) to the game lifecycle bus via `Subscription`. Stat modifiers are summed into `get_effective_stat`. Blessings are granted via `event.rewards["blessings"]` or `PlayerClassData.starting_blessings`.

Phase 7 added the spell system. `SpellData` (resource, mirrors `AttackData`) carries `spell_name`, `mana_cost`, `target_mode`, and `effects: Array[Resource]`. `EquipmentData` gains `spell_cost_multiplier: float = 1.0` and `bonus_prep_slots: int = 0`. `WeaponData` gains `innate_spells: Array[Resource]` — registered as player actions on equip alongside `attacks`, bypassing prep slots. `Enums.Slot` gains `OFFHAND` (value 6). `Player` gains mana (`max_mana`, `mana` derived from SPI like health from CON), a learned-spell roster, a prep-slot-indexed prepared list, and the `_do_cast` action callable. `PlayerClassData` gains `class_mana_bonus`, `starting_prep_slots`, `starting_learned_spells`, `starting_prepared_spells`. Mana restores fully at world-node entry in `_on_world_node_selected`.

Phase 8 extended the spell system with five additions. **Two-handed lock**: `WeaponData.is_two_handed` causes `Player._setup_equipment` to call `Inventory.lock_slot(OFFHAND)` on equip and `unlock_slot` on teardown; `Inventory._slot_locks: Dictionary` enforces this in `equip()`. **Spell animations**: `Weapon` gains `cast_animation_finished` signal and `_on_player_cast()` handler (falls back to "attack" anim if no "cast" anim exists); `_do_cast` in `Player` now gates `cast_hit` behind animation like `_do_attack` does for `attack_hit`. **Mana regen**: `EquipmentData.bonus_mana_regen`, `PlayerClassData.mana_regen_per_turn / mana_on_kill` feed into `Player.mana_regen / mana_on_kill` (computed in `_recalculate_mana_regen`, called from `_recalculate_max_mana`); `game.gd` restores mana at the start of each player turn and on each enemy kill. **Tomes**: `TomeData extends EquipmentData` (adds `spell`) so tomes are ordinary bag items in `Inventory._bag` (no separate list). `InventoryPanel._on_bag_button_pressed` branches on `TomeData` — instead of equipping, it removes the tome from the bag and calls `player.learn_spell` (blocked by the dungeon lock, since removal is); the detail panel shows "Teaches: <spell>". Delivered via `PlayerClassData.starting_tomes` and `event.rewards["tomes"]`, both routed to `add_to_bag`. **Affinity tags**: `EquipmentData.affinity_tags: Array[StringName]` — data field only; loot pool logic deferred until procedural generation is built.

Phase 9 added the **three-layer character identity**: alongside `PlayerClassData`, creation now picks a `BackgroundData` (*who you were*) and a `PatronSaintData` (*what watches over you*). `BackgroundData` carries a signed `stat_modifiers` shift, `starting_gold`, economy floats (`gold_reward_multiplier` read in `game.gd._apply_rewards`; `shop_buy_multiplier`/`shop_sell_multiplier` injected into the shop event's `data` dict and stacked onto `ShopData`'s own multipliers in `ShopEvent.initialize`), and an optional `passive: BlessingData`. `PatronSaintData` wraps three `BlessingData` `tiers` (one per act) sharing a `lineage_id` (new field on `BlessingData`). `Player` gained `gold_reward_multiplier`/`shop_buy_multiplier`/`shop_sell_multiplier` fields, `_background`/`_patron`/`_patron_tier_index` state, `_setup_background`/`_setup_patron` (mirroring `_setup_starting_blessings`), an `ascend_patron()` tier-swap (Phase 2 shrine hook), a `_background.stat_modifiers` term in `get_effective_stat`, and save/load fields. `Player.initialize()` / `GUI.character_created` / `CharacterCreationPanel.character_confirmed` all gained optional `background`/`patron` params (default `null`, back-compatible). The creation UI (`character_creation_panel.gd` + the `CharacterCreationPanel` subtree in `game.tscn`) is a hand-built 4-step wizard (Class → Background → Patron Saint → Confirm) anchored full-rect so it resizes with the viewport. Both resources are pure schema-driven in the content editor. Saint flow: `CharacterCreationPanel.character_confirmed → GUI.character_created → game._on_character_created → player.initialize(name, class, background, patron)`.

**Phase 2 — shrine ascension (2026-06-21).** A hand-placed `ShrineMapNode` (mirrors `ShopMapNode`; carries `shrine_scene` + `ascension_cost`, bypasses the floor pool) is placed as a between-acts checkpoint that funnels the act-1 end nodes into the boss. Selecting it loads `ShrineEvent`, which reads the player's active saint at runtime via new public `Player` accessors (`get_patron`, `can_ascend_patron`, `get_active_tier`, `get_next_tier`) and emits `shrine_requested(saint_name, has_next, next_tier_name, next_tier_desc, next_stat_mods, cost)`. `game._on_shrine_requested` shows `ShrinePanel` (Ascend / Leave). On Ascend, `GUI.shrine_ascend_requested → game._on_gui_shrine_ascend_requested → ShrineEvent.on_shrine_choice(true)`; in `_on_resolution` the event charges the gold tithe (`player.spend_gold`) and calls `player.ascend_patron()`, which **replaces** the current tier blessing with the next (never stacks). Leave keeps gold and tier. If there is no patron or it is already at the final tier the shrine is "silent" (Leave only). Tier ascension persists via the existing `_patron_tier_index` save field.

**Phase 3 — end-of-act town + act transition (2026-06-27).** `ShrineMapNode`/`ShrineEvent` were renamed `EndActMapNode`/`EndActEvent` and reframed as an end-of-act **town hub**. `EndActMapNode` adds `next_act_scene: PackedScene` (empty = final act). Selecting it loads `EndActEvent`, which emits `town_requested` and stays in `RUNNING` while `game._on_town_requested` shows `TownPanel` (services: **Temple**, **Travel Onward**). **Temple** (`GUI.town_temple_requested → game._on_gui_town_temple_requested`) reuses the unchanged `ShrinePanel`; ascension is now applied **live** in `game._on_gui_shrine_ascend_requested` (charge tithe + `ascend_patron`) and returns to the town, rather than at event resolution. **Travel Onward** (`GUI.town_travel_requested → game._on_gui_town_travel_requested → EndActEvent.on_travel_onward()`) completes the event. The single return point `game._on_dungeon_complete` branches on `EndActMapNode` to `_advance_to_next_act`, which either `GUI.swap_world_map(next_act_scene)` (frees the old map, re-instantiates named `WorldMap` so saved node paths stay valid, then `_enter_world_map`) and bumps `current_act`, or `_enter_victory()` when there is no next act. `RunSaveData` (now `VERSION = 2`) gained `current_act` + `active_act_scene_path`, and `_on_continue_requested` swaps to the saved act map before `apply_state_dict`. Placeholder act 2 is `world_map_act2.tscn` (standalone copy; a scene can't reference itself).

**Phase 9 — dual-action combat (2026-07-02).** The player turn splits into two per-hand action slots. `Player` swaps its single `_actions` registry for per-hand registries (`_hand_actions[Hand]`, with `_hand_attacks`/`_hand_spells` source lists) gated by `_mainhand_used`/`_offhand_used`; `begin_turn()` resets them, `execute_action(hand, name)` marks a hand and emits `action_resolved(hand)` (via a new `_action_resolving` flag in `_process`), and `end_turn()` is the sole emitter of `turn_ended` (End Turn button `GUI.end_turn_requested`, or stun). `_rebuild_hand_actions()` derives each hand's actions from its equipped item — `attacks`, plus the prepared repertoire iff `grants_casting` (a **focus**), else a weapon's `innate_spells`; an empty hand gets the shared `unarmed_strike.tres` punch; a two-hander's locked offhand draws from `locked_offhand_attacks`. `attacks` + `grants_casting` are promoted to `EquipmentData`; `WeaponData` adds `locked_offhand_attacks`. `game.gd` resolves/targets per hand and rebuilds a two-group bar on `Player.hand_actions_changed` / `action_resolved`; `GUI.rebuild_action_buttons` builds `MainhandActions`/`OffhandActions` groups + `EndTurnButton` under `ActionMenu` (fallback nodes auto-created if the scene omits them). See [[design.md]] — Dual-action combat.

**Phase 10 — per-hand weapon restriction + animated offhand weapons (2026-07-03).** `WeaponData` gains `hand_restriction` (`Enums.HandRestriction` — `MAINHAND_ONLY`/`OFFHAND_ONLY`/`EITHER`, default `MAINHAND_ONLY`) and `as_offhand_attacks`; the old `offhand_attacks` is renamed `locked_offhand_attacks`. `InventoryPanel._on_bag_button_pressed` routes a weapon to a slot via `_target_slot_for` (by `hand_restriction`), and an `EITHER` weapon enters a self-contained **hand-selection** mode — candidate slot buttons (`WEAPON`/`OFFHAND`) highlight, `_unhandled_input` cycles with `←/→` and confirms with `Space`/`Enter`/`ui_accept` or a slot click, `Esc` cancels; bag removal is deferred to confirm and a `visibility_changed` guard cancels a dangling choice. `Player._build_hand_actions` uses a weapon's `as_offhand_attacks` when it sits in the offhand (falling back to `attacks`). Animated offhand weapons: `_setup_equipment`/`_teardown_equipment` wire an OFFHAND `Weapon` node flipped `scale.x = -1`, driven by new `offhand_attack_performed`/`offhand_cast_performed` signals; `_do_attack`/`_do_cast` defer the offhand hit via parallel `_offhand_*` in-flight state, and `_is_turn_complete()`/`set_weapon_visible` account for it. Cosmetic mirrored `OffhandLayer` added to the paper doll. See [[design.md]] — Per-hand weapon restriction.

**Phase 11 — defense armor buffer + dodge decay (2026-07-07).** `DEF` becomes a per-round **armor buffer** (not percentage) on both `Player` and `Enemy`: `armor`/`max_armor` fields, `refresh_armor()` refilling to effective DEF, and an `_apply_defense()` rewritten to absorb damage from the buffer (overflow bleeds to HP, no 1-damage floor). Refresh happens at **round start** — `player.begin_turn()` for the player; `CombatEvent._on_round_started()` (newly subscribed to the `game.player_turn_started` bus signal in `_on_enter`/`_on_exit`) for every living enemy. `AGI` dodge (`Player._roll_dodge()`) halves per successful dodge that round via `_dodge_streak` (reset in `begin_turn()`). New signals `Player.armor_changed`/`armor_absorbed` and `Enemy.armor_changed` drive the armor HUD: `GUI.update_player_armor` (a `PlayerArmorBar`/`PlayerArmorLabel` in `PlayerHUD`) and `GUI.update_enemy_armor` (an `Armor` overlay `Sprite2D` on `HealthBar`, `set_armor`); `game._on_player_armor_absorbed` logs a combat line. `armor`/`max_armor`/`_dodge_streak` are transient (not saved). See [[design.md]] — DEF is a refreshing per-round armor buffer. **Armor wear (2026-12-10):** when `_apply_defense` drains a non-empty buffer to 0, `_wear_armor()` takes 2 points off max armor for the rest of the event. On `Player` the points go one at a time to random equipped HANDS/FEET/LEGS/TORSO/HEAD instances (`_armor_wear: ItemInstance → int`, each piece floored at 1 DEF, cleared in `reset_combat_state`). On `Enemy` they come off a flat `_armor_wear` (floor 1 DEF). `refresh_armor` subtracts the wear, and the new `armor_worn(lost)` signal on both feeds a `game.gd` combat-log line. See [[design.md]] — Armor wears down each time it breaks.

**Phase 12 — combat log message feed (2026-07-18).** The `GUI/CombatHUD/CombatLog` node became a spawner (`CombatLog extends Control`, `combat_log.gd`): `push(text)` enqueues, and a staggered `_drain()` (`max_queued` safety cap) instances one self-freeing `CombatMessage` (`combat_message.tscn` / `combat_message.gd`) per line. Spacing (`_gap_for`) prefers a named `advance_marker` read off the `CombatMessageFloat` timeline (`Animation.get_marker_time`, Godot 4.3+) so pacing tracks the animation; absent a marker it falls back to the `spawn_gap` export (tuned to 0.83s on the `CombatLog` node). Each message instance plays the authored `CombatMessageFloat` float-up-and-fade animation — extracted out of `game.tscn` into the reusable message scene (its `LabelSettings` is `resource_local_to_scene` so simultaneous messages don't share `font_color`). `GUI.log_message` now forwards to `push`; `show_event_hud` calls `clear()`. `game.gd` (the signal broker) captures events into the log at the existing player/enemy status closures (`status_applied` → "gains X" / "afflicted with X"; `status_expired` → "wears off"), enemy `died` ("slain"), and `_on_player_died` ("You fall"); dodge/armor lines already existed. `Combatant` gained `_clearing_combat_statuses` + `is_clearing_combat_statuses()` so the end-of-fight mass `clear_combat_statuses()` sweep (which fires `status_expired` per status) is suppressed from the log.

**Phase 13 — floating damage numbers (2026-07-18).** The stub `damage_number.gd` became `DamageNumber extends Control` (`damage_number.tscn`), mirroring the `CombatMessage` spawn-per-instance shape but positioned over a health bar instead of a fixed feed. `setup(amount, kind)` (`Kind` = `DAMAGE`/`HEAL`/`MANA`/`ARMOR`; `CRIT` added in Phase 14) sets the label (`-N` white / `+N` green / `-N` blue for mana / `-N` gray for armor) and starts a script `Tween` (`tween_method` closed-form arc — symmetric hump plus a net downward drag, so the number pops up, curves, and falls below its spawn) running in parallel with the authored `fade` animation; it self-frees on `animation_finished`. Per-instance variance comes from `rise_range`/`fall_range`/`drift_range`/`duration_range` exports (each rolled per number; drift direction follows the sign of `drift_range`, default left→right). The scene's `LabelSettings` is `resource_local_to_scene` (independent hue/alpha), and the `fade`/RESET tracks were retargeted from `label_settings:font_color` to the root's `modulate:a` so the fade (alpha) is decoupled from the per-kind hue. `GUI` gained a `DamageNumbers` overlay `Control` under `CombatHUD` (an `@onready` node ref `_damage_number_layer`; numbers parent here, not to the bar, so they survive the enemy's death mid-flight), a point-based `_spawn_at(origin, amount, kind)` fed by author-placed `Control` markers: enemies from a `DamageNumberSpawnpoint` child of the health-bar scene (`_bar_origin`, else the bar's top-center), the player from `PlayerDamageSpawnpoint` (damage + heal), and mana casts from `SpellSpendNumber` — both player markers are fixed points under `CombatHUD`. Public helpers `spawn_enemy_damage`/`spawn_player_damage`/`spawn_player_heal`/`spawn_player_mana_cost`/`spawn_player_armor_damage`; `hide_event_hud` frees any lingering numbers. `game.gd` calls these at the existing update sites — the enemy `damaged` lambda, `_on_player_damaged`, `_on_player_healed`, and `_on_player_mana_spent`. **One number per player hit, colored by outcome:** `Player.armor_absorbed` gained a `fully_absorbed: bool` (`roundf(net_amount) <= 0.0`); `_on_player_armor_absorbed` spawns the gray armor number only when the buffer ate the whole hit, so a partial hit shows just the white HP number (from `damaged`) and the two never stack.

**Phase 14 — LUCK critical hits (2026-07-21).** `LUCK` becomes functional as crit chance for attacks **and** spells (shared damage path); see [[ideas/luck-crit-loot-quality]]. `Combatant` gained `roll_crit()` (chance = effective `LUCK`/100, linear — no hidden constant) and `const CRIT_MULTIPLIER := 2.0`. The forward path: `game.gd` rolls once per target in each effect loop (`_on_player_attack_hit`, `_on_player_cast_hit`, `_on_enemy_move_performed`) and threads a `crit_mult` through a widened `Effect.apply(source, target, crit_mult := 1.0)` — so the whole hit doubles together. `DamageEffect` scales damage; `StatusEffect` scales the granted stacks by `crit_mult`; `ChainDamageEffect` (primary + flankers) and `GatedBleedEffect` (damage + doubled bleed stacks, the Saint-of-Ambush synergy) honor it too; `HealEffect`/`BraceEffect` accept and ignore it. (Per Phase 15 below, `BuffEffect` now honors it as well, and doubling stacks doubles a decaying status's duration — so crits extend stuns/buffs.) The backward path: `take_damage(...)` gained a trailing `is_crit` arg, carried out on the widened `damaged(amount, is_crit)` signal → `game.gd` → `GUI.spawn_*_damage(amount, is_crit)` → `DamageNumber.Kind.CRIT` (gold, `-N!`, 1.4× font); the two `damaged` handlers also push a "Critical hit! … takes N damage." line to the combat log. The `damaged(amount, is_crit)` signal was further widened to `damaged(amount, is_crit, total_amount)` — both the crit log line **and** the floating damage number (enemy and player) report `total_amount` (the full hit before armor), so an armor-soaked hit reads as damage dealt, not just the HP that bled through. Armor absorption stays visible via the armor bar (enemy) / gray absorbed number (player, full-soak only); the player's white total number doesn't fire on a full absorb, so the two never double-count. `amount` (net HP) still drives the health-bar update and the `enemy_damaged`/`player_damaged` bus signals. `Enemy` gained an `@export var luck := 0.0` (mapped in `_get_base_stat`) so crits can be authored per-enemy; existing enemies stay at 0 and never crit. DoT ticks never crit (they resolve via `apply_tick`, which passes no multiplier). Loot-quality scaling remains deferred.

**Phase 15 — statuses unify on stacks (2026-07-21).** `StatusData.stack_policy` and its `StackPolicy { REFRESH, STACK, MAX_DURATION }` enum were **removed** — every status is now stack-based. `Combatant.apply_status` lost its policy `match`: re-applying always bumps the single instance's `stacks`, and lifetime is `stacks` when `stack_decays` else `duration`. The one intensity lever is `stacks`, so a crit uniformly doubles the *stacks applied* (a 3-burn attack applies 6 on crit; tick damage itself is never separately doubled) — which reads as a deeper DoT pool for bleed/burn/poison and, because a decaying status's lifetime **is** its stack count, ×2 **duration** for stuns/buffs. The four former-REFRESH statuses (`stun`, `regen`, `haste`, `weaken`) migrated to `stack_decays = true`, with their appliers (`apply_regen`/`apply_haste`/`apply_weaken`) granting `stacks = 3` (stun stays 1) to preserve their prior durations. `BuffEffect` now builds a `stack_decays` status and grants `duration × crit_mult` stacks, so a crit buff lasts twice as long ("crit buffs"). See [[design.md]] — Statuses unify on stacks.

**Phase 16 — action preview (damage/status legibility) (2026-07-22).** First player-facing surfaces for [[ideas/player-facing-legibility]]. A new shared helper `AttackPreview` (`scripts/attack_preview.gd`, `RefCounted`) computes an attack/spell's raw-hit preview from its `effects` against a source node, **reusing `StatExprEval`** so previewed numbers match the runtime hit (non-crit, no armor mitigation). It walks the effects into typed `Line`s (`DAMAGE`/`STATUS`/`HEAL`/`BUFF`) and exposes `total_damage()`, `status_lines()`, and `tooltip_body()`, plus a static `humanize_expression()` (`strength * 0.5` → `STR × 0.5`) that surfaces the scaling stat. Two surfaces consume it: (1) the **target overlay** — the old code-drawn `TargetIndicator` `Node2D` is **removed** and replaced by `scenes/target.tscn` (`Control`, script `target_reticle.gd`); `game._spawn_indicator` instantiates it onto each candidate enemy and calls `set_preview(AttackPreview.compute(active_action, player), enemy)`, filling `TargetLabel` with the computed damage and the `Statuses` strip with status icons (stack badge = existing target stacks + granted); (2) the **action-button tooltip** — `GUI.set_preview_source(player)` gives the GUI a read-only stat source, and `_build_action_tooltip` composes name + target mode + `AttackPreview.tooltip_body()` into each `ActionButtonUI`'s hover tooltip (`configure(..., p_tooltip)`). SELF actions keep the vignette (no overlay); `ALL_ENEMIES` stamps the overlay on every enemy. See [[ideas/player-facing-legibility]].

**Phase 17 — weapon anatomy, item instances & tags (2026-07-31).** Weapon damage splits into two authored axes on `WeaponData`: `power` (flat) and `scaling` (stat coefficient), with a single `scaling_stat` (one-stat-one-job). `StatExprEval` exposes `power`/`scaling`/`scale` variables via an optional `context` dict (defaulting to 0, so stat-only expressions and spells are unaffected); `Effect.apply()` and every override take a trailing `context` and forward it. Shared/inline damage effects are rewritten as ratios `power * K + scale * scaling`; `Player.weapon_context_for(attack_data)` resolves the owning hand's weapon into `{power, scaling, scale, scale_stat}`, built once per hit in `game._on_player_attack_hit`. A new **runtime `ItemInstance`** (`RefCounted`, not on disk) wraps an `EquipmentData` base with `upgrade_level`, `rarity` (`Enums.Rarity`), and rolled `tags` (`TagData`), composing effective power/scaling/modifiers at read time — **THE LAW** (smithing→power, rarity→scaling, tags→both) is enforced in its accessors alone. `Inventory` now stores `ItemInstance` in `_equipped`/`_rings` (bag stays bare `EquipmentData`); `get_equipped()`/`get_all_equipped()`/signals still expose bases for back-compat, while `get_equipped_instance()`/`get_all_equipped_instances()` feed the composition sites (`Player.get_effective_stat`, `weapon_context_for`, `Equipment._on_equipped` procs, `AttackPreview`). Save/load serializes instance dicts with a legacy plain-string fallback. `TagData` reuses the equipment vocabulary plus `power_delta`/`scaling_delta`; mutation is code/debug-only (`smith`/`set_rarity`/`add_tag`) — no loot roll or smithy UI this pass. See [[ideas/weapon-anatomy-power-and-scaling]], [[ideas/equipment-tags-and-riders]].

**Phase 18 — uniform attack anatomy + buffable coefficient (2026-08-01).** A content-migration pass first brought every weapon basic-attack onto Phase 17's ratio form (the mace's `skull_bash` and the rapier's `rend`/`apply_bleed` front hit were still on baked stat expressions; unarmed got a real backing `WeaponData` — `resources/equipment/weapons/fists.tres` — so `Player.weapon_context_for` resolves the empty-hand punch through it; the dead `chop` orphans were deleted). Then the per-attack shape coefficient `K`, previously a literal baked into each expression (`power * 1.2 + …`), was promoted to a real knob: a new `AttackData.power_coefficient` (default 1.0) and a `coeff` variable in `StatExprEval` (whose absent-default is **1.0**, since it multiplies). Every weapon damage expression is now the single uniform form `power * coeff + scale * scaling`. The coefficient is **buffable**: `StatusData` gains `coefficient_add` / `coefficient_mult`, `Combatant` gains `get_attack_coeff_add()` (Σ) / `get_attack_coeff_mult()` (Π), and `weapon_context_for` resolves `coeff = (attack.power_coefficient + add) * mult` per hit — so both additive and multiplicative buffs compose. `AttackCoeffBuffEffect` (`Mode { ADD, MULTIPLY }`) authors such buffs as `stack_decays` statuses, mirroring `BuffEffect`. `AttackPreview.humanize_expression` hides `coeff` at its neutral 1.0 and surfaces it once a buff shifts it (`20 × 1.3 + STR × 0.5`). See [[ideas/weapon-anatomy-power-and-scaling]], [[daily/2026-08-01]].

**Phase 19 — `ActionData` base + flat power buff (2026-08-02).** The two things the player can do on a turn are unified: a new `ActionData` (`Resource`) base carries the shared carrier — `display_name`, `description`, `target_mode` (+ the `TargetMode` enum, moved here from `AttackData`), `cooldown`, `effects`, `icon`, `sound` — and `AttackData` / `SpellData` slim to `extends ActionData` plus their one anatomy knob (`power_coefficient`; `power` + `mana_cost`). Content renamed `attack_name`/`spell_name` → `display_name` and `cast_sfx` → `sound` across 25 `.tres`; call sites collapse to a single `.display_name` path and `ActionData.TargetMode`. Damage gains its missing buff lever: the term is now `(power + Σ power_add) * coeff + scale * scaling`, where `coeff` (the multiplicative power lever) is unchanged. `StatusData` gains `power_add`, `Combatant` gains `get_power_add()` (Σ), and `Player.weapon_context_for` / `spell_context_for` fold it into the injected `power` var (so `.tres` expressions are untouched, and the buff reaches both attacks and casts). `AttackCoeffBuffEffect` is generalized to `PowerBuffEffect` (`Mode { POWER_ADD, COEFF_ADD, COEFF_MULT }`). See [[ideas/weapon-anatomy-power-and-scaling]], [[daily/2026-08-02]].

**Phase 20 — equipment riders (2026-08-03).** The rider half of [[ideas/equipment-tags-and-riders]] — binary, rarity-gated behavior, the non-numeric counterpart to `TagData`. A polymorphic `RiderData` family: the base carries `rider_name` / `description` / `min_rarity` (default `RARE`), and two subclasses carry behavior — `StackBonusRider` (`bonus_stacks`) and `InnateSpellRider` (`spell`). `ItemInstance` gains a `riders` array composed like `tags`, but the **rarity gate is enforced in one accessor**: `effective_riders()` returns only riders whose `min_rarity <= rarity`, and `stack_bonus()` (Σ `StackBonusRider.bonus_stacks`) / `granted_innate_spells()` (Σ `InnateSpellRider.spell`) read only through it — a smithed common never gains a rider. **Stack rider** threads through the weapon context: `Player.weapon_context_for` sets `ctx["bonus_stacks"] = inst.stack_bonus()`, and `StatusEffect.apply` folds it in *before* the crit multiply (`int((stacks + bonus) * crit_mult)`), so a crit doubles `(base + bonus)` together; scope is statuses applied through the weapon's *attack* effects (proc-applied statuses carry no context, unaffected). **Innate-spell rider** is hand-local: `Player._build_hand_actions` registers `granted_innate_spells()` into `_hand_spells[hand]` (where `_do_cast` resolves), bypassing prep slots with no repertoire changes. Save/load serializes rider resource-paths alongside tags (legacy saves without the key load fine). Mutation is code/debug-only (`add_rider`) — no loot roll or UI. Examples: `resources/riders/venomous.tres`, `resources/riders/sparkbound.tres`. See [[ideas/equipment-tags-and-riders]], [[daily/2026-08-03]].

**Phase 21 — baked equipment payload + tag/rider tooling (2026-08-04).** `EquipmentData` gains three authoring-time fields — `base_rarity` (`Enums.Rarity`), `default_tags: Array[TagData]`, `default_riders: Array[RiderData]` — so a specific piece of gear can ship as a fixed / named magic item. `ItemInstance.wrap()` (the fresh-item factory) seeds them onto the new instance (`rarity = base.base_rarity`; `tags`/`riders` = duplicated base defaults); seeding lives **only** in `wrap()`, never in `_init()`/`from_dict()`, so a reloaded save stays authoritative and never double-applies. `base_rarity` exists because riders are rarity-gated — a fixed item must declare the rarity that unlocks its baked riders. Seeded payload is indistinguishable from rolled payload downstream, so THE LAW is unchanged. Content tooling caught up in the same pass: `TagData` was missing from `schema.json` (never added to the `export_schema.gd` allowlist) — added, plus a `TagData` annotations entry, `CONTENT_TYPES` rows for Tags/Riders, a rider-subclass picker in the editor's ＋New flow, and a `refresh_schema` MCP tool that re-reads `schema.json` from disk without restarting the sidecar. Example fixed item: `resources/equipment/weapons/serpents_kiss.tres` (RARE, bakes Venomous). See [[design.md]] — Equipment may bake fixed tags/riders, [[daily/2026-08-04]].

**Phase 22 — DoT riders split into two orthogonal levers (2026-08-04).** On a `stack_decays` DoT the single `stacks` number is both lifetime and per-tick multiplier, so `StackBonusRider` (`bonus_stacks`) read as both "longer" and "harder." Added **`PotencyRider`** (`potency_bonus`) as the second lever: flat **per-stack tick damage**, same duration. `ItemInstance.potency_bonus()` (Σ through the same `effective_riders()` gate) feeds `Player.weapon_context_for` → `ctx["potency_bonus"]` → `StatusEffect.apply` → `Combatant.apply_status(…, potency)`, which stores it on a new persistent `StatusInstance.potency` (weapon context is gone by tick time). `DamageEffect`/`BurstDamageEffect.apply_tick` add it per stack **before** the stack multiply; it is *not* crit-scaled (crit deepens stacks) and re-application keeps the max. The attack preview (`AttackPreview`) was also corrected to fold the weapon's `bonus_stacks` into the shown count and to display a `stack_decays` status's real lifetime (= stacks) rather than its authored `duration`, matching the live `gui._status_tooltip` readout. Content: `resources/riders/virulent.tres` (PotencyRider), now baked on Serpent's Kiss; `venomous.tres` stays a StackBonusRider (the "longer" lever). See [[design.md]] — DoT riders split, [[daily/2026-08-04]].

**Phase 23 — smithing goes per-attack + the town Smith service (2026-08-07).** Smithing's power move is now **per-attack**: `AttackData` gains `upgrade_scale` (default 2.0), `ItemInstance.effective_power()` drops the flat smith term (the global `POWER_PER_LEVEL` is retired), and a new `ItemInstance.smith_power_bonus(scale)` = `upgrade_level * scale` is folded into that attack's injected `power` var by `Player.weapon_context_for`. No `.tres` expressions changed and **THE LAW** (smithing → power) still holds; a multi-hit attack (which compounds the bonus ×coeff ×hits) is damped by a smaller authored scale. To make smithing durable, **`Inventory._bag` now holds `ItemInstance`s** (was bare `EquipmentData`): `equip()`/`unequip()` move the instance via `_add_instance_to_bag()` instead of re-wrapping, `remove_from_bag()` returns the removed instance, and new `equip_instance()`/`equip_ring_instance()` re-equip it — so smithing/rarity/tags survive unequip→re-equip and save/load (bag serializes instance dicts, legacy bare-path fallback). `get_bag()`/`add_to_bag()` stay base-facing (shop/display/`InventoryPanel` unchanged); `InventoryPanel`'s two equip-from-bag sites were rewired to the instance-aware path. The **Smith town service** wires the previously-dead button: `TownPanel.smith_requested → GUI.town_smith_requested → game._on_gui_town_smith_requested` opens a new `SmithPanel` weapon picker (equipped + bagged `WeaponData` instances, via `Inventory.get_bag_instances()`); a row emits `SmithPanel.upgrade_requested(index) → GUI.smith_upgrade_requested → game._on_gui_smith_upgrade_requested`, which spends `Game.SMITH_COST` (25g), calls `ItemInstance.smith(1)`, and refreshes in place; Leave (`smith_leave_requested`) returns to the town. See [[ideas/weapon-anatomy-power-and-scaling]], [[daily/2026-08-07]].

**Phase 24 — rider rarity becomes pool metadata, not a runtime gate (2026-08-08).** The Phase 20 rider *gate* is retired. `RiderData.min_rarity` is renamed to `rarity`, and `ItemInstance.effective_riders()` no longer compares it against the instance's rarity — it now just returns every non-null rider, so once a rider is attached it always applies (`stack_bonus`/`potency_bonus`/`granted_innate_spells` read through it unchanged). Rarity moves upstream to *generation*: new **`RiderPool`** (mirrors `FloorEventPool`) scans `res://resources/riders/`, buckets `RiderData` by `rarity`, and offers `pool_for(rarity)` / `pick_of_rarity(rarity, rng)` so a future loot roller draws a rider from the pool matching an item's rolled rarity and calls `ItemInstance.add_rider()`. `EquipmentData.base_rarity` reverts to meaning only "scaling tier" — a baked `default_riders` entry applies regardless of it, so it can no longer be mis-set to leave a rider silently inert. Content editor: the three rider `.tres` migrated `min_rarity → rarity`; `schema.json` regenerated (`make schema`). No loot generator consumes `RiderPool` yet. See [[design.md]] — Rider rarity is pool metadata, [[daily/2026-08-08]].

**Phase 25 — the town Trainer: per-attack upgrade paths (2026-08-08).** A third mutation axis, *shape*, beside smithing (power) and rarity (scaling). `AttackData` gains `rarity`, `lineage_id`, and `next_tier` (typed `Resource` to dodge the self-referencing `class_name` load cycle) — a **linked chain of hand-authored tiers**, so weapons keep referencing only their tier-0 attacks and no existing content needed editing. `ItemInstance` gains `attack_ranks: Dictionary` (`lineage_id → steps trained`, keyed by lineage so the shared base `WeaponData` stays immutable) and resolves the fought-with move via `effective_attack()`; `can_train_attack()` enforces **the cap — an attack may never sit more than one rarity step above its weapon**. `Player._build_hand_actions` routes every attack through `_resolve_attack(inst, atk)` (locked-offhand attacks resolve through the *mainhand* instance that owns them), so the upgraded `AttackData` lands in `_hand_attacks` and `_weapon_slot_owning_attack` / `weapon_context_for` / cooldowns / `AttackPreview` all follow unchanged; new public `Player.refresh_hand_actions()` lets the Trainer re-register a hand without a re-equip. When **every** attack in `base.attacks` reaches the next tier, `pending_promotion_rarity()` reports it and `game._apply_weapon_promotion` calls `set_rarity()` + draws one rider via `RiderPool.pick_of_rarity()` (**the pool's first consumer**) — riders accumulate. `Enums.Rarity` gains `LEGENDARY` (+`RARITY_SCALING` 0.4) plus `RARITY_NAMES` / `RARITY_COLORS` (white/green/blue/purple/gold). Service wiring follows the established three-hop relay on the previously-dead Trainer button: `TownPanel.trainer_requested → GUI.town_trainer_requested → game._on_gui_town_trainer_requested` opens the new **`TrainerPanel`** (two-level selection: weapon → its attacks, rarity-colored rows, always-visible promotion progress, status line naming the granted rider); a row emits `train_requested(weapon_index, attack_index) → GUI.trainer_train_requested → game._on_gui_trainer_train_requested`, which spends from `Game.TRAIN_COSTS` (keyed by target rarity: 40/90/180/350), calls `ItemInstance.train_attack()`, applies any promotion, and refreshes in place. Reuses the Smith's `_upgradable_weapons()` and its index-based row contract. `attack_ranks` serializes with StringName keys restored on load (legacy saves default to untrained). Content: Uncommon tiers for the battle axe's three attacks, plus riders filling the empty Uncommon/Epic/Legendary pools. See [[design.md]] — Attack training is a third mutation axis, [[daily/2026-08-08]].

**Phase 26 — attack chains become an external resource (2026-10-01).** The Phase 25 linked chain is replaced. New **`AttackChain`** (`Resource`) holds one `AttackData` slot per rarity (`common` / `uncommon` / `rare` / `epic` / `legendary`; gaps allowed) and walks in both directions (`tier(r)`, `base_rarity()`, `next_rarity(r)`, `prev_rarity(r)`, `resolve(r)`, `is_trainable()`). `AttackData` loses `rarity` / `lineage_id` / `next_tier` — a tier's rarity is the slot it sits in. `EquipmentData.attacks` and `WeaponData.as_offhand_attacks` / `locked_offhand_attacks` are now `Array[AttackChain]`; every previously-referenced attack got a chain in `resources/attacks/chains/` (17, four with Uncommon tiers). `ItemInstance.attack_ranks` (lineage → steps) becomes **`attack_tiers`** (chain `resource_path` → trained rarity, absent = base tier), and the training API (`attack_tier` / `effective_attack` / `next_attack_tier` / `can_train_attack` / `train_attack`) takes the chain. `Player._resolve_attack(inst, chain)`, `TrainerPanel` rows and `game._on_gui_trainer_train_requested` resolve through the chain; `_hand_attacks` still holds resolved `AttackData`, so everything downstream is unchanged. Content editor: `attack_chain.gd` added to the schema exporter allowlist, `annotations.json` element types switched to `AttackChain`, and a dedicated `AttackChainBuilder` panel (rarity-coloured slot rows + "+ new tier") replaces the generic form for chains. See [[design.md]] — Attack chains are an external per-rarity resource, [[daily/2026-10-01]].

**Phase 27 — Power action slot (2026-12-06).** `Player.Hand` is renamed **`ActionSlot`** (`MAINHAND`, `OFFHAND`, `POWER`), and the per-hand registries, cooldowns, signals and accessors follow it (`_slot_actions`/`_slot_attacks`/`_slot_spells`, `get_slot_*`, `is_slot_used`, `slot_actions_changed`, `action_resolved(action_slot)`). The two used-flags collapse into a `_used_slots` dict. Hand-only code keeps its hand naming (`_build_hand_actions`, the offhand animation path, `HandRestriction`). New **`PowerData`** (`extends ActionData`, flat `power`, no mana) fills the POWER slot. `_build_power_actions()` collects it from `BlessingData.powers` (so saint tiers swap powers on ascension) and from `ItemInstance.granted_powers()` (new **`PowerRider`**) across every equipped instance and ring, deduped by name. `add_blessing`/`remove_blessing` rebuild the slots when the blessing grants powers. One power per round, each with its own `cooldown`. `Game` targets powers through a third `_targeting_power` branch and resolves `power_hit` via `Hit.resolve` with `power_context_for`. `GUI` gains a `PowerActions` row (centred above End Turn, hidden when empty), and `_populate_hand_group` generalizes to `_populate_action_group` over any `ActionData`. `AttackPreview` handles `PowerData`. Content: `resources/powers/` (`ambush_strike`, `radiant_burst`), the EPIC `resources/riders/radiant.tres`, and Ambush tier 1 now grants Ambush Strike. See [[design.md]] — Power is a third action slot, [[daily/2026-12-06]].

**Phase 28 — alchemy (2026-12-13).** Consumables are multi-use brewed bottles. `ConsumableData` now carries `delivery` (DRINK / COAT / SPLASH) and `alchemy_effects` (`AlchemyEffectData`: polarity, `base_quality` = magnitude, `base_uses`, effects). The consumable belt holds `ItemInstance`s with `uses_remaining`/`brewed_effects`/`custom_name`/`brewed_price`; its signal and base getters stay base-typed. `IngredientData` stacks in the bag (`ItemInstance.count`, capped at `max_stack`), and `ApparatusData` (Muddler/Distiller) is owned in the bag. `Alchemy.preview()` is the pure rule set; `AlchemyPanel` (code-built, opened from a Muddler click via `InventoryPanel.alchemy_requested` → `GUI.alchemy_requested` → `Game._on_gui_alchemy_requested`, only when `_can_brew()`: world-map rest or town) emits `brew_requested`, and `Game` re-validates, consumes and adds the brewed instance. Effects read the brewed number through `QualityEffect` (adds `quality` to the context, read by `StatExprEval` and `StatusEffect.stacks_from_quality`). `Player.attack_hit` now carries the `hand`, so `Game._on_player_attack_hit` appends a coated weapon's effects to each target the swing lands on (Blind/dodge excluded via `Enemy.dodged`) and spends one `coat_hits` charge. The coat lives on the weapon's `ItemInstance` (`1 + Σ CoatHitsRider`) and persists between fights; `GUI.show_coat_hand_picker` / `coat_hand_chosen` picks the hand. See [[design.md]] — Alchemy (2026-12-13).

```mermaid
classDiagram
    class EquipmentData {
        <<Resource>>
        +String item_name
        +Dictionary stat_modifiers
        +PackedScene scene
        +Enums.Slot slot
        +bool is_ring
        +int price
        +Array~AttackChain~ attacks
        +bool grants_casting
        +Array on_equip_effects
        +Array on_unequip_effects
        +Array proc_effects
        +Array conditional_modifiers
        +float spell_cost_multiplier
        +int bonus_prep_slots
        +float bonus_mana_regen
        +Array~StringName~ affinity_tags
        +Enums.Rarity base_rarity
        +Array~TagData~ default_tags
        +Array~RiderData~ default_riders
    }
    class ProcDef {
        <<Resource>>
        +StringName trigger
        +String chance_expression
        +Effect effect
    }
    class ConditionalModifier {
        <<Resource>>
        +Enums.Stat stat
        +String amount_expression
        +String guard_expression
    }
    class WeaponData {
        +AudioStream attack_sfx
        +Array~Resource~ innate_spells
        +bool is_two_handed
        +HandRestriction hand_restriction
        +Array~AttackChain~ locked_offhand_attacks
        +Array~AttackChain~ as_offhand_attacks
        +float power
        +float scaling
        +Enums.Stat scaling_stat
    }
    class ItemInstance {
        <<RefCounted>>
        +EquipmentData base
        +int upgrade_level
        +Enums.Rarity rarity
        +Array~TagData~ tags
        +Array~RiderData~ riders
        +Dictionary attack_tiers
        +int count
        +Array brewed_effects
        +int uses_remaining
        +int max_uses
        +String custom_name
        +int brewed_price
        +Array coat_effects
        +int coat_hits
        +bool used_this_turn
        +brewed(template, effects, uses, price, name)$ ItemInstance
        +consumable_effects() Array
        +coat_hit_effects() Array
        +apply_coat(effects, hits)
        +spend_coat_hit()
        +coat_hits_bonus() int
        +label() String
        +sell_price() int
        +is_sellable() bool
        +effective_power() float
        +effective_scaling() float
        +effective_stat_modifiers() Dictionary
        +effective_proc_effects() Array
        +effective_conditional_modifiers() Array
        +effective_riders() Array
        +stack_bonus() int
        +granted_innate_spells() Array
        +granted_powers() Array
        +smith_power_bonus(scale) float
        +effective_attack(chain) AttackData
        +attack_tier(chain) int
        +can_train_attack(chain) bool
        +next_attack_tier(chain) AttackData
        +pending_promotion_rarity() int
        +attacks_at_rarity(tier) int
        +smith(levels)
        +set_rarity(r)
        +train_attack(chain)
        +add_tag(tag)
        +add_rider(rider)
        +to_dict() Dictionary
        +from_dict(d)$ ItemInstance
    }
    class TagData {
        <<Resource>>
        +String tag_name
        +float power_delta
        +float scaling_delta
        +Dictionary stat_modifiers
        +Array~Resource~ proc_effects
        +Array~Resource~ conditional_modifiers
    }
    class RiderData {
        <<Resource>>
        +String rider_name
        +Enums.Rarity rarity
    }
    class StackBonusRider {
        +int bonus_stacks
    }
    class PotencyRider {
        +int potency_bonus
    }
    class InnateSpellRider {
        +SpellData spell
    }
    class PowerRider {
        +PowerData power
    }
    class ArmorReflectRider {
        +float ratio
    }
    class StatusResistRider {
        +StringName status_tag
        +int charges_per_combat
    }
    class OffhandAttackRider {
        +AttackData attack
    }
    class MainhandAttackRider {
        +AttackData attack
    }
    class StatusStackRider {
        +int bonus_stacks
    }
    class SpellPowerRider {
        +float flat_power
    }
    class ManaCapacityRider {
        +float spi_multiplier
    }
    class SpellAbsorbRider {
        +float chance
    }
    class DodgeDecayRider {
        +float decay
    }
    class DodgeProcRider {
        +Effect effect
    }
    class AoeAttackProcRider {
        +Effect effect
    }
    class UnarmedHitRider {
        +Effect effect
    }
    class CritDamageRider {
        +float bonus
    }
    class CritProcRider {
        +Effect[] effects
    }
    class TomeData {
        +SpellData spell
        +item_rarity() Rarity
    }
    class ActionData {
        <<Resource>>
        +String display_name
        +String description
        +TargetMode target_mode
        +int cooldown
        +Array~Resource~ effects
        +Texture2D icon
        +AudioStream sound
    }
    class AttackData {
        +float power_coefficient
        +float upgrade_scale
        +bool unarmed
    }
    class AttackChain {
        <<Resource>>
        +AttackData common
        +AttackData uncommon
        +AttackData rare
        +AttackData epic
        +AttackData legendary
        +tier(rarity) AttackData
        +base_rarity() int
        +next_rarity(after) int
        +prev_rarity(before) int
        +resolve(rarity) AttackData
        +is_trainable() bool
    }
    class SpellData {
        +float mana_cost
        +float power
        +Rarity rarity
    }
    class PowerData {
        +float power
    }
    class Effect {
        <<Resource>>
        +apply(source, target)
        +apply_tick(source, target, instance)
    }
    class DamageEffect {
        +String damage_expression
        +String pierce_expression
    }
    class BurstDamageEffect {
        +apply_tick() scales by turns_remaining
    }
    class ChainDamageEffect {
        +float chain_multiplier
    }
    class StatusEffect {
        +StatusData status_data
        +int stacks
        +bool requires_hp_loss
    }
    class Hit {
        <<RefCounted>>
        +float hp_lost
        +bool drew_blood
        +resolve(effects, source, target, crit_mult, context)$ Hit
    }
    class BraceEffect {
        +String amount_expression
    }
    class BolsterEffect {
        +StatusData status_data
    }
    class TempHpEffect {
        +String amount_expression
    }
    class ManaRestoreEffect {
        +String amount_expression
    }
    class HealEffect {
        +String heal_expression
    }
    class BuffEffect {
        +Enums.Stat stat
        +String amount_expression
        +int duration
        +StringName tag
    }
    class AttackCoeffBuffEffect {
        +Mode mode
        +String amount_expression
        +int duration
    }
    class ConsumableData {
        +Delivery delivery
        +Array~AlchemyEffectData~ alchemy_effects
    }
    class AlchemyEffectData {
        <<Resource>>
        +Polarity polarity
        +float base_quality
        +int base_uses
        +Array~Effect~ effects
        +compute_quality(muddler_q, luck) int
        +compute_uses(distiller_q, luck) int
    }
    class IngredientData {
        +Array~AlchemyEffectData~ alchemy_effects
        +bool splash_catalyst
        +int max_stack
    }
    class ApparatusData {
        +Kind kind
        +float quality
    }
    class Alchemy {
        <<static rules>>
        +preview(ingredients, muddler, distiller, luck)$ Dictionary
        +template_for(delivery)$ ConsumableData
        +owned_apparatus(bag, kind)$ Array
        +describe(inst)$ String
    }
    class QualityEffect {
        <<runtime wrapper>>
        +Effect inner
        +int quality
    }
    class BlessingData {
        <<Resource>>
        +String display_name
        +Dictionary stat_modifiers
        +Dictionary subscriptions
        +Array~PowerData~ powers
        +StringName lineage_id
    }
    class BackgroundData {
        <<Resource>>
        +String display_name
        +Dictionary stat_modifiers
        +int starting_gold
        +float gold_reward_multiplier
        +float shop_buy_multiplier
        +float shop_sell_multiplier
        +BlessingData passive
    }
    class PatronSaintData {
        <<Resource>>
        +String display_name
        +StringName lineage_id
        +Array~BlessingData~ tiers
    }
    class PlayerClassData {
        <<Resource>>
        +Dictionary starting_equipped
        +Array starting_rings
        +Array starting_consumables
        +Array starting_blessings
        +Array starting_tomes
        +Dictionary growth_rates
        +int starting_prep_slots
        +Array starting_learned_spells
        +Array starting_prepared_spells
        +float mana_regen_per_turn
        +float mana_on_kill
    }
    class ShopData {
        <<Resource>>
        +String shop_name
        +Array~EquipmentData~ stock
        +float buy_price_multiplier
        +float sell_price_multiplier
        +LootPoolData stock_pool
    }
    class LootPoolData {
        <<Resource>>
        +int experience
        +int gold_min / gold_max
        +int item_count_min / item_count_max
        +Array~LootEntry~ entries
        +Dictionary rarity_weights
        +bool unique_items
    }
    class LootEntry {
        <<Resource>>
        +Kind kind (ITEM / RANDOM_TOME)
        +EquipmentData item
        +int weight
    }
    class Equipment {
        <<Node2D>>
        +EquipmentData data
        +ItemInstance item_instance
        +Game _game
        +Subscription _subscription
        +get_modifier(stat) float
        +_on_equipped()
        +_on_unequipped()
    }
    class Weapon {
        +AnimationPlayer anim_player
        +signal animation_finished
        +signal cast_animation_finished
        +_on_player_cast(spell, targets)
    }
    class Inventory {
        <<Node>>
        -Dictionary _equipped
        -Dictionary _slot_locks
        -Array _rings
        -Array _consumable_belt
        -Array~ItemInstance~ _bag
        +signal slot_changed
        +signal ring_changed
        +signal bag_changed
        +signal consumable_belt_changed
        +get_equipped(slot) EquipmentData
        +get_equipped_instance(slot) ItemInstance
        +get_all_equipped_instances() Array
        +get_bag() Array~EquipmentData~
        +get_bag_instances() Array~ItemInstance~
        +get_consumable_instance_at(i) ItemInstance
        +equip_consumable_instance(inst) bool
        +use_consumable(i) ItemInstance
        +reset_consumable_turn_flags()
        +can_accept(inst) bool
        +consume_ingredient_unit(inst) bool
        +equip_instance(slot, inst)
        +equip_ring_instance(inst) bool
        +lock_slot(slot)
        +unlock_slot(slot)
        +is_slot_locked(slot) bool
    }

    EquipmentData <|-- WeaponData
    EquipmentData <|-- ConsumableData
    EquipmentData <|-- IngredientData
    EquipmentData <|-- ApparatusData
    EquipmentData <|-- TomeData
    ActionData <|-- AttackData
    ActionData <|-- SpellData
    ActionData <|-- PowerData
    Equipment <|-- Weapon
    EquipmentData ..> Equipment : scene instantiates
    EquipmentData o-- ProcDef : proc_effects
    EquipmentData o-- ConditionalModifier : conditional_modifiers
    EquipmentData o-- TagData : default_tags
    EquipmentData o-- RiderData : default_riders
    ProcDef o-- Effect : effect
    ItemInstance ..> EquipmentData : wraps base
    ItemInstance o-- TagData : tags
    ItemInstance o-- RiderData : riders
    RiderData <|-- StackBonusRider
    RiderData <|-- PotencyRider
    RiderData <|-- InnateSpellRider
    InnateSpellRider ..> SpellData : grants (hand; castable list from armor)
    RiderData <|-- PowerRider
    PowerRider ..> PowerData : grants
    RiderData <|-- ArmorReflectRider
    RiderData <|-- StatusResistRider
    RiderData <|-- OffhandAttackRider
    OffhandAttackRider ..> AttackData : grants (offhand row)
    RiderData <|-- MainhandAttackRider
    MainhandAttackRider ..> AttackData : grants (mainhand row)
    RiderData <|-- StatusStackRider
    RiderData <|-- SpellPowerRider
    RiderData <|-- ManaCapacityRider
    RiderData <|-- SpellAbsorbRider
    RiderData <|-- DodgeDecayRider
    RiderData <|-- DodgeProcRider
    DodgeProcRider o-- Effect : applied to wearer on dodge
    RiderData <|-- AoeAttackProcRider
    AoeAttackProcRider o-- Effect : applied to wearer on each all-enemies attack
    RiderData <|-- UnarmedHitRider
    UnarmedHitRider o-- Effect : added to each unarmed attack's hit
    RiderData <|-- CritDamageRider
    RiderData <|-- CritProcRider
    CritProcRider o-- Effect : one random effect per enemy crit
    RiderData <|-- CoatHitsRider
    BlessingData o-- PowerData : powers
    Inventory o-- ItemInstance : equipped/rings/bag/belt
    Equipment ..> ItemInstance : item_instance
    PlayerClassData o-- EquipmentData : starting loadout
    PlayerClassData o-- BlessingData : starting_blessings
    PlayerClassData o-- TomeData : starting_tomes
    BlessingData o-- Effect : subscriptions
    BackgroundData o-- BlessingData : passive
    PatronSaintData o-- BlessingData : tiers
    ShopData o-- EquipmentData : stock
    ShopData o-- LootPoolData : stock_pool (rolled per visit)
    LootPoolData *-- LootEntry : entries
    LootEntry o-- EquipmentData : item
    TomeData ..> SpellData : item_rarity() = spell.rarity
    WeaponData o-- AttackChain : attacks
    AttackChain o-- AttackData : one tier per rarity
    ItemInstance ..> AttackChain : effective_attack (attack_tiers)
    WeaponData o-- SpellData : innate_spells
    TomeData o-- SpellData : spell
    ActionData o-- Effect : effects
    ConsumableData o-- AlchemyEffectData : alchemy_effects (premade)
    IngredientData o-- AlchemyEffectData : alchemy_effects (≤3)
    AlchemyEffectData o-- Effect : effects (read quality)
    ItemInstance o-- AlchemyEffectData : brewed_effects / coat_effects
    Alchemy ..> IngredientData : matches
    Alchemy ..> ApparatusData : muddler / distiller quality
    Effect <|-- QualityEffect
    QualityEffect o-- Effect : inner (+quality in context)
    BackgroundData o-- EquipmentData : starting_items
    Effect <|-- DamageEffect
    Effect <|-- HealEffect
    Effect <|-- BuffEffect
    Effect <|-- AttackCoeffBuffEffect
    Effect <|-- StatusEffect
    DamageEffect <|-- ChainDamageEffect
    Effect <|-- BraceEffect
    BraceEffect <|-- BolsterEffect
    BolsterEffect o-- StatusData : carries the bonus to the next refill
    Effect <|-- TempHpEffect
    Effect <|-- ManaRestoreEffect
    DamageEffect <|-- BurstDamageEffect
    StatusEffect o-- StatusData
    Hit ..> Effect : resolves one action's effects per target (gated pass last)
    StatusData o-- Effect : on_apply/on_tick/on_expire/subscriptions/on_hit_effect/on_hit_self_effect/on_dodge_effect
```

---

## 5. Combatant class hierarchy

`Combatant` is a `Node2D`-extending base class shared by `Player` and `Enemy`. It owns the status system (`_active_statuses`, `apply_status`, `remove_status`, `_tick_statuses`) and a virtual `_get_base_stat`. `get_effective_stat` on `Combatant` computes base + active-status stat_modifiers; `Player` overrides to also sum equipment modifiers. `BuffEffect` and `StatusEffect` both call `target.apply_status()` — valid for both combatants. `Player._on_stat_modifiers_changed()` calls `_recalculate_max_health()` so CON statuses update max HP immediately. See [[design.md]] — Effect System v2 (2026-05-02).

Status statuses can also carry `subscriptions` (signal name → Effect): `apply_status` wires them to the `game.gd` lifecycle bus via `Subscription` (bus injected into `_status_bus` — Player at `set_player`, Enemy at `_on_combat_enemy_added`) and `remove_status`/`clear_combat_statuses`/expiry unwire them, mirroring blessings. `_tick_statuses` invokes `on_tick` via `Effect.apply_tick(source, target, instance)` (defaults to `apply`) so a tick effect can read `instance.turns_remaining`. **Burn** is the exception: `StatusData.burst_on_turn_start` marks it a single-turn burst — it is skipped by `_tick_statuses` and instead resolved by the async `resolve_turn_start_bursts()` at the *start* of the bearer's turn (`Enemy.take_turn` awaits it; `Player.begin_turn` fires it), which walks `instance.stacks` down (N, N-1, … 1) calling `DamageEffect.apply_tick` (`base × stacks`) with a `BURST_STEP_DELAY` beat between hits, then removes the status. The `_is_burst_bearer_defeated()` hook (Player/Enemy → `is_dead`) stops a burst on death. (`BurstDamageEffect`, the earlier `turns_remaining`-scaling Fire effect, is now unused.) **Stat buffs** are the other turn-start exception: `StatusData.expires_on_turn_start` marks a steady status (fixed strength, no stack decay) that `_tick_statuses` skips; `expire_turn_start_statuses()` counts its `turns_remaining` down at the start of the bearer's turn and removes it at 0 (`Player.begin_turn` before `refresh_armor`, `Enemy.take_turn` before bursts; `-1` never expires). Re-applying one replaces the live instance's data instead of bumping stacks and keeps the longer duration; `BuffEffect` folds the live amount into the new data so same-stat buffs sum, and a crit doubles the amount. `has_armor_refresh_suppressed()` gates `refresh_armor()` for Shatter. `StatusData.outgoing_attack_add` (Σ via `Combatant.get_outgoing_attack_add()`) shifts the bearer's direct-hit damage in `DamageEffect._roll_damage` before the crit, floored at 0 (Blunted); patternless enemies apply it in `Enemy._emit_attack`. With `outgoing_add_per_stack` it is multiplied by stacks (Enrage). `StatusData.fortifies` (Fortify) makes a status's stacks a persistent armor pool: `_apply_defense` on both subclasses calls `Combatant._absorb_fortify` with whatever the round buffer didn't soak, draining stacks point for point and removing the status at 0. `refresh_armor` never touches it. See [[design.md]] — Fortify (2026-12-07). `StatusData.armor_refresh_add` (Σ add × stacks via `get_armor_refresh_add()`) is added to DEF in both `refresh_armor`s; `BolsterEffect` braces now and applies such a status so the bonus reaches the next refill. `StatusData.widens_to_all_enemies` (Hyperfocus, `has_widened_targeting()`) is read by `Player.effective_target_mode(action)`, which turns a SINGLE_ENEMY attack or power into ALL_ENEMIES; `Game._active_target_mode` targets through it, and `Player._do_attack` fires `AoeAttackProcRider` effects when an attack resolves as ALL_ENEMIES. `StatusData.crit_damage_add` and `CritDamageRider` feed `get_crit_damage_bonus()`, which `DamageEffect._roll_damage` adds to the crit multiplier on crits only; `Game._apply_player_crit_procs` runs `Player.apply_crit_procs` (one random `CritProcRider` effect) after each player hit that crits a living enemy. `StatusData.on_hit_effect` (imbue) is wired in `_wire_status_subscriptions` to the bus's `player_attack_hit` when the bearer is the Player, and applies the effect to each struck target. `StatusData.on_hit_self_effect` (self-imbue, Batter) is wired to the same signal but applies the effect to the bearer once per struck target. `StatusData.on_dodge_effect` (parry) is wired the same way to `player_dodged` (payload `enemy` = the attacker) and applies the effect to the enemy whose attack was dodged; `Game` re-emits `Player.dodged` as `player_dodged` with `_acting_enemy`, which it tracks from `enemy_turn_started/ended`. `take_damage`/`_apply_defense` on both subclasses take an optional `pierce`, now a 0–1 ratio: `floor(amount * pierce)` bypasses the armor buffer straight to HP and the remainder is absorbed normally (Frost). See [[design.md]] — Pierce is a percentage split. See [[design.md]] — Elemental & martial status-verb systems (2026-07-09).

`Player.reset_run_state()` is the single owner of per-run teardown (equipment teardown, blessing/status clear, spell roster clear, inventory dungeon-lock reset). Both `initialize()` and `apply_save_dict()` call it first; both game entry points (`_on_character_created`, `_on_continue_requested`) call `Game._reset_run_state()` before touching the player. See [[design.md]] — Run-state reset pattern (2026-05-08).

```mermaid
classDiagram
    class StatusInstance {
        <<Resource>>
        +StatusData data
        +int turns_remaining
        +int stacks
        +int potency
        +Node source
        +Subscription _subscription
    }
    class Combatant {
        <<Node2D>>
        +signal status_applied(data)
        +signal status_ticked(data, turns_remaining)
        +signal status_expired(data)
        -Array~StatusInstance~ _active_statuses
        -Node _status_bus
        +get_effective_stat(stat) float
        +apply_status(data, source, stacks)
        +remove_status(tag)
        +clear_combat_statuses()
        +has_preventing_status() bool
        +has_armor_refresh_suppressed() bool
        +get_fortify() float
        +reset_dodge_streak()
        #_absorb_fortify(amount) float
        #_roll_dodge() bool
        #_dodge_decay() float
        +get_active_statuses() Array
        +_tick_statuses()
        +resolve_turn_start_bursts()
        #_on_stat_modifiers_changed()
        #_get_base_stat(stat) float
    }
    class Player {
        +initialize(name, class_data)
        +reset_run_state()
        +apply_save_dict(d)
        +pass_turn()
        +get_effective_stat(stat) float
        +add_blessing(data)
        +remove_blessing(data)
        +get_blessings() Array
        -Array _blessings
        -Dictionary _blessing_subs
        -Game _game
        #_on_stat_modifiers_changed()
        #_get_base_stat(stat) float
    }
    class Enemy {
        +signal attack(damage)
        +signal move_performed(move)
        +signal dodged
        +signal interrupted(move)
        +float defense
        +float luck
        +float agility
        +StringName ally_tag
        +bool unique_name
        +EnemyPatternData pattern
        -int _pattern_index
        -EnemyMoveData _winding_up
        -Array _branch_queue
        +take_turn()
        +peek_next_move() EnemyMoveData
        #_emit_attack()
        #_get_base_stat(stat) float
    }
    class Skeleton {
    }
    class SkeletonLord {
    }
    class EnemyPatternData {
        <<Resource>>
        +String pattern_name
        +Array~EnemyMoveData~ moves
        +int loop_start
    }
    class EnemyMoveData {
        <<Resource>>
        +String move_name
        +Target target  PLAYER/SELF/ALLY
        +StringName ally_tag
        +Enums.MoveType move_type
        +Array~Effect~ effects
        +bool interruptible
        +StatusData interrupt_status
        +Array~EnemyMoveData~ interrupt_moves
        +Array~EnemyMoveData~ follow_ups
        +bool animates
    }

    Combatant o-- StatusInstance : _active_statuses
    StatusInstance o-- StatusData : data
    Combatant <|-- Player
    Combatant <|-- Enemy
    Enemy <|-- Skeleton
    Enemy <|-- SkeletonLord
    Enemy o-- EnemyPatternData : pattern
    EnemyPatternData o-- EnemyMoveData : moves
    EnemyMoveData o-- Effect : effects
    EnemyMoveData o-- EnemyMoveData : interrupt_moves
    EnemyMoveData o-- EnemyMoveData : follow_ups
```

`EnemyPatternData` is an ordered, looping list of `EnemyMoveData`; each move carries the same `Effect` subclasses the player uses. `Enemy._emit_attack()` (the single emission seam — animation-gated enemies fire it from an animation method track) emits `move_performed(move)` and advances `_pattern_index` when a pattern is set, else falls back to `attack(attack_damage)`. `game._on_enemy_move_performed()` applies the move's effects (`target = player`, or the enemy for `SELF` moves), mirroring `_on_player_attack_hit`. Patterns are additive to the `_perform_action()` override hook. See [[design.md]] — Enemy action patterns (2026-07-01). An `interruptible` move (wind-up) opens a window until the enemy next acts. Any HP loss in that window (`take_damage` → deferred `_resolve_interrupt`, also called in `take_turn` after bursts) applies `interrupt_status` (stun) to the enemy and loads `interrupt_moves` into `_branch_queue`. `peek_next_move`/`_emit_attack` serve the queue before the pattern, and the pattern restarts at move 0 once the queue is empty. `Enemy.interrupted` → a combat log line in `game.gd`. Dodge (`_roll_dodge`, `_dodge_streak`, `_dodge_decay`) lives on `Combatant`: Player overrides `_dodge_decay` for DodgeDecayRider, Enemy rolls off its `agility` export and emits `dodged`, and `CombatEvent._on_round_started` resets each enemy's streak. See [[design.md]] — Enemy wind-ups are interruptible moves with a branch (2026-12-07). After the last move the pattern returns to `loop_start` (not 0), so the first moves can be a one-time opener. A move's `follow_ups` are further parts that resolve in the same turn, each with its own target and crit roll (`game._resolve_enemy_move_part`). An `ALLY` part hits the living enemy whose `ally_tag` matches (`CombatEvent.find_enemy_by_tag`), with `game._friendly_fire` set so the player's bus triggers stay quiet. `animates = false` marks a lose-turn beat that `Skeleton` resolves without its attack animation. `CombatEvent._run_next_enemy_turn` skips enemies that died earlier in the round. See [[design.md]] — Enemy moves can be multi-part and target allies by tag (2026-12-09).
