import { and, eq, or } from "drizzle-orm";
import type { Friend, FriendState } from "@moon/proto/gen";
import { accounts, blocks, friendships } from "../db/schema.ts";
import { type Env, hubOf } from "../env.ts";
import { profileOf, profilesOf } from "../profile/service.ts";
import { DomainError } from "../shared/errors.ts";

const MAX_FRIENDS = 300;

type Row = typeof friendships.$inferSelect;

const pair = (a: string, b: string) => (a < b ? { lo_id: a, hi_id: b } : { lo_id: b, hi_id: a });
const isPair = (a: string, b: string) => {
  const { lo_id, hi_id } = pair(a, b);
  return and(eq(friendships.lo_id, lo_id), eq(friendships.hi_id, hi_id));
};
const otherOf = (row: Row, me: string) => (row.lo_id === me ? row.hi_id : row.lo_id);
const stateFor = (row: Row, me: string): FriendState => (row.state === "accepted" ? "accepted" : row.created_by === me ? "outgoing" : "incoming");

const rowsOf = (env: Env, me: string) =>
  env.db
    .select()
    .from(friendships)
    .where(or(eq(friendships.lo_id, me), eq(friendships.hi_id, me)))
    .limit(MAX_FRIENDS)
    .all();

const find = (env: Env, a: string, b: string) => env.db.select().from(friendships).where(isPair(a, b)).get();

export function acceptedFriends(env: Env, me: string): string[] {
  return rowsOf(env, me)
    .filter((r) => r.state === "accepted")
    .map((r) => otherOf(r, me));
}

export async function listFriends(env: Env, me: string): Promise<Friend[]> {
  const rows = rowsOf(env, me);
  const profiles = new Map((await profilesOf(env, rows.map((r) => otherOf(r, me)))).map((p) => [p.id, p]));
  return rows.flatMap((row) => {
    const profile = profiles.get(otherOf(row, me));
    if (profile === undefined) return [];
    const state = stateFor(row, me);
    return [{ profile: state === "accepted" ? profile : { ...profile, presence: "offline" as const }, state, since: row.created_at }];
  });
}

async function announce(env: Env, row: Row, to: string): Promise<Friend> {
  const friend: Friend = { profile: await profileOf(env, otherOf(row, to)), state: stateFor(row, to), since: row.created_at };
  const shown: Friend = friend.state === "accepted" ? friend : { ...friend, profile: { ...friend.profile, presence: "offline" } };
  hubOf(env, to).push({ type: "friend", data: shown });
  return shown;
}

function blockedEitherWay(env: Env, a: string, b: string): boolean {
  const row = env.db
    .select({ by: blocks.created_by })
    .from(blocks)
    .where(or(and(eq(blocks.created_by, a), eq(blocks.blocked_id, b)), and(eq(blocks.created_by, b), eq(blocks.blocked_id, a))))
    .get();
  return row !== undefined;
}

export async function acceptFriend(env: Env, me: string, other: string): Promise<Friend> {
  const row = find(env, me, other);
  if (row === undefined || (row.state === "pending" && row.created_by === me)) throw new DomainError("not_found");
  const accepted: Row = { ...row, state: "accepted" };
  env.db.update(friendships).set({ state: "accepted" }).where(isPair(me, other)).run();
  await announce(env, accepted, other);
  return announce(env, accepted, me);
}

export async function requestFriend(env: Env, me: string, name: string): Promise<Friend> {
  const target = env.db
    .select({ id: accounts.id })
    .from(accounts)
    .where(eq(accounts.name_key, name.normalize("NFKC").toLowerCase()))
    .get();
  if (target === undefined || target.id === me || blockedEitherWay(env, me, target.id)) throw new DomainError("not_found");
  const existing = find(env, me, target.id);
  if (existing !== undefined) return existing.created_by === me || existing.state === "accepted" ? announce(env, existing, me) : acceptFriend(env, me, target.id);
  if (rowsOf(env, me).length >= MAX_FRIENDS) throw new DomainError("conflict");
  const row: Row = { ...pair(me, target.id), created_by: me, created_at: Date.now(), state: "pending" };
  env.db.insert(friendships).values(row).run();
  await announce(env, row, target.id);
  return announce(env, row, me);
}

export function removeFriend(env: Env, me: string, other: string): void {
  env.db.delete(friendships).where(isPair(me, other)).run();
  hubOf(env, me).push({ type: "friend_removed", data: other });
  hubOf(env, other).push({ type: "friend_removed", data: me });
}

export function blockFriend(env: Env, me: string, other: string): void {
  env.db.insert(blocks).values({ created_by: me, blocked_id: other, created_at: Date.now() }).onConflictDoNothing().run();
  removeFriend(env, me, other);
}
