import { and, eq, gt, lt, sql } from "drizzle-orm";
import { drizzle } from "drizzle-orm/d1";
import type { Account, Login, Register, ResetPassword, Session } from "@moon/proto/gen";
import { accounts, auditEvents, type auditKinds, credentials, type emailPurposes, emailTokens, sessions } from "../db/schema.ts";
import type { Env } from "../env.ts";
import type { Call } from "../shared/contract.ts";
import { DomainError } from "../shared/errors.ts";
import { newToken, sha256, uuidv7 } from "../shared/ids.ts";
import { enforce, type Limit } from "../shared/limiter.ts";
import { sendMail } from "./mail.ts";
import { DECOY_HASH, hashPassword, verifyPassword } from "./password.ts";
import { openSession } from "./session.ts";

type EmailPurpose = (typeof emailPurposes)[number];
type AuditKind = (typeof auditKinds)[number];

const PER_IP: Limit = { burst: 20, perMinute: 10 };
const PER_EMAIL: Limit = { burst: 8, perMinute: 2 };
const PER_MAILBOX: Limit = { burst: 3, perMinute: 0.2 };
const TOKEN_LIFETIME_MS: Record<EmailPurpose, number> = { verify: 24 * 3600 * 1000, reset: 3600 * 1000 };
const SUBJECT: Record<EmailPurpose, string> = { verify: "月境：验证邮箱", reset: "月境：重设密码" };
const PAGE: Record<EmailPurpose, string> = { verify: "verify", reset: "reset" };

const normalEmail = (email: string) => email.trim().toLowerCase();
const nameKey = (name: string) => name.normalize("NFKC").toLowerCase();

async function limit(env: Env, ip: string, email: string): Promise<void> {
  await enforce(env, `ip:${ip}`, PER_IP);
  await enforce(env, `email:${email}`, PER_EMAIL);
}

const audit = (env: Env, kind: AuditKind, account: string | null, ip: string) =>
  drizzle(env.DB).insert(auditEvents).values({ id: uuidv7(), created_by: account, created_at: Date.now(), kind, ip });

async function mailToken(env: Env, account: string, email: string, purpose: EmailPurpose): Promise<void> {
  const token = newToken();
  const now = Date.now();
  await drizzle(env.DB)
    .insert(emailTokens)
    .values({ token_hash: await sha256(token), created_at: now, account_id: account, purpose, expires_at: now + TOKEN_LIFETIME_MS[purpose] });
  await sendMail(env, { to: email, subject: SUBJECT[purpose], text: `${SUBJECT[purpose]}\n\n${env.SITE_URL}/${PAGE[purpose]}#${token}\n\n如果不是你本人操作，忽略这封邮件即可。` });
}

async function takeToken(env: Env, token: string, purpose: EmailPurpose): Promise<string> {
  const row = await drizzle(env.DB)
    .delete(emailTokens)
    .where(and(eq(emailTokens.token_hash, await sha256(token)), eq(emailTokens.purpose, purpose), gt(emailTokens.expires_at, Date.now())))
    .returning({ account_id: emailTokens.account_id })
    .get();
  if (row === undefined) throw new DomainError("not_found");
  return row.account_id;
}

export async function register({ env, ip, c }: Call, req: Register): Promise<void> {
  const email = normalEmail(req.email);
  await limit(env, ip, email);
  const db = drizzle(env.DB);
  const password_hash = hashPassword(req.password);
  const taken = await db.select({ id: accounts.id }).from(accounts).where(eq(accounts.name_key, nameKey(req.name))).get();
  if (taken !== undefined) throw new DomainError("conflict");
  const known = await db.select({ id: credentials.account_id }).from(credentials).where(eq(credentials.email, email)).get();
  if (known !== undefined) {
    c.executionCtx.waitUntil(sendMail(env, { to: email, subject: "月境：这个邮箱已注册", text: `有人用你的邮箱注册月境，但它已经有账号了。忘记密码可以在 ${env.SITE_URL}/forgot 重设。` }));
    return;
  }
  const id = uuidv7();
  await db.batch([
    db.insert(accounts).values({ id, created_at: Date.now(), name: req.name, name_key: nameKey(req.name) }),
    db.insert(credentials).values({ account_id: id, email, password_hash }),
    audit(env, "REGISTERED", id, ip),
  ]);
  c.executionCtx.waitUntil(mailToken(env, id, email, "verify"));
}

export async function login({ env, ip, c }: Call, req: Login): Promise<Session> {
  const email = normalEmail(req.email);
  await limit(env, ip, email);
  const db = drizzle(env.DB);
  const row = await db
    .select({ id: accounts.id, name: accounts.name, created_at: accounts.created_at, password_hash: credentials.password_hash, verified_at: credentials.verified_at })
    .from(credentials)
    .innerJoin(accounts, eq(accounts.id, credentials.account_id))
    .where(eq(credentials.email, email))
    .get();
  const good = verifyPassword(req.password, row?.password_hash ?? DECOY_HASH);
  await audit(env, row !== undefined && good ? "LOGGED_IN" : "LOGIN_REJECTED", row?.id ?? null, ip);
  if (row === undefined || !good) throw new DomainError("unauthorized");
  const account: Account = { id: row.id, name: row.name, created_at: row.created_at, email_verified: row.verified_at !== null };
  return openSession(c, env, account, req.platform);
}

async function emailOf(env: Env, account: string): Promise<string> {
  const row = await drizzle(env.DB).select({ email: credentials.email }).from(credentials).where(eq(credentials.account_id, account)).get();
  if (row === undefined) throw new DomainError("not_found");
  return row.email;
}

export async function resendVerify({ env, account }: Call): Promise<void> {
  if (account.email_verified) return;
  const email = await emailOf(env, account.id);
  await enforce(env, `mailbox:${email}`, PER_MAILBOX);
  await mailToken(env, account.id, email, "verify");
}

export async function verifyEmail({ env, ip }: Call, token: string): Promise<void> {
  const account = await takeToken(env, token, "verify");
  await drizzle(env.DB).update(credentials).set({ verified_at: sql`coalesce(${credentials.verified_at}, ${Date.now()})` }).where(eq(credentials.account_id, account));
  await audit(env, "EMAIL_VERIFIED", account, ip);
}

export async function forgotPassword({ env, ip, c }: Call, raw: string): Promise<void> {
  const email = normalEmail(raw);
  await limit(env, ip, email);
  await enforce(env, `mailbox:${email}`, PER_MAILBOX);
  const row = await drizzle(env.DB).select({ id: credentials.account_id }).from(credentials).where(eq(credentials.email, email)).get();
  if (row !== undefined) c.executionCtx.waitUntil(mailToken(env, row.id, email, "reset"));
}

export async function resetPassword({ env, ip }: Call, req: ResetPassword): Promise<void> {
  await enforce(env, `ip:${ip}`, PER_IP);
  const account = await takeToken(env, req.token, "reset");
  const db = drizzle(env.DB);
  await db.batch([
    db
      .update(credentials)
      .set({ password_hash: hashPassword(req.password), verified_at: sql`coalesce(${credentials.verified_at}, ${Date.now()})` })
      .where(eq(credentials.account_id, account)),
    db.delete(sessions).where(eq(sessions.account_id, account)),
    db.delete(emailTokens).where(eq(emailTokens.account_id, account)),
    audit(env, "PASSWORD_RESET", account, ip),
  ]);
}

const AUDIT_KEPT_MS = 180 * 24 * 3600 * 1000;

export async function sweepExpired(env: Env): Promise<void> {
  const db = drizzle(env.DB);
  const now = Date.now();
  await db.batch([
    db.delete(sessions).where(lt(sessions.expires_at, now)),
    db.delete(emailTokens).where(lt(emailTokens.expires_at, now)),
    db.delete(auditEvents).where(lt(auditEvents.created_at, now - AUDIT_KEPT_MS)),
  ]);
}
