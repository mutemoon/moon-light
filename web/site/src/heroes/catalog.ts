import type { HeroKind } from "@moon/proto/gen";
import { type Hero, heroes } from "../game.ts";

export type RoleCategory = "全部" | "战士" | "法师" | "刺客" | "射手" | "坦克" | "辅助";

export const ROLE_CATEGORIES: readonly RoleCategory[] = [
  "全部",
  "战士",
  "法师",
  "刺客",
  "射手",
  "坦克",
  "辅助",
];

export interface HeroEntry {
  id: HeroKind;
  index: number;
  hero: Hero;
  categories: readonly RoleCategory[];
}

function classifyRole(role: string): RoleCategory[] {
  const cats: RoleCategory[] = ["全部"];
  if (/战士|斗士|重装|决斗/.test(role)) cats.push("战士");
  if (/法师|魔法|法刺/.test(role)) cats.push("法师");
  if (/刺客|刺杀|法刺/.test(role)) cats.push("刺客");
  if (/射手|炮手/.test(role)) cats.push("射手");
  if (/坦克|承伤|守护者|先手/.test(role)) cats.push("坦克");
  if (/辅助|守护/.test(role)) cats.push("辅助");
  if (cats.length === 1) cats.push("战士");
  return cats;
}

const ENTRIES = Object.entries(heroes) as [HeroKind, Hero][];

export const HERO_LIST: readonly HeroEntry[] = ENTRIES.map(([id, hero], index) => ({
  id,
  index,
  hero,
  categories: classifyRole(hero.role),
}));

export const CORE_HEROES: readonly HeroEntry[] = HERO_LIST.slice(0, 11);

const HERO_MAP = new Map<HeroKind, HeroEntry>(HERO_LIST.map((entry) => [entry.id, entry]));

export function heroById(id: HeroKind): HeroEntry | undefined {
  return HERO_MAP.get(id);
}

export function isHeroKind(value: string): value is HeroKind {
  return Object.hasOwn(heroes, value);
}
