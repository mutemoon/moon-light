import { DurableObject } from "cloudflare:workers";
import type { Queue, RoomSummary } from "@moon/proto/gen";
import { type Env, hubOf } from "../env.ts";
import { launch } from "../match/launch.ts";
import { pickGroup, splitTeams, type Ticket } from "../rating/rating.ts";
import { RoomDirectory } from "../room/directory.ts";
import { DomainError, domainErrorOf } from "../shared/errors.ts";

const PREFIX = "ticket:";
const ROUND_MS = 1000;

export class QueueObject extends DurableObject<Env> {
  private readonly directory = new RoomDirectory(this.ctx.storage);

  async listRoom(summary: RoomSummary): Promise<void> {
    await this.directory.put(summary);
  }

  async unlistRoom(code: string): Promise<void> {
    await this.directory.remove(code);
  }

  async rooms(): Promise<RoomSummary[]> {
    return this.directory.list();
  }

  async enter(account: string, points: number): Promise<Queue> {
    await hubOf(this.env, account).claim(account, { kind: "queue" });
    const ticket: Ticket = { account, points, since: Date.now() };
    await this.ctx.storage.put(PREFIX + account, ticket);
    await this.ctx.storage.setAlarm(Date.now() + ROUND_MS);
    const view = { since: ticket.since, waiting: (await this.tickets()).length };
    await hubOf(this.env, account).push({ type: "queue", data: view });
    return view;
  }

  async leave(account: string): Promise<void> {
    await this.ctx.storage.delete(PREFIX + account);
    if (await hubOf(this.env, account).release("queue")) await hubOf(this.env, account).push({ type: "queue_left", data: {} });
  }

  async view(account: string): Promise<Queue | null> {
    const ticket = await this.ctx.storage.get<Ticket>(PREFIX + account);
    return ticket === undefined ? null : { since: ticket.since, waiting: (await this.tickets()).length };
  }

  async alarm(): Promise<void> {
    while (await this.round());
    if ((await this.tickets()).length > 0) await this.ctx.storage.setAlarm(Date.now() + ROUND_MS);
  }

  private async round(): Promise<boolean> {
    const group = pickGroup(await this.tickets(), Number(this.env.RANKED_SIZE), Date.now());
    if (group === null) return false;
    const seats = splitTeams(group).flatMap((team, t) => team.map((ticket, slot) => ({ account: ticket.account, seat: t * 5 + slot, hero: "warden" as const })));
    try {
      await launch(this.env, "ranked", seats);
    } catch (error) {
      if (domainErrorOf(error)?.code === "unavailable") return false;
      throw error;
    }
    await this.ctx.storage.delete(group.map((t) => PREFIX + t.account));
    return true;
  }

  private async tickets(): Promise<Ticket[]> {
    return [...(await this.ctx.storage.list<Ticket>({ prefix: PREFIX })).values()];
  }
}
