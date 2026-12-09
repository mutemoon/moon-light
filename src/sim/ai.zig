//! Minion lane logic, tower targeting and hero bots.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const combat = @import("combat.zig");
const abilities = @import("abilities.zig");
const shop = @import("shop.zig");
const jungle = @import("jungle.zig");
const kits = @import("kits.zig");
const ai_kits = @import("ai_kits.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

const minion_sight: f32 = 800;

pub fn minionSystem(g: *Game) void {
    var near: Near = .{};
    var q = g.w.query(&.{ .lane, .order, .pos, .unit });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive) continue;
        const l = r.get(.lane);
        const o = r.get(.order);
        const p = r.get(.pos).p;

        const keep = o.kind == .attack and g.aimable(o.target, u.team) and
            g.w.get(o.target, .pos).?.p.dist(p) < minion_sight + 300;
        // Re-evaluate on a staggered schedule, or whenever the target is lost.
        const slot = (@as(u32, @intFromFloat(g.time * 30)) + r.e.index) % 10 == 0;
        if (!keep or (slot and isHero(g, o.target))) {
            const t = minionTarget(g, near.get(g), p, u.team, r.e);
            if (!t.isNone()) {
                o.* = .{ .kind = .attack, .target = t };
                continue;
            }
            if (o.kind == .attack) {
                o.* = .{ .kind = .move, .point = p };
                l.wp = nearestWaypoint(l.lane, u.team, p);
            }
        } else continue;

        const n = map.lanes[l.lane].len;
        const radius: f32 = 300;
        while (l.wp < n and p.dist(map.waypoint(l.lane, u.team, l.wp)) < radius) l.wp += 1;
        const goal = if (l.wp < n) map.waypoint(l.lane, u.team, l.wp) else map.forTeam(map.core, 1 - u.team);
        o.* = .{ .kind = .move, .point = goal };
    }
}

fn isHero(g: *Game, e: Entity) bool {
    return g.w.has(e, .hero);
}

/// First waypoint that is ahead of `p` along the lane.
pub fn nearestWaypoint(lane: usize, team: u8, p: Vec2) usize {
    const n = map.lanes[lane].len;
    var best: usize = 0;
    var bd: f32 = std.math.floatMax(f32);
    for (0..n - 1) |i| {
        const d = Vec2.segDist(p, map.waypoint(lane, team, i), map.waypoint(lane, team, i + 1));
        if (d < bd) {
            bd = d;
            best = i + 1;
        }
    }
    return best;
}

/// Living lane-side units in the order `minionTarget` used to visit them. Nothing in `minionSystem` moves, spawns or kills,
/// so one list serves the whole pass; built on first use.
const Near = struct {
    const cap = comp.Unit.max_count + 8;
    const V = @Vector(8, f32);
    x: [cap]f32 = undefined,
    y: [cap]f32 = undefined,
    radius: [cap]f32 = undefined,
    e: [cap]Entity = undefined,
    kind: [cap]data.UnitKind = undefined,
    len: usize = 0,
    built: bool = false,
    /// only units that walk (towers skip buildings)
    movers: bool = false,

    fn get(n: *Near, g: *Game) *const Near {
        if (!n.built) {
            n.built = true;
            if (n.movers) n.fill(g, &.{ .unit, .pos, .health, .mover }) else n.fill(g, &.{ .unit, .pos, .health });
            for (n.len..n.len + 8) |i| {
                n.x[i] = std.math.inf(f32); // never within reach
                n.y[i] = 0;
                n.radius[i] = 0;
            }
        }
        return n;
    }

    fn fill(n: *Near, g: *Game, comptime tags: []const comp.World.Tag) void {
        var q = g.w.query(tags);
        while (q.next()) |r| {
            const u = r.get(.unit);
            if (u.team == jungle.neutral or !u.alive) continue; // never aimable
            const p = r.get(.pos).p;
            n.x[n.len] = p.x;
            n.y[n.len] = p.y;
            n.radius[n.len] = u.radius;
            n.e[n.len] = r.e;
            n.kind[n.len] = u.kind;
            n.len += 1;
        }
    }

    /// Visits, in list order, each candidate whose edge is within `reach` of `p`: `c.p.dist(p) - c.radius` per lane, as the scalar test.
    const Within = struct {
        n: *const Near,
        px: V,
        py: V,
        reach: V,
        i: usize = 0,
        bits: u8 = 0,
        d: [8]f32 = undefined,

        fn next(w: *Within) ?struct { i: usize, d: f32 } {
            while (w.bits == 0) {
                if (w.i >= w.n.len) return null;
                const dx = @as(V, w.n.x[w.i..][0..8].*) - w.px;
                const dy = @as(V, w.n.y[w.i..][0..8].*) - w.py;
                const d = @sqrt(dx * dx + dy * dy) - @as(V, w.n.radius[w.i..][0..8].*);
                w.d = d;
                w.bits = @bitCast(d <= w.reach);
                w.i += 8;
            }
            const k = @ctz(w.bits);
            w.bits &= w.bits - 1;
            return .{ .i = w.i - 8 + k, .d = w.d[k] };
        }
    };
    fn within(n: *const Near, p: Vec2, reach: f32) Within {
        return .{ .n = n, .px = @splat(p.x), .py = @splat(p.y), .reach = @splat(reach) };
    }
};

fn minionTarget(g: *Game, near: *const Near, p: Vec2, team: u8, self: Entity) Entity {
    var best: Entity = .none;
    var bs: f32 = std.math.floatMax(f32);
    var it = near.within(p, minion_sight);
    while (it.next()) |c| {
        const e = near.e[c.i];
        if (!g.aimable(e, team)) continue;
        var score = c.d;
        switch (near.kind[c.i]) {
            .hero => {
                const h = g.w.get(e, .hero).?;
                // Defend allied heroes: a recent aggressor outranks everything nearby.
                score += if (h.aggro_until > g.time) -2000 else 1200;
            },
            .tower, .core, .barracks => score += 600,
            else => score += @as(f32, @floatFromInt((e.index ^ self.index) % 4)) * 40, // spread focus
        }
        if (score < bs) {
            bs = score;
            best = e;
        }
    }
    return best;
}

pub fn towerSystem(g: *Game) void {
    if (g.no_tower_attack) {
        var q0 = g.w.query(&.{.tower});
        while (q0.next()) |r| {
            const t = r.get(.tower);
            t.target = .none;
            t.ramp = 0;
        }
        return;
    }
    var walkers: Near = .{ .movers = true }; // camps are not the towers' business
    var q = g.w.query(&.{ .tower, .attack, .pos, .unit, .stats });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive) continue;
        const t = r.get(.tower);
        const at = r.get(.attack);
        if (t.disabled > 0) {
            t.disabled = @max(0, t.disabled - dt);
            t.target = .none;
            t.ramp = 0;
            continue;
        }
        const p = r.get(.pos).p;
        const range = r.get(.stats).range;
        at.cd -= dt;

        const prev = t.target;
        if (!g.aimable(t.target, u.team) or g.w.get(t.target, .pos).?.p.dist(p) > range + g.w.get(t.target, .unit).?.radius) t.target = .none;

        // Dive protection: switch to a hero that just hurt an allied hero under this tower.
        var best: Entity = .none;
        var bs: f32 = std.math.floatMax(f32);
        const near = walkers.get(g);
        var it = near.within(p, range);
        while (it.next()) |c| {
            const ce = near.e[c.i];
            if (!g.aimable(ce, u.team) or kits.realmIsolated(g, r.e, ce)) continue;
            var s = c.d;
            if (near.kind[c.i] == .hero) {
                const h = g.w.get(ce, .hero).?;
                if (h.aggro_until > g.time and allyHeroNear(g, p, u.team, range)) {
                    if (!isHero(g, t.target)) t.target = ce;
                }
                s += 10000; // heroes last: a 100-metre penalty in the old scale
            }
            if (s < bs) {
                bs = s;
                best = ce;
            }
        }
        if (t.target.isNone()) t.target = best;
        if (!t.target.eql(prev)) t.ramp = 0;
        if (t.target.isNone()) {
            t.ramp = 0;
            continue;
        }
        if (at.cd <= 0) {
            at.cd = r.get(.stats).attackPeriod();
            combat.launch(g, r.e, t.target);
        }
    }
}

fn allyHeroNear(g: *Game, p: Vec2, team: u8, range: f32) bool {
    for (g.heroes[team]) |h| {
        if (g.aliveUnit(h) != null and g.w.get(h, .pos).?.p.dist(p) < range + 200) return true;
    }
    return false;
}

// ------------------------------------------------------------------- bots

const think_interval: f32 = 0.2;

pub fn botSystem(g: *Game) void {
    var q = g.w.query(&.{ .bot, .hero, .unit, .pos, .health, .stats });
    while (q.next()) |r| {
        const bot = r.get(.bot);
        bot.think -= dt;
        if (bot.think > 0) continue;
        bot.think = think_interval + g.prng.random().float(f32) * 0.05;
        think(g, r.e, bot, r.get(.hero), r.get(.unit), r.get(.pos).p, r.get(.health), r.get(.stats));
    }
}

/// One bot decision for `e` now, whoever controls it (RL teacher: the env records what a bot would order).
pub fn thinkFor(g: *Game, e: Entity, bot: *comp.Bot) void {
    const w = g.w;
    think(g, e, bot, w.get(e, .hero).?, w.get(e, .unit).?, w.get(e, .pos).?.p, w.get(e, .health).?, w.get(e, .stats).?);
}

/// Distance meaning "nothing found".
const far: f32 = 1e9;

const Scan = struct {
    hero: Entity = .none, // weakest reachable enemy hero
    hero_d: f32 = far,
    enemies: u8 = 0,
    allies: u8 = 1,
    tower: Entity = .none, // closest enemy tower/core, vulnerable or not
    tower_d: f32 = far,
    barracks: Entity = .none, // closest one that can be hit
    barracks_d: f32 = far,
    last_hit: Entity = .none,
    minion: Entity = .none,
    minion_d: f32 = far,
    front: ?Vec2 = null, // furthest-advanced allied minion in our lane
    tanking: u8 = 0, // allied minions inside that tower's range
};

fn progress(team: u8, p: Vec2, lane: u8) f32 {
    // Distance travelled along the lane polyline.
    const n = map.lanes[lane].len;
    var acc: f32 = 0;
    var best: f32 = 0;
    var bd: f32 = std.math.floatMax(f32);
    for (0..n - 1) |i| {
        const a = map.waypoint(lane, team, i);
        const b = map.waypoint(lane, team, i + 1);
        const ab = b.sub(a);
        const t = std.math.clamp(p.sub(a).dot(ab) / ab.dot(ab), 0, 1);
        const d = p.dist(a.add(ab.mul(t)));
        if (d < bd) {
            bd = d;
            best = acc + ab.len() * t;
        }
        acc += ab.len();
    }
    return best;
}

fn scan(g: *Game, e: Entity, u: *comp.Unit, p: Vec2, st: *data.Stats, lane: u8) Scan {
    var s: Scan = .{};
    var hero_score: f32 = std.math.floatMax(f32);
    var lh_d: f32 = far;
    var front_prog: f32 = -1;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const o = r.get(.unit);
        if (!o.alive or r.e.eql(e) or o.team == jungle.neutral) continue;
        const op = r.get(.pos).p;
        const d = op.dist(p);
        if (o.team == u.team) {
            if (o.kind == .hero and d < 1400) s.allies += 1;
            if (g.w.get(r.e, .lane)) |l| if (l.lane == lane) {
                const pr = progress(u.team, op, lane);
                if (pr > front_prog) {
                    front_prog = pr;
                    s.front = op;
                }
            };
            continue;
        }
        if (!g.seen(r.e, u.team)) continue;
        switch (o.kind) {
            .hero => {
                if (d < 1400) s.enemies += 1;
                const score = d + 1400 * r.get(.health).hp / r.get(.health).max;
                if (d < 1400 and score < hero_score) {
                    hero_score = score;
                    s.hero = r.e;
                    s.hero_d = d;
                }
            },
            .barracks => if (d < s.barracks_d and g.targetable(r.e, u.team)) {
                s.barracks_d = d;
                s.barracks = r.e;
            },
            .tower, .core => if (d < s.tower_d and o.kind == .tower or (o.kind == .core and d < s.tower_d)) {
                s.tower_d = d;
                s.tower = r.e;
            },
            else => {
                if (d < s.minion_d) {
                    s.minion_d = d;
                    s.minion = r.e;
                }
                const dmg = combat.mitigate(st.ad, .physical, st.*, g.w.get(r.e, .stats).?.*);
                if (d < st.range + 400 and r.get(.health).hp < dmg * 1.3 and d < lh_d) {
                    lh_d = d;
                    s.last_hit = r.e;
                }
            },
        }
    }
    if (!s.tower.isNone()) {
        const tp = g.w.get(s.tower, .pos).?.p;
        const range = if (g.w.get(s.tower, .unit).?.kind == .tower) g.w.get(s.tower, .stats).?.range else 0;
        var mq = g.w.query(&.{ .lane, .unit, .pos });
        while (mq.next()) |r| {
            if (r.get(.unit).team == u.team and r.get(.pos).p.dist(tp) < range) s.tanking += 1;
        }
    }
    return s;
}

fn think(g: *Game, e: Entity, bot: *comp.Bot, h: *comp.Hero, u: *comp.Unit, p: Vec2, hp: *comp.Health, st: *data.Stats) void {
    upkeep(g, e, bot, h);
    if (!u.alive) return;

    // Late game: group up mid to close the match out.
    const lane: u8 = if (g.time > 14 * 60) 1 else bot.lane;
    const frac = hp.hp / hp.max;
    const home = map.forTeam(map.fountain, u.team);
    const s = scan(g, e, u, p, st, lane);

    if (g.inFountain(e)) {
        if (frac < 0.95 or h.mp < st.mp * 0.8) return g.command(e, .{ .move = home });
        bot.retreat = false;
    }
    // 隙 is thin-shelled: it leaves early, before a stun can pin it.
    if (frac < @as(f32, if (h.kind == .ash) 0.45 else 0.28)) bot.retreat = true;
    if (bot.retreat and frac > 0.85) bot.retreat = false;
    for (h.items, 0..) |it, i| switch (data.item(it).active) {
        .potion => if (frac < 0.55) g.command(e, .{ .use_item = @intCast(i) }),
        .tiamat, .ravenous, .stridebreaker => if (!s.hero.isNone() and s.hero_d < 420) g.command(e, .{ .use_item = @intCast(i) }),
        .stasis => if (frac < 0.25 and s.enemies > 0 and s.hero_d < 550) g.command(e, .{ .use_item = @intCast(i) }),
        .none => {},
    };

    if (bot.retreat) {
        if (h.recall > 0) return;
        if (s.enemies > 0 and s.hero_d < 800) {
            defensive(g, e, h, p, home, s);
        } else if (s.enemies == 0 and s.minion_d > 1100 and g.time - hp.last_hit > 1.5) {
            return g.command(e, .recall);
        }
        return g.command(e, .{ .move = home });
    }
    // Shopping trip when rich and the lane is calm.
    if (h.recall > 0) return;
    if (s.enemies == 0 and s.minion_d > 1200 and frac < 0.7 and g.time - hp.last_hit > 3 and wantsShop(bot, h)) return g.command(e, .recall);

    const in_tower = !s.tower.isNone() and g.w.get(s.tower, .unit).?.kind == .tower and s.tower_d < g.w.get(s.tower, .stats).?.range + 120;
    const tower_safe = !in_tower or s.tanking >= 2;
    const tower_on_me = in_tower and g.w.get(s.tower, .tower).?.target.eql(e);
    if (tower_on_me and frac < 0.8) return g.command(e, .{ .move = home });

    if (!s.hero.isNone()) {
        const ehp = g.w.get(s.hero, .health).?;
        const eh = g.w.get(s.hero, .hero).?;
        const ep = g.w.get(s.hero, .pos).?.p;
        // 隙 loses even brawls (no sustain, no hard crowd control): it only commits when well ahead.
        const nerve: f32 = if (h.kind == .ash) 0.7 else 1;
        const my = power(hp, h) * @as(f32, @floatFromInt(s.allies)) * nerve;
        const their = power(ehp, eh) * @as(f32, @floatFromInt(@max(s.enemies, 1)));
        const killable = ehp.hp < ehp.max * 0.25;
        const target_under_tower = underTower(g, ep, u.team);
        if ((my > their * 0.85 or killable) and (!target_under_tower or s.tanking >= 2 or (killable and frac > 0.6))) {
            combo(g, e, h, st, p, s.hero, s.hero_d, true);
            if (s.hero_d < st.range + 400 or killable) return g.command(e, .{ .attack = s.hero });
        } else if (my < their * 0.6 and s.hero_d < 900) {
            defensive(g, e, h, p, home, s);
            return g.command(e, .{ .move = home });
        }
    }

    // The jungler clears its own half's camps until the late-game push, waiting by the next one to return.
    if (bot.jungle and g.time < 14 * 60) {
        const calm = s.enemies == 0 and g.time - hp.last_hit > 2;
        const prey = jungle.prey(g, e, u.team, p);
        const fighting = if (prey) |m| g.camps[g.w.get(m, .wild).?.camp].foe.eql(e) else false;
        // Between camps: heal up, or spend the gold.
        if (!fighting and calm and (frac < 0.45 or wantsShop(bot, h))) return g.command(e, .recall);
        if (prey) |m| if (fighting or frac > 0.45) {
            const mp = g.w.get(m, .pos).?.p;
            // A camp in fog can't be attacked (the order is refused): walk there until it comes into sight.
            if (!g.seen(m, u.team)) return g.command(e, .{ .move = mp });
            if (fighting and (st.mp == 0 or h.mp > st.mp * 0.3)) combo(g, e, h, st, p, m, mp.dist(p), false);
            return g.command(e, .{ .attack = m });
        };
        return g.command(e, .{ .move = jungle.nextPost(g, u.team) });
    }

    // Objectives: contest nearby Dragon / Baron when healthy and no enemy champion is closer.
    if (frac > 0.65 and s.hero_d > 1100 and tower_safe) for (g.objectives.pits) |pit| {
        if (!pit.entity.isNone() and g.targetable(pit.entity, u.team) and pit.home.dist(p) < 1300) {
            if (h.mp > st.mp * 0.4) farmCast(g, e, h, p, pit.entity);
            return g.command(e, .{ .attack = pit.entity });
        }
    };
    // Objectives: hit a tower once minions absorb the shots.
    if (!s.tower.isNone() and g.targetable(s.tower, u.team) and s.tower_d < 1300 and tower_safe and s.tanking >= 2 and s.last_hit.isNone())
        return g.command(e, .{ .attack = s.tower });
    if (s.barracks_d < 1400 and tower_safe) return g.command(e, .{ .attack = s.barracks });
    const core = g.w.get(s.tower, .unit);
    if (core != null and core.?.kind == .core and g.targetable(s.tower, u.team) and s.tower_d < 1400)
        return g.command(e, .{ .attack = s.tower });

    if (!s.last_hit.isNone() and tower_safe) return g.command(e, .{ .attack = s.last_hit });
    if (!s.minion.isNone() and s.minion_d < st.range + 400 and tower_safe) {
        if (s.minion_d < 900 and h.mp > st.mp * 0.55) farmCast(g, e, h, p, s.minion);
        return g.command(e, .{ .attack = s.minion });
    }

    // Follow the wave, staying a little behind the front; otherwise hold at the lane's frontline tower.
    var goal = frontTower(g, u.team, lane);
    if (s.front) |f| {
        const back = map.forTeam(map.core, u.team).sub(f).norm();
        const gap: f32 = if (st.range > 400) 450 else 150;
        if (progress(u.team, f, lane) > progress(u.team, goal, lane) - 800) goal = f.add(back.mul(gap));
    }
    g.command(e, .{ .move = goal });
}

/// Skill points and the shop, the way bots spend them (also used for RL agents, src/rl).
pub fn upkeep(g: *Game, e: Entity, bot: *comp.Bot, h: *comp.Hero) void {
    const d = data.hero(h.kind);
    for (0..4) |_| {
        if (abilities.canLevel(h, 3)) abilities.levelUp(h, 3);
        // One point in each basic ability first, then max in order.
        for (d.skill_order) |s| if (h.rank[s] == 0) abilities.levelUp(h, s);
        for (d.skill_order) |s| abilities.levelUp(h, s);
    }
    if (shop.canShop(g, e)) buyNext(g, e, bot, h);
}

fn power(hp: *const comp.Health, h: *const comp.Hero) f32 {
    return (0.25 + hp.hp / hp.max) * (10 + @as(f32, @floatFromInt(h.level)) + h.total_gold / 900);
}

fn underTower(g: *Game, p: Vec2, team: u8) bool {
    var q = g.w.query(&.{ .tower, .unit, .pos, .stats });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind == .tower and u.alive and u.team != team and r.get(.pos).p.dist(p) < r.get(.stats).range + 50) return true;
    }
    return false;
}

fn frontTower(g: *Game, team: u8, lane: u8) Vec2 {
    var best = map.forTeam(.{ .x = 2900, .y = 2900 }, team);
    var bt: u8 = 9;
    var q = g.w.query(&.{ .tower, .unit, .pos });
    while (q.next()) |r| {
        const t = r.get(.tower);
        const u = r.get(.unit);
        if (u.team != team or !u.alive or u.kind != .tower or t.tier == map.tier_guard or t.lane != lane) continue;
        if (t.tier < bt) {
            bt = t.tier;
            best = r.get(.pos).p.add(map.forTeam(map.core, team).sub(r.get(.pos).p).norm().mul(300));
        }
    }
    return best;
}

/// Offensive ability use with simple target leading.
/// `ult`: the ultimate may go too (heroes); camps get the basic three only.
fn combo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, target: Entity, dist: f32, ult: bool) void {
    const d = data.hero(h.kind);
    const tpos = g.w.get(target, .pos).?;
    const vel = tpos.p.sub(tpos.prev).mul(1 / dt);
    const ehp = g.w.get(target, .health).?;
    for (0..4) |i| {
        const slot: u8 = @intCast(3 - i);
        const a = &d.abilities[slot];
        if (!abilities.ready(h, slot)) continue;
        // Keep the ultimate for real fights.
        if (slot == 3 and (!ult or ehp.hp > ehp.max * 0.7)) continue;
        switch (a.kind) {
            .bolt => if (dist < a.range * 0.9) {
                return g.command(e, .{ .cast = .{ .slot = slot, .at = tpos.p.add(vel.mul(dist / a.speed)) } });
            },
            .zone => if (dist < a.range + 100) {
                return g.command(e, .{ .cast = .{ .slot = slot, .at = tpos.p.add(vel.mul(a.delay * 0.7)) } });
            },
            .cone => if (dist < a.range) return g.command(e, .{ .cast = .{ .slot = slot, .at = tpos.p } }),
            .nova => if (dist < a.radius) return g.command(e, .{ .cast = .{ .slot = slot, .at = tpos.p } }),
            .dash => if (a.radius > 0 and dist < a.range + 100 and dist > 200) {
                return g.command(e, .{ .cast = .{ .slot = slot, .at = tpos.p } });
            },
            .self_buff => if (dist < st.range + 200 and (a.style != .mend or h.kit.cracks > hpMax(g, e) * 0.12)) return g.command(e, .{ .cast = .{ .slot = slot, .at = p } }),
            .special => if (ai_kits.combo(.{ .g = g, .e = e, .h = h, .st = st, .p = p, .slot = slot, .a = a, .tp = tpos.p, .vel = vel, .dist = dist, .ehp = ehp })) return,
        }
    }
}

fn hpMax(g: *Game, e: Entity) f32 {
    return g.w.get(e, .health).?.max;
}

fn farmCast(g: *Game, e: Entity, h: *comp.Hero, p: Vec2, minion: Entity) void {
    ai_kits.farmCast(g, e, h, p, minion);
}

fn defensive(g: *Game, e: Entity, h: *comp.Hero, p: Vec2, home: Vec2, s: Scan) void {
    const d = data.hero(h.kind);
    for (d.abilities, 0..) |a, i| {
        const slot: u8 = @intCast(i);
        if (!abilities.ready(h, slot)) continue;
        switch (a.kind) {
            .dash => return g.command(e, .{ .cast = .{ .slot = slot, .at = p.add(home.sub(p).norm().mul(a.range)) } }),
            .nova => if (slot != 3 and s.hero_d < a.radius) return g.command(e, .{ .cast = .{ .slot = slot, .at = p } }),
            .self_buff => return g.command(e, .{ .cast = .{ .slot = slot, .at = p } }),
            .special => if (ai_kits.defensive(g, e, h, p, home, s.hero_d, slot, &a)) return,
            else => {},
        }
    }
}

fn wantsShop(bot: *comp.Bot, h: *comp.Hero) bool {
    const build = data.hero(h.kind).build;
    if (bot.next_item >= build.len) return false;
    var used: [6]bool = undefined;
    return h.gold >= shop.price(h.items, build[bot.next_item], &used);
}

fn buyMissingComponent(g: *Game, e: Entity, have: *[6]data.ItemId, target: data.ItemId) bool {
    for (data.item(target).from) |c| {
        const owned = for (have) |*x| {
            if (x.* == c) {
                x.* = .none;
                break true;
            }
        } else false;
        if (owned) continue;
        if (shop.canBuy(g, e, c)) {
            g.command(e, .{ .buy = c });
            return true;
        }
        if (buyMissingComponent(g, e, have, c)) return true;
    }
    return false;
}

fn buyNext(g: *Game, e: Entity, bot: *comp.Bot, h: *comp.Hero) void {
    const build = data.hero(h.kind).build;
    while (bot.next_item < build.len) {
        const want = build[bot.next_item];
        // Make room for late-game items by selling potion or starter Doran's item when slots fill.
        if (bot.next_item >= 4) {
            var used: [6]bool = undefined;
            _ = shop.price(h.items, want, &used);
            const has_room = for (h.items, used) |it, c| {
                if (it == .none or c) break true;
            } else false;
            if (!has_room) {
                for (h.items, 0..) |it, i| if (it == .potion or data.item(it).tier == .starter) {
                    g.command(e, .{ .sell = @intCast(i) });
                    break;
                };
            }
        }
        if (shop.canBuy(g, e, want)) {
            g.command(e, .{ .buy = want });
            bot.next_item += 1;
            continue;
        }
        var have = h.items;
        if (!buyMissingComponent(g, e, &have, want)) break;
    }
    if (g.time < 60) {
        while (h.items[2] == .none and shop.canBuy(g, e, .potion)) g.command(e, .{ .buy = .potion });
    } else if (bot.next_item >= 3) {
        for (h.items, 0..) |it, i| if (it == .potion) g.command(e, .{ .sell = @intCast(i) });
    }
}
