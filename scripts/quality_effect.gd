class_name QualityEffect
extends Effect

## Runtime-only wrapper (never authored as .tres): resolves `inner` with the brewed `quality` added
## to the context, so alchemy effects can read it as the `quality` expression variable. Hit.resolve
## looks through this wrapper when checking the requires_hp_loss gate.

var inner: Effect = null
var quality: int = 1


static func make(inner_effect: Effect, brewed_quality: int) -> QualityEffect:
	var q := QualityEffect.new()
	q.inner = inner_effect
	q.quality = brewed_quality
	return q


func apply(source: Node, target: Node, crit_mult: float = 1.0, context: Dictionary = {}) -> void:
	if inner == null:
		return
	var ctx := context.duplicate()
	ctx["quality"] = float(quality)
	inner.apply(source, target, crit_mult, ctx)