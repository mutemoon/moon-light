import type { RoomSummary } from "@moon/proto/gen";

const LIFETIME_MS = 31 * 60 * 1000;
const PAGE = 50;

interface Entry {
  summary: RoomSummary;
  at: number;
}

export class RoomDirectory {
  private readonly entries = new Map<string, Entry>();

  put(summary: RoomSummary): void {
    this.entries.set(summary.code, { summary, at: Date.now() });
  }

  remove(code: string): void {
    this.entries.delete(code);
  }

  list(): RoomSummary[] {
    const now = Date.now();
    for (const [code, entry] of this.entries) {
      if (entry.at + LIFETIME_MS < now) this.entries.delete(code);
    }
    return [...this.entries.values()]
      .sort((a, b) => b.at - a.at)
      .slice(0, PAGE)
      .map((e) => e.summary);
  }
}
