import type { Fleet } from "./fleet/object.ts";
import type { Hub } from "./hub/object.ts";
import type { QueueObject } from "./queue/object.ts";
import type { RoomDirectory } from "./room/directory.ts";
import type { RoomObject } from "./room/object.ts";
import type { Limiter } from "./shared/limiter.ts";

export interface Env {
  DB: D1Database;
  CACHE: KVNamespace;
  HUB: DurableObjectNamespace<Hub>;
  ROOM: DurableObjectNamespace<RoomObject>;
  ROOMS: DurableObjectNamespace<RoomDirectory>;
  QUEUE: DurableObjectNamespace<QueueObject>;
  FLEET: DurableObjectNamespace<Fleet>;
  LIMITER: DurableObjectNamespace<Limiter>;
  SITE_ORIGINS: string;
  SITE_URL: string;
  MAIL_MODE: "log" | "smtp";
  MAIL_HOST?: string;
  MAIL_FROM?: string;
  MAIL_PASSWORD?: string;
  RANKED_SIZE: string;
  FLEET_KEY: string;
}

const SINGLETON = "main";

export const hubOf = (env: Env, account: string) => env.HUB.get(env.HUB.idFromName(account));
export const roomOf = (env: Env, code: string) => env.ROOM.get(env.ROOM.idFromName(code));
export const roomsOf = (env: Env) => env.ROOMS.get(env.ROOMS.idFromName(SINGLETON));
export const queueOf = (env: Env) => env.QUEUE.get(env.QUEUE.idFromName(SINGLETON));
export const fleetOf = (env: Env) => env.FLEET.get(env.FLEET.idFromName(SINGLETON));
