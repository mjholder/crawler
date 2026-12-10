class_name WorldMap
extends Control

# --- Signals ---

signal node_selected(node: WorldMapNode)

# --- Graph ---

# Set in editor — nodes that become AVAILABLE at game start (first row)
@export var initial_nodes: Array[NodePath]

# Debug override: a non-zero value replaces the seed passed to generate(), so every run
# gets the same slot types and floors.
@export var run_seed: int = 0

# --- Slot Generation ---

enum SlotType { DUNGEON, REST, SHOP }

# Concrete node scenes a MapSlotNode can be replaced with.
@export var dungeon_node_scene: PackedScene
@export var rest_node_scene: PackedScene
@export var shop_node_scene: PackedScene

# Config handed to generated rest / shop nodes.
@export var rest_scene: PackedScene
@export var shop_scene: PackedScene
@export var shop_data: ShopData

var _rng := RandomNumberGenerator.new()
var _floor_pool: FloorEventPool


func _ready() -> void:
	for child in $NodeContainer.get_children():
		# generate() may already have wired nodes it swapped in if it ran before _ready().
		if child is WorldMapNode and not child.node_selected.is_connected(_on_node_selected):
			child.node_selected.connect(_on_node_selected)


## Rolls this map for a run: replaces every MapSlotNode with a concrete node, resolves
## every dungeon's floor, then resets node states. Same seed + same content = same map.
func generate(seed_value: int) -> void:
	_rng.seed = run_seed if run_seed != 0 else seed_value

	_floor_pool = FloorEventPool.new()
	_floor_pool.build()

	var incoming := _build_incoming()
	for child in $NodeContainer.get_children():
		if child is MapSlotNode:
			_replace_slot(child, _roll_slot_type(child, incoming))

	for child in $NodeContainer.get_children():
		if child is DungeonMapNode:
			child.resolve_floor(_rng, _floor_pool)

	reset()


func reset() -> void:
	for child in $NodeContainer.get_children():
		if child is WorldMapNode:
			child.set_state(Enums.NodeState.LOCKED)
	for path in initial_nodes:
		var node := get_node(path) as WorldMapNode
		if node:
			node.set_state(Enums.NodeState.AVAILABLE)


# --- Public API ---

func to_state_dict() -> Dictionary:
	var result: Dictionary = {}
	for child in $NodeContainer.get_children():
		if child is WorldMapNode:
			result[String(get_path_to(child))] = child.state as int
	return result


func apply_state_dict(d: Dictionary) -> void:
	for path_str in d:
		var node := get_node_or_null(NodePath(path_str)) as WorldMapNode
		if node == null:
			push_warning("[WorldMap] Saved node path not found: %s — save may be stale" % path_str)
			continue
		node.set_state(d[path_str])


func get_world_map_node(path_str: String) -> WorldMapNode:
	return get_node_or_null(NodePath(path_str)) as WorldMapNode


func on_dungeon_complete(completed_node: WorldMapNode) -> void:
	completed_node.set_state(Enums.NodeState.COMPLETED)
	for path in completed_node.connected_nodes:
		var next := completed_node.get_node(path) as WorldMapNode
		if next and next.state == Enums.NodeState.LOCKED:
			next.set_state(Enums.NodeState.AVAILABLE)


# --- Slot Generation Helpers ---

# Node name -> names of the nodes whose connected_nodes point at it.
func _build_incoming() -> Dictionary:
	var incoming: Dictionary = {}
	for child in $NodeContainer.get_children():
		if not child is WorldMapNode:
			continue
		for path in child.connected_nodes:
			var target := child.get_node_or_null(path)
			if target == null:
				continue
			if not incoming.has(target.name):
				incoming[target.name] = []
			incoming[target.name].append(child.name)
	return incoming


# Weighted pick. A rest or shop never directly follows a node of the same type.
func _roll_slot_type(slot: MapSlotNode, incoming: Dictionary) -> SlotType:
	var weights := {
		SlotType.DUNGEON: slot.dungeon_weight,
		SlotType.REST: slot.rest_weight,
		SlotType.SHOP: slot.shop_weight,
	}
	for parent_name in incoming.get(slot.name, []):
		var parent := $NodeContainer.get_node_or_null(NodePath(String(parent_name)))
		if parent is RestMapNode:
			weights[SlotType.REST] = 0
		elif parent is ShopMapNode:
			weights[SlotType.SHOP] = 0

	var total := 0
	for type in weights:
		total += maxi(weights[type], 0)
	if total == 0:
		return SlotType.DUNGEON
	var roll := _rng.randi_range(1, total)
	for type in weights:
		roll -= maxi(weights[type], 0)
		if roll <= 0:
			return type
	return SlotType.DUNGEON


# Swaps the slot for a concrete node with the same name, layout and connections, so
# NodePaths (connections, initial_nodes, saved states) keep resolving.
func _replace_slot(slot: MapSlotNode, type: SlotType) -> void:
	var node: WorldMapNode
	match type:
		SlotType.REST:
			node = rest_node_scene.instantiate() as RestMapNode
			node.rest_scene = rest_scene
		SlotType.SHOP:
			node = shop_node_scene.instantiate() as ShopMapNode
			node.shop_scene = shop_scene
			node.shop_data = shop_data
		_:
			node = dungeon_node_scene.instantiate() as DungeonMapNode
			node.floor_tags = slot.floor_tags
	node.layout_mode = slot.layout_mode
	node.offset_left = slot.offset_left
	node.offset_top = slot.offset_top
	node.offset_right = slot.offset_right
	node.offset_bottom = slot.offset_bottom
	node.connected_nodes = slot.connected_nodes.duplicate()

	var container := slot.get_parent()
	var index := slot.get_index()
	var slot_name := slot.name
	# Detach first so the name is free (add_child would otherwise auto-rename the new node).
	container.remove_child(slot)
	slot.queue_free()
	node.name = slot_name
	container.add_child(node)
	container.move_child(node, index)
	node.node_selected.connect(_on_node_selected)


# --- Signal Handlers ---

func _on_node_selected(node: WorldMapNode) -> void:
	for child in $NodeContainer.get_children():
		if child is WorldMapNode and child != node and child.state == Enums.NodeState.AVAILABLE:
			child.set_state(Enums.NodeState.LOCKED)
	node_selected.emit(node)
