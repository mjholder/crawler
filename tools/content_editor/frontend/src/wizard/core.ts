import type { GameSchema } from "../types/schema.js";
import { CONTENT_TYPES, isSubclassOf } from "../types/schema.js";
import { FIELD_VISIBILITY } from "../types/fieldVisibility.js";
import type { WizardConfig, WizardData, WizardStep } from "./types.js";
import { resolveByClass, resolveDyn } from "./types.js";
import { authoredProps } from "./autoConfig.js";

// --- Target location ---

// Classes that are almost always embedded as sub-resources rather than saved
// as their own file.  Their wizard skips the File step and returns an inline value.
export const INLINE_CLASSES = new Set(["ProcDef", "ConditionalModifier", "FloorSlot", "WeightedEntry"]);

// Default directories for classes that aren't a sidebar content type.  Checked
// by ancestry, so subclasses (e.g. HealEffect → Effect) inherit their base's dir.
const EXTRA_DIRS: Array<[string, string]> = [
  ["StatusData", "res://resources/effects/statuses/"],
  ["Effect", "res://resources/effects/"],
  ["RiderData", "res://resources/riders/"],
  ["SpellData", "res://resources/spells/"],
  ["PowerData", "res://resources/powers/"],
  ["TomeData", "res://resources/tomes/"],
  ["ConsumableData", "res://resources/equipment/consumables/"],
];

export function defaultDirFor(cls: string, schema: GameSchema): string {
  const exact = CONTENT_TYPES.find((t) => t.cls === cls && t.dir);
  if (exact) return exact.dir;
  for (const [base, dir] of EXTRA_DIRS) if (isSubclassOf(cls, base, schema)) return dir;
  for (const t of CONTENT_TYPES) if (t.dir && isSubclassOf(cls, t.cls, schema)) return t.dir;
  return "res://resources/";
}

export function slugify(name: string): string {
  return name
    .toLowerCase()
    .replace(/['’]/g, "")
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

// --- Step evaluation ---

export function activeSteps(steps: WizardStep[], d: WizardData): WizardStep[] {
  return steps.filter((s) => !s.when || s.when(d));
}

/** Fields on a step, minus any FIELD_VISIBILITY hides for the current draft. */
export function stepFields(step: WizardStep, cls: string, d: WizardData): string[] {
  const fields = resolveDyn(step.fields, d, []);
  const pred = FIELD_VISIBILITY[cls];
  return pred ? fields.filter((f) => pred(f, d)) : fields;
}

export function isFilled(v: unknown): boolean {
  if (v === null || v === undefined) return false;
  if (typeof v === "string") return v.trim() !== "";
  if (typeof v === "number") return !Number.isNaN(v);
  // Null entries are "+ Add" placeholders the author never filled; they're
  // dropped at write time, so only real entries count.
  if (Array.isArray(v)) return v.some((x) => x !== null && x !== undefined);
  if (typeof v === "object") {
    const o = v as Record<string, unknown>;
    if ("__sn" in o) return isFilled(o.__sn);
    if ("__ref" in o) return isFilled(o.__ref);
    if ("_godot_meta" in o) return true;
    return Object.keys(o).length > 0;
  }
  return true;
}

/** Returns the first blocking problem on a step, or null when Next may proceed. */
export function stepProblem(step: WizardStep, cls: string, d: WizardData): string | null {
  const visible = new Set(stepFields(step, cls, d));
  for (const f of resolveDyn(step.required, d, [])) {
    if (visible.has(f) && !isFilled(d[f])) return `${f} is required`;
  }
  return step.validate?.(d) ?? null;
}

// --- Write payload ---

function sameValue(a: unknown, b: unknown): boolean {
  return JSON.stringify(a) === JSON.stringify(b);
}

/**
 * Builds the field set that reaches disk: only fields shown on an active step
 * (so values from a branch the author backed out of are dropped), filtered by
 * FIELD_VISIBILITY, minus untouched GDScript defaults and empty values, then
 * passed through the config's own prune.
 */
export function buildPayload(
  config: WizardConfig,
  cls: string,
  d: WizardData,
  schema: GameSchema,
): WizardData {
  const allSteps = config.steps(cls, schema);
  const keep = new Set(activeSteps(allSteps, d).flatMap((s) => stepFields(s, cls, d)));
  // Seed values that no step exposes (e.g. a weapon's scene) are always written.
  const onAnyStep = new Set(allSteps.flatMap((s) => resolveDyn(s.fields, d, [])));
  for (const k of Object.keys(resolveByClass(config.seed, cls))) if (!onAnyStep.has(k)) keep.add(k);
  const known = new Set(authoredProps(cls, schema).map((p) => p.name));
  const defaults = resolveByClass(config.gdDefaults, cls);
  let out: WizardData = {};
  for (const [k, v] of Object.entries(d)) {
    if (!keep.has(k) || !known.has(k)) continue;
    if (k in defaults && sameValue(v, defaults[k])) continue;
    if (!isFilled(v)) continue;
    // Drop null placeholders left by "+ Add" in arrays.
    out[k] = Array.isArray(v) ? v.filter((x) => x !== null && x !== undefined) : v;
  }
  if (config.prune) out = config.prune(out);
  return out;
}

export function initialDraft(config: WizardConfig, cls: string): WizardData {
  return { ...resolveByClass(config.gdDefaults, cls), ...resolveByClass(config.seed, cls) };
}
