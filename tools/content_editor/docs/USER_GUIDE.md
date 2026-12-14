# Content Editor — User Guide

A single-page reference for every screen and resource type in the editor.
Each section has an anchor so you can deep-link directly to it (e.g. `USER_GUIDE.md#dialogue-editor`).

**Field tooltips come from this file.** Every resource field's `?` tooltip in the editor is the
"In-game meaning" cell of its row in Part 2, and clicking the `?` opens this guide at that row.
Inside the editor you can also link to a single field with `#<section>/<field>` — e.g.
[`price`](#equipmentdata/price). When you add or rename an exported field, add or rename its row
here; `make guide-check` fails on any field without one.

---

## Table of Contents

**Part 1 — Tools**
1. [Sidebar — Content Browser](#sidebar)
2. [Form View — Generic Resource Editor](#form-view)
3. [Table View](#table-view)
4. [Where-Used Panel](#where-used)
5. [Dialogue Editor](#dialogue-editor)
6. [Event Editor](#event-editor)
   - [Combat / Boss Events](#combat-and-boss-events)
   - [Skill Check Events](#skill-check-events)
   - [Rest Events](#rest-events)
   - [Dialogue Events](#dialogue-events)
7. [Schema Refresh](#schema-refresh)
8. [Creation Wizard](#creation-wizard)

**Part 2 — Resource Reference**
- [WeaponData](#weapondata)
- [EquipmentData (Armor / Rings)](#equipmentdata)
- [ActionData (shared by attacks, spells and powers)](#actiondata)
- [AttackData](#attackdata)
- [AttackChain](#attackchain)
- [TagData](#tagdata)
- [Riders: RiderData, StackBonusRider, PotencyRider, InnateSpellRider, PowerRider, ArmorReflectRider, StatusResistRider, OffhandAttackRider, MainhandAttackRider, StatusStackRider, SpellPowerRider, ManaCapacityRider, SpellAbsorbRider, DodgeDecayRider, DodgeProcRider, AoeAttackProcRider, UnarmedHitRider, CritDamageRider, CritProcRider, CoatHitsRider](#riderdata)
- [Effects: Damage, Burst, Chain, Heal, Buff, Power Buff, Brace, Status](#effects)
- [ConditionalModifier](#conditionalmodifier)
- [ProcDef](#procdef)
- [StatusData](#statusdata)
- [ConsumableData](#consumabledata)
- [Alchemy: AlchemyEffectData, IngredientData, ApparatusData](#alchemyeffectdata)
- [PlayerClassData](#playerclassdata)
- [ShopData](#shopdata)
- [LootPoolData / LootEntry](#lootpooldata)
- [BlessingData](#blessingdata)
- [BackgroundData](#backgrounddata)
- [PatronSaintData](#patronsaintdata)
- [EnemyMoveData](#enemymovedata)
- [EnemyPatternData](#enemypatterndata)
- [SpellData](#spelldata)
- [PowerData](#powerdata)
- [TomeData](#tomedata)
- [DialogueData](#dialoguedata)
- [Event wrapper types](#event-wrapper-types)
- [DungeonFloorData](#dungeonfloordata)
- [FloorSlot](#floorslot)
- [WeightedEntry](#weightedentry)

**Part 3 — Common Workflows**
- [Add a new weapon end-to-end](#workflow-add-weapon)
- [Add a dialogue branch to an existing event](#workflow-add-dialogue-branch)
- [Bulk-tune damage across all weapons](#workflow-bulk-tune)
- [Track down what references an effect](#workflow-where-used)

---

## Part 1 — Tools

---

### Sidebar

The sidebar lists every content category. Clicking a category loads the list
of all `.tres` files of that type in the main panel. Clicking a file name opens
it for editing.

**Creating a new resource** — click the `+` button to the right of any
category name to open the [Creation Wizard](#creation-wizard). It walks you
through the resource step by step and only writes the file when you click
**Create**. The new file then opens in Form view.

**Polymorphic categories** — Effects and Riders begin with a **Type** step
where you pick the concrete class (e.g. `HealEffect`, `PotencyRider`). The
class baked into the `.tres` can't be changed after creation, so the wizard
asks first and then shows only that class's fields.

**Custom-view categories** — Dialogues and all five event types (Combat, Boss,
Dialogue, Skill Check, Rest) open a specialized editor instead of the generic
Form / Table. The Form / Table toggle is hidden for these.

---

### Form View

The form view is the main way to edit any `.tres` resource. Select a file from
the sidebar to open it.

**Header strip** — shows the Godot class name, the `res://` path, and the UID.
These are read-only metadata.

**Property list** — every `@export` field from the GDScript class is rendered
as a row: label on the left, widget on the right. Parent class fields appear
first (e.g. a `WeaponData` form shows `EquipmentData` fields before
`WeaponData`-specific ones).

**Field widgets by type:**

| Widget | When it appears |
|---|---|
| Checkbox | `bool` fields |
| Number input | `int` or `float` fields |
| Text input | `String` fields (single line) |
| Textarea | `String` field named `description` (auto-multiline) |
| Monospace text input | `StringName` fields |
| Dropdown | `enum` fields — shows name + integer value |
| Stat-dict editor | `Dictionary` keyed by `Enums.Stat` — shows stat-name dropdowns paired with number inputs; use `+ Add stat` to add a row |
| Array editor | `Array[Resource]` or `Array[StringName]` — indexed rows with `×` to remove, `+ Add` at the bottom; `+ New…` creates a new element with the [Creation Wizard](#creation-wizard) and appends it |
| Resource picker (dropdown) | `Resource` field pointing to a `.tres` — lists all files of the matching class; `→` navigates into the selected file; `+ new` creates one with the [Creation Wizard](#creation-wizard) and selects it |
| Asset picker (dropdown) | `Resource` field pointing to `Texture2D`, `AudioStream`, `SpriteFrames`, or `PackedScene` — lists files under `assets/` or `scenes/` |
| `inline` button | Appears on resource pickers — embeds the resource directly into this file instead of linking it externally; shows `[inline: ClassName]` with a `link instead` button to revert |
| Raw JSON textarea | Any other type — fallback for complex fields not covered above |

**Navigating into sub-resources** — clicking `→` next to a resource ref pushes
the referenced file onto a navigation stack and opens it in the same panel.
A `← Back` button appears in the toolbar to return to the parent.

**Saving** — click Save. The editor runs the linter first and shows any
warnings inline (dangling references, invalid expression variables). Warnings
do not block the save; they are advisory.

---

### Table View

The table view shows every resource of a class as rows in a spreadsheet.
Switch to it via the **Table** button in the toolbar (only available for
non-custom-view categories).

**When to use it** — bulk tuning. If you want to compare and edit `price` or
`stat_modifiers` across all weapons at once, the table is faster than opening
each form individually.

**Inline-editable cells** — `bool`, `int`, `float`, `String`, and `enum` fields
are editable in place: click the cell, change the value.

**Summary cells** — complex fields (arrays, resource refs, stat dicts) show a
short summary string. Click the cell to open that specific resource in the form
view.

**Saving** — a single **Save All** button at the top writes every row that has
an unsaved change.

---

### Where-Used

The Where-used panel appears at the bottom of the form view whenever the
open resource has a UID. It lists every other `.tres` file in the project that
holds a reference to this resource.

Each entry is a clickable link — clicking it navigates to that file using the
same nav stack as the `→` button.

**Example:** open `chop_damage.tres`, read its effects, then scroll down to
Where-used to see every `AttackData` that includes it. From there navigate to
each attack to audit the full chain.

The index is updated automatically on every save; the list is always current.

---

### Dialogue Editor

Dialogues use a **twin-file** pattern: a thin `.tres` shell (`DialogueData`)
holds the display name and layout positions; the actual content lives in a
sibling `.json` file. When you open a `DialogueData` for the first time (before
a `.json` exists), the editor auto-creates the sibling JSON and writes its path
back into the `.tres`.

**Graph** — nodes are cards on a React Flow canvas. Drag to reposition; scroll
to zoom. Click a node to select it and open its editor panel on the right.

**Node panel fields:**

| Field | What it controls |
|---|---|
| Speaker | Who is speaking. Leave blank for narrator/ambient text. |
| Text | The dialogue line shown to the player. |
| Consequence | Optional one-off side effect when this node is reached. See below. |
| Rewards | XP and gold granted when the player reaches this node. Leave 0 for no reward. |
| Choices | The options presented to the player. A node with zero choices is a **terminal node** — the dialogue ends there. |

**Choices** — each choice has a label (shown to the player) and a target node
set by drawing an edge in the graph. Add a choice with `+ Add`, then drag from
the orange handle on the choice row to the target node. Each choice handle
allows only one outgoing edge; drawing a new one replaces the old.

**Consequences** — when the player reaches a node, a single consequence fires
before the dialogue moves on:

| Action | `value` field | In-game effect |
|---|---|---|
| `give_item` | `res://` path to an `EquipmentData` | Adds the item to the player's bag |
| `give_gold` | Integer string, e.g. `"50"` | Gives the player that many gold |
| `set_flag` | Any string key, e.g. `"met_merchant"` | Sets a boolean flag; useful for branching in scripted events |
| `trigger_event` | Event identifier (not yet wired to game logic) | Placeholder for future scripted triggers |

**Toolbar buttons:**
- `+ Node` — adds a new unconnected node at the bottom of the canvas.
- `Delete "N"` — deletes the selected node; warns if other nodes reference it.
- `Save*` / `Saved` — saves both the JSON and the position data in the `.tres`.

**Layout** — on first open, nodes are auto-positioned using BFS from node `0`.
After that, positions are saved per-node in `node_positions_json` in the `.tres`
and restored on the next open.

**Example — 3-node intro → choice → branch:**

1. Open a new `DialogueData`. The editor auto-creates a JSON with node `0`.
2. Edit node `0`: Speaker `Guard`, Text `"Halt! State your business."`, add two
   choices: `"I'm a traveller"` and `"None of your concern."`.
3. Click `+ Node` twice to create nodes `1` and `2`.
4. Edit node `1`: Text `"Carry on, then."`, no choices (terminal).
5. Edit node `2`: Text `"I'll remember that."`, Consequence `set_flag` / value
   `"rude_to_guard"`, no choices (terminal).
6. Drag from choice-`0`'s orange handle on node `0` to node `1`. Drag from
   choice-`1`'s handle to node `2`.
7. Save.

---

### Event Editor

Events also use the twin-file pattern: a `.tres` wrapper (e.g. `CombatEventData`)
holds the `display_name` and the `event_path` pointing at a sibling `.json`.
The `.json` is auto-created on first open.

All event types share the same **header bar**: an editable Display Name field
and a Save button. The body below the header varies by event type.

---

#### Combat and Boss Events

Used for: regular combat encounters and boss fights. Both use
`CombatEventForm`. A `BossEventData` gets the same form with two extra features:
per-wave `on_clear_trigger` and a dedicated Dialogue Triggers section.

**Waves** — a combat event is a sequence of waves. Each wave runs until all
enemies in it are dead, then the next wave begins. Add waves with `+ Add Wave`;
remove with `× Remove`.

Per wave:
| Field | What it controls |
|---|---|
| Enemy rows | Each row: a scene picker (dropdown of `PackedScene` files under `scenes/`) and a count. Multiple rows = multiple enemy *types* in the same wave. |
| `max_active` | Optional cap on how many of this wave's enemies are on the field at once. The rest wait in reserve, and each death is immediately replaced in the same spot until the reserve runs out (e.g. 6 rats, `max_active: 3`). Leave it blank to spawn the whole wave. |
| `on_clear_trigger` *(boss only)* | Which dialogue trigger fires when this wave is cleared. Options: `on_start`, `on_mid`, `on_victory`. Use `on_mid` to fire a boss taunt partway through the fight. |

**Dialogue Triggers** — boss events (and combat events once they have at least
one wave) show three optional trigger slots:

| Trigger | When it fires |
|---|---|
| `on_start` | When the event begins, before wave 1. |
| `on_mid` | When a wave with `on_clear_trigger = "on_mid"` is cleared. |
| `on_victory` | When all waves are cleared and the fight ends. |

Each trigger is a path picker pointing to a `.json` dialogue file (the sibling
JSON for a `DialogueData`, not the `.tres`). Click `→` to navigate to and edit
the linked dialogue.

**Rewards** — what the player gets on event completion. Normally just a `loot_pool`; fixed
`experience` / `gold` are added on top of whatever the pool rolls.

| Field | What it controls |
|---|---|
| `loot_pool` | `res://` path to a [LootPoolData](#lootpooldata) `.tres`. Rolls XP, gold and items when the event completes; items are offered on the spoils screen. |
| `experience` | Fixed XP granted when the event completes (added to the pool's). |
| `gold` | Fixed gold granted when the event completes, added to the pool's (both scaled by the background's `gold_reward_multiplier`). |

**Example — a two-wave combat encounter:**
- Wave 1: `res://scenes/skeleton.tscn` × 2
- Wave 2: `res://scenes/skeleton.tscn` × 1, `res://scenes/skeleton_lord.tscn` × 1
- Rewards: experience `40`, gold `15`

**Example — a boss fight with mid-combat dialogue:**
- Wave 1: skeleton × 1 — `on_clear_trigger: on_mid`
- Wave 2: skeleton_lord × 1
- Dialogue Triggers: `on_start` → boss intro dialogue, `on_mid` → boss taunt,
  `on_victory` → boss defeat dialogue
- Rewards: experience `150`, gold `75`

---

#### Skill Check Events

A single stat roll against a hidden DC. The player sees a prompt and the
outcome (success / failure) triggers different dialogue and rewards.

| Field | What it controls |
|---|---|
| `name` | Internal identifier used by scripted floor sequences. |
| `label` | The prompt shown to the player in the UI, e.g. `"Sneak past the guard"`. |
| `stat` | Which stat is displayed to the player: STRENGTH, DEFENSE, CONSTITUTION, AGILITY, SPIRIT, LUCK. |
| `threshold_expression` | GDScript expression for the DC (difficulty class). Defaults to the selected stat's value when left blank. See below. |
| `on_success` | Path to a `.tres` DialogueData played on success (optional). |
| `on_failure` | Path to a `.tres` DialogueData played on failure (optional). |
| `rewards_on_success` | XP and gold granted when the check succeeds. |
| `rewards_on_failure` | XP and gold granted when the check fails (can be 0). |

**threshold_expression** is evaluated against the player's stats at roll time.
The roll is `d100 <= threshold` — higher threshold means a wider pass window
and an easier check. A threshold of 80 passes 80% of the time; a threshold of
10 passes 10% of the time. Leaving the field empty gives the original behavior:
DC equals the chosen stat's effective value, so the stat itself is the
percentage chance of success.

Available variables: `strength`, `defense`, `constitution`, `agility`, `spirit`,
`luck`, `max_health`, `health`. Standard arithmetic and comparisons work.

| Expression | Effect |
|---|---|
| _(empty)_ | DC = chosen stat value (default) |
| `agility - 10` | Harder than raw AGILITY |
| `agility + luck` | Easier for lucky/agile characters |
| `50` | Fixed DC of 50, stat is cosmetic |

**Example:**
```json
{
  "name": "sneak_past_guard",
  "label": "Sneak past the guard",
  "stat": "AGILITY",
  "threshold_expression": "agility - 10",
  "rewards_on_success": { "experience": 15, "gold": 0 },
  "rewards_on_failure": {},
  "on_success": "",
  "on_failure": ""
}
```

---

#### Rest Events

A rest stop that heals the player by a configurable expression.

| Field | What it controls |
|---|---|
| `heal_expression` | A stat expression evaluated against the player. The result is the flat HP healed. |

Available variables in the expression: `max_health`, `health`, `spirit`,
`constitution`, `strength`, `defense`, `agility`, `luck`.

| Expression | Heals |
|---|---|
| `max_health * 0.5` | 50% of max HP |
| `max_health * 0.25` | 25% of max HP |
| `spirit * 3` | 3 × the player's current Spirit stat |
| `50` | A flat 50 HP |

---

#### Dialogue Events

A pure story beat — no combat, no roll. Just fires a dialogue sequence.

| Field | What it controls |
|---|---|
| `name` | Internal identifier. |
| `dialogue` | Path to a dialogue JSON (the sibling `.json`, not the `.tres`). Click `→` to navigate to it. |

---

### Schema Refresh

The `↻ schema` button is in the top-right of the toolbar whenever a content
type is selected.

Click it when the field list looks stale — for example, you added a new
`@export` to a GDScript, reloaded the project in Godot, and the editor is not
showing the new field. The button re-runs the Godot schema export in the
background, updates the cached `schema.json`, and reloads the UI with the new
field list.

---

### Creation Wizard {#creation-wizard}

Opened by a sidebar `+`, or by `+ new` / `+ New…` on any resource picker.

- **Steps** — the rail on the left lists the steps. Choices made early decide
  which later steps appear. For example, a two-handed weapon gets a *Locked
  offhand* step and never asks about hand restriction, and an `Either`-hand
  weapon gets an *Offhand moveset* step. Fields marked `*` are required:
  **Next** stays disabled until they're filled and any cross-field rule passes.
  The reason is shown next to the button.
- **File** — the filename is derived from the name field (e.g. `item_name` →
  `war_hammer`) until you edit it. The directory defaults to the category's
  folder. A name that's already taken is flagged before you can continue.
- **Review** — every value, grouped by step, with skipped optional fields
  dimmed and lint warnings at the top. Click `edit` to jump back to a step.
- **What gets written** — only fields on steps that are still active, so a
  value set on a branch you later backed out of never reaches disk. Untouched
  GDScript defaults are left out, the same way Godot omits them.
- **Nested creation** — `+ new` inside a wizard opens a child wizard for that
  field (breadcrumb: `New WeaponData › New AttackChain › New AttackData`).
  Finishing the child creates its file and wires it into the parent field.
  Cancelling it writes nothing. `ProcDef`, `ConditionalModifier`, `FloorSlot`
  and `WeightedEntry` skip the File step and are embedded inline. Files made
  by child wizards stay on disk if you later cancel the parent; the editor
  warns you first.
- **From Form view** — `+ new` opens the wizard in a modal. The result goes
  into the field, and the form still needs **Save**.

Hand-authored step sets cover Weapons, Armor & Rings, Effects, Riders,
Attacks, Attack Chains, Blessings, Backgrounds, Patron Saints and Classes.
Every other type gets a generated wizard (Identity → Basics → References →
Advanced). Events and Dialogues only ask for a name; their JSON is created
when the editor first opens them.

---

## Part 2 — Resource Reference

---

### WeaponData

Extends `EquipmentData`. Stores everything needed to equip a weapon and use
it in combat.

**Fields inherited from EquipmentData** — see [EquipmentData](#equipmentdata).

**WeaponData-specific fields:**

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `power` | The weapon's flat damage number. Shared attack effects read it as `power` (e.g. `power * coeff + scale * scaling`), so changing it re-tunes every attack on this weapon at once. Smithing raises this. | Float | `10.0` |
| `scaling` | How strongly damage grows with `scaling_stat`. Read as `scaling` in expressions; the stat's value is `scale`. Rarity raises this. | Float | `0.5` |
| `scaling_stat` | The one stat this weapon scales off. Its value becomes the `scale` expression variable, so a STR axe and an AGI dagger can share the same damage effect. | Enum dropdown (Enums.Stat) | `Strength (0)`, `Agility (3)` |
| `hand_restriction` | Which hand(s) the weapon can be equipped into. `Either` lets the player pick at equip time; `Offhand Only` forces the offhand. | Enum dropdown | `Mainhand Only (0)`, `Offhand Only (1)`, `Either (2)` |
| `locked_offhand_attacks` | Two-handers only: actions given to the offhand this weapon locks while it sits in the mainhand (e.g. a self-buff). Empty = the offhand is idle. Shown only when `is_two_handed` is on. | Array of `AttackChain` refs | `[chains/brace.tres]` |
| `as_offhand_attacks` | This weapon's moveset when it is itself equipped in the offhand. Empty = use its normal `attacks`. Shown only when `hand_restriction` is `Either`. | Array of `AttackChain` refs | |
| `innate_spells` | Spells automatically known (and castable) while this weapon is equipped. | Array of `SpellData` refs | `[]` |
| `is_two_handed` | If true, equipping this weapon occupies the off-hand slot as well. | Checkbox | `false` |
| `attack_sfx` | Sound played on attack. | Asset picker (AudioStream) | |

**Example — Battle Axe:**
- `item_name`: `Battle Axe`
- `attacks`: `[slash, cleave, brace]`
- `stat_modifiers`: `STRENGTH +10`
- `price`: `80`
- `proc_effects`: one `ProcDef` — 25% chance on hit to apply Poison

---

### EquipmentData

Base class for all equippable items. `WeaponData`, `ConsumableData`, and armor
pieces all extend this.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `item_name` | Display name shown in the UI. | Text | `"Plate Helm"` |
| `description` | Flavour/tooltip text. | Textarea | `"Forged iron protection."` |
| `icon` | Icon shown on the reward (spoils) screen. Optional — falls back to the first `idle` frame of `sprite_frames`, then `paper_doll_front`, then the item name as text. | Asset picker (Texture2D) | |
| `sprite_frames` | Animation frames for the weapon hand or paper-doll layer. | Asset picker (SpriteFrames) | |
| `paper_doll_front` | Texture drawn on top of the character silhouette (front layer). | Asset picker (Texture2D) | |
| `paper_doll_back` | Texture drawn behind the character silhouette (back layer). | Asset picker (Texture2D) | |
| `equip_sfx` | Sound played when the item is equipped. | Asset picker (AudioStream) | |
| `unequip_sfx` | Sound played when the item is unequipped. | Asset picker (AudioStream) | |
| `stat_modifiers` | Flat bonuses to stats while this item is equipped. Keys are `Enums.Stat` integers. | Stat-dict editor | `STRENGTH +10, DEFENSE +5` |
| `scene` | The Equipment or Weapon scene to instantiate in the game tree. | Asset picker (PackedScene) | `res://scenes/weapon.tscn` |
| `slot` | Which equipment slot this item occupies. | Enum dropdown (Enums.Slot) | `WEAPON (0)`, `HEAD (5)`, `OFFHAND (6)` |
| `is_ring` | Set true for rings; they go into the ring slots rather than body slots. | Checkbox | `false` |
| `price` | Base price in the shop. Modified by the shop's `buy_price_multiplier`. | Number | `80` |
| `base_rarity` | Rarity a fresh copy of this item starts at — sets its `scaling` tier. Pick it for the scaling you want; baked riders apply at any rarity. | Enum dropdown (Enums.Rarity) | `Common (0)` … `Legendary (4)` |
| `default_tags` | Tags baked onto every fresh copy (for fixed/named magic items). They behave exactly like rolled tags. See [TagData](#tagdata). | Array of `TagData` refs | |
| `default_riders` | Riders baked onto every fresh copy. They always apply, whatever the item's rarity. See [RiderData](#riderdata). | Array of `RiderData` refs | |
| `attacks` | The actions this item gives the hand holding it (mainhand = Weapon slot, offhand = Offhand slot), shown as action buttons on the player's turn. Each entry is an [AttackChain](#attackchain); the hand fights with whichever tier this item has been trained to. | Array of `AttackChain` refs | `[chains/slash.tres, chains/cleave.tres]` |
| `grants_casting` | Makes this item a spellcasting focus: its hand can cast the player's prepared spells. With no focus in either hand the player can't cast at all. | Checkbox | `false` |
| `on_equip_effects` | Effects that fire once when the item is equipped (e.g. a one-time buff on pickup). | Array of `Effect` refs | |
| `on_unequip_effects` | Effects that fire once when the item is removed. | Array of `Effect` refs | |
| `proc_effects` | Conditional procs that fire during combat while this item is equipped. See [ProcDef](#procdef). | Array of `ProcDef` refs or inline | |
| `conditional_modifiers` | Stat bonuses that are only active while a guard condition is true. See [ConditionalModifier](#conditionalmodifier). | Array of `ConditionalModifier` refs or inline | |
| `spell_cost_multiplier` | Multiplier applied to the mana cost of all spells while equipped. `0.8` = 20% cheaper. | Float | `1.0` |
| `bonus_prep_slots` | Extra prepared-spell slots added while this item is equipped. | Integer | `0` |
| `bonus_mana_regen` | Extra mana restored per turn while equipped. | Float | `0.0` |
| `affinity_tags` | StringName tags used by future affinity / synergy systems. | Array of StringName | `[&"fire"]` |

**Slot integer reference:**

| Integer | Slot |
|---|---|
| 0 | WEAPON |
| 1 | HANDS |
| 2 | FEET |
| 3 | LEGS |
| 4 | TORSO |
| 5 | HEAD |
| 6 | OFFHAND |

---

### ActionData

The shared base of everything the player can *do* on a turn: [AttackData](#attackdata),
[SpellData](#spelldata) and [PowerData](#powerdata) all extend it, so these fields appear on
every one of those forms.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Name shown on the action button. | Text | `"Slash"`, `"Magic Missile"` |
| `description` | Tooltip text for the action. | Textarea | `"A sweeping blow."` |
| `target_mode` | Who the action hits. | Enum dropdown | `SINGLE_ENEMY (0)`, `ALL_ENEMIES (1)`, `SELF (2)` |
| `cooldown` | Player turns before the action can be used again. `0` = usable every turn. | Integer | `0`, `2` |
| `effects` | Ordered list of effects applied when the action lands. | Array of `Effect` refs or inline | `[power_damage.tres]` |
| `icon` | Icon shown on the action button. | Asset picker (Texture2D) | |
| `sound` | Sound played on use. | Asset picker (AudioStream) | |

---

### AttackData

A single move on a weapon's action list. Extends [ActionData](#actiondata) (name, target,
cooldown, effects, icon, sound) and adds the per-attack damage knobs:

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `power_coefficient` | Multiplier on the weapon's `power` for this move (the `coeff` expression variable). `1.0` = the weapon's power as-is; a heavy swing might use `1.5`, a jab `0.6`. Damage buffs raise it at runtime. | Float | `1.0` |
| `upgrade_scale` | Power this attack gains per smith level. Lower it for multi-hit attacks so their smithing bonus doesn't compound. | Float | `2.0` |
| `unarmed` | Marks a bare-handed or gauntleted strike (the empty-hand Punch, Sucker Punch, South Paw, Hands of Tork's One/Two). Unarmed attacks also apply every equipped `UnarmedHitRider`'s effect, e.g. Spiked Gauntlets' Bleed. | Checkbox | `true` |

**Example — Slash:**
- `display_name`: `"Slash"`
- `target_mode`: `SINGLE_ENEMY`
- `effects`: `[slash_damage.tres]`

**Example — Cleave:**
- `display_name`: `"Cleave"`
- `target_mode`: `ALL_ENEMIES`
- `effects`: `[chop_damage.tres]`

---

### AttackChain

One attack's upgrade path for the town Trainer: **one `AttackData` slot per rarity tier**
(`common`, `uncommon`, `rare`, `epic`, `legendary`). Weapons reference chains, never bare
attacks — an attack with no upgrades is simply a chain with only `common` filled. The slot an
attack sits in *is* its rarity; there is no lineage id or next-tier pointer to keep in sync.
Empty slots are allowed — training jumps to the next filled one, still subject to the
"one rarity step above the weapon" cap.

Chains live in `res://resources/attacks/chains/`; the tier attacks themselves stay in
`res://resources/attacks/`. The form shows a **Tiers** panel with one rarity-coloured row per
slot. An empty row's **+ new tier** button creates `<chain>_<rarity>.tres` seeded from the
nearest filled tier below it (same target mode, cooldown, effects) and wires it into the slot —
then edit the new attack and **Save** the chain.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `common` | The attack at Common rarity — the version every weapon starts with. Always fill this. | Resource picker (`AttackData`) | `slash.tres` |
| `uncommon` | The attack after training to Uncommon. Empty = training skips this tier. | Resource picker (`AttackData`) | `slash_uncommon.tres` |
| `rare` | The attack after training to Rare. Empty = training skips this tier. | Resource picker (`AttackData`) | |
| `epic` | The attack after training to Epic. Empty = training skips this tier. | Resource picker (`AttackData`) | |
| `legendary` | The attack after training to Legendary. Empty = training skips this tier. | Resource picker (`AttackData`) | |

**Example — Slash (`chains/slash.tres`):**
- `common`: `slash.tres` ("Slash")
- `uncommon`: `slash_uncommon.tres` ("Rending Slash")

---

### TagData

A rolled bonus composed onto an item (Rare tier and above), or baked onto a named item via
`default_tags`. Uses the same vocabulary as equipment, plus the two weapon-damage axes. Tags are
the only thing that may move **both** `power` and `scaling`.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `tag_name` | The tag's name. | Text | `"Fine Balance"` |
| `description` | Tooltip text explaining the tag. | Textarea | |
| `rarity` | Which loot tier this tag rolls at. A rolled item gets one tag-or-rider per tier from Rare up to its own rarity (a Legendary gets a Rare, an Epic and a Legendary affix). | Enum dropdown (Enums.Rarity) | `Rare (2)` |
| `weapon_only` | When on, loot generation only rolls this tag onto weapons. Use it for tags that only touch `power`/`scaling`. | Checkbox | `true` |
| `power_delta` | Added to the weapon's `power` (flat damage). | Float | `2.0` |
| `scaling_delta` | Added to the weapon's `scaling` (how much the scaling stat counts). | Float | `0.5` |
| `stat_modifiers` | Flat stat bonuses added on top of the item's own. | Stat-dict editor | `LUCK +5` |
| `proc_effects` | Extra procs appended to the item's own. See [ProcDef](#procdef). | Array of `ProcDef` refs or inline | |
| `conditional_modifiers` | Extra conditional bonuses appended to the item's own. See [ConditionalModifier](#conditionalmodifier). | Array of `ConditionalModifier` refs or inline | |

---

### RiderData

A rider grants an item a discrete *capability* rather than bigger numbers — something a smithed
Common can never match. Riders are a family like Effects: create one of the concrete types below.
Every rider has these base fields:

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `rider_name` | The rider's name, used in messages such as "Gained rider: …" on ascension. | Text | `"Serrated"` |
| `description` | Tooltip text explaining the rider. | Textarea | |
| `rarity` | Which rarity's loot pool this rider is drawn from. Pool metadata only — once on an item, a rider always applies. Never Common; Rare is the usual floor. | Enum dropdown (Enums.Rarity) | `Rare (2)` |
| `weapon_only` | When on, loot generation only rolls this rider onto weapons — for riders that act on the item's own attacks and would sit inert on armor or a ring. | Checkbox | `true` |

#### StackBonusRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `bonus_stacks` | Extra stacks added to every stacking status (poison, bleed, burn) this item's attacks apply. Added before a crit doubles the stacks. | Integer | `1` |

#### PotencyRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `potency_bonus` | Flat extra damage per stack on each tick of the stacking statuses this item applies — harder ticks, same duration. Not doubled by crits. | Integer | `1` |

#### InnateSpellRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `spell` | A spell castable without using a prep slot. On a weapon or offhand item it is castable from that hand; on armor or a ring it joins the castable list, so any hand holding a casting focus can cast it. | Resource picker (`SpellData`) | `magic_missile.tres` |

#### PowerRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `power` | A power added to the player's Power action slot while this item is equipped (any slot or ring). | Resource picker (`PowerData`) | `smite.tres` |

#### ArmorReflectRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `ratio` | Share of the enemy attack damage the player's armor absorbs that is dealt back to the attacker as a normal hit (its armor soaks it). Several reflect riders add together. | Float | `0.25` |

#### StatusResistRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `status_tag` | Tag of the status to resist (matches `StatusData.tag`). | Text | `"stun"` |
| `charges_per_combat` | How many applications of that status on the player are negated each fight. Charges refill when combat ends. | Integer | `1` |

#### OffhandAttackRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `attack` | An attack added to the player's offhand action row while this item is equipped (any slot), alongside whatever the offhand already offers — even under a two-hander's locked offhand. Using it spends the offhand action; its own `cooldown` applies. | Resource picker (`AttackData`) | `sucker_punch.tres` |

#### MainhandAttackRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `attack` | An attack added to the player's mainhand action row while this item is equipped (any slot), after the main weapon's own attacks (or the unarmed strike). Using it spends the mainhand action; its own `cooldown` applies. The mainhand twin of OffhandAttackRider. | Resource picker (`AttackData`) | `scale_sucker_punch.tres` |

#### StatusStackRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `bonus_stacks` | Extra stacks added to every status the wearer applies, on enemies or on themselves, from any action (attacks, spells, powers, procs). Added before a crit doubles the stacks. On a stack-decaying status such as Stun, +1 stack is +1 turn. Unlike StackBonusRider, it is not limited to this item's own hits. | Integer | `1` |

#### SpellPowerRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `flat_power` | Flat amount added to the `power` of every spell the wearer casts. Only damage spells read `power`, so heals and buffs are unaffected. | Float | `10.0` |

#### ManaCapacityRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `spi_multiplier` | Extra max MP per point of the wearer's effective SPI. Max MP is normally SPI × 2; a 0.5 rider makes it SPI × 2.5. Several riders add together. | Float | `0.5` |

#### SpellAbsorbRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `chance` | Chance (0 to 1) that an enemy move marked as a spell (`move_type` SPELL) is absorbed. The move does nothing, and the wearer restores MP equal to the damage it would have dealt, before armor. Physical moves are never absorbed. Chances from several items add, up to 1. | Float | `0.25` |

#### DodgeDecayRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `decay` | Share of the dodge chance each successful dodge removes for the rest of the round. Normally every dodge halves it (0.5); a 0.33 rider leaves two thirds after each dodge. With several riders the lowest decay is used. | Float | `0.33` |

#### DodgeProcRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `effect` | Effect applied to the wearer every time they dodge an attack. Pair it with a `BuffEffect` of `duration` -1 for a stat that builds up through a fight. | Resource picker (`Effect`) | `buff_agi_1_combat.tres` |

#### AoeAttackProcRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `effect` | Effect applied to the wearer each time they make an attack that hits all enemies: an attack whose target is all enemies (e.g. Cleave), or a single-target attack widened by a status such as Hyperfocus. Fires once per attack, not once per enemy hit. | Resource picker (`Effect`) | `apply_enrage.tres` |

#### UnarmedHitRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `effect` | Effect added to every unarmed attack (an `AttackData` with `unarmed` on) the wearer makes, applied to each target it hits along with the attack's own effects. A status that needs blood (Bleed) only lands if the hit deals HP damage, and a crit doubles its stacks. | Resource picker (`Effect`) | `apply_bleed.tres` |

#### CritDamageRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `bonus` | Added to the wearer's crit damage multiplier. Crits normally deal 2× damage; a 0.5 rider makes them 2.5×. Only damage changes: a crit still doubles status stacks. Several riders add together. | Float | `0.5` |

#### CritProcRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `effects` | Pool of effects. Each time the wearer crits a living enemy with an attack, spell or power, one effect is picked at random and applied to that enemy (not crit-boosted). Once per enemy crit, so an AOE crit on three enemies rolls three times. | Resource list (`Effect`) | `[apply_poison.tres, apply_stun.tres, …]` |

#### CoatHitsRider

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `bonus_hits` | Extra attacks every weapon coat (alchemy poison) the wearer applies lasts. A coat lasts 1 + the sum of every equipped CoatHitsRider. | Integer | `1` |

---

### Effects

Effects are the atomic units of game mechanics. All concrete types below are
created via the **Effects** sidebar row.

#### DamageEffect

Deals damage to the target equal to the result of `damage_expression`.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `damage_expression` | Expression evaluated against the **source** (attacker) stats. | Text | `"strength * 0.5"`, `"20 + (strength / 2)"`, `"15"` |
| `pierce_expression` | Armor pierce as a **0–1 ratio**: that share of the hit is sent straight to HP, bypassing the armor buffer; the rest hits armor normally. `"0"` = none. | Text | `"0.5"`, `"0.25"`, `"1"` |
| `bypass_armor` | Only for damage-over-time ticks (when used as a status's `on_tick`): ticks go straight to HP, ignoring armor. Direct hits still respect armor. | Checkbox | `true` for poison/bleed |

Available variables: `strength`, `defense`, `constitution`, `agility`,
`spirit`, `luck`, `max_health`, `health`, `armor` (the current armor buffer, what's
left this round), plus the weapon-anatomy terms
`power`, `coeff`, `scale` and `scaling` (see [WeaponData](#weapondata)).

Pierce is authored in quarters — `0.5` is the default for a piercing attack,
`1.0` ignores armor entirely. It is a strict upgrade (it can never *lower* total
damage vs. an unarmored target) and is clamped to `[0, 1]` at runtime. It is a
ratio, **not** a flat armor amount — e.g. a 20-damage hit at `0.5` against 5
armor sends 10 straight to HP and lands another 5 in overflow (15 total).

| Expression | Damage dealt |
|---|---|
| `"strength * 0.5"` | Half the attacker's Strength |
| `"20 + (strength / 2)"` | 20 flat + half Strength |
| `"15"` | Always 15 |
| `"strength + agility * 0.3"` | STR + 30% AGI |

#### BurstDamageEffect

Fire's signature damage-over-time, used as a status's `on_tick`. Damage scales with the
status's remaining duration, so a 3-turn burn hits 3 → 2 → 1. Has all
[DamageEffect](#damageeffect) fields; `damage_expression` is the amount **per remaining turn**
(`"1"` for a clean 3/2/1 curve).

#### ChainDamageEffect

Lightning's signature. Hits the chosen target, then arcs to both neighbouring enemies in the wave
for a fraction of the damage. Has all [DamageEffect](#damageeffect) fields plus:

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `chain_multiplier` | Share of the primary hit's damage dealt to each neighbour. | Float | `0.5` |

#### HealEffect

Restores HP to the target equal to the result of `heal_expression`.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `heal_expression` | Expression evaluated against the **target** (the character being healed) stats. | Text | `"max_health * 0.25"`, `"spirit * 3 + 10"`, `"50"` |

#### BuffEffect

Applies a flat stat buff to the target for `duration` turns. The amount stays the
same the whole time; it doesn't shrink like poison. Turns count off at the start of
the holder's turn, so `duration` 1 covers the rest of this turn and the opponent's
reply. Internally creates a `StatusData` on the fly; no separate `StatusData` resource
is needed.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `stat` | Which stat is buffed. | Enum dropdown (Enums.Stat) | `STRENGTH (0)`, `DEFENSE (1)` |
| `amount_expression` | Flat amount added to the stat. Evaluated against the target. | Text | `"20"`, `"spirit * 0.5"` |
| `duration` | Turns the buff lasts, counted at the start of the holder's turn. `-1` = until combat ends. | Integer | `1` (default) |
| `tag` | Status tag override. Empty = the shared `buff_<stat>` tag, so all buffs on one stat merge. Set a distinct tag to keep this buff separate, such as a fight-long stacking buff that would otherwise make a 1-turn buff on the same stat permanent. | Text (StringName) | `dodge_momentum_agi` |
| `icon` | Icon shown in the status strip. Empty = the shared regen icon. | Asset picker (Texture2D) | |

Applying a buff on the same stat (and same `tag`) again before it wears off adds to the live
amount (two +20 STR buffs = +40 STR) and keeps the longer remaining duration. A crit
doubles the amount, not the duration.

#### PowerBuffEffect

Buffs the target's outgoing damage for a number of turns — the "buff my damage" lever. Put it on
a `SELF` action to self-buff.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `mode` | Which part of the damage formula is buffed. `POWER_ADD`: flat bonus power ("+5 Power"). `COEFF_ADD`: a share of the weapon's power (`0.3` = +30%). `COEFF_MULT`: multiplies the coefficient (`1.3` = ×1.3). | Enum dropdown | `POWER_ADD (0)`, `COEFF_ADD (1)`, `COEFF_MULT (2)` |
| `amount_expression` | Size of the buff, read according to `mode`. Evaluated against the target. | Text | `"5"`, `"0.3"`, `"1.3"` |
| `duration` | Turns the buff lasts (poison-style countdown; a crit doubles it). | Integer | `3` |
| `icon` | Icon shown in the status strip. Empty = the shared regen icon. | Asset picker (Texture2D) | |

#### BraceEffect

Brace's signature: a one-round armor bump added straight onto the current armor buffer. It wears
off at the next round's armor refresh. Author on a `SELF` attack.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `amount_expression` | Flat armor added for this round. Evaluated against the bracing combatant. | Text | `"defense * 0.5"` |

#### BolsterEffect

A brace that outlasts the round (Scale's Adaptive Scales). It adds `amount_expression` armor right
away, like BraceEffect, then applies `status_data` with that many stacks. Give that status
`armor_refresh_add` 1 and `duration` 1, and the same amount is added again at the holder's next
armor refill. Granted on the enemy's turn, the bonus lasts through the next enemy round. Repeat
applications add up.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `amount_expression` | Armor added now, and the number of stacks of `status_data` applied. Evaluated against the source. | Text | `"5"` |
| `status_data` | Status that carries the bonus into the next armor refill. Set its `armor_refresh_add` to 1 so each stack is 1 armor. | Resource picker (`StatusData`) | `adaptive_scales.tres` |

#### TempHpEffect

Grants temporary HP. Damage drains it after the armor buffer and before real HP. Healing never
restores it and it doesn't raise max HP. It lasts until damage drains it or the combat ends, and
repeat grants stack. Player only. Author on a `SELF` action (e.g. the Unyielding power).

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `amount_expression` | Temporary HP granted. Evaluated against the source's stats. | Text | `"20"`, `"constitution * 0.2"` |

#### ManaRestoreEffect

Restores mana to the target, capped at max mana. Player only. Author on a `SELF` action (e.g. the
Quilted set's Bloodlet spell).

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `amount_expression` | Mana restored. Evaluated against the source's stats. | Text | `"50"`, `"spirit * 0.5"` |

#### StatusEffect

Applies a pre-authored `StatusData` resource to the target.
Use this when you need a status more complex than a simple stat buff (e.g.
Poison, Stun, Bleed).

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `status_data` | The `StatusData` resource to apply. | Resource picker or inline | `res://resources/effects/statuses/poison.tres` |
| `stacks` | How many stacks this application grants. A crit doubles it. | Integer | `1`, `3` |
| `requires_hp_loss` | Bleed's signature: the status only lands if the hit it rides on actually reduced HP (a fully armor-absorbed hit doesn't apply it). Only matters inside an action's `effects` list. | Checkbox | `false` |
| `stacks_from_quality` | Alchemy: the stacks come from the brewed quality instead of `stacks` (min 1). Use on effects listed by an `AlchemyEffectData`, e.g. Venom's poison. A crit still doubles them. | Checkbox | `true` |

---

### ConditionalModifier

A stat bonus that is only active when a runtime condition is true.
Embedded in an `EquipmentData.conditional_modifiers` array.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `stat` | Which stat is modified. | Enum dropdown (Enums.Stat) | `STRENGTH (0)` |
| `amount_expression` | How much to add. Evaluated against the item holder. | Text | `"10"`, `"constitution * 0.2"` |
| `guard_expression` | Condition check. If this expression evaluates to > 0, the modifier is active. | Text | `"1"` (always on), `"health < max_health * 0.5"` (below half HP) |

**Example — "Berserker" bonus: +20 STR when below 50% HP:**
- `stat`: `STRENGTH`
- `amount_expression`: `"20"`
- `guard_expression`: `"health < max_health * 0.5"`

---

### ProcDef

A conditional effect that may fire automatically during combat.
Embedded in an `EquipmentData.proc_effects` array.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `trigger` | The game signal that activates this proc. | StringName (monospace text) | `&"player_attack_hit"` |
| `chance_expression` | Probability of firing (0.0–1.0). Evaluated against the proc owner. | Text | `"0.25"` (25%), `"luck * 0.01"` |
| `apply_to_owner` | If true, the effect targets the item's owner instead of the triggering target. | Checkbox | `false` |
| `effect` | The Effect to apply when the proc fires. | Resource picker or inline | `res://resources/effects/apply_poison.tres` |

**Example — 25% chance to Poison on hit:**
- `trigger`: `&"player_attack_hit"`
- `chance_expression`: `"0.25"`
- `apply_to_owner`: false
- `effect`: `apply_poison.tres`

---

### StatusData

Defines a persistent status condition (buff, debuff, DoT) that can be applied
to a combatant.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `tag` | Unique identifier used for stack/refresh logic. Must be a StringName. | StringName | `&"poison"`, `&"stun"` |
| `display_name` | Label shown in the UI. | Text | `"Poison"` |
| `icon` | Icon shown in the status bar. | Asset picker (Texture2D) | |
| `duration` | How many turns the status lasts. | Integer | `3` |
| `stat_modifiers` | Flat stat changes active while this status is held. | Stat-dict editor | `DEFENSE -20` |
| `power_add` | Flat bonus power added to the holder's attacks while active. `0` = none. | Float | `5.0` |
| `coefficient_add` | Added to the holder's attack coefficient while active (`0.3` = +30% of weapon power). `0` = none. | Float | `0.3` |
| `coefficient_mult` | Multiplies the holder's attack coefficient while active. `1.0` = none. | Float | `1.3` |
| `prevents_action` | If true, the combatant cannot act on their turn while this status is active (stun). | Checkbox | `false` |
| `on_apply` | Effect that fires once when this status is first applied. | Resource (inline or ref) | |
| `on_tick` | Effect that fires at the start of each of the holder's turns while active (e.g. poison damage). | Resource (inline or ref) | `[inline DamageEffect: "3"]` |
| `on_expire` | Effect that fires once when the status runs out. | Resource (inline or ref) | |
| `stack_decays` | Poison-style: each tick uses up one stack and the status ends at 0 stacks, so stacks = turns left. Off = `duration` sets the lifetime and stacks only scale strength. | Checkbox | `true` for poison |
| `burst_on_turn_start` | Fire-style: the whole stack pool goes off at once at the start of the holder's turn (`on_tick` fires for stacks, stacks−1 … 1), then the status is removed. | Checkbox | `false` |
| `expires_on_turn_start` | Steady buff: strength stays fixed while `duration` counts down at the start of the holder's turn (not the end). Re-applying replaces it rather than adding stacks, keeping the longer duration. `stack_decays` is ignored. | Checkbox | `false` (stat buffs set it) |
| `persistence` | `COMBAT` statuses clear when the fight ends; `PERSISTENT` ones (from gear or backgrounds) last the whole run. | Enum dropdown | `COMBAT (0)`, `PERSISTENT (1)` |
| `suppresses_armor_refresh` | Shatter: while held, the holder's armor doesn't refill at the start of the round. | Checkbox | `false` |
| `incoming_attack_multiplier` | Multiplies attack damage the holder takes (damage-over-time ticks are unaffected). `1.5` = vulnerable, `0.5` = warded. | Float | `1.0` |
| `outgoing_attack_add` | Flat amount added to each direct hit the holder deals, before crits, never below 0 (damage-over-time ticks are unaffected). Negative = blunted. Not multiplied by stacks unless `outgoing_add_per_stack` is on. | Float | `-10.0` |
| `outgoing_add_per_stack` | Enrage: multiplies `outgoing_attack_add` by the stacks held, so each re-application raises the bonus instead of just refreshing it. | Checkbox | `true` for Enrage |
| `armor_refresh_add` | Armor added on top of DEF each time the holder's armor refills, per stack. Pair with `duration` 1 (not `expires_on_turn_start`) to carry a bonus into the next round. | Float | `1.0` |
| `fortifies` | Fortify: the status's stacks are an armor pool that lasts until used up. It soaks damage after the holder's per-round armor and before HP, isn't refilled when armor refreshes, and loses 1 stack per point absorbed. Pierce goes past it. The status is removed at 0. Use `duration` -1. | Checkbox | `true` |
| `crit_damage_add` | Keen Edge: added to the holder's crit damage multiplier, per stack (`0.05` = +5%). Damage only. | Float | `0.05` |
| `widens_to_all_enemies` | Hyperfocus: while the **player** holds this status, their single-target attacks and powers hit every enemy. Spells are unaffected. | Checkbox | `false` |
| `miss_chance` | Blind: the chance (0–1) that each of the bearer's weapon attacks misses a target. It's rolled before the target's dodge. Spells and powers are unaffected. The highest active value applies. | Number | `0.5` |
| `on_hit_effect` | Imbue: while the **player** holds this status, every weapon hit applies this effect to each target struck. | Resource (inline or ref) | `apply_blunted.tres` |
| `on_hit_self_effect` | Imbue (self): while the **player** holds this status, every weapon hit applies this effect to the player once per target struck (Batter: Bolster per enemy hit). | Resource (inline or ref) | `bolster_10_enemy.tres` |
| `on_dodge_effect` | Parry: while the **player** holds this status, every attack they dodge applies this effect to the attacking enemy. | Resource (inline or ref) | `damage_20_plus_half_agi.tres` |
| `subscriptions` | Game signal → Effect bindings active only while the status is held (e.g. retaliate on `player_damaged`). Per-turn effects belong in `on_tick` instead. | Subscriptions editor | `{ "player_damaged": <DamageEffect> }` |

Re-applying a status always adds to one instance's stacks; a crit doubles the stacks granted.

**Example — Poison (decaying stacks):**
- `tag`: `&"poison"`, `display_name`: `"Poison"`
- `on_tick`: inline `DamageEffect` with `damage_expression: "3"`, `bypass_armor: true`
- `stack_decays`: `true`

---

### ConsumableData

Extends `EquipmentData`. A potion or poison placed in the consumable belt. Its strength comes from
its alchemical effects: an authored ("premade") consumable is computed as if brewed with Good
apparatus at LCK 50 — quality `floor(base_quality × 1.25)`, uses `floor(base_uses × 1.125)` (min 1).
In combat each belt item can be used once per turn; outside combat there is no limit.

All `EquipmentData` fields apply. Additional fields:

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `delivery` | How it's used. DRINK applies to you. COAT coats a held weapon during combat; the next attack that lands applies it to every target struck. SPLASH hits all enemies during combat. | Enum dropdown | `DRINK (0)`, `COAT (1)`, `SPLASH (2)` |
| `alchemy_effects` | The alchemical effects it carries, each at premade quality. | Resource list (`AlchemyEffectData`) | `[healing.tres]` |
| `use_sfx` | Sound played on use. | Asset picker (AudioStream) | |
| `is_consumable` | Internal marker, always true. Not saved to the file — ignore it. | Checkbox | |

Note: `slot` on a consumable is ignored — consumables go into belt slots, not
equipment slots. `price` is still used by shops.

---

### AlchemyEffectData

One alchemical property an ingredient carries (Healing, Venom, …). Two slotted ingredients sharing
the same `AlchemyEffectData` put it into the brew. Lives in `resources/alchemy/effects/`.

Quality = `floor(base_quality × muddler quality × (1 + LCK/200))`, min 1.
Uses = `floor(base_uses × distiller quality × (1 + LCK/400))`, min 1 (no distiller = 0.5).
A brew with several effects gets the lowest uses among them.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Name shown on ingredients, previews and auto-named brews. | Text | `"Healing"` |
| `description` | Short description of what it does. | Textarea | |
| `icon` | Optional icon. | Asset picker (Texture2D) | |
| `polarity` | POSITIVE brews are drunk; NEGATIVE brews are weapon coats (or splash with Flash Powder). Mixing both is blocked. | Enum dropdown | `POSITIVE (0)`, `NEGATIVE (1)` |
| `base_quality` | The magnitude before apparatus and LCK — the number itself (25 = 25 HP, 3 = 3 stacks). Effects read it as the `quality` expression variable. | Float | `20` |
| `base_uses` | Swigs or coatings before apparatus and LCK. | Integer | `1` |
| `effects` | Effects applied per use. Use `quality` in their expressions (`HealEffect "quality"`), or `stacks_from_quality` on a `StatusEffect`. | Resource list (`Effect`) | `[heal_quality.tres]` |

#### IngredientData

Extends `EquipmentData`. An alchemy ingredient. Stacks in the bag (one slot per stack, up to
`max_stack`; extras open a new slot). Each slot of the Alchemy panel takes a different ingredient
type, and every slotted ingredient is used up.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `alchemy_effects` | Up to 3 alchemical effects. | Resource list (`AlchemyEffectData`) | `[healing.tres, might.tres, venom.tres]` |
| `splash_catalyst` | Flash Powder: turns an all-negative brew into a splash poison. Can't be brewed with a positive effect. | Checkbox | `false` |
| `max_stack` | Most units one bag slot holds. | Integer | `4` |

`price` is per unit; a stack sells for price × count.

#### ApparatusData

Extends `EquipmentData`. Alchemy gear, owned in the bag (never equipped). Clicking a Muddler at a
world-map rest or in town opens the Alchemy panel. Authored tiers: Basic 0.75, Good 1.0,
Exquisite 1.5, Master 2.0.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `kind` | MUDDLER scales quality and is required to brew; DISTILLER scales uses and is optional. | Enum dropdown | `MUDDLER (0)`, `DISTILLER (1)` |
| `quality` | The multiplier. A brew's value is Σ ingredient prices × (muddler + distiller quality) / 2. | Float | `1.0` |

---

### PlayerClassData

Defines a playable class: its starting stats, starting equipment, and
per-level growth.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `class_name_text` | Class name shown in character creation. | Text | `"Warrior"` |
| `description` | Flavour text shown when picking the class. | Textarea | |

**Starting stats** (all `float`, default 50.0 each):

| Field | Stat it sets | Effect on the player |
|---|---|---|
| `strength` | STR | Scales physical damage expressions |
| `constitution` | CON | Scales max HP |
| `agility` | AGI | Scales dodge, speed, and AGI-gated checks |
| `spirit` | SPI | Scales max mana and SPI-based spell power |
| `luck` | LCK | Scales proc chances and LCK-gated outcomes |

Defense is not a class stat — it comes from equipment.

**Mana tuning:**

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `mana_regen_per_turn` | Mana restored at the start of each player turn. | Float | `1.0` |
| `mana_on_kill` | Mana restored each time the player kills an enemy. | Float | `0.0` |

**Growth (per level-up):**

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `growth_rates` | Dictionary of `Enums.Stat → float` bonuses applied each level. | Stat-dict editor | `STRENGTH +3, CONSTITUTION +2` |

Warrior example: `{ 0: 3.0, 2: 2.0 }` means +3 STR and +2 CON per level.

**Starting equipment** — all of these auto-equip or populate the inventory when
a run begins with this class:

| Field | In-game meaning | Widget |
|---|---|---|
| `starting_equipped` | Slot → `EquipmentData`. One item per body slot at run start. | Stat-dict-style editor (slot keys) |
| `starting_rings` | Rings auto-equipped at run start. | Array of `EquipmentData` refs |
| `starting_bag` | Items placed in the bag (inventory) at run start. | Array of `EquipmentData` refs |
| `starting_consumable_slots` | Number of belt slots the class begins with. | Integer |
| `starting_consumables` | Consumables auto-loaded into belt slots. | Array of `ConsumableData` refs |
| `starting_blessings` | Blessings granted immediately at run start. | Array of `BlessingData` refs |

**Spells:**

| Field | In-game meaning | Widget |
|---|---|---|
| `starting_prep_slots` | How many prepared-spell slots the class starts with. | Integer |
| `starting_learned_spells` | Full spell roster known at run start. | Array of `SpellData` refs |
| `starting_prepared_spells` | Which of the learned spells are prepared (active) at run start. Must be a subset of `starting_learned_spells`. | Array of `SpellData` refs |
| `starting_tomes` | Tomes placed in inventory at run start. | Array of `TomeData` refs |

---

### ShopData

Defines the inventory and pricing of a shop encounter.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `shop_name` | Display name shown in the shop UI. | Text | `"Pete's Wares"` |
| `stock` | The items for sale. Any `EquipmentData` (weapon, armor, ring, consumable). | Array of `EquipmentData` refs | |
| `buy_price_multiplier` | Multiplier applied to each item's `price` when the player buys. `1.0` = full price. | Float | `1.0` |
| `sell_price_multiplier` | Fraction of `price` the player receives when selling. | Float | `0.5` |
| `stock_pool` | Optional [LootPoolData](#lootpooldata) rolled on **every visit** for extra stock on top of `stock`. Rolled items carry rarity and affixes, and "random tome" rows pick tomes by spell rarity. Only the pool's items are used, not its XP or gold. Turn on the pool's `unique_items` so stock doesn't repeat. | Resource picker (`LootPoolData`) | `shop_pete_rolled.tres` |

---

### LootPoolData

A reusable reward table. Events point at one from their rewards (`"loot_pool": "res://resources/loot_pools/act1_low.tres"`).
When the event completes the pool rolls XP, gold and a number of items. Each item draws a base from
`entries` by weight and a rarity from `rarity_weights`, then gets one tag-or-rider per tier from Rare
up to that rarity. Armor authored as `_common` / `_rare` / `_epic` / `_legendary` variants is swapped
for the rolled tier's variant. Consumables and tomes never roll rarity. Items appear on the spoils
screen: the player claims what fits in the bag and anything left behind is lost.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Editor-facing label for the pool. | Text | `"Act 1 — Low"` |
| `experience` | XP granted every time the pool is rolled. | Integer | `25` |
| `gold_min` | Lowest gold roll (inclusive). | Integer | `10` |
| `gold_max` | Highest gold roll (inclusive). Equal to `gold_min` for a fixed amount. | Integer | `20` |
| `item_count_min` | Fewest items rolled. `0` lets the pool drop nothing. | Integer | `0` |
| `item_count_max` | Most items rolled. | Integer | `1` |
| `entries` | The item table. See [LootEntry](#lootentry). | Array of `LootEntry` (inline) | |
| `rarity_weights` | Relative odds per rarity (`Enums.Rarity` → weight). Missing tiers have weight 0. The item's own `base_rarity` is a floor. For "random tome" rows the roll picks the spell rarity instead. | Dictionary (int → int) | `{0: 80, 1: 15, 2: 5}` |
| `unique_items` | When on, one roll never yields the same base twice (it rerolls a few times, then gives up). Use it for shop stock. | Checkbox | `true` |

#### LootEntry

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `kind` | `ITEM` (0) drops `item`. `RANDOM_TOME` (1) ignores `item`: the pool's rarity roll picks a tome whose spell has that rarity, from every tome in `resources/tomes/`. If no tome exists at that tier it steps down, then up. | Enum dropdown (LootEntry.Kind) | `RANDOM_TOME (1)` |
| `item` | The base item (`EquipmentData`, `WeaponData`, `ConsumableData` or `TomeData`) this row drops. Unused for `RANDOM_TOME` rows. For tiered armor, point at the `_common` variant. | Resource picker | `chain_coif_common.tres` |
| `weight` | Relative chance of this row being picked — `3` is 3× as likely as `1`. | Integer | `2` |

---

### BlessingData

A run-persistent passive bonus. Blessings are granted by class kits or events
and remain active for the entire run.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Name shown in the blessings list. | Text | `"Warrior's Resolve"` |
| `description` | Tooltip text. | Textarea | `"Increases toughness under duress."` |
| `icon` | Icon shown in the UI. | Asset picker (Texture2D) | |
| `stat_modifiers` | Flat stat bonuses active for the whole run. | Stat-dict editor | `DEFENSE +10` |
| `subscriptions` | Signal → Effect bindings. Each entry fires `effect.apply(player, player)` when the named game signal fires. Use this for reactive procs (on-kill regen, on-hit counter, etc.). Always self-targeted. | Raw JSON fallback | `{ "enemy_died": <HealEffect> }` |
| `lineage_id` | Leave empty for ordinary blessings. Patron-saint tiers share their saint's `lineage_id` so the game can swap tiers at a shrine. | StringName | `&"ambush"` |
| `powers` | Powers added to the player's Power action slot while the blessing is held. On a saint tier, they swap out when the saint ascends. | Array of `PowerData` refs | `[smite.tres]` |

Note: `subscriptions` currently uses the raw JSON widget because it is a mixed-
type Dictionary. Edit it carefully; the key is a signal name string and the
value is an inline Effect object in the Godot JSON marker format.

---

### BackgroundData

"Who you were" — the character-creation layer alongside class and patron saint. A small stat
shift, starting gold, economy tweaks, and one optional passive. Fixed for the whole run.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Name shown in character creation. | Text | `"Gravedigger"` |
| `description` | Flavour text shown in character creation. | Textarea | |
| `icon` | Icon shown in character creation. | Asset picker (Texture2D) | |
| `stat_modifiers` | Flat stat shift for the whole run. Negative values are fine for a drawback. | Stat-dict editor | `CONSTITUTION +5, LUCK -3` |
| `starting_gold` | Gold the character starts the run with. | Integer | `25` |
| `starting_items` | Items added to the bag at run start (e.g. a Basic Muddler and a few ingredients). | Resource list (`EquipmentData`) | `[muddler_basic.tres]` |
| `gold_reward_multiplier` | Multiplies gold received from events. `1.0` = normal. | Float | `1.2` |
| `shop_buy_multiplier` | Multiplied onto shop buy prices. Lower = cheaper purchases. | Float | `0.9` |
| `shop_sell_multiplier` | Multiplied onto shop sell prices. Higher = better sales. | Float | `1.1` |
| `passive` | Optional unique passive, granted as a blessing at run start (stat modifiers and/or subscriptions). | Resource picker (`BlessingData`) or inline | |

---

### PatronSaintData

"What watches over you" — the character-creation layer whose boon evolves across the run's three
acts. A saint is a lineage of three [BlessingData](#blessingdata) tiers; the form's **Lineage**
panel manages `lineage_id` and `tiers`.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Saint's name shown in character creation. | Text | `"Saint of Ambush"` |
| `description` | Flavour text shown in character creation. | Textarea | |
| `icon` | Icon shown in character creation. | Asset picker (Texture2D) | |
| `lineage_id` | Shared id tying the saint to its tier blessings; every tier must carry the same value. | StringName (Lineage panel) | `&"ambush"` |
| `tiers` | The three tier blessings by act: 0 = Act 1 (granted at creation), 1 = Act 2, 2 = Act 3 (via shrine ascension). | Array of `BlessingData` (Lineage panel) | |

---

### EnemyMoveData

One move an enemy can make on its turn.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `move_name` | Name of the move. | Text | `"Bite"` |
| `description` | Description of what the move does. | Textarea | |
| `target` | Who the move affects: the player, the enemy itself, or another enemy picked by `ally_tag` (friendly fire). | Enum dropdown | `PLAYER (0)`, `SELF (1)`, `ALLY (2)` |
| `ally_tag` | With target `ALLY`: which enemy gets hit, matched against the enemy scene's `ally_tag`. If that enemy is dead or absent, this part does nothing and the rest of the move still happens. Friendly fire doesn't trigger the player's on-damage or on-kill effects. | Text (StringName) | `&"boney"` |
| `move_type` | Whether the move is a physical attack or a spell. Spell moves can be absorbed by SpellAbsorbRider armor. Defaults to physical. | Enum dropdown | `PHYSICAL (0)`, `SPELL (1)` |
| `effects` | Effects applied when the move is used, in order. | Array of `Effect` refs or inline | `[bite_damage.tres]` |
| `interruptible` | Makes this a wind-up. If the enemy loses any HP (after armor and Fortify) before its next action, the move is interrupted. DoT ticks and turn-start burn count. | Checkbox | `true` |
| `interrupt_status` | Status the enemy applies to itself when interrupted. Usually stun, so it skips its next turn. | Resource picker (`StatusData`) | `stun.tres` |
| `interrupt_moves` | Moves played in order after an interrupt (once the stun clears), in place of the rest of the pattern. Then the pattern restarts at its first move. | Array of `EnemyMoveData` refs | `[hulking_fortify_roar.tres]` |
| `follow_ups` | Extra parts of a multi-part move, played in order on the same turn. Each part has its own target and effects, e.g. a sweep on the player, then an uppercut on an ally. Only a part's name, `target`, `ally_tag`, `move_type` and `effects` are used. | Array of `EnemyMoveData` refs | `[joe_uppercut_boney.tres]` |
| `animates` | Off for a lose-turn beat (dazed, spinning): the enemy skips its attack animation and the log reads "loses a turn". | Checkbox | `false` |
| `condition` | Makes the move depend on an ally, for beats an ally causes. `ALLY_ALIVE`: the ally named by `condition_ally_tag` must still be standing, e.g. Joe only ducks while Boney is alive. `STRUCK_BY_ALLY`: that ally's friendly fire must have hit this enemy (not been dodged) since it last acted, e.g. Boney is only dazed if Joe's uppercut actually landed. If the condition fails, `fallback_move` plays instead. | Enum dropdown | `ALWAYS (0)`, `ALLY_ALIVE (1)`, `STRUCK_BY_ALLY (2)` |
| `condition_ally_tag` | The ally the `condition` checks, matched against the enemy scene's `ally_tag`. | Text (StringName) | `&"joe"` |
| `fallback_move` | Move played in this move's place when `condition` fails. The pattern still moves on to the next step as normal. Leave empty for no swap. | Resource picker (`EnemyMoveData`) | `boney_poke.tres` |
| `icon` | Icon for the move. | Asset picker (Texture2D) | |
| `sound` | Sound played when the move is used. | Asset picker (AudioStream) | |

---

### EnemyPatternData

An enemy's move script. The enemy cycles through `moves` in order, looping back to `loop_start`.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `pattern_name` | Name used to identify the pattern in the editor. | Text | `"Wolf — bite, bite, howl"` |
| `description` | Notes describing the pattern. | Textarea | |
| `moves` | Moves in the order the enemy uses them; repeats when it reaches the end. | Array of `EnemyMoveData` refs | `[bite, bite, howl]` |
| `loop_start` | The move index the pattern jumps back to after its last move. 0 repeats from the top. Higher values make the earlier moves a one-time opener. | Number | `2` |

---

### SpellData

A castable spell. Spells are learned from tomes and prepared into active slots. Extends
[ActionData](#actiondata) (name, target, cooldown, effects, icon, sound) and adds:

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `mana_cost` | Mana consumed on cast. | Float | `5.0` |
| `power` | The spell's flat damage number — the `power` variable in its effects. Spells have no stat scaling, so this *is* the damage. | Float | `12.0` |
| `rarity` | The spell's rarity tier. A tome teaching this spell takes this as its own rarity, so it decides which tier a "random tome" loot roll draws the tome from and how the tome is colored in the bag, shop and spoils screen. What rarity does to cost and efficiency is not designed yet. | Enum dropdown (Enums.Rarity) | `Rare (2)` |

---

### PowerData

A power: the action in the player's third per-round action slot, next to the two hands. Powers
come from blessings (`BlessingData.powers`, including patron saint tiers) or from a rare+ item's
[PowerRider](#powerrider). The player can use one power per round, and each power also has its own
`cooldown`. Powers cost no mana. Extends [ActionData](#actiondata) (name, target, cooldown,
effects, icon, sound) and adds:

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `power` | The power's flat damage number — the `power` variable in its effects. Powers have no stat scaling, so this *is* the damage. | Float | `20.0` |

---

### TomeData

A collectible bag item that teaches a spell. Extends `EquipmentData`, so it lives in
the bag like any other item; clicking it in the inventory learns its spell instead of
equipping. Found in shops and as loot. Only the fields below are meaningful — the
inherited equipment fields (`slot`, `stat_modifiers`, `attacks`, …) are unused.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `item_name` | Display name. | Text | `"Tome of Magic Missile"` |
| `description` | Tooltip text. | Textarea | |
| `price` | Sell price. | Integer | `30` |
| `spell` | The spell this tome teaches when read. The tome's rarity comes from the spell's `rarity` (its own `base_rarity` is ignored unless `spell` is empty). | Resource picker (`SpellData`) | `magic_missile.tres` |

---

### DialogueData

The `.tres` shell for a dialogue graph. All content lives in the sibling `.json`;
this resource just ties the name and JSON path together.

| Field | In-game meaning | Widget | Notes |
|---|---|---|---|
| `display_name` | Name shown in the dialogue editor toolbar and in pickers. | Text | Set this; it becomes the dialogue's JSON `name` field on save. |
| `dialogue_path` | Path to the sibling `.json` file. | Text (read-only in the dialogue editor) | Auto-set on first open. |
| `node_positions_json` | JSON blob storing `{ nodeId: { x, y } }` positions for the graph. | (managed by the editor) | Do not edit by hand. |

Open a `DialogueData` to get the [Dialogue Editor](#dialogue-editor).

---

### Event Wrapper Types

`CombatEventData`, `BossEventData`, `DialogueEventData`, `SkillCheckEventData`,
and `RestEventData` are all thin wrappers with the same two fields:

| Field | In-game meaning | Widget |
|---|---|---|
| `display_name` | Name shown in the dungeon floor and event pickers. | Text |
| `event_path` | Path to the sibling `.json` file. | Text (auto-set) |

Open any of these to get the [Event Editor](#event-editor) for that type.

---

### DungeonFloorData

Describes one procedural floor template. The dungeon builds a floor by
resolving each `FloorSlot` in the `slots` array in order.

| Field | In-game meaning | Widget | Example |
|---|---|---|---|
| `display_name` | Name shown in logs and the dungeon selector. | Text | `"Standard Medium"` |
| `tags` | String tags used to filter which floors are eligible at a given point in the run (e.g. `["act1"]`, `["boss"]`). | Array of String | `["demo"]` |
| `slots` | Ordered list of `FloorSlot` resources. Each slot produces one event. | Array (inline FloorSlot) | |

---

### FloorSlot

One event position in a `DungeonFloorData`. `FloorSlot` is a tagged union:
the `type` field controls which variant is active, and the editor
**only shows the fields relevant to the selected type** — the others are hidden.

Use the **Floor Slots** sidebar tab for a focused builder that shows a
floor-picker and lets you add, edit, and reorder slots without opening the
full `DungeonFloorData` form.

| Field | In-game meaning | Widget |
|---|---|---|
| `type` | How this slot picks its event: `Fixed` (one specific event), `Random Type` (any event of a category), or `Weighted` (pick from a weighted list). | Enum dropdown |
| `event` | Fixed only: the event that always runs in this slot. | Resource picker |
| `event_type` | Random Type only: the category to draw a random event from. | Enum dropdown |
| `entries` | Weighted only: the options to pick from, proportional to each entry's weight. See [WeightedEntry](#weightedentry). | Array (inline WeightedEntry) |

#### FIXED (type = 0)

Runs one specific event every time.

| Field | Widget | Notes |
|---|---|---|
| `type` | Enum dropdown | Set to `Fixed (0)` |
| `event` | Resource picker | The event `.tres` to run (e.g. `boss/dragon.tres`) |

#### RANDOM_TYPE (type = 1)

Picks a random event of the given category from the stock pool each run.

| Field | Widget | Notes |
|---|---|---|
| `type` | Enum dropdown | Set to `Random Type (1)` |
| `event_type` | Enum dropdown | `combat (0)`, `boss (1)`, `dialogue (2)`, `skill_check (3)`, `rest (4)` |

#### WEIGHTED (type = 2)

Picks from an explicit list proportionally by weight.

| Field | Widget | Notes |
|---|---|---|
| `type` | Enum dropdown | Set to `Weighted (2)` |
| `entries` | Array (inline WeightedEntry) | See WeightedEntry below |

**Examples:**
- Fixed boss: `type = FIXED`, `event = boss/dragon.tres`
- Any random rest: `type = RANDOM_TYPE`, `event_type = rest (4)`
- Weighted: `type = WEIGHTED`, entries = `[combat × 3, dialogue × 1, rest × 2]`

---

### WeightedEntry

One option in a `FloorSlot` of type WEIGHTED. Each entry is itself a small
union: it either names a **specific event** or a **random category** — not
both. The game resolves whichever branch is active:

```
entry.event != null  →  always run that specific event
entry.event == null  →  pick a random event of entry.event_type from the pool
```

The editor hides the unused field automatically:

- **Set `event`** (link or inline a `.tres`) → `event_type` disappears.
  Clear `event` (set the picker back to `(none)`) → `event_type` reappears.
- **Leave `event` empty** → only `event_type` is shown; choose the category.

| Field | Widget | Notes |
|---|---|---|
| `event` | Resource picker | Specific event `.tres`. Clear to use `event_type` instead. |
| `event_type` | Enum dropdown | Only shown when `event` is null. Same values as `FloorSlot.event_type`. |
| `weight` | Integer | Relative probability — `3` is 3× as likely as `1`. Minimum effective weight is 1. |

---

## Part 3 — Common Workflows

---

### Add a new weapon end-to-end {#workflow-add-weapon}

1. **Start the weapon wizard.** In the sidebar, click `+` on **Weapons**. Fill
   in Identity, Handedness and Damage (`power` / `scaling`). The weapon's
   `scene` is preset to `res://scenes/weapon.tscn`, and the slot follows from
   the hand restriction.

2. **Attacks.** On the Attacks step, pick existing `AttackChain`s, or click
   `+ New…` to create one in place. Inside that child wizard, `+ new` on the
   `common` slot creates the `AttackData`. Its Effects step usually reuses
   `effects/power_damage.tres`, or you can `+ New…` a new effect. Each child
   is created and wired up when you finish it.

3. **Finish the remaining steps** (visuals, economy, extras), check the
   Review page, and click **Create**.

3. **Verify.** Open the Where-used panel — the weapon should have no inbound
   refs yet. Navigate into one of your attacks via the `→` button to confirm
   the damage expression looks right. Navigate back with `← Back`.

4. **Add to a class or shop.** Open a `PlayerClassData` and add the weapon to
   `starting_bag` or `starting_equipped`. Or open a `ShopData` and add it to
   `stock`.

---

### Add a dialogue branch to an existing event {#workflow-add-dialogue-branch}

1. Open the **Dialogue Events** sidebar row and pick (or create) a
   `DialogueEventData`. The Event Editor opens.

2. The `dialogue` field in the form shows which `DialogueData` JSON is linked.
   Click `→` to navigate to it — this opens the Dialogue Editor.

3. In the graph, select the node where you want to add a branch. In the side
   panel, click `+ Add` under Choices, type the choice label.

4. Click `+ Node` to create a new destination node. Edit its text and
   (optionally) a consequence.

5. Draw the edge: drag from the new choice's orange handle to the new node.

6. Save. Navigate `← Back` to the event if needed.

---

### Bulk-tune damage across all weapons {#workflow-bulk-tune}

1. In the sidebar, click **Attacks**.
2. Switch to **Table** view using the toolbar button.
3. Each row is one `AttackData`. The `effects` column shows a summary.
   For rows whose damage you want to change, click the cell to open that
   attack's form view.
4. In the form, navigate into the `DamageEffect` via `→`, edit
   `damage_expression`, save, then `← Back` to the attack.
5. When you've edited all the attacks you care about, return to the table
   and click **Save All** to flush any uncommitted numeric edits.

Alternatively: if you share one `DamageEffect` `.tres` across multiple attacks
(by referencing the same file), editing it once updates all attacks that use it.
Check the Where-used panel on the effect file first to see the blast radius.

---

### Track down what references an effect {#workflow-where-used}

1. In the sidebar, click **Effects** and pick the effect file (e.g.
   `chop_damage.tres`).
2. Scroll to the bottom of the form view — the **Where-used** panel lists every
   `.tres` that holds a reference to this UID.
3. Click any entry to navigate to it and see the full context.

This is useful before changing a `DamageEffect`'s expression: see exactly which
attacks (and therefore which weapons) will be affected, and verify no unintended
hits.
