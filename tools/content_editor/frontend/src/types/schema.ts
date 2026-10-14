export interface PropDescriptor {
  name: string;
  type: string;
  enum_ref?: string;
  enum_values?: Record<string, number>;
  flag_values?: Record<string, number>;
  element_type?: string;
  key_type?: string;
  value_type?: string;
  resource_type?: string;
}

export interface ClassDescriptor {
  script: string;
  extends: string;
  properties: PropDescriptor[];
}

export interface GameSchema {
  classes: Record<string, ClassDescriptor>;
  enums: Record<string, Record<string, number>>;
  // Names of the lifecycle-bus signals declared on game.gd; drives the
  // subscriptions widget's signal dropdown.
  lifecycle_signals?: string[];
}

/** All properties for a class, parent props first (matches get_property_list). */
export function getAllProperties(
  className: string,
  schema: GameSchema
): PropDescriptor[] {
  const cls = schema.classes[className];
  if (!cls) return [];
  const parentProps = cls.extends ? getAllProperties(cls.extends, schema) : [];
  const ownNames = new Set(cls.properties.map((p) => p.name));
  return [
    ...parentProps.filter((p) => !ownNames.has(p.name)),
    ...cls.properties,
  ];
}

/** Returns the set of concrete subclass names for a given base class. */
export function getConcreteSubclasses(baseCls: string, schema: GameSchema): string[] {
  return Object.entries(schema.classes)
    .filter(([, desc]) => {
      let cur = desc.extends;
      while (cur) {
        if (cur === baseCls) return true;
        cur = schema.classes[cur]?.extends ?? "";
      }
      return false;
    })
    .map(([name]) => name);
}

/** True when `cls` is `base` or descends from it. */
export function isSubclassOf(cls: string, base: string, schema: GameSchema): boolean {
  let cur: string | undefined = cls;
  while (cur) {
    if (cur === base) return true;
    cur = schema.classes[cur]?.extends;
  }
  return false;
}

// Content types shown in the sidebar — each maps to a script_class and default new-file dir.
// Entries with isBuilder:true are custom views (no file list, no + button).
export const CONTENT_TYPES = [
  { label: "Weapons",      cls: "WeaponData",      dir: "res://resources/equipment/weapons/" },
  { label: "Armor & Rings",cls: "EquipmentData",   dir: "res://resources/equipment/armor/" },
  { label: "Tags",         cls: "TagData",          dir: "res://resources/tags/" },
  { label: "Riders",       cls: "RiderData",        dir: "res://resources/riders/" },
  { label: "Attacks",      cls: "AttackData",       dir: "res://resources/attacks/" },
  { label: "Attack Chains",cls: "AttackChain",      dir: "res://resources/attacks/chains/" },
  { label: "Enemy Patterns",cls: "EnemyPatternData", dir: "res://resources/enemy_patterns/" },
  { label: "Enemy Moves",  cls: "EnemyMoveData",    dir: "res://resources/enemy_moves/" },
  // Listed by DamageEffect, but "+" creates from the whole Effect family.
  { label: "Effects",      cls: "DamageEffect",     dir: "res://resources/effects/", createCls: "Effect" },
  { label: "Classes",      cls: "PlayerClassData",  dir: "res://resources/classes/" },
  { label: "Backgrounds",  cls: "BackgroundData",   dir: "res://resources/backgrounds/" },
  { label: "Patron Saints",cls: "PatronSaintData",  dir: "res://resources/patron_saints/" },
  { label: "Blessings",    cls: "BlessingData",     dir: "res://resources/blessings/" },
  { label: "Shops",        cls: "ShopData",         dir: "res://resources/shops/" },
  { label: "Dialogues",    cls: "DialogueData",     dir: "res://resources/dialogue/" },
  { label: "Combat Events",  cls: "CombatEventData",    dir: "res://resources/events/combat/" },
  { label: "Boss Events",    cls: "BossEventData",      dir: "res://resources/events/boss/" },
  { label: "Dialogue Events",cls: "DialogueEventData",  dir: "res://resources/events/dialogue/" },
  { label: "Skill Checks",   cls: "SkillCheckEventData",dir: "res://resources/events/skill_check/" },
  { label: "Rest Events",    cls: "RestEventData",      dir: "res://resources/events/rest/" },
  { label: "Dungeon Floors", cls: "DungeonFloorData",  dir: "res://resources/dungeon_floors/" },
  { label: "Floor Slots",    cls: "FloorSlotBuilder",  dir: "", isBuilder: true },
] as const;

export type ContentTypeCls = (typeof CONTENT_TYPES)[number]["cls"];

export const EVENT_TYPES = new Set([
  "CombatEventData",
  "BossEventData",
  "DialogueEventData",
  "SkillCheckEventData",
  "RestEventData",
]);

export const BUILDER_VIEWS = new Set<string>(["FloorSlotBuilder"]);
