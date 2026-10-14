import type { GameSchema } from "../types/schema.js";

export type WizardData = Record<string, unknown>;

type Dyn<T> = T | ((d: WizardData) => T);

export interface WizardStep {
  id: string;
  title: string;
  /** Short guidance shown above the step's fields. */
  help?: string;
  /** Branch gate: the step is skipped (and its fields pruned) when false. */
  when?: (d: WizardData) => boolean;
  /** Props rendered on this step, in order. */
  fields: Dyn<string[]>;
  /** Subset of `fields` that must be filled before Next is enabled. */
  required?: Dyn<string[]>;
  /** Cross-field rule; a returned message blocks Next. */
  validate?: (d: WizardData) => string | null;
  /** Render a dedicated panel instead of generic field rows (fields still drive pruning/required). */
  custom?: "lineage";
}

export interface WizardConfig {
  /** Class to create, or the family base when `family` is set. */
  cls: string;
  /** Polymorphic family: a "Choose type" step picks one of these concrete classes first. */
  family?: Array<{ cls: string; label?: string; hint?: string }>;
  /**
   * Known GDScript defaults.  Seeded into the draft so branches and widgets
   * show real values, then stripped at write time if left unchanged — Godot
   * omits defaults from .tres files and so do we.
   */
  gdDefaults?: WizardData | ((cls: string) => WizardData);
  /** Non-default starting values that are written as-is (e.g. a weapon's scene). */
  seed?: WizardData | ((cls: string) => WizardData);
  /** Steps for the chosen class.  Receives the concrete class for families. */
  steps: (cls: string, schema: GameSchema) => WizardStep[];
  /** Field whose value seeds the filename slug. */
  nameField?: string;
  /** Final cleanup before writing (drop fields on inactive branches, etc.). */
  prune?: (d: WizardData) => WizardData;
}

/** Result handed back when a wizard finishes. */
export type WizardResult =
  | { kind: "file"; path: string; cls: string }
  | { kind: "inline"; value: WizardData };

export function resolveByClass(v: WizardData | ((cls: string) => WizardData) | undefined, cls: string): WizardData {
  if (!v) return {};
  return typeof v === "function" ? v(cls) : v;
}

export function resolveDyn<T>(v: Dyn<T> | undefined, d: WizardData, fallback: T): T {
  if (v === undefined) return fallback;
  return typeof v === "function" ? (v as (d: WizardData) => T)(d) : v;
}
