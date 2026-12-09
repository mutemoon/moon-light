import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { call } from "@moon/proto/runtime";
import type { MatchReport } from "@moon/proto/gen";
import { PASSWORD, Player, refused, Server } from "./harness.ts";

let server: Server;
before(async () => {
  server = await Server.start({ RANKED_SIZE: "2" });
});
after(() => {
  if (process.env["MOON_LOG"]) console.log(server.output);
  server.stop();
});

const reportFor = (match: string, winner: 0 | 1 | null): MatchReport => ({
  server: "test",
  match,
  winner,
  duration_s: 1200,
  outcomes: [0, 5].map((seat) => ({ seat, left: false, kills: 3, deaths: 1, assists: 2, cs: 90 })),
});

test("auth: verification gates play, answers never reveal an address, reset ends sessions", async () => {
  const email = "ann@example.com";
  await call(server.base, "register", { email, password: PASSWORD, name: "Ann" });
  await assert.rejects(call(server.base, "register", { email: "other@example.com", password: PASSWORD, name: "aNN" }), refused("conflict"));
  assert.deepEqual(await call(server.base, "register", { email: "ANN@example.com", password: PASSWORD, name: "Ann2" }), {});
  await assert.rejects(call(server.base, "login", { email, password: "wrong password", platform: "client" }), refused("unauthorized"));
  await assert.rejects(call(server.base, "login", { email: "nobody@example.com", password: PASSWORD, platform: "client" }), refused("unauthorized"));
  const session = await call(server.base, "login", { email, password: PASSWORD, platform: "client" });
  const token = session.token ?? "";
  await assert.rejects(call(server.base, "createRoom", { name: "r", password: null, hidden: true }, token), refused("forbidden"));
  const link = await server.mailTo(email, "verify");
  await call(server.base, "verifyEmail", { token: link });
  await assert.rejects(call(server.base, "verifyEmail", { token: link }), refused("not_found"));
  assert.equal((await call(server.base, "me", {}, token)).email_verified, true);
  assert.deepEqual(await call(server.base, "forgotPassword", { email: "nobody@example.com" }), {});
  await call(server.base, "forgotPassword", { email });
  await call(server.base, "resetPassword", { token: await server.mailTo(email, "reset"), password: "another long one" });
  await assert.rejects(call(server.base, "me", {}, token), refused("unauthorized"));
  await assert.rejects(call(server.base, "login", { email, password: PASSWORD, platform: "client" }), refused("unauthorized"));
  assert.ok(await call(server.base, "login", { email, password: "another long one", platform: "client" }));
});

test("website session: HttpOnly cookie, foreign origins refused", async () => {
  const p = await server.player("Cookie");
  const headers = { "content-type": "application/json", origin: "http://localhost:5391" };
  const res = await fetch(`${server.base}/v1/auth/login`, { method: "POST", headers, body: JSON.stringify({ email: p.email, password: PASSWORD, platform: "web" }) });
  const cookie = res.headers.get("set-cookie") ?? "";
  assert.match(cookie, /HttpOnly/);
  assert.match(cookie, /SameSite=Lax/);
  const body: unknown = await res.json();
  assert.equal((body as { token: unknown }).token, null);
  const sent = cookie.split(";")[0] ?? "";
  assert.equal((await fetch(`${server.base}/v1/me`, { headers: { cookie: sent } })).status, 200);
  const evil = { "content-type": "application/json", origin: "http://evil.example", cookie: sent };
  assert.equal((await fetch(`${server.base}/v1/rooms`, { method: "POST", headers: evil, body: JSON.stringify({ name: "x", password: null, hidden: true }) })).status, 403);
  assert.equal((await fetch(`${server.base}/v1/rooms`, { method: "POST", headers: { ...headers, cookie: sent }, body: JSON.stringify({ name: "x", password: null, hidden: true, extra: 1 }) })).status, 400);
});

test("rate limit: guessing one address stops after a few tries", async () => {
  const codes: string[] = [];
  for (let i = 0; i < 12; i++) {
    await call(server.base, "login", { email: "target@example.com", password: "guess number one", platform: "client" }).catch((e) => codes.push(e.error.code));
  }
  assert.ok(codes.includes("rate_limited"));
});

test("friends: request, accept, presence, remove, block", async () => {
  const [a, b] = [await server.player("Fa"), await server.player("Fb")];
  await Promise.all([a.connect(), b.connect()]);
  assert.equal((await a.call("friendRequest", { name: "fB" })).state, "outgoing");
  assert.equal((await b.next("friend")).state, "incoming");
  await assert.rejects(a.call("friendAccept", { id: b.account.id }), refused("not_found"));
  assert.equal((await b.call("friendAccept", { id: a.account.id })).state, "accepted");
  assert.equal((await a.next("friend", (f) => f.state === "accepted")).profile.presence, "online");
  b.disconnect();
  await a.next("profile", (p) => p.id === b.account.id && p.presence === "offline");
  assert.equal((await a.call("friends", {})).friends.length, 1);
  await a.call("friendBlock", { id: b.account.id });
  assert.equal((await a.call("friends", {})).friends.length, 0);
  await assert.rejects(b.call("friendRequest", { name: "Fa" }), refused("not_found"));
  await assert.rejects(a.call("friendRequest", { name: "Fa" }), refused("not_found"));
});

async function roomOfTwo(prefix: string): Promise<[Player, Player]> {
  const [a, b] = [await server.player(`${prefix}a`), await server.player(`${prefix}b`)];
  await Promise.all([a.connect(), b.connect()]);
  const room = await a.call("createRoom", { name: "窑口", password: "pw", hidden: true });
  await b.call("joinRoom", { code: room.code, password: "pw" });
  return [a, b];
}

test("rooms: password, seats, host rights, kicking, host hand-over", async () => {
  const [a, b, c] = [await server.player("Ra"), await server.player("Rb"), await server.player("Rc")];
  await Promise.all([a.connect(), b.connect(), c.connect()]);
  const room = await a.call("createRoom", { name: "窑口", password: "pw", hidden: true });
  await assert.rejects(b.call("joinRoom", { code: room.code, password: "no" }), refused("forbidden"));
  await assert.rejects(b.call("joinRoom", { code: "ZZZZZZ", password: null }), refused("not_found"));
  const joined = await b.call("joinRoom", { code: room.code, password: "pw" });
  assert.equal(joined.seats.filter((s) => s.profile !== null).length, 2);
  assert.notEqual(joined.seats.find((s) => s.profile?.id === a.account.id)?.team, joined.seats.find((s) => s.profile?.id === b.account.id)?.team);
  await assert.rejects(b.call("createRoom", { name: "two", password: null, hidden: true }), refused("conflict"));
  await assert.rejects(b.call("enqueue", {}), refused("conflict"));
  await assert.rejects(b.call("arrangeSeat", { team: 0, slot: 4, kind: "bot" }), refused("forbidden"));
  await a.call("arrangeSeat", { team: 0, slot: 4, kind: "closed" });
  await assert.rejects(b.call("takeSeat", { team: 0, slot: 4, hero: "warden", ready: false }), refused("conflict"));
  const moved = await b.call("takeSeat", { team: 0, slot: 2, hero: "warden", ready: false });
  assert.equal(moved.seats.filter((s) => s.profile?.id === b.account.id).length, 1);
  await assert.rejects(a.call("startRoom", {}), refused("conflict"));
  await c.call("joinRoom", { code: room.code, password: "pw" });
  await a.call("arrangeSeat", { team: 0, slot: 2, kind: "open" });
  assert.equal(await b.next("room_left"), room.code);
  await a.call("leaveRoom", {});
  assert.equal((await c.next("room", (r) => r.host === c.account.id)).host, c.account.id);
  await c.call("leaveRoom", {});
  await assert.rejects(a.call("joinRoom", { code: room.code, password: "pw" }), refused("not_found"));
});

test("room list: public rooms show up and go away, private ones never; bots are placed by the host", async () => {
  const [a, b, c] = [await server.player("La"), await server.player("Lb"), await server.player("Lc")];
  await Promise.all([a.connect(), b.connect(), c.connect()]);
  const open = await a.call("createRoom", { name: "来人", password: null, hidden: false });
  const secret = await b.call("createRoom", { name: "私窑", password: null, hidden: true });
  const listed = (await c.call("rooms", {})).rooms;
  assert.ok(!listed.some((r) => r.code === secret.code));
  assert.deepEqual(listed.find((r) => r.code === open.code), { code: open.code, name: "来人", host: "La", locked: false, players: 1, bots: 0, seats: 10 });
  assert.ok((await c.call("joinRoom", { code: secret.code, password: null })).hidden);
  const full = await a.call("arrangeSeat", { team: 1, slot: 0, kind: "bot" });
  assert.equal(full.seats.filter((s) => s.kind === "bot").length, 1);
  await a.call("arrangeSeat", { team: 1, slot: 1, kind: "closed" });
  assert.deepEqual((await c.call("rooms", {})).rooms.filter((r) => r.code === open.code).map((r) => [r.bots, r.seats]), [[1, 9]]);
  await a.call("leaveRoom", {});
  assert.ok(!(await c.call("rooms", {})).rooms.some((r) => r.code === open.code));
});

test("room start: no server is an error, then everyone gets a ticket; results are recorded once", async () => {
  const [a, b] = await roomOfTwo("S");
  const seat = (await b.next("room")).seats.find((s) => s.profile?.id === b.account.id);
  await b.call("takeSeat", { team: seat?.team ?? 1, slot: seat?.slot ?? 0, hero: "warden", ready: true });
  await assert.rejects(a.call("startRoom", {}), refused("unavailable"));
  assert.equal(await server.heartbeat(), 200);
  await a.call("startRoom", {});
  const [ra, rb] = [await a.next("match_ready"), await b.next("match_ready")];
  assert.equal(ra.match, rb.match);
  assert.notEqual(ra.invite, rb.invite);
  assert.match(ra.invite, /^moon:\/\/127\.0\.0\.1:27700\/t\.[A-Za-z0-9_-]{187}$/);
  await assert.rejects(a.call("enqueue", {}), refused("conflict"));
  a.disconnect();
  await a.connect();
  assert.equal(await server.fleet("report", reportFor(ra.match, 0), "ff".repeat(32)), 401);
  assert.equal(await server.fleet("report", reportFor(ra.match, 0)), 200);
  const over = await b.next("match_over");
  assert.equal(over.winner, 0);
  assert.equal(over.state, "finished");
  assert.equal(over.players.find((p) => p.team === 0)?.kills, 3);
  assert.ok(over.players.every((p) => p.points_delta === 0));
  assert.equal(await server.fleet("report", reportFor(ra.match, 1)), 200);
  assert.equal((await b.call("matches", {})).matches[0]?.winner, 0);
  await a.call("enqueue", {});
  await a.call("dequeue", {});
});

test("ranked: queue pairs players, the result moves both ratings exactly once", async () => {
  await server.heartbeat();
  const [a, b] = [await server.player("Qa"), await server.player("Qb")];
  await Promise.all([a.connect(), b.connect()]);
  await a.call("enqueue", {});
  await assert.rejects(a.call("enqueue", {}), refused("conflict"));
  await b.call("enqueue", {});
  const ready = await a.next("match_ready");
  await b.next("match_ready");
  assert.equal(ready.mode, "ranked");
  await Promise.all([1, 2, 3].map(() => server.fleet("report", reportFor(ready.match, 1))));
  const over = await a.next("match_over");
  assert.deepEqual(over.players.map((p) => p.points_delta).sort((x, y) => x - y), [-24, 24]);
  const board = await call(server.base, "leaderboard", {});
  assert.deepEqual(board.standings.map((s) => s.profile.rank?.points), [1524, 1476]);
  assert.ok(board.standings.every((s) => (s.profile.rank?.wins ?? 0) + (s.profile.rank?.losses ?? 0) === 1));
  a.pushes.length = 0;
  a.disconnect();
  await a.connect();
});

test("an abandoned match moves nothing and frees its players", async () => {
  await server.heartbeat();
  const [a, b] = [await server.player("Xa"), await server.player("Xb")];
  await Promise.all([a.connect(), b.connect()]);
  await Promise.all([a.call("enqueue", {}), b.call("enqueue", {})]);
  const ready = await a.next("match_ready");
  await server.fleet("report", { ...reportFor(ready.match, null), outcomes: [] });
  const over = await a.next("match_over");
  assert.equal(over.state, "abandoned");
  assert.ok(over.players.every((p) => p.points_delta === 0));
  await b.next("match_over");
  await b.call("enqueue", {});
  await b.call("dequeue", {});
});

test("leaving a match for good frees the player", async () => {
  const a = await server.player("Gone");
  await a.connect();
  await assert.rejects(a.call("leaveMatch", {}), refused("not_found"));
  await a.call("createRoom", { name: "走", password: null, hidden: true });
  await server.heartbeat();
  await a.call("startRoom", {});
  const ready = await a.next("match_ready");
  await assert.rejects(a.call("enqueue", {}), refused("conflict"));
  await a.call("leaveMatch", {});
  assert.equal(await a.next("match_left"), ready.match);
  await a.call("enqueue", {});
  await a.call("dequeue", {});
});

test("feedback: accepts anonymous and signed-in submissions, validates input, and enforces rate limit", async () => {
  const anon = await call(server.base, "feedback", {
    category: "bug",
    message: "第一行：主界面进入训练场\n第二行：帧率表现不错",
    contact: "  tester@example.com  ",
    context: "build#1 windows-x86_64 home",
  });
  assert.match(anon.id, /^[0-9a-f-]{36}$/);

  const p = await server.player("FbUser");
  const authed = await p.call("feedback", {
    category: "balance",
    message: "磐在 6 级前护盾数值偏高，建议微调",
    contact: null,
    context: "build#1 windows-x86_64 match:warden",
  });
  assert.match(authed.id, /^[0-9a-f-]{36}$/);

  await assert.rejects(call(server.base, "feedback", { category: "idea", message: "太短", contact: null, context: "" }), /request feedback/);
  const evil = { category: "feel", message: "bad\u0000msg", contact: null, context: "" };
  assert.equal((await fetch(`${server.base}/v1/feedback`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(evil) })).status, 400);

  const codes: string[] = [];
  for (let i = 0; i < 6; i++) {
    await call(server.base, "feedback", { category: "feel", message: "重复测试提交内容", contact: null, context: "spam" }).catch((e) => codes.push(e.error.code));
  }
  assert.ok(codes.includes("rate_limited"));
});
