import assert from "node:assert/strict";
import { test } from "node:test";
import type { Friend, Hello, Room } from "@moon/proto/gen";
import { reduce } from "../src/lobby/state.ts";

const hello: Hello = {
  account: { id: "a", name: "甲", email_verified: true, created_at: 0 },
  rank: { tier: "glaze", division: 4, points: 1500, wins: 0, losses: 0, placements_left: 5 },
  friends: [],
  room: null,
  queue: null,
  match: null,
};
const room: Room = { code: "AAAAAA", name: "r", host: "a", locked: false, seats: [] };
const friend: Friend = { profile: { id: "b", name: "乙", presence: "online", rank: null }, state: "incoming", since: 0 };
const start = reduce(null, { type: "hello", data: hello });

test("nothing happens before hello, and hello replaces everything but the last result", () => {
  assert.equal(reduce(null, { type: "room", data: room }), null);
  assert.deepEqual(start, { ...hello, lastMatch: null });
});

test("leaving one room does not close another", () => {
  const inRoom = reduce(start, { type: "room", data: room });
  assert.equal(reduce(inRoom, { type: "room_left", data: "BBBBBB" })?.room, room);
  assert.equal(reduce(inRoom, { type: "room_left", data: "AAAAAA" })?.room, null);
});

test("a friend is updated in place, never doubled", () => {
  const one = reduce(start, { type: "friend", data: friend });
  const two = reduce(one, { type: "friend", data: { ...friend, state: "accepted" } });
  assert.equal(two?.friends.length, 1);
  assert.equal(two?.friends[0]?.state, "accepted");
  assert.equal(reduce(two, { type: "profile", data: { ...friend.profile, presence: "in_match" } })?.friends[0]?.profile.presence, "in_match");
  assert.equal(reduce(two, { type: "friend_removed", data: "b" })?.friends.length, 0);
});

test("a match takes over the stage and its result clears it", () => {
  const ready = { match: "m", mode: "ranked" as const, invite: "moon://x", expires_at: 1 };
  const playing = reduce(reduce(start, { type: "queue", data: { since: 0, waiting: 1 } }), { type: "match_ready", data: ready });
  assert.equal(playing?.queue, null);
  const over = reduce(playing, { type: "match_over", data: { id: "m", mode: "ranked", state: "finished", started_at: 0, duration_s: 1, winner: 0, players: [] } });
  assert.equal(over?.match, null);
  assert.equal(over?.lastMatch?.id, "m");
});
