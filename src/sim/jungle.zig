//! Jungle camps (docs/jungle.md): monsters stand guard, all turn on whoever hurts one of them, walk home past the leash
//! and come back a while after the camp is cleared. The killer takes gold and xp; the two buff monsters hand over a boon.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const map = @import("map.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const combat = @import("combat.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const dt = types.dt;

/// Team of every monster: an enemy to both sides.
pub const neutral: u8 = 2;
/// Camp `i` of `map.camps` is entry 2i (team 0's half) and 2i+1 (team 1's, turned).
pub const count = 2 * map.camps.len;
/// How far a monster follows from its post before it gives up (units).
pub const leash: f32 = 850;
const max_members = 5;

pub const Camp = struct {
    mark: u8 = 'b', // moon.map letter
    home: Vec2 = .{},
    face: f32 = 0,
    members: [max_members]Entity = @splat(.none),
    back: f32 = data.camp_first, // game time it next stands; infinite while standing
    foe: Entity = .none,
};

/// Where each member stands: `x` toward the camp's facing, `y` to its left (units).
const Den = struct { kind: data.UnitKind, x: f32 = 0, y: f32 = 0, turn: f32 = 0 };
fn dens(mark: u8) []const Den {
    return switch (mark) {
        'b' => &.{.{ .kind = .blue_buff }},
        'r' => &.{.{ .kind = .red_buff }},
        't' => &.{.{ .kind = .turtle }},
        'w' => &.{ .{ .kind = .wolf_big }, .{ .kind = .wolf, .x = 125, .y = 165, .turn = 0.35 }, .{ .kind = .wolf, .x = 70, .y = -180, .turn = -0.5 } },
        'h' => &.{ .{ .kind = .hen_big }, .{ .kind = .hen, .x = 150, .y = 115, .turn = 0.4 }, .{ .kind = .hen, .x = 185, .y = -40, .turn = -0.15 }, .{ .kind = .hen, .x = 100, .y = -165, .turn = -0.8 }, .{ .kind = .hen, .x = -25, .y = 190, .turn = 1.2 } },
        'g' => &.{ .{ .kind = .bug_big }, .{ .kind = .bug, .x = 145, .y = -150, .turn = -0.45 } },
        else => unreachable,
    };
}
pub fn boss(mark: u8) bool {
    return mark == 'b' or mark == 'r';
}
/// Team whose half the camp lies in.
pub fn half(i: usize) u8 {
    return @intCast(i % 2);
}

pub fn init(g: *Game, sandbox: bool) void {
    for (map.camps, 0..) |s, i| for (0..2) |t| {
        const home = map.forTeam(s.p, @intCast(t));
        g.camps[i * 2 + t] = .{ .mark = s.kind, .home = home, .face = opening(home), .back = if (sandbox) std.math.inf(f32) else data.camp_first };
    };
}

/// The direction with the most open ground, so a camp faces out of its nook.
fn opening(p: Vec2) f32 {
    var best: f32 = 0;
    var bs: f32 = -1e9;
    for (0..24) |i| {
        const a = @as(f32, @floatFromInt(i)) * std.math.tau / 24;
        var s: f32 = 0;
        for ([_]f32{ 300, 600, 900 }) |r| s += @min(map.terrain.wall(p.add(Vec2.fromAngle(a).mul(r)).mul(1 / map.unit_per_m)), 5);
        if (s > bs + 0.01) {
            bs = s;
            best = a;
        }
    }
    return best;
}

/// Put every member of camp `i` back on its post, full health.
pub fn stand(g: *Game, i: usize) void {
    const c = &g.camps[i];
    const fwd = Vec2.fromAngle(c.face);
    const left = Vec2.init(-fwd.y, fwd.x);
    c.members = @splat(.none);
    c.foe = .none;
    c.back = std.math.inf(f32);
    for (dens(c.mark), 0..) |d, k| {
        const p = g.nav.snap(c.home.add(fwd.mul(d.x)).add(left.mul(d.y)));
        c.members[k] = g.spawnMonster(d.kind, p, c.face + d.turn, @intCast(i));
    }
}

fn valid(g: *Game, c: *const Camp, foe: Entity) bool {
    if (foe.isNone() or !g.aimable(foe, neutral)) return false;
    return g.w.get(foe, .pos).?.p.dist(c.home) < leash + 300;
}

/// Hurt: the whole camp turns on the attacker, unless it already has someone to fight.
pub fn provoke(g: *Game, w: *const comp.Wild, src: Entity) void {
    if (game.objectives.State.isObjective(w.camp)) return g.objectives.provoke(g, w.camp, src);
    const c = &g.camps[w.camp];
    const su = g.aliveUnit(src) orelse return;
    if (su.team == neutral or valid(g, c, c.foe)) return;
    c.foe = src;
}

pub fn system(g: *Game) void {
    for (&g.camps, 0..) |*c, i| {
        if (g.time >= c.back) stand(g, i);
        if (valid(g, c, c.foe)) continue;
        // Lost the foe: turn on whoever else hurt the camp lately, else go home.
        c.foe = .none;
        for (c.members) |m| {
            const hp = g.w.get(m, .health) orelse continue;
            if (g.aliveUnit(m) != null and g.time - hp.last_hit < 3 and valid(g, c, hp.last_src)) c.foe = hp.last_src;
        }
    }
    var q = g.w.query(&.{ .wild, .unit, .pos, .order, .health });
    while (q.next()) |r| {
        if (!r.get(.unit).alive) continue;
        const w = r.get(.wild);
        if (game.objectives.State.isObjective(w.camp)) continue;
        const pos = r.get(.pos);
        const o = r.get(.order);
        const hp = r.get(.health);
        const c = &g.camps[w.camp];
        const away = pos.p.dist(w.home);
        if (!w.back and !c.foe.isNone() and away < leash) {
            if (o.kind != .attack or !o.target.eql(c.foe)) o.* = .{ .kind = .attack, .target = c.foe };
            continue;
        }
        // No foe: mend quickly; away from the post, walk back there untouchable and arrive whole.
        hp.hp = @min(hp.max, hp.hp + hp.max * 0.2 * dt);
        if (!w.back and away > 30) w.back = true;
        if (!w.back) continue;
        if (away < 30) {
            w.back = false;
            hp.hp = hp.max;
            o.* = .{};
            pos.face = w.face;
        } else if (o.kind != .move) o.* = .{ .kind = .move, .point = w.home };
    }
}

/// A monster fell: pay the killer, hand over a boon, start the camp's clock once it is empty.
pub fn slain(g: *Game, e: Entity, killer: Entity, p: Vec2) void {
    const u = g.w.get(e, .unit).?;
    const camp = g.w.get(e, .wild).?.camp;
    if (game.objectives.State.isObjective(camp)) return g.objectives.slain(g, e, killer, p);
    const c = &g.camps[camp];
    if (g.w.get(killer, .hero)) |h| {
        h.cs += 1;
        g.giveGold(killer, u.gold, p);
        combat.shareXp(g, p, g.w.get(killer, .unit).?.team, u.xp);
        const b = g.w.get(killer, .buffs).?;
        switch (u.kind) {
            .blue_buff => b.add(.{ .kind = .lunar, .time = data.boon_time, .stats = data.lunar_stats }),
            .red_buff => b.add(.{ .kind = .ember, .time = data.boon_time, .stats = data.ember_stats }),
            else => {},
        }
    }
    g.w.kill(e);
    for (c.members) |m| if (!m.eql(e) and g.aliveUnit(m) != null) return;
    c.foe = .none;
    c.back = g.time + if (boss(c.mark)) data.buff_back else data.camp_back;
}

/// For bots: the monster to hit next on `team`'s half, the one `e` is already fighting first, else the nearest standing camp.
pub fn prey(g: *Game, e: Entity, team: u8, p: Vec2) ?Entity {
    var best: ?Entity = null;
    var bs: f32 = std.math.floatMax(f32);
    for (&g.camps, 0..) |*c, i| {
        if (half(i) != team) continue;
        const mine = c.foe.eql(e);
        for (c.members) |m| {
            const mu = g.aliveUnit(m) orelse continue;
            if (g.w.get(m, .wild).?.back) continue;
            // Small ones first inside a fight: fewer mouths biting sooner.
            const k: f32 = if (mine) 1 else 0.1;
            const s = g.w.get(m, .pos).?.p.dist(p) - (if (mine) @as(f32, 1e6) else 0) + g.w.get(m, .health).?.hp * k + mu.radius;
            if (s < bs) {
                bs = s;
                best = m;
            }
        }
    }
    return best;
}

/// For bots: the post of `team`'s camp that returns soonest.
pub fn nextPost(g: *Game, team: u8) Vec2 {
    var best = map.forTeam(map.camps[0].p, team);
    var bt: f32 = std.math.floatMax(f32);
    for (&g.camps, 0..) |*c, i| if (half(i) == team and c.back - @as(f32, if (boss(c.mark)) 1 else 0) < bt) {
        bt = c.back - @as(f32, if (boss(c.mark)) 1 else 0);
        best = c.home;
    };
    return best;
}

test "camp list: two buffs and four small camps on each half, six in all" {
    try std.testing.expectEqual(@as(usize, 6), map.camps.len);
}
