# Crawler — Claude Context

## Project

Turn-based roguelike dungeon crawler. **Godot 4.6**, GDScript only. Early prototype — core turn loop exists, most systems are stubs or not yet built.

## Directory Layout

```
scripts/   # GDScript source
scenes/    # Godot .tscn files
assets/    # Raw media only
  audio/
  sprites/
    ui/          # background, health bar
    world_map/   # map background, node icons
    paper_doll/  # body/armor/arms layers
    enemies/     # per-enemy animation frames
    weapons/     # per-weapon icon + animation frames
    _archive/    # unreferenced legacy art (not deleted)
resources/ # All .tres data resources (equipment, events, world_map, effects…)
journal/   # Developer docs (design decisions, ideas, daily logs)
```

## Key Files

| File | Role |
|---|---|
| `scripts/game.gd` | Turn state machine; orchestrates turn flow only |
| `scripts/player.gd` | Player character; action registry pattern |
| `scripts/enemy.gd` | Enemy base class; AI via `_perform_action()` hook |
| `scripts/enums.gd` | Shared `Enums` class — `TurnState`, `Stat`, `Slot` |
| `scripts/equipment_data.gd` | `EquipmentData` resource (base) and `WeaponData` |
| `scripts/equipment.gd` | `Equipment` base node — visuals, modifiers, hooks |
| `scripts/weapon.gd` | `Weapon extends Equipment` — attack animation and SFX |
| `scripts/blessing_data.gd` | `BlessingData` resource — stat mods, lifecycle `subscriptions`, `lineage_id` (saint tier marker) |
| `scripts/background_data.gd` | `BackgroundData` resource — character-creation "who you were" layer (stat shift, gold, economy mods, optional passive) |
| `scripts/patron_saint_data.gd` | `PatronSaintData` resource — character-creation "what watches over you" layer; wraps 3 `BlessingData` tiers |
| `scripts/character_creation_panel.gd` | Hand-built wizard UI: Class → Background → Patron Saint → Confirm |
| `scripts/alchemy.gd` | `Alchemy` — pure brewing rules (`preview()` → effects/quality/uses/delivery/price/error), apparatus lookup, item descriptions |
| `scripts/alchemy_effect_data.gd` | `AlchemyEffectData` — one alchemical property (polarity, `base_quality` = magnitude, `base_uses`, effects reading `quality`) |
| `scripts/alchemy_panel.gd` | Code-built brewing UI (3 slots, apparatus pickers, live preview, name field); opened by clicking a Muddler at a world-map rest or in town |
| `journal/design.md` | Architectural decisions with rationale — read before changing structure |
| `journal/architecture.md` | Mermaid architecture map — high-level graph, event hierarchy, signal flow, equipment model |
| `journal/ideas-board.md` | Kanban backlog (Obsidian Kanban plugin) — **the** backlog; cards link to per-idea docs in `journal/ideas/`. See `journal/detailed/kanban-workflow.md`. (The old flat `ideas.md` was migrated onto the board 2026-07-10 and removed.) |
| `journal/ideas-archive.md` | Resolved ideas (shipped / dropped), kept for history |
| `journal/daily/` | Session logs |

## Established Architecture

These decisions are documented in `journal/design.md`. Do not change them without discussion.

**Turn flow** — `game.gd` owns the state machine (`NO_TURN → PLAYER_TURN → ENEMY_TURN → GAME_OVER / ENEMY_CLEARED`). It stays thin: it knows turn order, not event internals.

**Scoped ownership** — The player lives on `game.gd` and persists across the run. Enemies are owned by the event that spawns them and freed when the event ends.

**Explicit setup** — No scene-tree auto-discovery. `game.gd` receives participants via `set_player()` and `load_*_event()`. This keeps save loading and procedural generation viable.

**Player action registry** — Actions are stored as `Dictionary[String, Callable]`. New actions use `register_action(name, callable)`. `execute_action()` is the single point that emits `turn_ended` — do not emit it elsewhere.

**Enemy AI hook** — Subclasses override `_perform_action(target: Node)`. `game.gd` calls `enemy.take_turn(player)` uniformly for all enemy types. Don't add enemy type checks in game.gd.

**Event state machine (planned)** — Base `Event` class with phases `SETUP → RUNNING → RESOLUTION → COMPLETE` and virtual hooks `_on_setup()`, `_on_running()`, `_on_resolution()`. Events emit `event_complete` when done; game.gd waits for that signal without inspecting internal phase state.

**Signal-based UI separation** — Player and Enemy emit signals; UI connects externally. Emitters do not reference the UI.

## Conventions

- GDScript 4.x typed syntax — use type hints on function parameters and return values
- Signals declared at the top of the file, before stats
- Section comments use `# --- Section Name ---`
- Extension hooks on Enemy (`_on_ready`, `_on_damaged`, `_on_death`) use a leading underscore and do nothing in the base class
- `@export` vars on Player and Enemy are base stats (STR/CON/AGI/SPI/LCK); effective values are computed by adding equipment modifier layers on top — see `journal/detailed/character.md`
- Prefer guard clauses over nested conditionals

## Journal

Log significant decisions in `journal/design.md` using the template at the top of that file. Log daily work in `journal/daily/YYYY-MM-DD.md` using `journal/daily/TEMPLATE.md`.

Cross-references between journal files use Obsidian wikilinks: `[[design.md]]`, `[[detailed/character.md]]`, `[[daily/YYYY-MM-DD]]`. This keeps the graph view useful. Class and system names stay as inline code.

When updating a daily journal entry, merge new content into existing sections — never duplicate a section header. There is exactly one "Next session" section per entry; add new items to it and check off completed ones within the same update. Check off completed tasks regardless of which section they appear in — including items carried forward from a previous entry. Verify against the actual code before marking complete.

## Architecture map

`journal/architecture.md` holds Mermaid diagrams of the code structure — high-level graph, Event class hierarchy, turn/signal flow, and the Equipment/Inventory data model. It is a snapshot; keep it current.

Update it, without waiting to be asked, when any of the following change:
- A class is added, removed, or renamed (especially Event subclasses, Enemy subclasses, or top-level systems like Inventory/GUI/WorldMap).
- A signal is added, removed, or rewired between emitter and listener.
- The turn flow or event phase machine changes.
- The Equipment/Weapon/Inventory data model changes shape.

Edit only the affected diagram — don't regenerate the whole file. Verify each change against the actual code before committing. If an architectural *decision* is changing (not just its shape), log the decision in `journal/design.md` first; `architecture.md` reflects *what is*, not *why*.

## What's Not Built Yet

- Procedural map *layout* — `WorldMap` positions/connections are hand-authored in each act scene; only `MapSlotNode` types (dungeon/rest/shop) and dungeon floors are rolled per run from `run_seed` (`WorldMap.generate()`)
- World item pickup / loot drops — rewards are delivered as `event.rewards` dicts (XP, gold, stock mutations); there is no ground-drop or pickup interaction yet
- Save / load
