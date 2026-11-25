import { DurableObject } from "cloudflare:workers";
import type { Heartbeat } from "@moon/proto/gen";
import type { Env } from "../env.ts";
import { abandonServer } from "../match/settle.ts";

interface Server extends Heartbeat {
  seen: number;
  next: number;
}

export interface Assignment {
  server: string;
  host: string;
  port: number;
}

const PREFIX = "server:";
const FRESH_MS = 15_000;
const LOST_MS = 90_000;

export class Fleet extends DurableObject<Env> {
  async heartbeat(beat: Heartbeat): Promise<void> {
    const key = PREFIX + beat.server;
    const before = await this.ctx.storage.get<Server>(key);
    await this.ctx.storage.put(key, { ...beat, seen: Date.now(), next: before?.next ?? 0 });
    if ((await this.ctx.storage.getAlarm()) === null) await this.ctx.storage.setAlarm(Date.now() + LOST_MS);
  }

  async assign(): Promise<Assignment | null> {
    const now = Date.now();
    const servers = await this.ctx.storage.list<Server>({ prefix: PREFIX });
    const [best] = [...servers.entries()]
      .filter(([, s]) => !s.draining && now - s.seen < FRESH_MS && s.rooms < s.capacity)
      .sort(([, a], [, b]) => a.rooms / a.capacity - b.rooms / b.capacity);
    if (best === undefined) return null;
    const [key, server] = best;
    await this.ctx.storage.put(key, { ...server, rooms: server.rooms + 1, next: server.next + 1 });
    return { server: server.server, host: server.host, port: server.port + (server.next % server.workers) };
  }

  async alarm(): Promise<void> {
    const now = Date.now();
    const servers = await this.ctx.storage.list<Server>({ prefix: PREFIX });
    for (const [key, server] of servers) {
      if (now - server.seen < LOST_MS) continue;
      await abandonServer(this.env, server.server);
      await this.ctx.storage.delete(key);
    }
    if ((await this.ctx.storage.list({ prefix: PREFIX, limit: 1 })).size > 0) await this.ctx.storage.setAlarm(now + LOST_MS);
  }
}
