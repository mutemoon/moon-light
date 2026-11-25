import { and, desc, eq, inArray } from "drizzle-orm";
import { drizzle } from "drizzle-orm/d1";
import type { Leaderboard, Profile, Rank } from "@moon/proto/gen";
import { accounts, ratings } from "../db/schema.ts";
import { type Env, hubOf } from "../env.ts";
import { newStanding, rankOf, SEASON, type Standing } from "../rating/rating.ts";
import { DomainError } from "../shared/errors.ts";

const BOARD_KEY = `leaderboard:${SEASON}`;
const BOARD_SIZE = 100;
const BOARD_CACHE_SECONDS = 60;

export async function standingsOf(env: Env, ids: readonly string[]): Promise<Map<string, Standing>> {
  const rows = await drizzle(env.DB)
    .select()
    .from(ratings)
    .where(and(eq(ratings.season, SEASON), inArray(ratings.account_id, [...ids])));
  return new Map(rows.map((r) => [r.account_id, r]));
}

export async function rankFor(env: Env, id: string): Promise<Rank> {
  return rankOf((await standingsOf(env, [id])).get(id) ?? newStanding());
}

export async function profilesOf(env: Env, ids: readonly string[]): Promise<Profile[]> {
  if (ids.length === 0) return [];
  const rows = await drizzle(env.DB).select({ id: accounts.id, name: accounts.name }).from(accounts).where(inArray(accounts.id, [...ids]));
  const standings = await standingsOf(env, ids);
  const presences = await Promise.all(rows.map((r) => hubOf(env, r.id).presence()));
  return rows.map((r, i) => {
    const standing = standings.get(r.id);
    return { id: r.id, name: r.name, presence: presences[i] ?? "offline", rank: standing === undefined ? null : rankOf(standing) };
  });
}

export async function profileOf(env: Env, id: string): Promise<Profile> {
  const [profile] = await profilesOf(env, [id]);
  if (profile === undefined) throw new DomainError("not_found");
  return profile;
}

export async function leaderboard(env: Env): Promise<Leaderboard> {
  const cached = await env.CACHE.get<Leaderboard>(BOARD_KEY, "json");
  if (cached !== null) return cached;
  const rows = await drizzle(env.DB)
    .select({ id: accounts.id, name: accounts.name, points: ratings.points, wins: ratings.wins, losses: ratings.losses })
    .from(ratings)
    .innerJoin(accounts, eq(accounts.id, ratings.account_id))
    .where(eq(ratings.season, SEASON))
    .orderBy(desc(ratings.points))
    .limit(BOARD_SIZE);
  const board: Leaderboard = {
    season: SEASON,
    standings: rows.map((r, i) => ({ place: i + 1, profile: { id: r.id, name: r.name, presence: "offline", rank: rankOf(r) } })),
  };
  await env.CACHE.put(BOARD_KEY, JSON.stringify(board), { expirationTtl: BOARD_CACHE_SECONDS });
  return board;
}
