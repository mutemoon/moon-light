import type { Env } from "../env.ts";
import { fleetKey } from "./key.ts";
import { DomainError } from "../shared/errors.ts";
import { fromHex } from "../shared/ids.ts";

const SKEW_MS = 60_000;

export async function verifyFleet(env: Env, time: string | undefined, signature: string | undefined, body: string): Promise<void> {
  if (time === undefined || signature === undefined || Math.abs(Date.now() - Number(time)) > SKEW_MS) throw new DomainError("unauthorized");
  const key = await crypto.subtle.importKey("raw", fleetKey(env), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  const good = await crypto.subtle.verify("HMAC", key, fromHex(signature), new TextEncoder().encode(`${time}.${body}`));
  if (!good) throw new DomainError("unauthorized");
}
