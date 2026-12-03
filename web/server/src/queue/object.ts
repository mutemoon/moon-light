import type { Queue, RoomSummary } from "@moon/proto/gen";
import { type Env, hubOf } from "../env.ts";
import { launch } from "../match/launch.ts";
import { pickGroup, splitTeams, type Ticket } from "../rating/rating.ts";
import { RoomDirectory } from "../room/directory.ts";
import { domainErrorOf } from "../shared/errors.ts";

const ROUND_MS = 1000;

export class QueueObject {
  private readonly directory = new RoomDirectory();
  private readonly ticketMap = new Map<string, Ticket>();
  private timer: NodeJS.Timeout | null = null;
  private ticking = false;
  private readonly env: Env;

  constructor(env: Env) {
    this.env = env;
  }

  listRoom(summary: RoomSummary): void {
    this.directory.put(summary);
  }

  unlistRoom(code: string): void {
    this.directory.remove(code);
  }

  rooms(): RoomSummary[] {
    return this.directory.list();
  }

  async enter(account: string, points: number): Promise<Queue> {
    await hubOf(this.env, account).claim(account, { kind: "queue" });
    const ticket: Ticket = { account, points, since: Date.now() };
    this.ticketMap.set(account, ticket);
    this.schedule();
    const view = { since: ticket.since, waiting: this.ticketMap.size };
    hubOf(this.env, account).push({ type: "queue", data: view });
    return view;
  }

  async leave(account: string): Promise<void> {
    this.ticketMap.delete(account);
    if (await hubOf(this.env, account).release("queue")) hubOf(this.env, account).push({ type: "queue_left", data: {} });
  }

  view(account: string): Queue | null {
    const ticket = this.ticketMap.get(account);
    return ticket === undefined ? null : { since: ticket.since, waiting: this.ticketMap.size };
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
      void this.tick().catch((error: Error) => console.error(JSON.stringify({ queue_error: error.message })));
    }, ROUND_MS);
    this.timer.unref();
  }

  private async tick(): Promise<void> {
    if (this.ticking) return;
    this.ticking = true;
    try {
      while (await this.round());
    } finally {
      this.ticking = false;
    }
    if (this.ticketMap.size > 0) this.schedule();
  }

  private async round(): Promise<boolean> {
    const group = pickGroup([...this.ticketMap.values()], Number(this.env.RANKED_SIZE), Date.now());
    if (group === null) return false;
    const seats = splitTeams(group).flatMap((team, t) => team.map((ticket, slot) => ({ account: ticket.account, seat: t * 5 + slot, hero: "warden" as const })));
    try {
      await launch(this.env, "ranked", seats);
    } catch (error) {
      if (domainErrorOf(error)?.code === "unavailable") return false;
      throw error;
    }
    for (const ticket of group) this.ticketMap.delete(ticket.account);
    return true;
  }
}
