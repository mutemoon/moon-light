import assert from "node:assert/strict";
import { test } from "node:test";
import { newStanding, pickGroup, pointsDelta, rankOf, splitTeams, type Ticket } from "../src/rating/rating.ts";

const at = (points: number, games = 10) => ({ points, wins: games, losses: 0 });
const ticket = (account: string, points: number, since = 0): Ticket => ({ account, points, since });

test("even teams trade the same points; upsets pay more; placements move faster", () => {
  const even = [at(1500), at(1500)];
  assert.equal(pointsDelta(at(1500), even, even, true), 12);
  assert.equal(pointsDelta(at(1500), even, even, false), -12);
  assert.ok(pointsDelta(at(1300), [at(1300)], [at(1700)], true) > pointsDelta(at(1700), [at(1700)], [at(1300)], true));
  assert.equal(pointsDelta(newStanding(), [newStanding()], [newStanding()], true), 24);
  assert.equal(pointsDelta(at(2900), [at(2900)], [at(800)], true), 1);
  assert.equal(pointsDelta(at(0), [at(0)], [at(0)], false), 0);
});

test("every tier is reachable and better points never mean a worse rank", () => {
  const tiers = new Set<string>();
  const order = ["iron", "bronze", "silver", "gold", "platinum", "emerald", "diamond", "master", "grandmaster", "challenger"];
  let last = -1;
  for (let p = 0; p < 3000; p += 5) {
    const r = rankOf(at(p));
    tiers.add(r.tier);
    const value = order.indexOf(r.tier) * 10 + (4 - r.division);
    assert.ok(value >= last, `${p}`);
    assert.ok(r.division >= 1 && r.division <= 4);
    last = Math.max(last, value);
  }
  assert.equal(tiers.size, 10);
});

test("grouping: closest players first, wider the longer they wait", () => {
  const far = [ticket("a", 1000), ticket("b", 2000)];
  assert.equal(pickGroup(far, 2, 0), null);
  assert.equal(pickGroup(far, 2, 79_000), null);
  assert.equal(pickGroup(far, 2, 81_000)?.length, 2);
  assert.deepEqual(pickGroup([ticket("a", 1000), ticket("b", 1150), ticket("c", 1160)], 2, 0)?.map((t) => t.account), ["b", "c"]);
  assert.equal(pickGroup([ticket("a", 1)], 2, 0), null);
});

test("teams: the split with the smallest gap", () => {
  const group = [1000, 1100, 1200, 1300, 1400, 1500, 1600, 1700, 1800, 1900].map((p, i) => ticket(`${i}`, p));
  const [a, b] = splitTeams(group);
  const sum = (t: Ticket[]) => t.reduce((s, x) => s + x.points, 0);
  assert.equal(a.length, 5);
  assert.equal(b.length, 5);
  assert.ok(Math.abs(sum(a) - sum(b)) <= 100);
});
