class_name BolsterEffect
extends BraceEffect

## A brace that outlasts the round (Scale's Adaptive Scales). Adds `amount_expression` armor right
## now like BraceEffect, then applies `status_data` with that many stacks. Author the status with
## `armor_refresh_add` 1 (per stack) and a normal duration 1, so a bonus granted on the enemy's turn
## is folded into the bearer's next refresh_armor and the buffer carries it through the next enemy
## round. Repeat applications stack both halves.
@export var status_data: StatusData = null


func apply(source: Node, target: Node, crit_mult: float = 1.0, context: Dictionary = {}) -> void:
	super.apply(source, target, crit_mult, context)
	if target == null or status_data == null or not target.has_method("apply_status"):
		return
	var amount := int(roundf(_eval.evaluate(amount_expression, source, context)))
	if amount <= 0:
		return
	target.apply_status(status_data, source, amount)
