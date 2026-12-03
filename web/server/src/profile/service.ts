import { and, desc, eq, inArray } from "drizzle-orm";
import type { Leaderboard, Profile, Rank } from "@moon/proto/gen";
import { accounts, ratings } from "../db/schema.ts";
import { type Env, hubOf } from "../env.ts";
import { newStanding, rankOf, SEASON, type Standing } from "../rating/rating.ts";
import { DomainError } from "../shared/errors.ts";

const BOARD_SIZE = 100;
const BOARD_CACHE_MS = 60_000;

export function standingsOf(env: Env, ids: readonly string[]): Map<string, Standing> {
  if (ids.length === 0) return new Map();
  const rows = env.db
    .select()
    .from(ratings)
    .where(and(eq(ratings.season, SEASON), inArray(ratings.account_id, [...ids])))
    .all();
  return new Map(rows.map((r) => [r.account_id, r]));
}

export function rankFor(env: Env, id: string): Rank {
  return rankOf(standingsOf(env, [id]).get(id) ?? newStanding());
}

export async function profilesOf(env: Env, ids: readonly string[]): Promise<Profile[]> {
  if (ids.length === 0) return [];
  const rows = env.db.select({ id: accounts.id, name: accounts.name }).from(accounts).where(inArray(accounts.id, [...ids])).all();
  const standings = standingsOf(env, ids);
  return rows.map((r) => {
    const standing = standings.get(r.id);
    return { id: r.id, name: r.name, presence: hubOf(env, r.id).presence(), rank: standing === undefined ? null : rankOf(standing) };
  });
}

export async function profileOf(env: Env, id: string): Promise<Profile> {
  const [profile] = await profilesOf(env, [id]);
  if (profile === undefined) throw new DomainError("not_found");
  return profile;
}

export function leaderboard(env: Env): Leaderboard {
  const cached = env.runtime.leaderboardCache;
  const now = Date.now();
  if (cached !== null && cached.expiresAt > now) return cached.board;
  const rows = env.db
    .select({ id: accounts.id, name: accounts.name, points: ratings.points, wins: ratings.wins, losses: ratings.losses })
    .from(ratings)
    .innerJoin(accounts, eq(accounts.id, ratings.account_id))
    .where(eq(ratings.season, SEASON))
    .orderBy(desc(ratings.points))
    .limit(BOARD_SIZE)
    .all();
  const board: Leaderboard = {
    season: SEASON,
    standings: rows.map((r, i) => ({ place: i + 1, profile: { id: r.id, name: r.name, presence: "offline", rank: rankOf(r) } })),
  };
  env.runtime.leaderboardCache = { board, expiresAt: now + BOARD_CACHE_MS };
  return board;
}
