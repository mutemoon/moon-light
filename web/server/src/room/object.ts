import { DurableObject } from "cloudflare:workers";
import type { ArrangeSeat, HeroKind, Profile, Room, RoomSeat, RoomSummary, TakeSeat } from "@moon/proto/gen";
import { type Env, hubOf, queueOf } from "../env.ts";
import { launch } from "../match/launch.ts";
import { DomainError } from "../shared/errors.ts";
import { sha256 } from "../shared/ids.ts";

const STATE = "room";
const TEAM_SIZE = 5;
const DEFAULT_HERO: HeroKind = "warden";
const IDLE_MS = 30 * 60 * 1000;

interface State {
  room: Room;
  password: string | null;
}

const openSeats = (): RoomSeat[] =>
  [0, 1].flatMap((team) => Array.from({ length: TEAM_SIZE }, (_, slot) => ({ team, slot, kind: "open" as const, profile: null, hero: DEFAULT_HERO, ready: false })));

const cleared = (seat: RoomSeat, kind: RoomSeat["kind"]): RoomSeat => ({ ...seat, kind, profile: null, hero: DEFAULT_HERO, ready: false });
const summaryOf = (room: Room): RoomSummary => ({
  code: room.code,
  name: room.name,
  host: room.seats.find((s) => s.profile?.id === room.host)?.profile?.name ?? room.name,
  locked: room.locked,
  players: members(room).length,
  bots: room.seats.filter((s) => s.kind === "bot").length,
  seats: room.seats.filter((s) => s.kind !== "closed").length,
});
const members = (room: Room) => room.seats.flatMap((s) => (s.profile === null ? [] : [s.profile.id]));

export class RoomObject extends DurableObject<Env> {
  async create(code: string, name: string, password: string | null, hidden: boolean, host: Profile): Promise<Room | null> {
    if ((await this.ctx.storage.get(STATE)) !== undefined) return null;
    await hubOf(this.env, host.id).claim(host.id, { kind: "room", code });
    const room: Room = { code, name, host: host.id, locked: password !== null, hidden, seats: openSeats() };
    this.sit(room, host);
    return this.save({ room, password: password === null ? null : await sha256(password) });
  }

  async view(): Promise<Room | null> {
    return (await this.ctx.storage.get<State>(STATE))?.room ?? null;
  }

  async join(profile: Profile, password: string | null): Promise<Room> {
    const state = await this.state();
    if (members(state.room).includes(profile.id)) return state.room;
    if (state.password !== null && (password === null || (await sha256(password)) !== state.password)) throw new DomainError("forbidden");
    if (!state.room.seats.some((s) => s.kind === "open")) throw new DomainError("conflict");
    await hubOf(this.env, profile.id).claim(profile.id, { kind: "room", code: state.room.code });
    this.sit(state.room, profile);
    return this.save(state);
  }

  async take(account: string, want: TakeSeat): Promise<Room> {
    const state = await this.state();
    const from = this.seatOf(state.room, account);
    const to = state.room.seats.find((s) => s.team === want.team && s.slot === want.slot);
    if (to === undefined) throw new DomainError("not_found");
    if (to !== from && to.kind !== "open") throw new DomainError("conflict");
    const { profile } = from;
    Object.assign(from, cleared(from, "open"));
    Object.assign(to, { kind: "human", profile, hero: want.hero, ready: want.ready });
    return this.save(state);
  }

  async arrange(account: string, want: ArrangeSeat): Promise<Room> {
    const state = await this.state();
    if (state.room.host !== account) throw new DomainError("forbidden");
    const seat = state.room.seats.find((s) => s.team === want.team && s.slot === want.slot);
    if (seat === undefined || want.kind === "human" || seat.profile?.id === account) throw new DomainError("bad_request");
    const removed = seat.profile;
    Object.assign(seat, cleared(seat, want.kind));
    if (removed !== null) await this.dismiss(state.room.code, removed.id);
    return this.save(state);
  }

  async leave(account: string): Promise<void> {
    const state = await this.state();
    const seat = this.seatOf(state.room, account);
    Object.assign(seat, cleared(seat, "open"));
    await this.dismiss(state.room.code, account);
    const [next] = members(state.room);
    if (next === undefined) return this.close(state.room.code);
    if (state.room.host === account) state.room.host = next;
    await this.save(state);
  }

  async start(account: string): Promise<void> {
    const state = await this.state();
    if (state.room.host !== account) throw new DomainError("forbidden");
    const people = state.room.seats.filter((s) => s.profile !== null);
    if (people.some((s) => !s.ready && s.profile?.id !== account)) throw new DomainError("conflict");
    await launch(
      this.env,
      "custom",
      people.flatMap((s) => (s.profile === null ? [] : [{ account: s.profile.id, seat: s.team * TEAM_SIZE + s.slot, hero: s.hero }])),
      state.room.seats.flatMap((s) => (s.kind === "open" || s.kind === "closed" ? [s.team * TEAM_SIZE + s.slot] : [])),
    );
    await this.close(state.room.code);
  }

  async alarm(): Promise<void> {
    const state = await this.ctx.storage.get<State>(STATE);
    if (state === undefined) return;
    await Promise.all(members(state.room).map((id) => this.dismiss(state.room.code, id)));
    await this.close(state.room.code);
  }

  private async close(code: string): Promise<void> {
    await this.ctx.storage.deleteAll();
    await queueOf(this.env).unlistRoom(code);
  }

  private async state(): Promise<State> {
    const state = await this.ctx.storage.get<State>(STATE);
    if (state === undefined) throw new DomainError("not_found");
    return state;
  }

  private seatOf(room: Room, account: string): RoomSeat {
    const seat = room.seats.find((s) => s.profile?.id === account);
    if (seat === undefined) throw new DomainError("not_found");
    return seat;
  }

  private sit(room: Room, profile: Profile): void {
    const count = (team: number) => room.seats.filter((s) => s.team === team && s.profile !== null).length;
    const free = room.seats.filter((s) => s.kind === "open").sort((a, b) => count(a.team) - count(b.team) || a.team - b.team || a.slot - b.slot);
    const [seat] = free;
    if (seat === undefined) throw new DomainError("conflict");
    Object.assign(seat, { kind: "human", profile: { ...profile, presence: "in_room" }, ready: false });
  }

  private async dismiss(code: string, account: string): Promise<void> {
    const hub = hubOf(this.env, account);
    await hub.release("room");
    await hub.push({ type: "room_left", data: code });
  }

  private async save(state: State): Promise<Room> {
    await this.ctx.storage.put(STATE, state);
    await this.ctx.storage.setAlarm(Date.now() + IDLE_MS);
    if (!state.room.hidden) await queueOf(this.env).listRoom(summaryOf(state.room));
    await Promise.all(members(state.room).map((id) => hubOf(this.env, id).push({ type: "room", data: state.room })));
    return state.room;
  }
}
