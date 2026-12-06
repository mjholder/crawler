# <Set Name> Set

**Added:** YYYY-MM-DD
**Archetype:** <class / playstyle this set is built for, e.g. Warrior>
**Theme:** <one line — the set's identity and what its stats push toward>
**Status:** Designed | Authored | Playtested

## Pieces

| Slot  | Item name | File stem |
| :---- | :-------- | :-------- |
| Head  |           |           |
| Torso |           |           |
| Legs  |           |           |
| Hands |           |           |
| Feet  |           |           |

Files live in `resources/equipment/armor/<set>/<stem>_<rarity>.tres`, one per piece per rarity.

## Stats by Rarity

Columns are `Enums.Stat` modifiers. Drop the columns the set doesn't use; add AGI / SPI / LCK as needed.

### Common

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  |     |     |     |
| Torso |     |     |     |
| Legs  |     |     |     |
| Hands |     |     |     |
| Feet  |     |     |     |

### Rare

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  |     |     |     |
| Torso |     |     |     |
| Legs  |     |     |     |
| Hands |     |     |     |
| Feet  |     |     |     |

### Epic

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  |     |     |     |
| Torso |     |     |     |
| Legs  |     |     |     |
| Hands |     |     |     |
| Feet  |     |     |     |

### Legendary

| Piece | DEF | STR | CON |
| :---- | --- | --- | --- |
| Head  |     |     |     |
| Torso |     |     |     |
| Legs  |     |     |     |
| Hands |     |     |     |
| Feet  |     |     |     |

## Legendary Effects

Kinds: **Stat** (folded into `stat_modifiers`), **Power** (a `PowerRider` in `default_riders` granting a `PowerData`), **Passive** (needs a rider or mechanic, so say which).

| Piece | Kind | Name | Effect | Cooldown |
| :---- | :--- | :--- | :----- | -------- |
| Head  |      |      |        |          |
| Torso |      |      |        |          |
| Legs  |      |      |        |          |
| Hands |      |      |        |          |
| Feet  |      |      |        |          |

## Implementation

<!-- Fill in once authored: which resources implement each legendary effect. -->
- Set riders: `resources/riders/sets/<set>/` (a subfolder keeps them out of the random `RiderPool`, which scans only the top level of `resources/riders/`)
- Powers: `resources/powers/`
- Leaf effects: `resources/effects/`

## Open Questions

-
