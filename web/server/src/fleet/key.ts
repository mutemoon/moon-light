import type { Env } from "../env.ts";
import { fromHex, toHex } from "../shared/ids.ts";

const EXAMPLE = toHex(Uint8Array.from({ length: 32 }, (_, i) => i));
const HEX_KEY = /^[0-9a-f]{64}$/;

export function fleetKey(env: Env): Uint8Array<ArrayBuffer> {
  const local = new URL(env.SITE_URL).hostname === "localhost";
  if (!HEX_KEY.test(env.FLEET_KEY) || (env.FLEET_KEY === EXAMPLE && !local)) throw new Error("FLEET_KEY must be a private 64-digit hex key");
  return fromHex(env.FLEET_KEY);
}
