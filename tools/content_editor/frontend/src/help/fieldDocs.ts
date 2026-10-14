/**
 * Per-field help, parsed from the USER_GUIDE.md resource tables.
 *
 * The guide is the single source of truth: every field shown in a form should
 * have a row `| \`field\` | meaning | … |` in its class's section.  Field anchors
 * are a naming convention — `<sectionAnchor>/<field>`, e.g. `equipmentdata/price`
 * — so the markdown itself stays free of HTML anchors.
 *
 * Pure module (no Vite-only imports) so sidecar/scripts/check-guide.ts can reuse it.
 */
import type { GameSchema } from "../types/schema.js";

export function slugify(heading: string): string {
  // Explicit {#anchor} markers win over the generated slug.
  const explicit = heading.match(/\{#([a-z0-9-]+)\}/);
  if (explicit) return explicit[1];
  return heading
    .toLowerCase()
    .replace(/[^\w\s-]/g, "")
    .trim()
    .replace(/\s+/g, "-");
}

export interface FieldDocEntry {
  /** Meaning cell (markdown). */
  text: string;
  /** Section whose table actually holds the row (may be a subsection). */
  section: string;
}

/** sectionAnchor → field → entry.  Rows also roll up into ancestor sections. */
export type FieldDocIndex = Map<string, Map<string, FieldDocEntry>>;

const ROW_RE = /^\|\s*`(\w+)`[^|]*\|/;
// Header names that hold the human explanation, in preference order.
const MEANING_HEADERS = [/meaning/i, /what it/i, /effect on/i, /notes/i];

function splitCells(line: string): string[] {
  // `\|` stays inside a cell; drop the empty edges outside the outer pipes.
  return line.split(/(?<!\\)\|/).slice(1, -1).map((c) => c.trim().replace(/\\\|/g, "|"));
}

export function parseFieldDocs(raw: string): FieldDocIndex {
  const index: FieldDocIndex = new Map();
  // Heading stack of [level, anchor] so rows roll up into parent sections.
  const stack: Array<[number, string]> = [];
  let meaningCol = 1;
  const lines = raw.split("\n");

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const h = line.match(/^(#{2,4}) (.+)/);
    if (h) {
      const level = h[1].length;
      while (stack.length && stack[stack.length - 1][0] >= level) stack.pop();
      stack.push([level, slugify(h[2])]);
      continue;
    }
    if (!stack.length || !line.startsWith("|")) continue;

    // Header row (followed by the |---| separator): pick the meaning column.
    if (/^\|\s*-/.test(lines[i + 1] ?? "")) {
      const headers = splitCells(line);
      const hit = MEANING_HEADERS.map((re) => headers.findIndex((c) => re.test(c))).find((n) => n > 0);
      meaningCol = hit ?? 1;
      continue;
    }

    const m = line.match(ROW_RE);
    if (!m) continue;
    const text = splitCells(line)[meaningCol] ?? "";
    if (!text) continue;
    const own = stack[stack.length - 1][1];
    for (const [, anchor] of stack) {
      const fields = index.get(anchor) ?? new Map<string, FieldDocEntry>();
      index.set(anchor, fields);
      if (!fields.has(m[1])) fields.set(m[1], { text, section: own });
    }
  }
  return index;
}

/**
 * Guide section holding each class's field table, where it isn't simply the
 * lower-cased class name.
 */
export const FIELD_SECTION: Record<string, string> = {
  CombatEventData: "event-wrapper-types",
  BossEventData: "event-wrapper-types",
  SkillCheckEventData: "event-wrapper-types",
  RestEventData: "event-wrapper-types",
  DialogueEventData: "event-wrapper-types",
};

export function sectionForClass(cls: string): string {
  return FIELD_SECTION[cls] ?? cls.toLowerCase();
}

export interface FieldDoc {
  /** Meaning cell from the guide table (markdown). */
  text: string;
  /** Drawer anchor of the form `<section>/<field>`. */
  anchor: string;
}

/** Looks up a field's doc on `cls`, walking up the schema inheritance chain. */
export function lookupFieldDoc(
  index: FieldDocIndex,
  cls: string,
  field: string,
  schema: GameSchema | null
): FieldDoc | null {
  const seen = new Set<string>();
  let cur: string | undefined = cls;
  while (cur && !seen.has(cur)) {
    seen.add(cur);
    const entry = index.get(sectionForClass(cur))?.get(field);
    if (entry) return { text: entry.text, anchor: `${entry.section}/${field}` };
    cur = schema?.classes[cur]?.extends || undefined;
  }
  return null;
}

/** Splits a drawer anchor into its section and optional field. */
export function splitAnchor(anchor: string): { section: string; field: string | null } {
  const i = anchor.indexOf("/");
  if (i < 0) return { section: anchor, field: null };
  return { section: anchor.slice(0, i), field: anchor.slice(i + 1) };
}
