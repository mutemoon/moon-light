import { drizzle } from "drizzle-orm/d1";
import type { HeroKind, MatchReady, RoomMode } from "@moon/proto/gen";
import { sealTicket } from "@moon/proto/grant";
import { matches, matchPlayers } from "../db/schema.ts";
import { type Env, fleetOf, hubOf } from "../env.ts";
import { fleetKey } from "../fleet/key.ts";
import { DomainError } from "../shared/errors.ts";
import { uuidv7 } from "../shared/ids.ts";

export interface Seating {
  account: string;
  seat: number;
  hero: HeroKind;
}

const TICKET_LIFETIME_MS = 2 * 3600 * 1000;

export async function launch(env: Env, mode: RoomMode, seats: readonly Seating[], empty: readonly number[] = []): Promise<void> {
  const place = await fleetOf(env).assign();
  if (place === null) throw new DomainError("unavailable");
  const now = Date.now();
  const id = uuidv7(now);
  const expires_at = now + TICKET_LIFETIME_MS;
  const db = drizzle(env.DB);
  const mask = empty.reduce((bits, seat) => bits | (1 << seat), 0);
  const blank = { left: false, kills: 0, deaths: 0, assists: 0, cs: 0, points_delta: 0 };
  await db.batch([
    db.insert(matches).values({ id, created_at: now, mode, server: place.server, state: "running", duration_s: 0 }),
    ...seats.map((s) => db.insert(matchPlayers).values({ match_id: id, account_id: s.account, seat: s.seat, hero: s.hero, ...blank })),
  ]);
  await Promise.all(
    seats.map(async (s) => {
      const grant = { match: id, ident: s.account, seat: s.seat, humans: seats.length, expires_ms: expires_at, key: crypto.getRandomValues(new Uint8Array(32)), empty: mask };
      const ticket = await sealTicket(fleetKey(env), grant, crypto.getRandomValues(new Uint8Array(12)));
      const ready: MatchReady = { match: id, mode, invite: `moon://${place.host}:${place.port}/t.${ticket}`, expires_at };
      await hubOf(env, s.account).claim(s.account, { kind: "match", ready });
    }),
  );
}
