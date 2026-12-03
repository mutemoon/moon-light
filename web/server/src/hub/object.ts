import type { WebSocket as WsSocket } from "ws";
import type { Account, Match, MatchReady, Presence, Push } from "@moon/proto/gen";
import { type Env, hubOf, queueOf, roomOf } from "../env.ts";
import { acceptedFriends, listFriends } from "../friends/service.ts";
import { profileOf, rankFor } from "../profile/service.ts";
import { DomainError } from "../shared/errors.ts";

export type Activity = { kind: "room"; code: string } | { kind: "queue" } | { kind: "match"; ready: MatchReady };

const PRESENCE: Record<Activity["kind"], Presence> = { room: "in_room", queue: "in_queue", match: "in_match" };

export class Hub {
  private readonly sockets = new Set<WsSocket>();
  private currentActivity: Activity | null = null;
  private accountId: string | null = null;
  private readonly env: Env;

  constructor(env: Env, accountId: string) {
    this.env = env;
    this.accountId = accountId;
  }

  async connect(account: Account, socket: WsSocket): Promise<void> {
    this.accountId = account.id;
    const first = this.sockets.size === 0;
    this.sockets.add(socket);
    socket.on("close", () => {
      this.sockets.delete(socket);
      if (this.sockets.size === 0) void this.announce();
    });
    const hello: Push = { type: "hello", data: await this.hello(account) };
    if (socket.readyState === socket.OPEN) socket.send(JSON.stringify(hello));
    if (first) void this.announce();
  }

  push(message: Push): void {
    const text = JSON.stringify(message);
    for (const socket of this.sockets) {
      if (socket.readyState === socket.OPEN) socket.send(text);
    }
  }

  presence(): Presence {
    const activity = this.activity();
    if (activity !== null) return PRESENCE[activity.kind];
    return this.sockets.size > 0 ? "online" : "offline";
  }

  activity(): Activity | null {
    if (this.currentActivity?.kind === "match" && this.currentActivity.ready.expires_at < Date.now()) {
      this.currentActivity = null;
      return null;
    }
    return this.currentActivity;
  }

  async claim(account: string, next: Activity): Promise<void> {
    const current = this.activity();
    const upgrade = next.kind === "match" && current?.kind !== "match";
    const repeat = current?.kind === "room" && next.kind === "room" && current.code === next.code;
    if (current !== null && !upgrade && !repeat) throw new DomainError("conflict");
    this.accountId = account;
    this.currentActivity = next;
    if (next.kind === "match") this.push({ type: "match_ready", data: next.ready });
    await this.announce();
  }

  async release(kind: Activity["kind"]): Promise<boolean> {
    const current = this.activity();
    if (current?.kind !== kind) return false;
    this.currentActivity = null;
    await this.announce();
    return true;
  }

  async leaveMatch(): Promise<void> {
    const current = this.activity();
    if (current?.kind !== "match") throw new DomainError("not_found");
    await this.release("match");
    this.push({ type: "match_left", data: current.ready.match });
  }

  async matchOver(match: Match): Promise<void> {
    const current = this.activity();
    if (current?.kind === "match" && current.ready.match === match.id) await this.release("match");
    this.push({ type: "match_over", data: match });
  }

  private async hello(account: Account) {
    const activity = this.activity();
    return {
      account,
      rank: rankFor(this.env, account.id),
      friends: await listFriends(this.env, account.id),
      room: activity?.kind === "room" ? roomOf(this.env, activity.code).view() : null,
      queue: activity?.kind === "queue" ? queueOf(this.env).view(account.id) : null,
      match: activity?.kind === "match" ? activity.ready : null,
    };
  }

  private async announce(): Promise<void> {
    const id = this.accountId;
    if (id === null) return;
    const profile = { ...(await profileOf(this.env, id)), presence: this.presence() };
    const friends = acceptedFriends(this.env, id);
    for (const friendId of friends) hubOf(this.env, friendId).push({ type: "profile", data: profile });
  }
}
