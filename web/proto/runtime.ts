// Interprets the tables in gen.ts. Shared by the website and the control-plane server; no dependencies.
import { routes, schemas } from "./gen.ts";
import type { ApiError, Routes } from "./gen.ts";

export type Schema =
  | ["bool"]
  | ["int", number, number]
  | ["str", number, number, "text" | "multiline" | "email" | "id" | "name" | "code"]
  | ["enum", string[]]
  | ["opt", Schema]
  | ["list", number, Schema]
  | ["obj", { [field: string]: Schema }]
  | ["union", { [tag: string]: Schema }]
  | ["ref", string];

export interface RouteInfo {
  method: "GET" | "POST" | "DELETE";
  path: string;
  auth: "none" | "session" | "verified" | "fleet";
  req: string;
  res: string;
}

const formats = {
  text: /^[^\p{Cc}]*$/u,
  multiline: /^(?:[^\p{Cc}]|\n)*$/u,
  email: /^[^\s@\p{Cc}]+@[^\s@\p{Cc}]+$/u,
  id: /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
  code: /^[A-HJ-NP-Z2-9]+$/,
  name: /^[\p{L}\p{N}_]+$/u,
};

/** Returns the path of the first problem, or null when `v` matches. Unknown fields are problems. */
export function check(s: Schema, v: unknown, at = "$"): string | null {
  switch (s[0]) {
    case "ref":
      return check(schemas[s[1]]!, v, at);
    case "bool":
      return typeof v === "boolean" ? null : at;
    case "int":
      return Number.isInteger(v) && (v as number) >= s[1] && (v as number) <= s[2] ? null : at;
    case "str": {
      if (typeof v !== "string") return at;
      const n = [...v].length;
      return n >= s[1] && n <= s[2] && formats[s[3]].test(v) ? null : at;
    }
    case "enum":
      return typeof v === "string" && s[1].includes(v) ? null : at;
    case "opt":
      return v === null ? null : check(s[1], v, at);
    case "list": {
      if (!Array.isArray(v) || v.length > s[1]) return at;
      for (let i = 0; i < v.length; i++) {
        const bad = check(s[2], v[i], `${at}[${i}]`);
        if (bad) return bad;
      }
      return null;
    }
    case "union": {
      if (!isObject(v) || typeof v.type !== "string" || !Object.hasOwn(s[1], v.type)) return at;
      if (Object.keys(v).some((k) => k !== "type" && k !== "data")) return at;
      return check(s[1][v.type]!, v.data, `${at}.${v.type}`);
    }
    case "obj": {
      if (!isObject(v)) return at;
      for (const k of Object.keys(v)) if (!Object.hasOwn(s[1], k)) return `${at}.${k}`;
      for (const [k, f] of Object.entries(s[1])) {
        const bad = Object.hasOwn(v, k) ? check(f, v[k], `${at}.${k}`) : `${at}.${k}`;
        if (bad) return bad;
      }
      return null;
    }
  }
}

function isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

export class CallError extends Error {
  error: ApiError | null;
  constructor(message: string, error: ApiError | null = null) {
    super(message);
    this.error = error;
  }
}

/** Typed call. Validates both directions, so a drifting server fails loudly here. */
export async function call<K extends keyof Routes>(base: string, name: K, req: Routes[K]["req"], token?: string): Promise<Routes[K]["res"]> {
  const r: RouteInfo = routes[name];
  const bad = check(["ref", r.req], req);
  if (bad) throw new CallError(`request ${name}: ${bad}`);
  const res = await fetch(base + r.path, {
    method: r.method,
    headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
    ...(r.method === "POST" ? { body: JSON.stringify(req) } : {}),
  });
  const body: unknown = await res.json();
  if (!res.ok) throw new CallError(`${name}: HTTP ${res.status}`, check(["ref", "ApiError"], body) ? null : (body as ApiError));
  const wrong = check(["ref", r.res], body);
  if (wrong) throw new CallError(`response ${name}: ${wrong}`);
  return body as Routes[K]["res"];
}
