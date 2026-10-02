/**
 * Dedicated builder for an AttackChain: one AttackData slot per rarity tier
 * (Common → Legendary). The slot an attack sits in IS its rarity, so there is
 * no lineage id or next-tier pointer to keep in sync — authoring a chain is
 * just filling rows. Empty slots are allowed; the Trainer skips over them.
 * An empty row can create a fresh AttackData tier file in one click, named
 * after the chain (`<chain>_<rarity>.tres`) beside the other attacks.
 */
import { useState } from "react";
import type { GameSchema, PropDescriptor } from "../types/schema.js";
import { FieldRenderer } from "./FieldRenderer.js";
import { api } from "../api.js";

const ATTACK_DIR = "res://resources/attacks/";

// Mirrors Enums.RARITY_NAMES / RARITY_COLORS in scripts/enums.gd.
const TIERS = [
  { slot: "common",    label: "Common",    color: "#ffffff" },
  { slot: "uncommon",  label: "Uncommon",  color: "#4caf50" },
  { slot: "rare",      label: "Rare",      color: "#2196f3" },
  { slot: "epic",      label: "Epic",      color: "#9c27b0" },
  { slot: "legendary", label: "Legendary", color: "#ffb300" },
] as const;

type Ref = { __ref: string };

interface Props {
  resPath: string;
  data: Record<string, unknown>;
  updateField: (name: string, value: unknown) => void;
  schema: GameSchema;
  onNavigate?: (path: string) => void;
}

export function AttackChainBuilder({ resPath, data, updateField, schema, onNavigate }: Props) {
  const [status, setStatus] = useState<string>("");
  const [busy, setBusy] = useState(false);

  // The chain file's basename doubles as the stem for new tier files.
  const chainName = resPath.split("/").pop()?.replace(/\.tres$/, "") ?? "attack";

  function refPath(ref: unknown): string | null {
    return ref && typeof ref === "object" && "__ref" in (ref as object)
      ? (ref as Ref).__ref
      : null;
  }

  async function createTier(slot: string, label: string) {
    const path = `${ATTACK_DIR}${chainName}_${slot}.tres`;
    setBusy(true);
    setStatus(`Creating ${path.split("/").pop()}…`);
    try {
      await api.newResource(path, "AttackData");
      // Seed the new tier from the nearest filled tier below it so target mode,
      // cooldown and effects start from the attack being upgraded.
      const below = TIERS.slice(0, TIERS.findIndex((t) => t.slot === slot))
        .map((t) => refPath(data[t.slot]))
        .filter((p): p is string => !!p)
        .pop();
      const created = (await api.readResource(path)) as Record<string, unknown>;
      if (below) {
        const source = (await api.readResource(below)) as Record<string, unknown>;
        for (const [k, v] of Object.entries(source)) {
          if (k !== "_godot_meta") created[k] = v;
        }
        created.display_name = `${String(source.display_name ?? titleCase(chainName))} (${label})`;
      } else if (!created.display_name) {
        created.display_name = titleCase(chainName);
      }
      await api.writeResource(path, created);
      updateField(slot, { __ref: path });
      setStatus(`Created ${path.split("/").pop()}. Remember to Save the chain.`);
    } catch (e) {
      setStatus(`Create failed: ${String(e)}`);
    } finally {
      setBusy(false);
    }
  }

  const tierProp: PropDescriptor = { name: "tier", type: "Resource", resource_type: "AttackData" };

  return (
    <div style={styles.panel}>
      <div style={styles.title}>Tiers</div>

      {TIERS.map(({ slot, label, color }) => {
        const ref = data[slot] ?? null;
        const path = refPath(ref);
        return (
          <div key={slot} style={styles.tierRow}>
            <span style={{ ...styles.rarity, color }}>{label}</span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <FieldRenderer
                prop={tierProp}
                value={ref}
                onChange={(v) => updateField(slot, v)}
                schema={schema}
                onNavigate={onNavigate}
              />
            </div>
            {!path && (
              <button style={styles.createBtn} onClick={() => createTier(slot, label)} disabled={busy}>
                + new tier
              </button>
            )}
          </div>
        );
      })}

      {status && <div style={styles.status}>{status}</div>}
    </div>
  );
}

function titleCase(s: string): string {
  return s.replace(/(^|[_\s])(\w)/g, (_, sep, c) => (sep ? " " : "") + c.toUpperCase()).trim();
}

const styles = {
  panel: {
    border: "1px solid #3a3a52",
    borderRadius: 6,
    background: "#181824",
    padding: "10px 12px",
    marginBottom: 12,
  },
  title: { color: "#bbe", fontSize: 13, fontWeight: 600, marginBottom: 8 },
  tierRow: {
    display: "flex",
    alignItems: "center",
    gap: 8,
    padding: "5px 0",
    borderTop: "1px solid #262636",
  },
  rarity: { fontSize: 12, fontWeight: 600, width: 90, flexShrink: 0 },
  createBtn: {
    padding: "3px 8px",
    background: "#223322",
    border: "1px solid #345034",
    color: "#9c9",
    cursor: "pointer",
    borderRadius: 3,
    fontSize: 12,
    flexShrink: 0,
  },
  status: { color: "#9ab", fontSize: 11, marginTop: 8, fontStyle: "italic" as const },
} as const;
