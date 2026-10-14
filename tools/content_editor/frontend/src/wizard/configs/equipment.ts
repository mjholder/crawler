import type { WizardConfig, WizardData, WizardStep } from "../types.js";

const SLOT_WEAPON = 0;
const SLOT_OFFHAND = 6;
const HAND_MAINHAND_ONLY = 0;
const HAND_OFFHAND_ONLY = 1;
const HAND_EITHER = 2;

const EQUIPMENT_DEFAULTS: WizardData = {
  slot: SLOT_WEAPON,
  is_ring: false,
  price: 0,
  base_rarity: 0,
  grants_casting: false,
  spell_cost_multiplier: 1.0,
  bonus_prep_slots: 0,
  bonus_mana_regen: 0.0,
};

const visualsStep: WizardStep = {
  id: "visuals",
  title: "Visuals & sound",
  help: "Sprites and SFX. Leave blank to fill in later.",
  fields: ["sprite_frames", "paper_doll_front", "paper_doll_back", "equip_sfx", "unequip_sfx"],
};

const economyStep: WizardStep = {
  id: "economy",
  title: "Economy & rarity",
  fields: ["price", "base_rarity", "default_tags", "default_riders"],
};

const castingStep: WizardStep = {
  id: "casting",
  title: "Casting",
  help: "Only needed if this item turns on spellcasting.",
  fields: (d) => d.grants_casting
    ? ["grants_casting", "spell_cost_multiplier", "bonus_prep_slots", "bonus_mana_regen", "affinity_tags"]
    : ["grants_casting"],
};

const effectsStep: WizardStep = {
  id: "effects",
  title: "Effects & procs",
  fields: ["stat_modifiers", "on_equip_effects", "on_unequip_effects", "proc_effects", "conditional_modifiers"],
};

// --- Weapons ---

// Weapon slot is derived from hand_restriction at equip time (see
// inventory_panel.gd `_target_slot_for`), so the wizard never asks for `slot`;
// a two-hander locks the offhand, so it can only be MAINHAND_ONLY.
export const weaponConfig: WizardConfig = {
  cls: "WeaponData",
  nameField: "item_name",
  gdDefaults: {
    ...EQUIPMENT_DEFAULTS,
    is_two_handed: false,
    hand_restriction: HAND_MAINHAND_ONLY,
    power: 0.0,
    scaling: 0.0,
    scaling_stat: 0,
  },
  seed: { scene: { __ref: "res://scenes/weapon.tscn" } },
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["item_name", "description"],
      required: ["item_name", "description"],
    },
    {
      id: "handling",
      title: "Handedness",
      help: "Two-handed weapons always take the mainhand and lock the offhand.",
      fields: (d) => d.is_two_handed ? ["is_two_handed"] : ["is_two_handed", "hand_restriction"],
    },
    {
      id: "damage",
      title: "Damage",
      help: "Smithing moves power; rarity moves scaling. Attacks read both via their effect expressions.",
      fields: ["power", "scaling", "scaling_stat"],
      validate: (d) => (Number(d.power) || 0) <= 0 && (Number(d.scaling) || 0) <= 0
        ? "Set power and/or scaling above 0 — otherwise every attack deals nothing"
        : null,
    },
    {
      id: "attacks",
      title: "Attacks",
      help: "Each entry is an AttackChain (one AttackData per rarity tier).",
      fields: ["attacks"],
      required: ["attacks"],
    },
    {
      id: "as_offhand",
      title: "Offhand moveset",
      help: "Used when this weapon sits in the offhand. Empty falls back to the normal attacks.",
      when: (d) => !d.is_two_handed && d.hand_restriction !== HAND_MAINHAND_ONLY,
      fields: ["as_offhand_attacks"],
    },
    {
      id: "locked_offhand",
      title: "Locked offhand",
      help: "Actions the locked offhand gets while this two-hander is in the mainhand. Empty means the offhand is idle.",
      when: (d) => d.is_two_handed === true,
      fields: ["locked_offhand_attacks"],
    },
    { ...visualsStep, fields: [...(visualsStep.fields as string[]), "attack_sfx"] },
    economyStep,
    { ...effectsStep, fields: [...(effectsStep.fields as string[]), "innate_spells"] },
    castingStep,
  ],
  prune: (d) => {
    const out = { ...d };
    if (out.is_two_handed) delete out.hand_restriction;
    // Keep the authored slot consistent with how the weapon actually equips.
    if (out.hand_restriction === HAND_OFFHAND_ONLY) out.slot = SLOT_OFFHAND;
    return out;
  },
};

// --- Armor, rings, offhand pieces ---

export const equipmentConfig: WizardConfig = {
  cls: "EquipmentData",
  nameField: "item_name",
  gdDefaults: EQUIPMENT_DEFAULTS,
  seed: { slot: 4 }, // TORSO — the GDScript default (WEAPON) is invalid for non-weapons
  steps: () => [
    {
      id: "identity",
      title: "Identity",
      fields: ["item_name", "description"],
      required: ["item_name", "description"],
    },
    {
      id: "kind",
      title: "Kind",
      help: "Rings go in ring slots and ignore the body slot.",
      fields: (d) => d.is_ring ? ["is_ring"] : ["is_ring", "slot"],
      validate: (d) => !d.is_ring && d.slot === SLOT_WEAPON
        ? "Weapons are authored as WeaponData — pick a body slot or Offhand"
        : null,
    },
    {
      id: "stats",
      title: "Stats",
      fields: ["stat_modifiers"],
    },
    {
      id: "attacks",
      title: "Offhand actions",
      help: "Actions this offhand piece adds (e.g. a shield bash or brace).",
      when: (d) => !d.is_ring && d.slot === SLOT_OFFHAND,
      fields: ["attacks"],
    },
    { ...effectsStep, fields: ["on_equip_effects", "on_unequip_effects", "proc_effects", "conditional_modifiers"] },
    {
      ...visualsStep,
      // Rings have no paper-doll layers.
      fields: (d) => d.is_ring
        ? ["sprite_frames", "equip_sfx", "unequip_sfx"]
        : (visualsStep.fields as string[]),
    },
    economyStep,
    castingStep,
  ],
  prune: (d) => {
    const out = { ...d };
    if (out.is_ring) delete out.slot;
    return out;
  },
};
