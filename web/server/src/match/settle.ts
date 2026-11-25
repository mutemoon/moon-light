import { and, desc, eq, inArray, sql } from "drizzle-orm";
import { drizzle } from "drizzle-orm/d1";
import type { HeroKind, Match, MatchReport, Profile } from "@moon/proto/gen";
import { schemas } from "@moon/proto/gen";
import { check } from "@moon/proto/runtime";
import { accounts, matches, matchPlayers, type MatchPlayerRow, type MatchRow, ratingEvents, ratings } from "../db/schema.ts";
import { type Env, hubOf } from "../env.ts";
import { standingsOf } from "../profile/service.ts";
import { newStanding, pointsDelta, SEASON } from "../rating/rating.ts";
import { uuidv7 } from "../shared/ids.ts";

const TEAM_SIZE = 5;
const HISTORY = 50;

const teamOf = (seat: number) => Math.floor(seat / TEAM_SIZE);

function isHero(hero: string): hero is HeroKind {
  const schema = schemas["HeroKind"];
  return schema !== undefined && check(schema, hero) === null;
}

function heroOf(hero: string): HeroKind {
  if (!isHero(hero)) throw new Error(`unknown hero ${hero}`);
  return hero;
}

async function view(env: Env, rows: readonly MatchRow[]): Promise<Match[]> {
  if (rows.length === 0) return [];
  const players = await drizzle(env.DB)
    .select({ player: matchPlayers, name: accounts.name })
    .from(matchPlayers)
    .innerJoin(accounts, eq(accounts.id, matchPlayers.account_id))
    .where(inArray(matchPlayers.match_id, rows.map((m) => m.id)));
  const result = ({ player, name }: { player: MatchPlayerRow; name: string }) => {
    const profile: Profile = { id: player.account_id, name, presence: "offline", rank: null };
    const { kills, deaths, assists, cs, points_delta } = player;
    return { profile, team: teamOf(player.seat), hero: heroOf(player.hero), kills, deaths, assists, cs, points_delta };
  };
  return rows.map((m) => ({
    id: m.id,
    mode: m.mode,
    state: m.state,
    started_at: m.created_at,
    duration_s: m.duration_s,
    winner: m.winner,
    players: players.filter((p) => p.player.match_id === m.id).map(result),
  }));
}

export async function history(env: Env, account: string): Promise<Match[]> {
  const db = drizzle(env.DB);
  const mine = db.select({ id: matchPlayers.match_id }).from(matchPlayers).where(eq(matchPlayers.account_id, account));
  return view(env, await db.select().from(matches).where(inArray(matches.id, mine)).orderBy(desc(matches.id)).limit(HISTORY));
}

async function announce(env: Env, id: string): Promise<void> {
  const [match] = await view(env, await drizzle(env.DB).select().from(matches).where(eq(matches.id, id)));
  if (match === undefined) return;
  await Promise.all(match.players.map((p) => hubOf(env, p.profile.id).matchOver(match)));
}

export async function settle(env: Env, report: MatchReport): Promise<void> {
  const db = drizzle(env.DB);
  const match = await db.select().from(matches).where(eq(matches.id, report.match)).get();
  if (match === undefined || match.state !== "running") return;
  const players = await db.select().from(matchPlayers).where(eq(matchPlayers.match_id, match.id));
  const standings = await standingsOf(env, players.map((p) => p.account_id));
  const standing = (p: MatchPlayerRow) => standings.get(p.account_id) ?? newStanding();
  const team = (t: number) => players.filter((p) => teamOf(p.seat) === t).map(standing);
  const rated = match.mode === "ranked" && report.winner !== null;
  const nonce = uuidv7();
  const ours = sql`exists (select 1 from ${matches} where ${matches.id} = ${match.id} and ${matches.settled_by} = ${nonce})`;
  const now = Date.now();
  const statements = players.flatMap((p) => {
    const outcome = report.outcomes.find((o) => o.seat === p.seat);
    const won = teamOf(p.seat) === report.winner;
    const delta = rated ? pointsDelta(standing(p), team(teamOf(p.seat)), team(1 - teamOf(p.seat)), won) : 0;
    const stats = { left: outcome?.left ?? true, kills: outcome?.kills ?? 0, deaths: outcome?.deaths ?? 0, assists: outcome?.assists ?? 0, cs: outcome?.cs ?? 0, points_delta: delta };
    const player = db
      .update(matchPlayers)
      .set(stats)
      .where(and(eq(matchPlayers.match_id, match.id), eq(matchPlayers.account_id, p.account_id), ours));
    if (!rated) return [player];
    const before = standing(p);
    const after = { points: before.points + delta, wins: before.wins + (won ? 1 : 0), losses: before.losses + (won ? 0 : 1) };
    return [
      player,
      db
        .insert(ratings)
        .select(sql`select ${p.account_id}, ${SEASON}, ${after.points}, ${after.wins}, ${after.losses} where ${ours}`)
        .onConflictDoUpdate({ target: [ratings.account_id, ratings.season], set: after }),
      db.insert(ratingEvents).select(sql`select ${match.id}, ${p.account_id}, ${now}, ${SEASON}, ${delta} where ${ours}`),
    ];
  });
  await db.batch([
    db
      .update(matches)
      .set({ state: report.winner === null ? "abandoned" : "finished", settled_by: nonce, winner: report.winner, duration_s: report.duration_s })
      .where(and(eq(matches.id, match.id), eq(matches.state, "running"))),
    ...statements,
  ]);
  await announce(env, match.id);
}

export async function abandonServer(env: Env, server: string): Promise<void> {
  const lost = await drizzle(env.DB)
    .update(matches)
    .set({ state: "abandoned" })
    .where(and(eq(matches.server, server), eq(matches.state, "running")))
    .returning({ id: matches.id });
  await Promise.all(lost.map((m) => announce(env, m.id)));
}
