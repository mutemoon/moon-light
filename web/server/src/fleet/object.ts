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

const FRESH_MS = 15_000;
const LOST_MS = 90_000;

export class Fleet {
  private readonly servers = new Map<string, Server>();
  private timer: NodeJS.Timeout | null = null;
  private readonly env: Env;

  constructor(env: Env) {
    this.env = env;
  }

  heartbeat(beat: Heartbeat): void {
    const before = this.servers.get(beat.server);
    this.servers.set(beat.server, { ...beat, seen: Date.now(), next: before?.next ?? 0 });
    this.schedule();
  }

  assign(): Assignment | null {
    const now = Date.now();
    const [best] = [...this.servers.entries()]
      .filter(([, s]) => !s.draining && now - s.seen < FRESH_MS && s.rooms < s.capacity)
      .sort(([, a], [, b]) => a.rooms / a.capacity - b.rooms / b.capacity);
    if (best === undefined) return null;
    const [key, server] = best;
    const updated: Server = { ...server, rooms: server.rooms + 1, next: server.next + 1 };
    this.servers.set(key, updated);
    return { server: updated.server, host: updated.host, port: updated.port + (updated.next % updated.workers) };
  }

  stop(): void {
    if (this.timer !== null) {
      clearTimeout(this.timer);
      this.timer = null;
    }
  }

  private schedule(): void {
    if (this.timer !== null) return;
    this.timer = setTimeout(() => {
      this.timer = null;
      void this.sweep().catch((error: Error) => console.error(JSON.stringify({ fleet_error: error.message })));
    }, LOST_MS);
    this.timer.unref();
  }

  private async sweep(): Promise<void> {
    const now = Date.now();
    for (const [key, server] of this.servers) {
      if (now - server.seen < LOST_MS) continue;
      await abandonServer(this.env, server.server);
      this.servers.delete(key);
    }
    if (this.servers.size > 0) this.schedule();
  }
}
