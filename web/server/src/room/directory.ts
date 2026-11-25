import type { RoomSummary } from "@moon/proto/gen";

const PREFIX = "room:";
const LIFETIME_MS = 31 * 60 * 1000;
const PAGE = 50;

interface Entry {
  summary: RoomSummary;
  at: number;
}

export class RoomDirectory {
  private readonly storage: DurableObjectStorage;

  constructor(storage: DurableObjectStorage) {
    this.storage = storage;
  }

  async put(summary: RoomSummary): Promise<void> {
    await this.storage.put<Entry>(PREFIX + summary.code, { summary, at: Date.now() });
  }

  async remove(code: string): Promise<void> {
    await this.storage.delete(PREFIX + code);
  }

  async list(): Promise<RoomSummary[]> {
    const entries = await this.storage.list<Entry>({ prefix: PREFIX });
    const stale = [...entries].filter(([, e]) => e.at + LIFETIME_MS < Date.now()).map(([key]) => key);
    if (stale.length > 0) await this.storage.delete(stale.slice(0, 128));
    return [...entries]
      .filter(([key]) => !stale.includes(key))
      .map(([, e]) => e)
      .sort((a, b) => b.at - a.at)
      .slice(0, PAGE)
      .map((e) => e.summary);
  }
}
