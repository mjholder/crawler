class_name TempHpEffect
extends Effect

## Grants temporary HP: a pool that soaks damage after the armor buffer and before real HP.
## It can't be healed back up and doesn't raise max_health. It lasts until damage drains it or the
## combat ends (Player.reset_combat_state). Repeat grants stack additively. Player-only for now;
## a target without add_temp_hp() ignores it. `amount_expression` is evaluated against the source.
@export var amount_expression: String = "20"

var _eval := StatExprEval.new()


func apply(source: Node, target: Node, _crit_mult: float = 1.0, context: Dictionary = {}) -> void:
	if target == null or not target.has_method("add_temp_hp"):
		return
	target.add_temp_hp(_eval.evaluate(amount_expression, source, context))
