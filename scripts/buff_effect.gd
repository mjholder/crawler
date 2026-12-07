class_name BuffEffect
extends Effect

## Flat +amount to one stat for `duration` turns — the amount holds steady, it never decays like
## poison. Each turn counts off at the start of the bearer's turn, so duration 1 lasts until their
## next turn (covering the opponent's reply). Re-applying the same stat buff while it's live adds
## to the amount and keeps the longer duration; a crit doubles the amount (not the duration).
@export var stat: Enums.Stat = Enums.Stat.STRENGTH
@export var amount_expression: String = "5"
## Turns the buff lasts. -1 = until combat ends.
@export var duration: int = 1
## Status tag override. Empty = the shared `buff_<stat>` tag, so every buff on a stat sums into one
## status. Give a distinct tag to keep this buff apart (e.g. a fight-long stacking buff, which would
## otherwise turn a 1-turn spike on the same stat permanent).
@export var tag: StringName = &""
## Optional per-buff icon. When null, falls back to the regen icon so the runtime-built
## status still shows up in the status strip instead of an invisible slot.
@export var icon: Texture2D = null

var _eval := StatExprEval.new()

# Reused as the default status icon (regen already carves its 32x32 region out of the
# shared status-sheet atlas) so we don't re-declare the atlas region here.
const _DEFAULT_ICON := preload("res://resources/effects/statuses/regen.tres")


func apply(source: Node, target: Node, crit_mult: float = 1.0, context: Dictionary = {}) -> void:
	if target == null or not target.has_method("apply_status"):
		return
	var status_tag := tag if tag != &"" else StringName("buff_" + Enums.Stat.keys()[stat].to_lower())
	var amount := _eval.evaluate(amount_expression, target, context) * crit_mult + _live_amount(target, status_tag)
	var data := StatusData.new()
	data.tag = status_tag
	data.display_name = "%s %s" % [_format_amount(amount), Enums.Stat.keys()[stat].capitalize()]
	data.icon = icon if icon != null else _DEFAULT_ICON.icon
	data.duration = duration
	data.stat_modifiers = {stat: amount}
	data.expires_on_turn_start = true
	target.apply_status(data, source)


# The amount an already-active buff on this stat carries, so a re-application sums onto it.
func _live_amount(target: Node, status_tag: StringName) -> float:
	if not target.has_method("get_active_statuses"):
		return 0.0
	for instance in target.get_active_statuses():
		if instance.data.tag == status_tag:
			return float(instance.data.stat_modifiers.get(stat, 0.0))
	return 0.0


# Signed, whole numbers drop the decimals ("+20"), fractional amounts keep one ("+2.5").
func _format_amount(amount: float) -> String:
	if is_equal_approx(amount, roundf(amount)):
		return "%+d" % int(roundf(amount))
	return "%+.1f" % amount
