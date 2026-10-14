import type { GameSchema } from "../../types/schema.js";
import { isSubclassOf } from "../../types/schema.js";
import type { WizardConfig } from "../types.js";
import { autoConfig } from "../autoConfig.js";
import { weaponConfig, equipmentConfig } from "./equipment.js";
import { effectConfig, riderConfig } from "./families.js";
import {
  attackConfig, attackChainConfig, blessingConfig, backgroundConfig,
  patronSaintConfig, playerClassConfig,
} from "./misc.js";

const CONFIGS: WizardConfig[] = [
  weaponConfig, equipmentConfig, effectConfig, riderConfig,
  attackConfig, attackChainConfig, blessingConfig, backgroundConfig,
  patronSaintConfig, playerClassConfig,
];

const BY_CLASS = new Map(CONFIGS.map((c) => [c.cls, c]));

/**
 * Wizard config for a class: an exact hand-authored match, else a family whose
 * base the class descends from (e.g. HealEffect → Effect), else the schema-
 * derived fallback.  Family entries are filtered to classes the schema knows.
 */
export function getWizardConfig(cls: string, schema: GameSchema): WizardConfig {
  const exact = BY_CLASS.get(cls);
  const config = exact
    ?? CONFIGS.find((c) => c.family && isSubclassOf(cls, c.cls, schema))
    ?? autoConfig(cls);
  if (!config.family) return config;
  return { ...config, family: config.family.filter((f) => f.cls in schema.classes) };
}
