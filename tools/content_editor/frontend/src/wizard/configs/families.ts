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
  TempHpEffect:      { amount_expression: "20" },
};

const EFFECT_REQUIRED: Record<string, string[]> = {
  StatusEffect: ["status_data"],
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
    { cls: "TempHpEffect", hint: "Temporary HP that lasts until broken or combat ends (self)" },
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
  ],
  nameField: "rider_name",
  gdDefaults: (cls) => ({
    rarity: 2, // RARE
    ...(cls === "StackBonusRider" ? { bonus_stacks: 1 } : {}),
    ...(cls === "PotencyRider" ? { potency_bonus: 1 } : {}),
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
      fields: cls === "StackBonusRider" ? ["bonus_stacks"]
        : cls === "PotencyRider" ? ["potency_bonus"]
        : cls === "PowerRider" ? ["power"]
        : ["spell"],
      required: cls === "InnateSpellRider" ? ["spell"] : cls === "PowerRider" ? ["power"] : [],
      validate: (d) => {
        if (cls === "InnateSpellRider" || cls === "PowerRider") return null;
        const n = Number(d.bonus_stacks ?? d.potency_bonus ?? 1);
        return n < 1 ? "Bonus must be at least 1" : null;
      },
    },
  ],
};
