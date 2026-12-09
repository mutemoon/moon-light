import { test } from "node:test";
import assert from "node:assert/strict";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { grantExample, routes, schemas } from "./gen.ts";
import { sealTicket } from "./grant.ts";
import { call, check, type Schema } from "./runtime.ts";

const id = "01890a5d-ac96-774b-bcce-b302099a8057";

/** A valid value for any schema. */
function sample(s: Schema): unknown {
  switch (s[0]) {
    case "ref": return sample(schemas[s[1]]!);
    case "bool": return true;
    case "int": return s[2];
    case "str": return s[3] === "id" ? id : s[3] === "email" ? "a@b.c" : s[3] === "code" ? "A".repeat(s[1]) : "a".repeat(s[1]);
    case "enum": return s[1][0];
    case "opt": return sample(s[1]);
    case "list": return [sample(s[2])];
    case "union": { const [k, f] = Object.entries(s[1])[0]!; return { type: k, data: sample(f) }; }
    case "obj": return Object.fromEntries(Object.entries(s[1]).map(([k, f]) => [k, sample(f)]));
  }
}

test("every reference resolves and every type accepts its sample", () => {
  for (const [name, s] of Object.entries(schemas)) assert.equal(check(s, sample(s)), null, name);
  for (const r of Object.values(routes)) assert.ok(schemas[r.req] && schemas[r.res]);
});

test("every object rejects a missing, an extra and a null-ed field", () => {
  for (const [name, s] of Object.entries(schemas)) {
    if (s[0] !== "obj") continue;
    const good = sample(s) as Record<string, unknown>;
    assert.equal(check(s, { ...good, extra: 1 }), "$.extra", name);
    for (const [k, f] of Object.entries(s[1])) {
      const { [k]: _, ...rest } = good;
      assert.equal(check(s, rest), `$.${k}`, name);
      if (f[0] !== "opt") assert.ok(check(s, { ...good, [k]: null }), `${name}.${k}`);
    }
  }
});

test("limits and formats", () => {
  const reg = { email: "a@b.c", password: "0123456789", name: "磐_1" };
  const bad = (o: object) => check(schemas.Register!, { ...reg, ...o });
  assert.equal(bad({}), null);
  assert.equal(bad({ password: "short" }), "$.password");
  assert.equal(bad({ email: "nope" }), "$.email");
  assert.equal(bad({ name: "a b" }), "$.name");
  assert.equal(bad({ name: "a\u0000b" }), "$.name");
  assert.equal(check(["int", 0, 255], 256), "$");
  assert.equal(check(["int", 0, 255], 1.5), "$");
  assert.equal(check(schemas.Push!, { type: "constructor", data: {} }), "$");
  assert.equal(check(schemas.FeedbackMessage!, "第一行：卡顿\n第二行：复现步骤"), null);
  assert.equal(check(schemas.FeedbackMessage!, "短"), "$");
  assert.equal(check(schemas.FeedbackMessage!, "第一行\u0000非法"), "$");
});

test("grant: TypeScript seals exactly what Zig seals", async () => {
  const key = Uint8Array.from({ length: 32 }, (_, i) => i);
  const text = await sealTicket(key, { match: "11111111-1111-1111-1111-111111111111", ident: "22222222-2222-2222-2222-222222222222", seat: 3, humans: 9, expires_ms: 0x123456789a, key, empty: 0x201 }, new Uint8Array(12).fill(7));
  assert.equal(text, grantExample);
});

test("routes: names, paths and methods are unique", () => {
  const keys = Object.values(routes).map((r) => `${r.method} ${r.path}`);
  assert.equal(new Set(keys).size, keys.length);
});

test("call: checks the request, the response and the error body over real HTTP", async () => {
  let reply: [number, unknown] = [200, {}];
  let hits = 0;
  const server = createServer((_, res) => { hits++; res.writeHead(reply[0]).end(JSON.stringify(reply[1])); });
  await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  try {
    await assert.rejects(call(base, "forgotPassword", { email: "nope" }), /request forgotPassword: \$\.email/);
    assert.equal(hits, 0);
    reply = [200, sample(schemas.Account!)];
    assert.equal((await call(base, "me", {}, "t")).id, id);
    reply = [200, { id }];
    await assert.rejects(call(base, "me", {}), /response me: \$\.name/);
    reply = [429, { code: "rate_limited", request_id: id, retry_after_ms: 5 }];
    await assert.rejects(call(base, "me", {}), (e: any) => e.error.code === "rate_limited");
  } finally {
    server.close();
  }
});
