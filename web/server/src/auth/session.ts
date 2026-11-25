import { and, eq, gt } from "drizzle-orm";
import { drizzle } from "drizzle-orm/d1";
import { deleteCookie, getCookie, setCookie } from "hono/cookie";
import type { Account, Platform, Session } from "@moon/proto/gen";
import { accounts, credentials, sessions } from "../db/schema.ts";
import type { Env } from "../env.ts";
import type { AppContext } from "../shared/contract.ts";
import { newToken, sha256 } from "../shared/ids.ts";

const COOKIE = "moon_session";
const LIFETIME_MS = 30 * 24 * 3600 * 1000;
const BEARER = "Bearer ";

const cookiePath = (env: Env) => new URL(env.SITE_URL).pathname;

const tokenOf = (c: AppContext): string | undefined => {
  const header = c.req.header("authorization");
  return header?.startsWith(BEARER) ? header.slice(BEARER.length) : getCookie(c, COOKIE);
};

export async function authenticate(c: AppContext): Promise<Account | null> {
  const token = tokenOf(c);
  if (token === undefined) return null;
  const row = await drizzle(c.env.DB)
    .select({ id: accounts.id, name: accounts.name, created_at: accounts.created_at, verified_at: credentials.verified_at })
    .from(sessions)
    .innerJoin(accounts, eq(accounts.id, sessions.account_id))
    .innerJoin(credentials, eq(credentials.account_id, accounts.id))
    .where(and(eq(sessions.token_hash, await sha256(token)), gt(sessions.expires_at, Date.now())))
    .get();
  if (row === undefined) return null;
  return { id: row.id, name: row.name, created_at: row.created_at, email_verified: row.verified_at !== null };
}

export async function openSession(c: AppContext, env: Env, account: Account, platform: Platform): Promise<Session> {
  const token = newToken();
  const now = Date.now();
  const expires_at = now + LIFETIME_MS;
  await drizzle(env.DB).insert(sessions).values({ token_hash: await sha256(token), created_at: now, account_id: account.id, platform, expires_at });
  if (platform === "client") return { token, expires_at, account };
  const secure = env.SITE_URL.startsWith("https://");
  setCookie(c, COOKIE, token, { httpOnly: true, sameSite: "Lax", secure, path: cookiePath(env), maxAge: LIFETIME_MS / 1000 });
  return { token: null, expires_at, account };
}

export async function closeSession(c: AppContext): Promise<void> {
  const token = tokenOf(c);
  if (token !== undefined) await drizzle(c.env.DB).delete(sessions).where(eq(sessions.token_hash, await sha256(token)));
  deleteCookie(c, COOKIE, { path: cookiePath(c.env) });
}
