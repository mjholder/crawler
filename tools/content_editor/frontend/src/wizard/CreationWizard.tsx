import { useEffect, useMemo, useState } from "react";
import type { GameSchema, PropDescriptor } from "../types/schema.js";
import { isSubclassOf } from "../types/schema.js";
import { getFieldDirOverride } from "../types/fieldVisibility.js";
import { api } from "../api.js";
import { FieldRenderer, FormRow } from "../components/FieldRenderer.js";
import { LineageBuilder } from "../components/LineageBuilder.js";
import type { WizardData, WizardResult, WizardStep } from "./types.js";
import { resolveDyn } from "./types.js";
import { getWizardConfig } from "./configs/index.js";
import { authoredProps, guessNameField } from "./autoConfig.js";
import {
  INLINE_CLASSES, activeSteps, buildPayload, defaultDirFor, initialDraft,
  isFilled, slugify, stepFields, stepProblem,
} from "./core.js";

interface Props {
  requestedCls: string;
  schema: GameSchema;
  /** Overrides the class's default directory (sidebar content-type dir). */
  dir?: string;
  onFinish: (result: WizardResult) => void;
  onCancel: () => void;
}

type Page =
  | { id: "__type"; kind: "type"; title: string }
  | { id: string; kind: "step"; title: string; step: WizardStep }
  | { id: "__file"; kind: "file"; title: string }
  | { id: "__review"; kind: "review"; title: string };

export function CreationWizard({ requestedCls, schema, dir, onFinish, onCancel }: Props) {
  const config = useMemo(() => getWizardConfig(requestedCls, schema), [requestedCls, schema]);

  // Family candidates narrowed to what the requesting field accepts — a
  // DamageEffect-typed slot shouldn't offer HealEffect.
  const candidates = useMemo(
    () => (config.family ?? []).filter((f) => isSubclassOf(f.cls, requestedCls, schema)),
    [config, requestedCls, schema],
  );
  const needsTypePick = candidates.length > 1;

  const [cls, setCls] = useState<string | null>(
    needsTypePick ? null : (candidates[0]?.cls ?? requestedCls),
  );
  const [data, setData] = useState<WizardData>(() => (cls ? initialDraft(config, cls) : {}));
  const [pageId, setPageId] = useState<string>("");
  const [dirInput, setDirInput] = useState<string>(() => dir ?? defaultDirFor(cls ?? requestedCls, schema));
  const [filename, setFilename] = useState("");
  const [filenameTouched, setFilenameTouched] = useState(false);
  const [fileExists, setFileExists] = useState(false);
  const [lint, setLint] = useState<Array<{ path: string; message: string }>>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const inline = cls !== null && INLINE_CLASSES.has(cls);
  const nameField = config.nameField ?? (cls ? guessNameField(cls, schema) : undefined);
  const propByName = useMemo(
    () => new Map<string, PropDescriptor>(cls ? authoredProps(cls, schema).map((p) => [p.name, p]) : []),
    [cls, schema],
  );

  const steps = useMemo(() => (cls ? config.steps(cls, schema) : []), [config, cls, schema]);

  const pages: Page[] = [
    ...(needsTypePick ? [{ id: "__type", kind: "type", title: "Type" } as const] : []),
    ...activeSteps(steps, data).map((s) => ({ id: s.id, kind: "step", title: s.title, step: s }) as const),
    ...(inline ? [] : [{ id: "__file", kind: "file", title: "File" } as const]),
    { id: "__review", kind: "review", title: "Review" } as const,
  ];
  // A branch change can hide the page we were on; fall back to the first page.
  const idx = Math.max(0, pages.findIndex((p) => p.id === pageId));
  const page = pages[idx];

  // Filename follows the name field until the author edits it by hand.
  const derivedName = nameField ? slugify(String(data[nameField] ?? "")) : "";
  const effectiveFilename = filenameTouched ? filename : derivedName;
  const fullPath = `${dirInput.endsWith("/") ? dirInput : dirInput + "/"}${effectiveFilename}.tres`;

  useEffect(() => {
    if (page.kind !== "file" || !effectiveFilename) { setFileExists(false); return; }
    const t = setTimeout(() => {
      api.exists(fullPath).then(setFileExists).catch(() => setFileExists(false));
    }, 200);
    return () => clearTimeout(t);
  }, [page.kind, fullPath, effectiveFilename]);

  useEffect(() => {
    if (page.kind !== "review" || !cls) return;
    const meta = { class: cls, script: schema.classes[cls]?.script ?? "", inline: false, path: fullPath };
    api.lintData({ ...buildPayload(config, cls, data, schema), _godot_meta: meta })
      .then(setLint)
      .catch(() => setLint([]));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [page.kind]);

  function problemFor(p: Page): string | null {
    switch (p.kind) {
      case "type": return cls ? null : "Choose a type";
      case "step": return stepProblem(p.step, cls!, data);
      case "file":
        if (!effectiveFilename) return "Filename is required";
        if (!/^[a-z0-9_\-]+$/i.test(effectiveFilename)) return "Use letters, numbers, _ and - only";
        if (!dirInput.startsWith("res://")) return "Directory must start with res://";
        if (fileExists) return `${effectiveFilename}.tres already exists`;
        return null;
      case "review": return null;
    }
  }

  // Furthest page reachable: every page before it must be valid.
  let reachable = 0;
  while (reachable < pages.length - 1 && !problemFor(pages[reachable])) reachable++;

  const problem = problemFor(page);

  function go(i: number) {
    setError("");
    setPageId(pages[i].id);
  }

  function pickType(next: string) {
    if (next === cls) return;
    setCls(next);
    setData(initialDraft(config, next));
    if (!dir) setDirInput(defaultDirFor(next, schema));
  }

  function update(name: string, value: unknown) {
    setData((prev) => ({ ...prev, [name]: value }));
  }

  async function finish() {
    if (!cls) return;
    const payload = buildPayload(config, cls, data, schema);
    const script = schema.classes[cls]?.script ?? "";
    if (inline) {
      onFinish({ kind: "inline", value: { ...payload, _godot_meta: { class: cls, script, inline: true } } });
      return;
    }
    setBusy(true);
    setError("");
    try {
      await api.newResource(fullPath, cls, payload);
      onFinish({ kind: "file", path: fullPath, cls });
    } catch (e) {
      const msg = String(e);
      setError(msg.includes("409") ? `${effectiveFilename}.tres already exists — pick another name` : `Failed to create: ${msg}`);
      if (msg.includes("409")) setPageId("__file");
    } finally {
      setBusy(false);
    }
  }

  // --- Page bodies ---

  function renderField(name: string, required: boolean) {
    const prop = propByName.get(name);
    if (!prop || !cls) return null;
    return (
      <FormRow key={name} label={required ? `${name} *` : name} field={name} ownerClass={cls}>
        <FieldRenderer
          prop={prop}
          value={data[name]}
          onChange={(v) => update(name, v)}
          schema={schema}
          ownerClass={cls}
          dirOverride={getFieldDirOverride(cls, name)}
        />
      </FormRow>
    );
  }

  function renderBody() {
    switch (page.kind) {
      case "type":
        return (
          <div style={styles.typeGrid}>
            {candidates.map((f) => (
              <button
                key={f.cls}
                style={{ ...styles.typeCard, ...(cls === f.cls ? styles.typeCardActive : {}) }}
                onClick={() => pickType(f.cls)}
              >
                <div style={styles.typeCardTitle}>{f.label ?? f.cls}</div>
                {f.label && <div style={styles.typeCardCls}>{f.cls}</div>}
                {f.hint && <div style={styles.typeCardHint}>{f.hint}</div>}
              </button>
            ))}
          </div>
        );

      case "step": {
        const fields = stepFields(page.step, cls!, data);
        const required = new Set(resolveDyn(page.step.required, data, []));
        if (page.step.custom === "lineage") {
          return <LineageBuilder data={data} updateField={update} schema={schema} />;
        }
        return fields.map((f) => renderField(f, required.has(f)));
      }

      case "file":
        return (
          <>
            <FormRow label="directory">
              <input style={styles.input} value={dirInput} onChange={(e) => setDirInput(e.target.value)} />
            </FormRow>
            <FormRow label="filename *">
              <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                <input
                  style={styles.input}
                  value={effectiveFilename}
                  placeholder={nameField ? `derived from ${nameField}` : "file_name"}
                  onChange={(e) => { setFilename(e.target.value); setFilenameTouched(true); }}
                />
                <span style={{ color: "#666", fontSize: 12 }}>.tres</span>
                {filenameTouched && derivedName && (
                  <button style={styles.linkBtn} onClick={() => setFilenameTouched(false)}>
                    reset to {derivedName}
                  </button>
                )}
              </div>
            </FormRow>
            <div style={styles.pathPreview}>{fullPath}</div>
          </>
        );

      case "review":
        return (
          <>
            {lint.length > 0 && (
              <div style={styles.lintPanel}>
                {lint.map((l, i) => (
                  <div key={i}><span style={{ color: "#fa0", fontFamily: "monospace" }}>{l.path}</span> {l.message}</div>
                ))}
              </div>
            )}
            {activeSteps(steps, data).map((s) => (
              <div key={s.id} style={styles.reviewGroup}>
                <div style={styles.reviewTitle}>
                  {s.title}
                  <button style={styles.linkBtn} onClick={() => setPageId(s.id)}>edit</button>
                </div>
                {stepFields(s, cls!, data).map((f) => {
                  const filled = isFilled(data[f]);
                  return (
                    <div key={f} style={styles.reviewRow}>
                      <span style={styles.reviewKey}>{f}</span>
                      <span style={filled ? styles.reviewVal : styles.reviewSkipped}>
                        {filled ? summarize(data[f], propByName.get(f), schema) : "— skipped"}
                      </span>
                    </div>
                  );
                })}
              </div>
            ))}
            <div style={styles.pathPreview}>
              {inline ? `Embedded inline as ${cls}` : `Creates ${fullPath}`}
            </div>
          </>
        );
    }
  }

  const isLast = idx === pages.length - 1;

  return (
    <div style={styles.root}>
      <nav style={styles.rail}>
        <div style={styles.railTitle}>New {cls ?? requestedCls}</div>
        {pages.map((p, i) => (
          <button
            key={p.id}
            disabled={i > reachable}
            style={{
              ...styles.railItem,
              ...(i === idx ? styles.railItemActive : {}),
              ...(i > reachable ? styles.railItemLocked : {}),
            }}
            onClick={() => go(i)}
          >
            <span style={styles.railNum}>{i + 1}</span>
            {p.title}
          </button>
        ))}
      </nav>

      <section style={styles.main}>
        <div style={styles.header}>
          <div style={styles.title}>{page.title}</div>
          {page.kind === "step" && page.step.help && <div style={styles.help}>{page.step.help}</div>}
          {page.kind === "type" && <div style={styles.help}>Pick the concrete kind to create.</div>}
        </div>
        <div style={styles.body}>{renderBody()}</div>
        <div style={styles.footer}>
          <button style={styles.cancelBtn} onClick={onCancel}>Cancel</button>
          <span style={styles.problem}>{error || (page.kind !== "review" ? problem : "") || ""}</span>
          <button style={styles.navBtn} disabled={idx === 0} onClick={() => go(idx - 1)}>Back</button>
          {isLast ? (
            <button style={styles.primaryBtn} disabled={busy || reachable < idx} onClick={finish}>
              {busy ? "Creating…" : inline ? "Add" : "Create"}
            </button>
          ) : (
            <button style={styles.primaryBtn} disabled={!!problem} onClick={() => go(idx + 1)}>Next</button>
          )}
        </div>
      </section>
    </div>
  );
}

// --- Review formatting ---

function refName(path: string): string {
  return path.split("/").pop()?.replace(/\.tres$/, "") ?? path;
}

function summarize(v: unknown, prop: PropDescriptor | undefined, schema: GameSchema): string {
  if (typeof v === "boolean") return v ? "yes" : "no";
  if (typeof v === "number" && prop?.type === "enum") {
    const entries = prop.enum_ref ? schema.enums[prop.enum_ref] : prop.enum_values;
    const name = Object.entries(entries ?? {}).find(([, n]) => n === v)?.[0];
    return name ?? String(v);
  }
  if (Array.isArray(v)) return v.map((x) => summarize(x, undefined, schema)).join(", ");
  if (v && typeof v === "object") {
    const o = v as Record<string, unknown>;
    if ("__ref" in o) return refName(String(o.__ref));
    if ("__sn" in o) return String(o.__sn);
    if ("_godot_meta" in o) return `[inline ${(o._godot_meta as { class?: string }).class ?? ""}]`;
    return Object.entries(o).map(([k, x]) => `${k}: ${summarize(x, undefined, schema)}`).join(", ");
  }
  const s = String(v);
  return s.length > 120 ? s.slice(0, 117) + "…" : s;
}

const styles = {
  root: { flex: 1, display: "flex", overflow: "hidden", background: "#111", minHeight: 0 },
  rail: {
    width: 190, minWidth: 190, borderRight: "1px solid #2a2a2a", background: "#151515",
    padding: "10px 0", overflowY: "auto" as const,
  },
  railTitle: { padding: "4px 14px 10px", fontSize: 13, fontWeight: 600, color: "#ddd" },
  railItem: {
    display: "flex", alignItems: "center", gap: 8, width: "100%", padding: "6px 14px",
    background: "none", border: "none", color: "#999", cursor: "pointer", textAlign: "left" as const, fontSize: 12,
  },
  railItemActive: { background: "#2a2a4a", color: "#fff" },
  railItemLocked: { color: "#444", cursor: "default" },
  railNum: {
    display: "inline-block", width: 18, height: 18, lineHeight: "18px", borderRadius: 9,
    background: "#262626", textAlign: "center" as const, fontSize: 10, flexShrink: 0,
  },
  main: { flex: 1, display: "flex", flexDirection: "column" as const, minWidth: 0 },
  header: { padding: "12px 16px", borderBottom: "1px solid #2a2a2a", background: "#161616" },
  title: { fontSize: 15, fontWeight: 600, color: "#eee" },
  help: { fontSize: 12, color: "#888", marginTop: 4 },
  body: { flex: 1, overflowY: "auto" as const, padding: "8px 16px" },
  footer: {
    display: "flex", alignItems: "center", gap: 8, padding: "10px 16px",
    borderTop: "1px solid #2a2a2a", background: "#161616",
  },
  problem: { flex: 1, color: "#e98", fontSize: 12, textAlign: "right" as const },
  cancelBtn: {
    padding: "6px 14px", background: "none", border: "1px solid #533", color: "#c88",
    borderRadius: 4, cursor: "pointer", fontSize: 13,
  },
  navBtn: {
    padding: "6px 14px", background: "#222", border: "1px solid #444", color: "#ccc",
    borderRadius: 4, cursor: "pointer", fontSize: 13,
  },
  primaryBtn: {
    padding: "6px 18px", background: "#2a4a2a", border: "1px solid #3a6a3a", color: "#8f8",
    borderRadius: 4, cursor: "pointer", fontSize: 13,
  },
  linkBtn: {
    marginLeft: 8, background: "none", border: "none", color: "#7af", cursor: "pointer", fontSize: 11, padding: 0,
  },
  input: {
    background: "#222", color: "#eee", border: "1px solid #444", borderRadius: 3,
    padding: "3px 6px", fontSize: 13, width: "100%", fontFamily: "monospace",
  },
  pathPreview: { marginTop: 12, fontSize: 12, color: "#8a8", fontFamily: "monospace" },
  typeGrid: { display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))", gap: 10, paddingTop: 8 },
  typeCard: {
    textAlign: "left" as const, padding: "10px 12px", background: "#1a1a1a", border: "1px solid #333",
    borderRadius: 6, cursor: "pointer", color: "#ccc",
  },
  typeCardActive: { border: "1px solid #66a", background: "#22223a" },
  typeCardTitle: { fontSize: 13, fontWeight: 600, color: "#eee" },
  typeCardCls: { fontSize: 10, color: "#777", fontFamily: "monospace", marginTop: 2 },
  typeCardHint: { fontSize: 12, color: "#999", marginTop: 6 },
  reviewGroup: { marginBottom: 12 },
  reviewTitle: { fontSize: 12, fontWeight: 600, color: "#aab", padding: "6px 0 4px", borderBottom: "1px solid #2a2a2a" },
  reviewRow: { display: "flex", gap: 8, padding: "3px 0", fontSize: 12 },
  reviewKey: { width: 180, minWidth: 180, color: "#888", fontFamily: "monospace" },
  reviewVal: { color: "#ddd", wordBreak: "break-word" as const },
  reviewSkipped: { color: "#555", fontStyle: "italic" as const },
  lintPanel: {
    background: "#1a1000", border: "1px solid #443300", borderRadius: 4, padding: "6px 10px",
    marginBottom: 10, fontSize: 12, color: "#caa",
  },
} as const;
