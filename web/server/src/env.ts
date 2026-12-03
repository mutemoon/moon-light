import type { Leaderboard } from "@moon/proto/gen";
import type { DbClient } from "./db/client.ts";
import { Fleet } from "./fleet/object.ts";
import { Hub } from "./hub/object.ts";
import { QueueObject } from "./queue/object.ts";
import { RoomObject } from "./room/object.ts";
import { Limiter } from "./shared/limiter.ts";

export interface Runtime {
  hubs: Map<string, Hub>;
  rooms: Map<string, RoomObject>;
  queue: QueueObject | null;
  fleet: Fleet | null;
  limiters: Map<string, Limiter>;
  leaderboardCache: { board: Leaderboard; expiresAt: number } | null;
}

export interface Env {
  db: DbClient;
  runtime: Runtime;
  SITE_ORIGINS: string;
  SITE_URL: string;
  MAIL_MODE: "log" | "smtp";
  MAIL_HOST?: string;
  MAIL_FROM?: string;
  MAIL_PASSWORD?: string;
  RANKED_SIZE: string;
  FLEET_KEY: string;
}

export function createRuntime(): Runtime {
  return {
    hubs: new Map(),
    rooms: new Map(),
    queue: null,
    fleet: null,
    limiters: new Map(),
    leaderboardCache: null,
  };
}

export function stopRuntime(runtime: Runtime): void {
  runtime.queue?.stop();
  runtime.fleet?.stop();
  for (const room of runtime.rooms.values()) room.stop();
}

export function hubOf(env: Env, account: string): Hub {
  let hub = env.runtime.hubs.get(account);
  if (hub === undefined) {
    hub = new Hub(env, account);
    env.runtime.hubs.set(account, hub);
  }
  return hub;
}

export function roomOf(env: Env, code: string): RoomObject {
  let room = env.runtime.rooms.get(code);
  if (room === undefined) {
    room = new RoomObject(env, code);
    env.runtime.rooms.set(code, room);
  }
  return room;
}

export function queueOf(env: Env): QueueObject {
  if (env.runtime.queue === null) env.runtime.queue = new QueueObject(env);
  return env.runtime.queue;
}

export function fleetOf(env: Env): Fleet {
  if (env.runtime.fleet === null) env.runtime.fleet = new Fleet(env);
  return env.runtime.fleet;
}

export function limiterOf(env: Env, key: string): Limiter {
  let limiter = env.runtime.limiters.get(key);
  if (limiter === undefined) {
    limiter = new Limiter();
    env.runtime.limiters.set(key, limiter);
  }
  return limiter;
}
