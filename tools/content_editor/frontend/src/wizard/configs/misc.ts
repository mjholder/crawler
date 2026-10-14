import type { WizardConfig } from "../types.js";

export const attackConfig: WizardConfig = {
  cls: "AttackData",
  nameField: "display_name",
  gdDefaults: { target_mode: 0, cooldown: 0, power_coefficient: 1.0, upgrade_scale: 2.0 },
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["display_name", "description"],
      required: ["display_name", "description"],
    },
    {
      id: "targeting",
      title: "Targeting & cooldown",
      fields: ["target_mode", "cooldown"],
    },
    {
      id: "effects",
      title: "Effects",
      help: "Most weapon hits reuse effects/power_damage.tres; the weapon supplies the numbers.",
      fields: ["effects"],
      required: ["effects"],
    },
    {
      id: "scaling",
      title: "Scaling",
      help: "power_coefficient multiplies the weapon's power (bound as `coeff`); upgrade_scale is how much each Trainer tier adds.",
      fields: ["power_coefficient", "upgrade_scale"],
    },
    { id: "presentation", title: "Icon & sound", fields: ["icon", "sound"] },
  ],
};

export const attackChainConfig: WizardConfig = {
  cls: "AttackChain",
  steps: () => [
    {
      id: "common",
      title: "Base attack",
      help: "The Common slot is the attack every weapon starts with.",
      fields: ["common"],
      required: ["common"],
    },
    {
      id: "upgrades",
      title: "Trainer upgrades",
      help: "Optional: the attack the town Trainer promotes this into at each rarity. Empty slots are skipped — training jumps to the next filled one.",
      fields: ["uncommon", "rare", "epic", "legendary"],
    },
  ],
};

export const blessingConfig: WizardConfig = {
  cls: "BlessingData",
  nameField: "display_name",
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["display_name", "description", "icon"],
      required: ["display_name", "description"],
    },
    { id: "stats", title: "Stat modifiers", fields: ["stat_modifiers"] },
    {
      id: "subscriptions",
      title: "Lifecycle subscriptions",
      help: "Effects that fire on game lifecycle signals.",
      fields: ["subscriptions"],
      validate: (d) => {
        const hasStats = Object.keys((d.stat_modifiers as object) ?? {}).length > 0;
        const hasSubs = Object.keys((d.subscriptions as object) ?? {}).length > 0;
        return hasStats || hasSubs ? null : "A blessing needs stat modifiers or at least one subscription";
      },
    },
  ],
};

export const backgroundConfig: WizardConfig = {
  cls: "BackgroundData",
  nameField: "display_name",
  gdDefaults: { starting_gold: 0, gold_reward_multiplier: 1.0, shop_buy_multiplier: 1.0, shop_sell_multiplier: 1.0 },
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["display_name", "description", "icon"],
      required: ["display_name", "description"],
    },
    { id: "stats", title: "Stat shift", fields: ["stat_modifiers"] },
    {
      id: "economy",
      title: "Economy",
      fields: ["starting_gold", "gold_reward_multiplier", "shop_buy_multiplier", "shop_sell_multiplier"],
    },
    { id: "passive", title: "Passive", help: "Optional BlessingData granted at start.", fields: ["passive"] },
  ],
};

export const patronSaintConfig: WizardConfig = {
  cls: "PatronSaintData",
  nameField: "display_name",
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["display_name", "description", "icon"],
      required: ["display_name", "description"],
    },
    {
      id: "lineage",
      title: "Lineage & tiers",
      help: "One BlessingData per act (3 tiers), all sharing the saint's lineage_id.",
      fields: ["lineage_id", "tiers"],
      custom: "lineage",
      required: ["lineage_id", "tiers"],
      validate: (d) => (Array.isArray(d.tiers) && d.tiers.length !== 3 ? "A patron saint has exactly 3 tiers" : null),
    },
  ],
};

export const playerClassConfig: WizardConfig = {
  cls: "PlayerClassData",
  nameField: "class_name_text",
  gdDefaults: {
    strength: 50.0, constitution: 50.0, agility: 50.0, spirit: 50.0, luck: 50.0,
    starting_consumable_slots: 2, starting_prep_slots: 2, mana_regen_per_turn: 0.0, mana_on_kill: 0.0,
  },
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["class_name_text", "description"],
      required: ["class_name_text", "description"],
    },
    { id: "stats", title: "Base stats", fields: ["strength", "constitution", "agility", "spirit", "luck"] },
    { id: "growth", title: "Growth rates", fields: ["growth_rates"] },
    {
      id: "equipment",
      title: "Starting equipment",
      fields: ["starting_equipped", "starting_rings", "starting_bag"],
    },
    {
      id: "consumables",
      title: "Consumables & blessings",
      fields: ["starting_consumable_slots", "starting_consumables", "starting_blessings"],
      validate: (d) => {
        const n = Array.isArray(d.starting_consumables) ? d.starting_consumables.length : 0;
        return n > Number(d.starting_consumable_slots ?? 2) ? "More starting consumables than slots" : null;
      },
    },
    {
      id: "magic",
      title: "Magic",
      fields: [
        "starting_prep_slots", "starting_learned_spells", "starting_prepared_spells",
        "starting_tomes", "mana_regen_per_turn", "mana_on_kill",
      ],
      validate: (d) => {
        const prepared = Array.isArray(d.starting_prepared_spells) ? d.starting_prepared_spells.length : 0;
        return prepared > Number(d.starting_prep_slots ?? 2) ? "More prepared spells than prep slots" : null;
      },
    },
  ],
};
