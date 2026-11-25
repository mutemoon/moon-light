import { DurableObject } from "cloudflare:workers";
import type { Account, Match, MatchReady, Presence, Push } from "@moon/proto/gen";
import { type Env, hubOf, queueOf, roomOf } from "../env.ts";
import { acceptedFriends, listFriends } from "../friends/service.ts";
import { profileOf, rankFor } from "../profile/service.ts";
import { DomainError } from "../shared/errors.ts";

export type Activity = { kind: "room"; code: string } | { kind: "queue" } | { kind: "match"; ready: MatchReady };

const ACTIVITY = "activity";
const ACCOUNT = "account";
const PRESENCE: Record<Activity["kind"], Presence> = { room: "in_room", queue: "in_queue", match: "in_match" };

export class Hub extends DurableObject<Env> {
  async fetch(request: Request): Promise<Response> {
    const account: Account = JSON.parse(request.headers.get("x-moon-account") ?? "null");
    await this.ctx.storage.put(ACCOUNT, account.id);
    const pair = new WebSocketPair();
    const first = this.ctx.getWebSockets().length === 0;
    this.ctx.acceptWebSocket(pair[1]);
    const hello: Push = { type: "hello", data: await this.hello(account) };
    pair[1].send(JSON.stringify(hello));
    if (first) this.ctx.waitUntil(this.announce());
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  async webSocketMessage(): Promise<void> {}

  async webSocketClose(socket: WebSocket, code: number): Promise<void> {
    socket.close(code === 1005 || code === 1006 ? 1000 : code);
    if (this.ctx.getWebSockets().filter((s) => s !== socket).length === 0) await this.announce();
  }

  push(message: Push): void {
    const text = JSON.stringify(message);
    for (const socket of this.ctx.getWebSockets()) socket.send(text);
  }

  async presence(): Promise<Presence> {
    const activity = await this.activity();
    if (activity !== null) return PRESENCE[activity.kind];
    return this.ctx.getWebSockets().length > 0 ? "online" : "offline";
  }

  async activity(): Promise<Activity | null> {
    const activity = (await this.ctx.storage.get<Activity>(ACTIVITY)) ?? null;
    if (activity?.kind === "match" && activity.ready.expires_at < Date.now()) {
      await this.ctx.storage.delete(ACTIVITY);
      return null;
    }
    return activity;
  }

  async claim(account: string, next: Activity): Promise<void> {
    const current = await this.activity();
    const upgrade = next.kind === "match" && current?.kind !== "match";
    const repeat = current?.kind === "room" && next.kind === "room" && current.code === next.code;
    if (current !== null && !upgrade && !repeat) throw new DomainError("conflict");
    await this.ctx.storage.put({ [ACTIVITY]: next, [ACCOUNT]: account });
    if (next.kind === "match") this.push({ type: "match_ready", data: next.ready });
    await this.announce();
  }

  async release(kind: Activity["kind"]): Promise<boolean> {
    const current = await this.activity();
    if (current?.kind !== kind) return false;
    await this.ctx.storage.delete(ACTIVITY);
    await this.announce();
    return true;
  }

  async leaveMatch(): Promise<void> {
    const current = await this.activity();
    if (current?.kind !== "match") throw new DomainError("not_found");
    await this.release("match");
    this.push({ type: "match_left", data: current.ready.match });
  }

  async matchOver(match: Match): Promise<void> {
    const current = await this.activity();
    if (current?.kind === "match" && current.ready.match === match.id) await this.release("match");
    this.push({ type: "match_over", data: match });
  }

  private async hello(account: Account) {
    const activity = await this.activity();
    return {
      account,
      rank: await rankFor(this.env, account.id),
      friends: await listFriends(this.env, account.id),
      room: activity?.kind === "room" ? await roomOf(this.env, activity.code).view() : null,
      queue: activity?.kind === "queue" ? await queueOf(this.env).view(account.id) : null,
      match: activity?.kind === "match" ? activity.ready : null,
    };
  }

  private async announce(): Promise<void> {
    const id = await this.ctx.storage.get<string>(ACCOUNT);
    if (id === undefined) return;
    const profile = { ...(await profileOf(this.env, id)), presence: await this.presence() };
    const friends = await acceptedFriends(this.env, id);
    await Promise.all(friends.map((f) => hubOf(this.env, f).push({ type: "profile", data: profile })));
  }
}
