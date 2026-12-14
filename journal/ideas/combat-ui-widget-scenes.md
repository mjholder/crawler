# Reusable combat-UI widget scenes

**Added:** 2026-07-11
**Summary:** Extract the code-built combat-UI widgets (attack buttons, consumable belt slots, status icons) into reusable `.tscn` scenes — each with its own small script — following the `health_bar.tscn` pattern.

## Notes

Right now the combat UI mixes three different patterns for "reusable" widgets, which
makes restyling inconsistent — some pieces are editable as scenes, others only in code.

Existing patterns in the codebase:
- **PackedScene + `instantiate()`** — `health_bar.tscn`, instanced via
  `@export var _health_bar_scene: PackedScene` in `gui.gd`. The clean model to follow.
- **Hidden template node + `.duplicate()`** — the consumable belt keeps a hidden
  `ConsumableButton` in `game.tscn` and duplicates it (`consumable_belt_ui.gd:52`).
  Works, but the widget definition is buried in `game.tscn`.
- **`Node.new()` in code** — attack buttons and status icons are built entirely in
  GDScript, no scene at all.

### Audit

| Element | Current form | Reusable scene? | Action |
|---|---|---|---|
| Enemy health/armor bar | `health_bar.tscn` + instantiate | ✅ done | model to follow |
| Attack/action buttons | `Button.new()` inline (`gui.gd` `_add_action_button`) | ❌ code-built | **extract → `action_button.tscn`** |
| Consumable belt slot | hidden template Button in `game.tscn`, `.duplicate()`d | ⚠️ half-way | **extract → `consumable_slot.tscn`** |
| Player status icon | `TextureRect.new()` + stack `Label` inline (`gui.gd` `_make_status_icon`) | ❌ code-built | **extract → `status_icon.tscn`** |
| Enemy status label | bare `Label.new()` on the health bar (`gui.gd` `add_enemy_status_label`) | ❌ code-built | optional — fold into `health_bar.tscn` or a small enemy-status widget |
| End Turn button | static node in `game.tscn` | single instance | leave as-is (unless it should share the attack-button style) |
| Combat log | static `RichTextLabel` | single instance | leave as-is |
| Player resource bars (HP/armor/mana/XP) | static nodes in `game.tscn` | single instance, shared visual pattern | optional `resource_bar.tscn` to dedupe styling; low priority |

### The real win: scene **+ script**, not just scene

The biggest payoff is moving per-widget *behavior* out of `gui.gd` (700+ lines). The
attack button currently owns a lot of logic that lives in `gui.gd`: text formatting
(`"%s (%d)"`), `hand`/`action`/`cost` metadata, disabled gating, and the targeting
highlight (`modulate = Color(1.4,1.4,0.6)`). A small script on the extracted scene can
own its own appearance + state, so `gui.gd` just instances and feeds data. Same for the
status icon (icon + stack badge + tooltip builder).

### Direction

Standardize all three on the `health_bar.tscn` pattern (a real `.tscn` instanced via
`@export PackedScene` / `preload`) rather than the template-duplicate approach — one
consistent way to build reusable widgets, and it un-buries the consumable button from
`game.tscn`. Worth doing as one coherent pass since it touches `gui.gd`,
`consumable_belt_ui.gd`, and `game.tscn` together.

Related legibility work: [[ideas/player-facing-legibility]] (tooltips / proc visibility
could ride on these widget scripts).

### Code-built UI added by alchemy (2026-12-13)

Both of these were built in GDScript, following the existing `RewardPanel` (also code-built). They
are candidates to rebuild as `.tscn` scenes. Keep each script's public API and signals, which are
what `gui.gd` / `game.gd` depend on, and replace only the node construction. See [[ideas/alchemy]].

| UI | Where it's built | Node tree today | Keep (API / signals) |
|---|---|---|---|
| **Alchemy panel** | `scripts/alchemy_panel.gd` → `_build()` (whole panel); `_refresh()` rebuilds the ingredient rows. Instanced with `AlchemyPanel.new()` in `gui.gd` `_ready()`, next to `RewardPanel`. | Full-rect `Control` → dimmer `ColorRect` → centered `PanelContainer` (760×520) → `VBoxContainer`: title `Label`; apparatus row (`Label` + Muddler `OptionButton`, `Label` + Distiller `OptionButton`); 3 slot `Button`s; body `HBoxContainer` [left: "Ingredients" `Label`, `ScrollContainer` → `VBoxContainer` of ingredient `Button`s, empty `Label` · right: "Result" `Label`, preview `Label`, red error `Label`]; name row (`Label` + `LineEdit`, max 40); status `Label`; button row (Brew, Close). | `open(bag, luck, muddler)`, `refresh(bag)`, `show_status(msg)`; signals `brew_requested(ingredients, muddler, distiller, brew_name)`, `close_requested`. GUI wrappers: `show_/refresh_/hide_alchemy_panel`, `show_alchemy_status`, `is_alchemy_open`. |
| **Coat hand picker** | `scripts/gui.gd` → `show_coat_hand_picker(belt_index, hands)` / `hide_coat_hand_picker()`; built fresh on each call and freed on close. | Centered `PanelContainer` → `VBoxContainer`: "Coat which weapon?" `Label`, one `Button` per weapon hand, Cancel `Button`. | `show_coat_hand_picker(belt_index, hands)` where `hands` = `[{"hand": Enums.Slot, "name": String}]`; signal `coat_hand_chosen(belt_index, hand)`; `hide_coat_hand_picker()` (game.gd calls it on enemy turn / event exit; Esc closes it). |

#### Minimum components per screen

These are the nodes the script has to reach (via `@onready` / `%UniqueName` once it's a scene).
Everything else (dimmer, titles, section labels, containers and spacing) is layout and up to you.

**Alchemy panel**

| Component | Type | Why it's needed |
|---|---|---|
| Muddler picker | `OptionButton` | Lists owned Muddlers. `item_selected` → `_on_muddler_selected`. The item **id** is the index into `_muddlers`. |
| Distiller picker | `OptionButton` | Item id 0 = "None"; id N = `_distillers[N - 1]`. `item_selected` → `_on_distiller_selected`. |
| 3 slot buttons | `Button` ×3 (`Alchemy.SLOT_COUNT`) | Show the slotted ingredient or "Empty slot"; pressing one clears it (`_on_slot_pressed(i)`). |
| Ingredient list | any `Container` (inside a `ScrollContainer` if the list can grow) | The script fills it with one row per owned ingredient type and clears it on every refresh. A row only needs to be pressable and show text. It could become its own `ingredient_row.tscn`. |
| Empty-ingredients message | `Label` (or any `Control`) | Shown when the bag has no ingredients. |
| Preview text | `Label` (or `RichTextLabel`) | Delivery line, "• Effect N" lines, uses and value. |
| Error text | `Label` | Why the brew is blocked; empty when brewable. |
| Name field | `LineEdit` | Auto-filled until the player types. `text_changed` → `_on_name_changed`. |
| Status text | `Label` | "Brewed X." and failures sent back by `game.gd` (`show_status`). |
| Brew button | `Button` | `pressed` → `_on_brew_pressed`; the script toggles `disabled`. |
| Close button | `Button` | `pressed` → emit `close_requested`. |

Root: a full-rect `Control` with `mouse_filter = STOP`, so clicks don't fall through to the
inventory panel underneath. It must sit **above** `InventoryPanel` in the GUI tree, and the script
hides it in `_ready()`.

**Coat hand picker**

| Component | Type | Why it's needed |
|---|---|---|
| Hand button container | any `Container` | Filled with one button per weapon hand; cleared each time the picker opens. |
| Hand button | `Button` (one per entry in `hands`) | Text = weapon name; pressing hides the picker and emits `coat_hand_chosen(belt_index, hand)`. Only two hands exist, so two fixed buttons (Mainhand / Offhand) that you show, hide and relabel work too. |
| Cancel button | `Button` | Hides the picker without emitting anything. |

Root: a centered `PanelContainer` (or a `PopupPanel`). If it becomes a persistent scene node
instead of being built per call, `show_coat_hand_picker` / `hide_coat_hand_picker` should
show/hide it rather than create/free it, and the `_coat_picker != null` checks in `handle_esc`
become `visible` checks. It needs `belt_index` stored on the node between open and choice.

Not new UI: alchemy only changed the **text and enabled state** of existing scene nodes. These are
the consumable belt slots (`ItemInstance.label()`, greyed after use), the inventory bag and slot
buttons, and shop rows. The detail panes append `Alchemy.describe(inst)`.

## Shipped
<nothing yet>

## Remaining
- `action_button.tscn` (+ script) — replace `_add_action_button` / `_populate_hand_group` construction
- `consumable_slot.tscn` (+ script) — replace the hidden `ConsumableButton` template + `.duplicate()` in `consumable_belt_ui.gd`
- `status_icon.tscn` (+ script) — replace `_make_status_icon`
- (optional) enemy status widget, `resource_bar.tscn`
- `alchemy_panel.tscn`: rebuild `AlchemyPanel` as a scene (see the table above)
- `coat_hand_picker.tscn`: rebuild the coat hand picker as a scene (see the table above)
