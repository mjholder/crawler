class_name Hit
extends RefCounted

## Resolves one action's full effect list against one target as a single package. Effects that
## depend on the hit's outcome (a `StatusEffect` with `requires_hp_loss`) are deferred until every
## other effect has resolved, then applied only if the outcome qualifies. This keeps attacks a
## composite of single-purpose effects — damage and status are listed separately — while the
## outcome gate still sees the hit as a whole, independent of authored order.

## HP the target lost across the immediate pass (armor-absorbed damage doesn't count).
var hp_lost: float = 0.0
## True when the hit reduced the target's HP — the gate for `requires_hp_loss` effects.
var drew_blood: bool = false


## Applies `effects` from `source` to `target`. `crit_mult` (rolled once per target by the caller)
## and `context` (weapon/spell anatomy) are passed through to every effect unchanged.
static func resolve(effects: Array, source: Node, target: Node, crit_mult: float = 1.0, context: Dictionary = {}) -> Hit:
	var hit := Hit.new()
	if target == null:
		return hit
	var hp_before := _health_of(target)
	var gated: Array[Effect] = []
	for effect_res in effects:
		var effect := effect_res as Effect
		if effect == null:
			continue
		if _is_hp_gated(effect):
			gated.append(effect)
			continue
		effect.apply(source, target, crit_mult, context)
	hit.hp_lost = maxf(hp_before - _health_of(target), 0.0)
	hit.drew_blood = hit.hp_lost > 0.0
	if not hit.drew_blood:
		return hit
	for effect in gated:
		effect.apply(source, target, crit_mult, context)
	return hit


## Public face of the outcome gate, for callers that apply effects after the hit (weapon coats).
static func is_hp_gated(effect: Effect) -> bool:
	return _is_hp_gated(effect)


static func _is_hp_gated(effect: Effect) -> bool:
	# Alchemy coats arrive wrapped in a QualityEffect; gate on the wrapped effect.
	var inner := effect
	if inner is QualityEffect:
		inner = (inner as QualityEffect).inner
	return inner is StatusEffect and (inner as StatusEffect).requires_hp_loss


static func _health_of(target: Node) -> float:
	var hp = target.get("health")
	return float(hp) if hp != null else 0.0
