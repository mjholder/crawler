import { createContext, useContext } from "react";
import type { GameSchema } from "../types/schema.js";

/**
 * Lets field-help badges anywhere in the tree open the help drawer and resolve
 * inherited field docs without threading `onHelp` / `schema` through every widget.
 */
export interface HelpApi {
  openHelp: (anchor: string) => void;
  schema: GameSchema | null;
}

export const HelpContext = createContext<HelpApi | null>(null);

export function useHelp(): HelpApi | null {
  return useContext(HelpContext);
}
