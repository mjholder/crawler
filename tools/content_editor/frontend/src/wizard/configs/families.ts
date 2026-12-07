import type { WizardConfig, WizardData, WizardStep } from "../types.js";
import { authoredProps } from "../autoConfig.js";

// --- Effects ---

// GDScript defaults per concrete effect (see scripts/*_effect.gd).  Seeded so
// the author sees the real starting expression instead of a blank box.
const EFFECT_DEFAULTS: Record<string, WizardData> = {
  DamageEffect:      { damage_expression: "strength * 0.5", pierce_expression: "0", bypass_armor: false },
  BurstDamageEffect: { damage_expression: "strength * 0.5", pierce_expression: "0", bypass_armor: false },
  ChainDamageEffect: { damage_expression: "strength * 0.5", pierce_expression: "0", bypass_armor: false, chain_multiplier: 0.5 },
  HealEffect:        { heal_expression: "max_health * 0.25" },
  BuffEffect:        { stat: 0, amount_expression: "5", duration: 3 },
  PowerBuffEffect:   { mode: 0, amount_expression: "5", duration: 3 },
  StatusEffect:      { stacks: 1, requires_hp_loss: false },
  BraceEffect:       { amount_expression: "defense * 0.5" },
  BolsterEffect:     { amount_expression: "5" },
  TempHpEffect:      { amount_expression: "20" },
  ManaRestoreEffect: { amount_expression: "25" },
};

const EFFECT_REQUIRED: Record<string, string[]> = {
  StatusEffect: ["status_data"],
  BolsterEffect: ["status_data"],
};

export const effectConfig: WizardConfig = {
  cls: "Effect",
  family: [
    { cls: "DamageEffect", hint: "Direct damage from an expression" },
    { cls: "HealEffect", hint: "Restore health" },
    { cls: "BuffEffect", hint: "Temporary stat buff/debuff" },
    { cls: "PowerBuffEffect", hint: "Buff outgoing damage (power / coefficient)" },
    { cls: "StatusEffect", hint: "Apply stacks of a StatusData (optionally only if the hit drew blood)" },
    { cls: "BurstDamageEffect", hint: "DoT that scales with remaining duration (status on_tick)" },
    { cls: "ChainDamageEffect", hint: "Hit + arc to adjacent enemies" },
    { cls: "BraceEffect", hint: "One-round armor bump (self)" },
    { cls: "BolsterEffect", hint: "Armor now + the same in next round's armor, via a status" },
    { cls: "TempHpEffect", hint: "Temporary HP that lasts until broken or combat ends (self)" },
    { cls: "ManaRestoreEffect", hint: "Restore mana, capped at max (self)" },
  ],
  gdDefaults: (cls) => EFFECT_DEFAULTS[cls] ?? {},
  steps: (cls, schema): WizardStep[] => [
    {
      id: "params",
      title: "Parameters",
      help: "Expressions are evaluated against the source's stats (power, coeff, scale, strength, …).",
      fields: authoredProps(cls, schema).map((p) => p.name),
      required: EFFECT_REQUIRED[cls] ?? [],
    },
  ],
};

// --- Riders ---

export const riderConfig: WizardConfig = {
  cls: "RiderData",
  family: [
    { cls: "StackBonusRider", label: "Stack bonus", hint: "+N status stacks — longer DoT" },
    { cls: "PotencyRider", label: "Potency", hint: "+N per-stack tick damage — harder DoT" },
    { cls: "InnateSpellRider", label: "Innate spell", hint: "Grants a spell" },
    { cls: "PowerRider", label: "Power", hint: "Grants a power (third action slot)" },
    { cls: "ArmorReflectRider", label: "Armor reflect", hint: "Reflects a share of armor-absorbed damage" },
    { cls: "StatusResistRider", label: "Status resist", hint: "Negates a status N times per fight" },
    { cls: "OffhandAttackRider", label: "Offhand attack", hint: "Grants an extra attack in the offhand row" },
    { cls: "MainhandAttackRider", label: "Mainhand attack", hint: "Grants an extra attack in the mainhand row" },
    { cls: "StatusStackRider", label: "Status stacks", hint: "+N stacks on every status the wearer applies" },
    { cls: "SpellPowerRider", label: "Spell power", hint: "+N flat damage on attack spells" },
    { cls: "ManaCapacityRider", label: "Mana capacity", hint: "+N × SPI to max MP" },
    { cls: "SpellAbsorbRider", label: "Spell absorb", hint: "Chance to absorb enemy spells into MP" },
    { cls: "DodgeDecayRider", label: "Dodge decay", hint: "Each dodge cuts the next dodge chance by less" },
    { cls: "DodgeProcRider", label: "Dodge proc", hint: "Applies an effect to the wearer on each dodge" },
    { cls: "AoeAttackProcRider", label: "AOE attack proc", hint: "Applies an effect to the wearer on each attack that hits all enemies" },
    { cls: "CritDamageRider", label: "Crit damage", hint: "+N to the crit damage multiplier" },
    { cls: "CritProcRider", label: "Crit proc", hint: "Each crit on an enemy applies one random effect from a pool" },
  ],
  nameField: "rider_name",
  gdDefaults: (cls) => ({
    rarity: 2, // RARE
    ...(cls === "StackBonusRider" || cls === "StatusStackRider" ? { bonus_stacks: 1 } : {}),
    ...(cls === "SpellPowerRider" ? { flat_power: 10 } : {}),
    ...(cls === "ManaCapacityRider" ? { spi_multiplier: 0.5 } : {}),
    ...(cls === "SpellAbsorbRider" ? { chance: 0.25 } : {}),
    ...(cls === "DodgeDecayRider" ? { decay: 0.33 } : {}),
    ...(cls === "CritDamageRider" ? { bonus: 0.5 } : {}),
    ...(cls === "PotencyRider" ? { potency_bonus: 1 } : {}),
    ...(cls === "ArmorReflectRider" ? { ratio: 0.25 } : {}),
    ...(cls === "StatusResistRider" ? { status_tag: "stun", charges_per_combat: 1 } : {}),
  }),
  steps: (cls) => [
    {
      id: "identity",
      title: "Identity",
      fields: ["rider_name", "description", "rarity"],
      required: ["rider_name", "description"],
    },
    {
      id: "effect",
      title: "Effect",
      fields: cls === "StackBonusRider" || cls === "StatusStackRider" ? ["bonus_stacks"]
        : cls === "SpellPowerRider" ? ["flat_power"]
        : cls === "ManaCapacityRider" ? ["spi_multiplier"]
        : cls === "SpellAbsorbRider" ? ["chance"]
        : cls === "DodgeDecayRider" ? ["decay"]
        : cls === "DodgeProcRider" || cls === "AoeAttackProcRider" ? ["effect"]
        : cls === "CritDamageRider" ? ["bonus"]
        : cls === "CritProcRider" ? ["effects"]
        : cls === "PotencyRider" ? ["potency_bonus"]
        : cls === "PowerRider" ? ["power"]
        : cls === "OffhandAttackRider" || cls === "MainhandAttackRider" ? ["attack"]
        : cls === "ArmorReflectRider" ? ["ratio"]
        : cls === "StatusResistRider" ? ["status_tag", "charges_per_combat"]
        : ["spell"],
      required: cls === "InnateSpellRider" ? ["spell"] : cls === "PowerRider" ? ["power"]
        : cls === "OffhandAttackRider" || cls === "MainhandAttackRider" ? ["attack"]
        : cls === "DodgeProcRider" || cls === "AoeAttackProcRider" ? ["effect"]
        : cls === "CritProcRider" ? ["effects"]
        : cls === "StatusResistRider" ? ["status_tag"] : [],
      validate: (d) => {
        if (cls === "InnateSpellRider" || cls === "PowerRider" || cls === "OffhandAttackRider" || cls === "MainhandAttackRider"
          || cls === "DodgeProcRider" || cls === "AoeAttackProcRider") return null;
        if (cls === "CritDamageRider") return Number(d.bonus ?? 0) > 0 ? null : "Bonus must be above 0";
        if (cls === "CritProcRider") {
          return Array.isArray(d.effects) && d.effects.length > 0 ? null : "Add at least one effect to the pool";
        }
        if (cls === "DodgeDecayRider") {
          const v = Number(d.decay ?? 0.5);
          return v >= 0 && v < 1 ? null : "Decay must be at least 0 and below 1";
        }
        if (cls === "ArmorReflectRider") return Number(d.ratio ?? 0) > 0 ? null : "Ratio must be above 0";
        if (cls === "StatusResistRider") return Number(d.charges_per_combat ?? 1) < 1 ? "Charges must be at least 1" : null;
        if (cls === "SpellPowerRider") return Number(d.flat_power ?? 0) > 0 ? null : "Spell power must be above 0";
        if (cls === "ManaCapacityRider") return Number(d.spi_multiplier ?? 0) > 0 ? null : "Multiplier must be above 0";
        if (cls === "SpellAbsorbRider") {
          const c = Number(d.chance ?? 0);
          return c > 0 && c <= 1 ? null : "Chance must be above 0 and at most 1";
        }
        const n = Number(d.bonus_stacks ?? d.potency_bonus ?? 1);
        return n < 1 ? "Bonus must be at least 1" : null;
      },
    },
  ],
};
