class_name StatusEffect
extends Effect

@export var status_data: StatusData = null

## How many stacks this application grants. Only meaningful for STACK-policy statuses
## (burn, poison, bleed) — e.g. a 3-stack burn hit that bursts 3/2/1.
@export var stacks: int = 1

## Outcome gate (Bleed's signature): when true, this status lands only if the hit it rides on
## actually reduced the target's HP. Fully-absorbed hits don't bleed; overflow past armor or an
## explicit pierce does. Evaluated by `Hit.resolve`, which defers gated effects until every other
## effect of the action has resolved — so authored order doesn't matter. Only meaningful inside an
## action's `effects` list (attack/spell/enemy move/consumable); direct applies (ticks, procs,
## subscriptions) ignore it.
@export var requires_hp_loss: bool = false

## Alchemy: when true, the granted stacks come from the brewed `quality` in the context (set by
## QualityEffect), floored at 1, instead of `stacks`. Falls back to `stacks` when no quality is present.
@export var stacks_from_quality: bool = false


func apply(source: Node, target: Node, crit_mult: float = 1.0, _context: Dictionary = {}) -> void:
	if target == null or status_data == null or not target.has_method("apply_status"):
		return
	# Stack-bonus riders add flat stacks via the weapon context (0 when absent). Folded in before the
	# crit multiply so a crit doubles (base + bonus) together — the intended rider/crit interaction.
	var bonus := int(_context.get("bonus_stacks", 0))
	# Wearer-scoped StatusStackRiders (armor) add to every status the source applies, any action.
	if is_instance_valid(source) and source.has_method("get_status_stack_bonus"):
		bonus += source.get_status_stack_bonus()
	# Potency riders add flat per-stack tick damage. It is a fixed property of the edge, not a stack,
	# so it rides straight onto the instance uncrit — a lucky strike deepens stacks, not potency.
	var potency := int(_context.get("potency_bonus", 0))
	# A crit doubles applied stacks. apply_status ignores the count for non-STACK policies,
	# so duration/control statuses get no free duration — exactly the strict-stacking rule.
	var base_stacks := stacks
	if stacks_from_quality and _context.has("quality"):
		base_stacks = maxi(1, int(_context["quality"]))
	target.apply_status(status_data, source, int((base_stacks + bonus) * crit_mult), potency)
