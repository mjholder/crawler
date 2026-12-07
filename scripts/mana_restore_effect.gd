class_name ManaRestoreEffect
extends Effect

## Restores mana to the target, capped at max_mana (Player.restore_mana). Player-only for now;
## a target without restore_mana() ignores it. `amount_expression` is evaluated against the source.
@export var amount_expression: String = "25"

var _eval := StatExprEval.new()


func apply(source: Node, target: Node, _crit_mult: float = 1.0, context: Dictionary = {}) -> void:
	if target == null or not target.has_method("restore_mana"):
		return
	target.restore_mana(_eval.evaluate(amount_expression, source, context))
