class_name Alchemy
extends RefCounted

## Pure brewing rules — no state. The Alchemy panel calls preview() on every change and game.gd
## brews from the same result, so the numbers the player sees are the numbers they get.
##
## Rules (journal/ideas/alchemy.md): up to 3 slots, each a DIFFERENT ingredient type. Every
## alchemical effect shared by 2+ slotted ingredients goes into the brew (3-of-a-kind = 2).
## All POSITIVE -> DRINK. All NEGATIVE -> COAT, or SPLASH with a catalyst (Flash Powder).
## Mixed polarity, or a catalyst with a POSITIVE effect, is blocked.

const SLOT_COUNT := 3
## Distiller quality used when the player owns none.
const NO_DISTILLER_QUALITY := 0.5
## Authored ("premade") consumables are brewed at Good gear and LCK 50.
const PREMADE_APPARATUS_QUALITY := 1.0
const PREMADE_LUCK := 50.0

const TEMPLATE_POTION := "res://resources/alchemy/templates/brewed_potion.tres"
const TEMPLATE_POISON := "res://resources/alchemy/templates/brewed_poison.tres"
const TEMPLATE_SPLASH := "res://resources/alchemy/templates/brewed_splash.tres"


## Evaluates a brew. `ingredients` is an Array of IngredientData (nulls ignored); `distiller` may be
## null. Returns:
##   "effects":   Array of {"effect": AlchemyEffectData, "quality": int}, in first-seen order
##   "uses":      int (lowest across effects; 0 when there are no effects)
##   "delivery":  ConsumableData.Delivery as int, or -1 when not brewable
##   "price":     int — floor(Σ ingredient prices × (muddler + distiller) / 2)
##   "auto_name": String ("" when there are no effects)
##   "error":     String — "" when brewable, otherwise the reason shown to the player
static func preview(ingredients: Array, muddler: ApparatusData, distiller: ApparatusData, luck: float) -> Dictionary:
	var result := {"effects": [], "uses": 0, "delivery": -1, "price": 0, "auto_name": "", "error": ""}
	var slotted: Array[IngredientData] = []
	for ing in ingredients:
		if ing is IngredientData:
			slotted.append(ing as IngredientData)
	var muddler_q := muddler.quality if muddler != null else 0.0
	var distiller_q := distiller.quality if distiller != null else NO_DISTILLER_QUALITY

	# Count how many distinct slotted ingredients carry each effect (first-seen order).
	var order: Array[AlchemyEffectData] = []
	var counts: Dictionary = {}
	var catalyst := false
	var price_sum := 0
	for ing in slotted:
		price_sum += ing.price
		if ing.splash_catalyst:
			catalyst = true
		var seen: Array[AlchemyEffectData] = []
		for eff in ing.alchemy_effects:
			if eff == null or seen.has(eff):
				continue
			seen.append(eff)
			if not counts.has(eff):
				counts[eff] = 0
				order.append(eff)
			counts[eff] += 1

	var has_positive := false
	var has_negative := false
	var uses := -1
	var names: Array[String] = []
	for eff in order:
		if int(counts[eff]) < 2:
			continue
		if eff.polarity == AlchemyEffectData.Polarity.POSITIVE:
			has_positive = true
		else:
			has_negative = true
		var q := eff.compute_quality(muddler_q, luck) if muddler != null else 0
		result["effects"].append({"effect": eff, "quality": q})
		var u := eff.compute_uses(distiller_q, luck)
		uses = u if uses < 0 else mini(uses, u)
		names.append(eff.display_name)
	result["uses"] = maxi(uses, 0)
	result["price"] = floori(float(price_sum) * (muddler_q + distiller_q) / 2.0)

	var delivery := -1
	if has_positive and not has_negative:
		delivery = ConsumableData.Delivery.DRINK
	elif has_negative and not has_positive:
		delivery = ConsumableData.Delivery.SPLASH if catalyst else ConsumableData.Delivery.COAT
	if not names.is_empty():
		result["auto_name"] = auto_name(delivery, names)

	result["error"] = _first_error(slotted, muddler, names.is_empty(), has_positive, has_negative, catalyst)
	if result["error"] == "":
		result["delivery"] = delivery
	return result


static func _first_error(slotted: Array[IngredientData], muddler: ApparatusData, no_effects: bool, has_positive: bool, has_negative: bool, catalyst: bool) -> String:
	if muddler == null:
		return "You need a Muddler to brew."
	if slotted.size() < 2:
		return "Add at least two ingredients."
	for i in slotted.size():
		for j in range(i + 1, slotted.size()):
			if slotted[i] == slotted[j]:
				return "Each slot needs a different ingredient."
	if no_effects:
		return "These ingredients share no effects."
	if has_positive and has_negative:
		return "Positive and negative effects cancel out — this mixture would be inert."
	if catalyst and has_positive:
		return "Flash Powder only works with poisons."
	return ""


## "Potion of Healing & Regen", "Poison of Venom", "Splash Poison of Venom".
static func auto_name(delivery: int, effect_names: Array[String]) -> String:
	var joined := " & ".join(effect_names)
	match delivery:
		ConsumableData.Delivery.COAT:
			return "Poison of %s" % joined
		ConsumableData.Delivery.SPLASH:
			return "Splash Poison of %s" % joined
	return "Potion of %s" % joined


## The template ConsumableData a brewed instance wraps, by delivery.
static func template_for(delivery: int) -> ConsumableData:
	match delivery:
		ConsumableData.Delivery.COAT:
			return load(TEMPLATE_POISON) as ConsumableData
		ConsumableData.Delivery.SPLASH:
			return load(TEMPLATE_SPLASH) as ConsumableData
	return load(TEMPLATE_POTION) as ConsumableData


## Every bag instance holding an ApparatusData of `kind`, best quality first.
static func owned_apparatus(instances: Array, kind: ApparatusData.Kind) -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	for inst in instances:
		if inst is ItemInstance and inst.base is ApparatusData and (inst.base as ApparatusData).kind == kind:
			out.append(inst)
	out.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		return (a.base as ApparatusData).quality > (b.base as ApparatusData).quality)
	return out


## The highest-quality owned apparatus of `kind`, or null.
static func best_apparatus(instances: Array, kind: ApparatusData.Kind) -> ItemInstance:
	var owned := owned_apparatus(instances, kind)
	return owned[0] if not owned.is_empty() else null

# --- Display ---

const DELIVERY_NAMES := {
	ConsumableData.Delivery.DRINK: "Potion — drink it",
	ConsumableData.Delivery.COAT: "Poison — coat a weapon during combat",
	ConsumableData.Delivery.SPLASH: "Splash poison — throw at all enemies during combat",
}


## "Healing (+)" / "Venom (−)".
static func effect_tag(effect: AlchemyEffectData) -> String:
	var sign := "+" if effect.polarity == AlchemyEffectData.Polarity.POSITIVE else "−"
	return "%s (%s)" % [effect.display_name, sign]


## Detail-pane lines for an alchemy item (ingredient, consumable, apparatus) or a coated weapon.
## Empty for anything else, so callers can append it unconditionally.
static func describe(inst: ItemInstance) -> String:
	if inst == null or inst.base == null:
		return ""
	var lines: Array[String] = []
	var base := inst.base
	if base is IngredientData:
		var ing := base as IngredientData
		lines.append("Ingredient (x%d)" % inst.count)
		if ing.splash_catalyst:
			lines.append("Catalyst: turns a poison into a splash throwable")
		for eff in ing.alchemy_effects:
			if eff != null:
				lines.append("• %s" % effect_tag(eff))
	elif base is ConsumableData:
		lines.append(String(DELIVERY_NAMES.get((base as ConsumableData).delivery, "")))
		lines.append("Uses: %d / %d" % [inst.uses_remaining, inst.max_uses])
		for entry in inst.brewed_effects:
			var eff := entry.get("effect") as AlchemyEffectData
			if eff != null:
				lines.append("• %s %d" % [eff.display_name, int(entry.get("quality", 0))])
	elif base is ApparatusData:
		var app := base as ApparatusData
		var kind := "Muddler — scales quality" if app.kind == ApparatusData.Kind.MUDDLER else "Distiller — scales uses"
		lines.append("%s (x%s)" % [kind, str(app.quality)])
		if app.kind == ApparatusData.Kind.MUDDLER:
			lines.append("Click at a rest site or in town to brew")
	if inst.has_coat():
		var parts: Array[String] = []
		for entry in inst.coat_effects:
			var eff := entry.get("effect") as AlchemyEffectData
			if eff != null:
				parts.append("%s %d" % [eff.display_name, int(entry.get("quality", 0))])
		lines.append("Coated: %s (%d hit%s left)" % [", ".join(parts), inst.coat_hits, "" if inst.coat_hits == 1 else "s"])
	return "\n".join(lines)
