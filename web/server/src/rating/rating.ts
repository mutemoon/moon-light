import type { Rank, Tier } from "@moon/proto/gen";

export const SEASON = 1;
export const START_POINTS = 1500;
const PLACEMENTS = 5;
const K_PLACEMENT = 48;
const K_SETTLED = 24;
const DIVISIONS = 4;
const DIVISION_POINTS = 50;

const FLOORS: readonly (readonly [Tier, number])[] = [
  ["challenger", 2700],
  ["grandmaster", 2500],
  ["master", 2300],
  ["diamond", 2100],
  ["emerald", 1900],
  ["platinum", 1700],
  ["gold", 1500],
  ["silver", 1300],
  ["bronze", 1100],
  ["iron", 0],
];

export interface Standing {
  points: number;
  wins: number;
  losses: number;
}

export const newStanding = (): Standing => ({ points: START_POINTS, wins: 0, losses: 0 });

export function rankOf(s: Standing): Rank {
  const [tier, floor] = FLOORS.find(([, low]) => s.points >= low) ?? ["iron", 0];
  const base = tier === "iron" ? 900 : floor;
  const step = Math.min(DIVISIONS - 1, Math.max(0, Math.floor((s.points - base) / DIVISION_POINTS)));
  const apex = tier === "master" || tier === "grandmaster" || tier === "challenger";
  const division = apex ? 1 : DIVISIONS - step;
  return { tier, division, points: s.points, wins: s.wins, losses: s.losses, placements_left: Math.max(0, PLACEMENTS - s.wins - s.losses) };
}

const average = (team: readonly Standing[]) => team.reduce((sum, s) => sum + s.points, 0) / team.length;

export function pointsDelta(me: Standing, mine: readonly Standing[], theirs: readonly Standing[], won: boolean): number {
  const expected = 1 / (1 + 10 ** ((average(theirs) - average(mine)) / 400));
  const k = me.wins + me.losses < PLACEMENTS ? K_PLACEMENT : K_SETTLED;
  const delta = Math.round(k * ((won ? 1 : 0) - expected));
  return won ? Math.max(1, delta) : 0 - Math.min(me.points, Math.max(1, -delta));
}

export interface Ticket {
  account: string;
  points: number;
  since: number;
}

const WINDOW_START = 200;
const WINDOW_PER_SECOND = 10;

export function pickGroup(tickets: readonly Ticket[], size: number, now: number): Ticket[] | null {
  const sorted = [...tickets].sort((a, b) => a.points - b.points || a.since - b.since);
  let best: Ticket[] | null = null;
  let bestSpread = Number.POSITIVE_INFINITY;
  for (let i = 0; i + size <= sorted.length; i++) {
    const group = sorted.slice(i, i + size);
    const points = group.map((t) => t.points);
    const spread = Math.max(...points) - Math.min(...points);
    const waited = (now - Math.min(...group.map((t) => t.since))) / 1000;
    if (spread <= WINDOW_START + WINDOW_PER_SECOND * waited && spread < bestSpread) {
      best = group;
      bestSpread = spread;
    }
  }
  return best;
}

export function splitTeams(group: readonly Ticket[]): [Ticket[], Ticket[]] {
  const half = group.length / 2;
  const total = group.reduce((sum, t) => sum + t.points, 0);
  let best = 0;
  let bestGap = Number.POSITIVE_INFINITY;
  for (let mask = 0; mask < 1 << group.length; mask++) {
    const picked = group.filter((_, i) => mask & (1 << i));
    if (picked.length !== half) continue;
    const gap = Math.abs(total - 2 * picked.reduce((sum, t) => sum + t.points, 0));
    if (gap < bestGap) {
      best = mask;
      bestGap = gap;
    }
  }
  return [group.filter((_, i) => best & (1 << i)), group.filter((_, i) => !(best & (1 << i)))];
}
