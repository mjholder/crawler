import { createContext, useContext } from "react";

/**
 * Lets resource pickers deep inside FieldRenderer launch a nested creation
 * wizard without threading callbacks through every widget.  `onCreated`
 * receives the value to store in the field: `{ __ref }` for a saved file, or
 * an inline sub-resource object.
 */
export interface WizardLauncher {
  createNew: (resourceType: string, onCreated: (value: unknown) => void) => void;
}

export const WizardContext = createContext<WizardLauncher | null>(null);

export function useWizardLauncher(): WizardLauncher | null {
  return useContext(WizardContext);
}
