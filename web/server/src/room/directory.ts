import { DurableObject } from "cloudflare:workers";
import type { RoomSummary } from "@moon/proto/gen";
import type { Env } from "../env.ts";

const PREFIX = "room:";
const LIFETIME_MS = 31 * 60 * 1000;
const PAGE = 50;

interface Entry {
  summary: RoomSummary;
  at: number;
}

export class RoomDirectory extends DurableObject<Env> {
  async put(summary: RoomSummary): Promise<void> {
    await this.ctx.storage.put<Entry>(PREFIX + summary.code, { summary, at: Date.now() });
  }

  async remove(code: string): Promise<void> {
    await this.ctx.storage.delete(PREFIX + code);
  }

  async list(): Promise<RoomSummary[]> {
    const entries = await this.ctx.storage.list<Entry>({ prefix: PREFIX });
    const stale = [...entries].filter(([, e]) => e.at + LIFETIME_MS < Date.now()).map(([key]) => key);
    if (stale.length > 0) await this.ctx.storage.delete(stale.slice(0, 128));
    return [...entries]
      .filter(([key]) => !stale.includes(key))
      .map(([, e]) => e)
      .sort((a, b) => b.at - a.at)
      .slice(0, PAGE)
      .map((e) => e.summary);
  }
}
