import { useMemo, useRef, useState } from "react";
import { createPortal } from "react-dom";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import { fieldDocIndex } from "../help/sections.js";
import { lookupFieldDoc, sectionForClass } from "../help/fieldDocs.js";
import { useHelp } from "../help/HelpContext.js";

interface Props {
  /** Schema class owning the field (inherited docs are found via `extends`)… */
  cls?: string;
  /** …or a guide section to read directly (JSON-backed event forms). */
  section?: string;
  field: string;
  /** Overrides the click target (default: the field's own guide row). */
  helpAnchor?: string;
}

/**
 * `?` badge next to a field label.  Hover/focus shows the field's meaning from
 * USER_GUIDE.md; click opens the help drawer at that row.
 */
export function FieldHelp({ cls, section, field, helpAnchor }: Props) {
  const help = useHelp();
  const btnRef = useRef<HTMLButtonElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; above: boolean } | null>(null);

  const doc = useMemo(() => {
    if (cls) return lookupFieldDoc(fieldDocIndex, cls, field, help?.schema ?? null);
    const entry = section ? fieldDocIndex.get(section)?.get(field) : undefined;
    return entry ? { text: entry.text, anchor: `${entry.section}/${field}` } : null;
  }, [cls, section, field, help?.schema]);

  if (!doc) {
    // Gaps are visible while developing; `make guide-check` catches them too.
    if (!import.meta.env.DEV) return null;
    return (
      <span
        style={{ ...s.badge, ...s.missing }}
        title={`Undocumented — add a \`${field}\` row to USER_GUIDE.md › ${section ?? sectionForClass(cls ?? "")}`}
      >
        ?
      </span>
    );
  }

  function show() {
    const r = btnRef.current?.getBoundingClientRect();
    if (!r) return;
    // Flip above the badge when there isn't room below.
    const above = r.bottom + 160 > window.innerHeight;
    const left = Math.max(8, Math.min(r.left - 8, window.innerWidth - POPOVER_WIDTH - 8));
    setPos({ left, top: above ? r.top - 6 : r.bottom + 6, above });
  }

  const target = helpAnchor ?? doc.anchor;

  return (
    <>
      <button
        ref={btnRef}
        type="button"
        style={s.badge}
        aria-label={`Help for ${field}`}
        onMouseEnter={show}
        onMouseLeave={() => setPos(null)}
        onFocus={show}
        onBlur={() => setPos(null)}
        onClick={(e) => {
          e.preventDefault();
          setPos(null);
          help?.openHelp(target);
        }}
      >
        ?
      </button>
      {pos &&
        createPortal(
          <div
            style={{
              ...s.popover,
              left: pos.left,
              top: pos.top,
              transform: pos.above ? "translateY(-100%)" : undefined,
            }}
            className="field-help-popover"
          >
            <style>{popoverCss}</style>
            <ReactMarkdown remarkPlugins={[remarkGfm]}>{doc.text}</ReactMarkdown>
            {help && <div style={s.footer}>Click ? for the full reference</div>}
          </div>,
          document.body
        )}
    </>
  );
}

const POPOVER_WIDTH = 320;

const s = {
  badge: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    width: 14,
    height: 14,
    marginLeft: 5,
    padding: 0,
    borderRadius: "50%",
    border: "1px solid #4a5a7a",
    background: "#1a2030",
    color: "#7af",
    fontSize: 9,
    fontWeight: 700,
    fontFamily: "system-ui, sans-serif",
    lineHeight: 1,
    cursor: "help",
    verticalAlign: "middle",
  },
  missing: {
    borderStyle: "dashed",
    borderColor: "#444",
    background: "none",
    color: "#555",
  },
  popover: {
    position: "fixed",
    zIndex: 2000,
    width: POPOVER_WIDTH,
    padding: "8px 10px",
    background: "#1b1b28",
    border: "1px solid #3a3a55",
    borderRadius: 4,
    boxShadow: "0 4px 16px rgba(0,0,0,0.5)",
    color: "#ccc",
    fontSize: 12,
    lineHeight: 1.45,
    fontFamily: "system-ui, sans-serif",
    pointerEvents: "none",
  },
  footer: {
    marginTop: 6,
    color: "#667",
    fontSize: 10,
  },
} as const satisfies Record<string, React.CSSProperties>;

const popoverCss = `
  .field-help-popover p { margin: 0; }
  .field-help-popover code {
    background: #262636;
    border-radius: 3px;
    padding: 0 3px;
    font-size: 11px;
    color: #c9c;
  }
  .field-help-popover a { color: #7af; text-decoration: none; }
`;
