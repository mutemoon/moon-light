import type { Context, Hono } from "hono";
import type { Account, Routes } from "@moon/proto/gen";
import { routes } from "@moon/proto/gen";
import { check, type RouteInfo } from "@moon/proto/runtime";
import type { Env } from "../env.ts";
import { verifyFleet } from "../fleet/signature.ts";
import { authenticate } from "../auth/session.ts";
import { DomainError } from "./errors.ts";

export interface AppEnv {
  Bindings: Env;
  Variables: { requestId: string };
}
export type AppContext = Context<AppEnv>;

export interface Call {
  c: AppContext;
  env: Env;
  ip: string;
  account: Account;
}

const ANONYMOUS: Account = { id: "", name: "", email_verified: false, created_at: 0 };
const SAFE_METHODS: readonly string[] = ["GET"];

export const clientIp = (c: AppContext) => c.req.header("x-real-ip") ?? c.req.header("cf-connecting-ip") ?? "unknown";

function requireTrustedOrigin(c: AppContext): void {
  const origin = c.req.header("origin");
  if (origin === undefined || SAFE_METHODS.includes(c.req.method)) return;
  if (!c.env.SITE_ORIGINS.split(",").includes(origin)) throw new DomainError("forbidden");
}

async function identify(c: AppContext, auth: RouteInfo["auth"], body: string): Promise<Account> {
  if (auth === "none") return ANONYMOUS;
  if (auth === "fleet") {
    await verifyFleet(c.env, c.req.header("x-moon-time"), c.req.header("x-moon-sig"), body);
    return ANONYMOUS;
  }
  const account = await authenticate(c);
  if (account === null) throw new DomainError("unauthorized");
  if (auth === "verified" && !account.email_verified) throw new DomainError("forbidden");
  return account;
}

function parse(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    throw new DomainError("bad_request");
  }
}

function isRequest<K extends keyof Routes>(name: K, value: unknown): value is Routes[K]["req"] {
  return check(["ref", routes[name].req], value) === null;
}

export function bind<K extends keyof Routes>(app: Hono<AppEnv>, name: K, handler: (call: Call, req: Routes[K]["req"]) => Promise<Routes[K]["res"]>): void {
  const info: RouteInfo = routes[name];
  app.on(info.method, info.path, async (c) => {
    requireTrustedOrigin(c);
    const text = info.method === "POST" ? await c.req.text() : "{}";
    const account = await identify(c, info.auth, text);
    const req = parse(text);
    if (!isRequest(name, req)) throw new DomainError("bad_request");
    const res = await handler({ c, env: c.env, ip: clientIp(c), account }, req);
    const wrong = check(["ref", info.res], res);
    if (wrong !== null) throw new Error(`response ${String(name)}: ${wrong}`);
    return c.json<unknown>(res);
  });
}
