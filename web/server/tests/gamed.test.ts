import assert from "node:assert/strict";
import { type ChildProcess, execFile, spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { promisify } from "node:util";
import { Server } from "./harness.ts";

const BIN = join(import.meta.dirname, "../../../zig-out/bin");
const GAMED = join(BIN, "moba-gamed");
const NET = join(BIN, "moba-net");
const PORT = 27800;
const run = promisify(execFile);
const ready = existsSync(GAMED) && existsSync(NET);

let server: Server;
let gamed: ChildProcess;

before(async () => {
  if (!ready) return;
  server = await Server.start({ RANKED_SIZE: "2" });
  const args = ["--control", server.base, "--name", "real", "--host", "127.0.0.1", "--port", String(PORT), "--abandon", "6"];
  gamed = spawn(GAMED, args, { env: { ...process.env, MOON_FLEET_KEY: "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f" }, stdio: ["ignore", "ignore", "inherit"] });
});
after(() => {
  if (!ready) return;
  gamed.kill();
  server.stop();
});

const play = async (invite: string, seconds: number): Promise<{ ok: boolean; seat: number; moved: number; clock: number }> =>
  JSON.parse((await run(NET, ["join", invite, String(seconds)])).stdout);

test("a room started on the website is played on a real game server, which reports back", { skip: !ready && "build moba-gamed and moba-net first" }, async () => {
  const [a, b] = [await server.player("Ga"), await server.player("Gb")];
  await Promise.all([a.connect(), b.connect()]);
  const room = await a.call("createRoom", { name: "real", password: null, hidden: true });
  await b.call("joinRoom", { code: room.code, password: null });
  await b.call("takeSeat", { team: 1, slot: 3, hero: "warden", ready: true });
  for (let i = 0; ; i++) {
    const error = await a.call("startRoom", {}).then(() => null, (e: unknown) => e);
    if (error === null) break;
    assert.ok(i < 40, String(error));
    await new Promise((done) => setTimeout(done, 250));
  }
  const [ra, rb] = [await a.next("match_ready"), await b.next("match_ready")];
  const [pa, pb] = await Promise.all([play(ra.invite, 8), play(rb.invite, 8)]);
  assert.deepEqual([pa.ok, pb.ok, pa.seat, pb.seat], [true, true, 0, 8]);
  assert.ok(pa.moved > 500 && pb.moved > 500 && pa.clock > 150);
  const over = await a.next("match_over", () => true);
  assert.equal(over.id, ra.match);
  assert.equal(over.state, "abandoned");
  assert.ok(over.duration_s > 3);
  const again = await play(ra.invite, 3).catch(() => null);
  assert.equal(again, null);
});
