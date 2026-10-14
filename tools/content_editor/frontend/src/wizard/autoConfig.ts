import type { GameSchema, PropDescriptor } from "../types/schema.js";
import { getAllProperties } from "../types/schema.js";
import type { WizardConfig, WizardStep } from "./types.js";

// Underscore-prefixed props (e.g. `_eval`) are runtime caches, not authored data.
export function authoredProps(cls: string, schema: GameSchema): PropDescriptor[] {
  return getAllProperties(cls, schema).filter((p) => !p.name.startsWith("_"));
}

const IDENTITY_RE = /(^|_)name(_text)?$|^description$/;
// Fields that hold a JSON sidecar path the custom editors manage themselves.
const MANAGED_FIELDS = new Set(["event_path", "dialogue_path", "node_positions_json"]);

/** First String prop that looks like a display name — drives the filename slug. */
export function guessNameField(cls: string, schema: GameSchema): string | undefined {
  return authoredProps(cls, schema).find(
    (p) => p.type === "String" && /(^|_)name(_text)?$/.test(p.name),
  )?.name;
}

/**
 * Schema-derived steps for classes without a hand-authored config:
 * Identity → Basics → References → Advanced.  Empty groups are dropped.
 */
export function autoSteps(cls: string, schema: GameSchema): WizardStep[] {
  const props = authoredProps(cls, schema).filter((p) => !MANAGED_FIELDS.has(p.name));
  const identity: string[] = [];
  const basics: string[] = [];
  const refs: string[] = [];
  const advanced: string[] = [];
  for (const p of props) {
    if (IDENTITY_RE.test(p.name)) identity.push(p.name);
    else if (["bool", "int", "float", "enum", "flags", "String", "StringName"].includes(p.type)) basics.push(p.name);
    else if (p.type === "Resource" || p.type === "Array") refs.push(p.name);
    else advanced.push(p.name);
  }
  const nameField = guessNameField(cls, schema);
  const steps: WizardStep[] = [];
  if (identity.length) steps.push({ id: "identity", title: "Identity", fields: identity, required: nameField ? [nameField] : [] });
  if (basics.length) steps.push({ id: "basics", title: "Basics", fields: basics });
  if (refs.length) steps.push({ id: "refs", title: "References", fields: refs });
  if (advanced.length) steps.push({ id: "advanced", title: "Advanced", fields: advanced });
  return steps;
}

export function autoConfig(cls: string): WizardConfig {
  return { cls, steps: autoSteps };
}
