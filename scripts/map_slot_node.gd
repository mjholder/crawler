class_name MapSlotNode
extends WorldMapNode

# --- Slot Config ---

## Design-time placeholder. Hand-place it in a world map scene like any other node;
## WorldMap.generate() rolls a concrete type for it each run and swaps it out for a
## DungeonMapNode / RestMapNode / ShopMapNode with the same name, position and connections.

## Relative chance of each type. Set a weight to 0 to rule that type out for this slot.
@export var dungeon_weight: int = 6
@export var rest_weight: int = 2
@export var shop_weight: int = 2

## Passed to the DungeonMapNode if this slot rolls a dungeon. See Enums.FloorTag.
@export_flags("Short:1", "Medium:2", "Mixed:4", "Demo:8") var floor_tags: int = 0
