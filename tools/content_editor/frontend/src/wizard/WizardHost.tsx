import { useCallback, useMemo, useRef, useState } from "react";
import type { GameSchema } from "../types/schema.js";
import { CreationWizard } from "./CreationWizard.js";
import { WizardContext } from "./WizardContext.js";
import type { WizardResult } from "./types.js";

interface Frame {
  key: number;
  requestedCls: string;
  dir?: string;
  /** Child frames hand their result back to the field that launched them. */
  onCreated?: (value: unknown) => void;
}

interface Props {
  requestedCls: string;
  schema: GameSchema;
  dir?: string;
  onFinish: (result: WizardResult) => void;
  onCancel: () => void;
}

/**
 * Hosts a stack of creation wizards.  "+ new" in any picker pushes a child
 * frame; finishing it writes the child (or builds its inline value), pops, and
 * wires the result into the parent field.  Parent frames stay mounted (hidden)
 * so their in-progress draft survives the detour.
 */
export function WizardHost({ requestedCls, schema, dir, onFinish, onCancel }: Props) {
  const nextKey = useRef(1);
  const [stack, setStack] = useState<Frame[]>([{ key: 0, requestedCls, dir }]);
  // Files written by finished child frames — they stay on disk even if the
  // root wizard is later cancelled.
  const [createdChildren, setCreatedChildren] = useState<string[]>([]);

  const createNew = useCallback((resourceType: string, onCreated: (value: unknown) => void) => {
    setStack((s) => [...s, { key: nextKey.current++, requestedCls: resourceType, onCreated }]);
  }, []);
  const launcher = useMemo(() => ({ createNew }), [createNew]);

  function finishFrame(frame: Frame, result: WizardResult) {
    if (stack.length === 1) {
      onFinish(result);
      return;
    }
    if (result.kind === "file") {
      setCreatedChildren((c) => [...c, result.path]);
      frame.onCreated?.({ __ref: result.path });
    } else {
      frame.onCreated?.(result.value);
    }
    setStack((s) => s.slice(0, -1));
  }

  function cancelFrame() {
    if (stack.length > 1) {
      setStack((s) => s.slice(0, -1));
      return;
    }
    if (createdChildren.length > 0) {
      const ok = window.confirm(
        `Cancel creating ${requestedCls}?\n\nThese files were already created by nested wizards and will stay on disk:\n` +
          createdChildren.map((p) => `  ${p}`).join("\n"),
      );
      if (!ok) return;
    }
    onCancel();
  }

  return (
    <WizardContext.Provider value={launcher}>
      <div style={styles.root}>
        {stack.length > 1 && (
          <div style={styles.crumbs}>
            {stack.map((f, i) => (
              <span key={f.key}>
                {i > 0 && <span style={styles.sep}> › </span>}
                <span style={i === stack.length - 1 ? styles.crumbActive : styles.crumb}>New {f.requestedCls}</span>
              </span>
            ))}
          </div>
        )}
        {stack.map((f, i) => (
          <div key={f.key} style={{ ...styles.frame, display: i === stack.length - 1 ? "flex" : "none" }}>
            <CreationWizard
              requestedCls={f.requestedCls}
              schema={schema}
              dir={f.dir}
              onFinish={(r) => finishFrame(f, r)}
              onCancel={cancelFrame}
            />
          </div>
        ))}
      </div>
    </WizardContext.Provider>
  );
}

const styles = {
  root: { flex: 1, display: "flex", flexDirection: "column" as const, overflow: "hidden", minHeight: 0 },
  frame: { flex: 1, minHeight: 0, flexDirection: "column" as const },
  crumbs: { padding: "6px 16px", fontSize: 12, background: "#13131e", borderBottom: "1px solid #222233" },
  crumb: { color: "#6677aa" },
  crumbActive: { color: "#ccd", fontWeight: 600 },
  sep: { color: "#445" },
} as const;
