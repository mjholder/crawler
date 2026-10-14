/**
 * Guide coverage check: every schema field must have a row in its class's
 * USER_GUIDE.md table (directly or via an ancestor class).  Those rows drive
 * the editor's field tooltips, so a missing row means a field with no help.
 *
 * Usage:  npm run check-guide --workspace=sidecar
 */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { parseFieldDocs, lookupFieldDoc, sectionForClass } from "../../frontend/src/help/fieldDocs.js";
import { getAllProperties, type GameSchema } from "../src/schema.js";

const CE_DIR = join(import.meta.dirname, "..", "..");
const schema = JSON.parse(readFileSync(join(CE_DIR, "schema.json"), "utf8")) as GameSchema;
const index = parseFieldDocs(readFileSync(join(CE_DIR, "docs/USER_GUIDE.md"), "utf8"));

// Classes with no form of their own (pure bases / abstract).
const SKIP_CLASSES = new Set(["Effect"]);

let missing = 0;
for (const cls of Object.keys(schema.classes).sort()) {
  if (SKIP_CLASSES.has(cls)) continue;
  const gaps = getAllProperties(cls, schema)
    .map((p) => p.name)
    // `_`-prefixed props are script internals that leak into the schema (e.g. `_eval`).
    .filter((f) => !f.startsWith("_"))
    .filter((f) => !lookupFieldDoc(index, cls, f, schema));
  if (gaps.length === 0) continue;
  missing += gaps.length;
  const hasSection = index.has(sectionForClass(cls));
  console.log(`${cls}${hasSection ? "" : `  (no "${sectionForClass(cls)}" section)`}`);
  for (const f of gaps) console.log(`  - ${f}`);
}

// Stale rows: a class section documents a field no class mapped to it has
// (renamed or removed export).  Only rows owned by that exact section count.
const fieldsBySection = new Map<string, Set<string>>();
for (const cls of Object.keys(schema.classes)) {
  const section = sectionForClass(cls);
  const names = fieldsBySection.get(section) ?? new Set<string>();
  for (const p of getAllProperties(cls, schema)) names.add(p.name);
  fieldsBySection.set(section, names);
}
let stale = 0;
for (const [section, known] of fieldsBySection) {
  const rows = [...(index.get(section) ?? new Map()).entries()]
    .filter(([f, e]) => e.section === section && !known.has(f));
  if (rows.length === 0) continue;
  stale += rows.length;
  console.log(`#${section}  (documents fields the class doesn't have)`);
  for (const [f] of rows) console.log(`  ~ ${f}`);
}

if (missing > 0 || stale > 0) {
  console.error(`\n${missing} field(s) missing, ${stale} stale row(s) in docs/USER_GUIDE.md`);
  process.exit(1);
}
console.log("Guide covers every schema field.");
