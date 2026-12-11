pub const std = @import("std");
pub const math = @import("math");
pub const Vec2 = math.Vec2;
pub const data = @import("../data.zig");
pub const comp = @import("../components.zig");
pub const game = @import("../game.zig");
pub const Game = game.Game;
pub const types = @import("../types.zig");
pub const Entity = types.Entity;
pub const dt = types.dt;
pub const abilities = @import("../abilities.zig");
pub const combat = @import("../combat.zig");
pub const items = @import("../items.zig");
pub const movement = @import("../movement.zig");
pub const kits = @import("../kits.zig");
pub const kit_api = @import("../kit_api.zig");
pub const effect = @import("../effect.zig");
pub const field = @import("../field.zig");
pub const projectile = @import("../projectile.zig");
pub const spellbook = @import("../spellbook.zig");
pub const summon = @import("../summon.zig");

pub fn dyn(h: *comp.Hero) *kits.DynState {
    return &h.kit.dyn;
}

pub fn dynConst(h: *const comp.Hero) *const kits.DynState {
    return &h.kit.dyn;
}

pub fn rankIdx(rank: u8, comptime max_r: usize) usize {
    return std.math.clamp(@as(usize, rank), 1, max_r) - 1;
}

pub fn teamOf(g: *const Game, e: Entity) u8 {
    return if (g.w.get(e, .unit)) |u| u.team else 255;
}

pub fn posOf(g: *const Game, e: Entity) Vec2 {
    return if (g.w.get(e, .pos)) |p| p.p else .{};
}

pub fn dirTo(from: Vec2, to: Vec2) Vec2 {
    return to.sub(from).norm();
}

pub fn nearestHero(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    return effect.nearestTarget(g, src, teamOf(g, src), center, range, .{ .heroes_only = true });
}

pub fn nearestEnemy(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    return effect.nearestTarget(g, src, teamOf(g, src), center, range, .{});
}

pub fn nearestAlly(g: *Game, src: Entity, team: u8, center: Vec2, range: f32, include_self: bool) Entity {
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure()) continue;
        if (!include_self and r.e.eql(src)) continue;
        if (!src.isNone() and kits.realmIsolated(g, src, r.e)) continue;
        const d = r.get(.pos).p.dist(center) - u.radius;
        if (d <= range and d < best_dist) {
            best_dist = d;
            best = r.e;
        }
    }
    return best;
}

pub const CcHit = struct {
    kind: data.Cc = .none,
    dur: f32 = 0,
    amt: f32 = 0,

    pub fn of(a: *const data.Ability) CcHit {
        return .{ .kind = a.cc, .dur = a.cc_dur, .amt = a.cc_amt };
    }
};

pub fn strikeList(g: *Game, src: Entity, targets: effect.TargetList, a: *const data.Ability, dmg: f32, cc: CcHit) u8 {
    var count: u8 = 0;
    for (targets.slice()) |dst| {
        if (kits.realmIsolated(g, src, dst)) continue;
        if (dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
        if (cc.kind != .none and cc.dur > 0) _ = effect.applyCc(g, src, dst, cc.kind, cc.dur, cc.amt);
        count += 1;
    }
    return count;
}

pub fn circleHit(g: *Game, src: Entity, center: Vec2, radius: f32, a: *const data.Ability, dmg: f32, cc: CcHit, filter: effect.TargetFilter) u8 {
    return strikeList(g, src, effect.queryCircle(g, src, teamOf(g, src), center, radius, filter), a, dmg, cc);
}

pub fn coneHit(g: *Game, src: Entity, origin: Vec2, angle: f32, range: f32, half_angle: f32, a: *const data.Ability, dmg: f32, cc: CcHit) u8 {
    return strikeList(g, src, effect.queryCone(g, src, teamOf(g, src), origin, angle, range, half_angle, .{}), a, dmg, cc);
}

pub fn rectHit(g: *Game, src: Entity, origin: Vec2, angle: f32, length: f32, half_width: f32, a: *const data.Ability, dmg: f32, cc: CcHit) u8 {
    return strikeList(g, src, effect.queryRect(g, src, teamOf(g, src), origin, angle, length, half_width, .{}), a, dmg, cc);
}

pub fn fireBolt(g: *Game, src: Entity, cursor: Vec2, a: *const data.Ability, dmg: f32, speed: f32, range: f32, width: f32, pierce: bool) Entity {
    const p = posOf(g, src);
    const u = g.w.get(src, .unit);
    const rad: f32 = if (u) |unit| unit.radius else 0;
    const dir = dirTo(p, cursor);
    return projectile.spawnLinear(g, .{
        .src = src,
        .team = if (u) |unit| unit.team else 255,
        .start = p.add(dir.mul(rad)),
        .dir = dir,
        .speed = speed,
        .range = range,
        .width = width,
        .dmg = dmg,
        .dtype = a.dtype,
        .pierce = pierce,
        .explode = a.explode,
        .push = a.push,
        .ability = a,
        .color = a.color,
    });
}

pub fn dashHit(g: *Game, e: Entity, cursor: Vec2, range: f32, speed: f32, radius: f32, a: *const data.Ability, dmg: f32, cc: CcHit, wall_mode: effect.WallMode) u8 {
    const start = posOf(g, e);
    if (!effect.dashUnit(g, e, .{ .cursor = cursor, .range = range, .speed = speed, .wall_mode = wall_mode })) return 0;
    if (radius <= 0) return 0;
    const m = g.w.get(e, .mover) orelse return 0;
    const end = start.add(m.dash_vel.mul(m.dash_t));
    const delta = end.sub(start);
    return rectHit(g, e, start, delta.angle(), delta.len(), radius, a, dmg, cc);
}

pub fn startChannel(h: *comp.Hero, slot: u8, dur: f32, cursor: Vec2, target: Entity, can_move: bool) void {
    h.kit.dyn.channel = .{
        .active = dur > 0,
        .slot = slot,
        .t = dur,
        .dur = dur,
        .cursor = cursor,
        .target = target,
        .can_move = can_move,
    };
}

pub fn pointBlankRange(a: *const data.Ability) f32 {
    return if (a.range > 0) a.range else if (a.radius > 0) a.radius else 300;
}

pub fn standardAiCombo(ctx: kit_api.AiCtx) bool {
    const st = ctx.st;
    const a = ctx.a;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const my_hp = ctx.g.w.get(ctx.e, .health) orelse return false;
    switch (a.kind) {
        .self_buff => if (dist < @max(st.range + 150, 500) and (a.shield > 0 or my_hp.hp < my_hp.max * 0.8 or ctx.slot == 3)) return ctx.cast(ctx.p),
        .nova => if (dist <= a.radius * 0.9) return ctx.cast(ctx.p),
        .cone => if (dist <= a.range * 0.9) return ctx.cast(tp.add(vel.mul(0.15))),
        .dash => if (dist > st.range * 0.8 and dist <= a.range + 150) return ctx.cast(tp),
        .bolt, .zone => if (dist <= a.range * 0.92) return ctx.cast(tp.add(vel.mul(0.25))),
        .special => {
            const r = if (a.range > 0) a.range else if (a.radius > 0) a.radius else st.range + 150;
            const ok = if (ctx.slot == 3)
                dist <= r * 0.9 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)
            else
                dist <= r * 0.92;
            if (ok) {
                return ctx.cast(tp.add(vel.mul(0.2)));
            }
        },
    }
    return false;
}

pub fn runSim(g: *Game, sec: f32) void {
    const end = g.time + sec;
    while (g.time < end and g.winner == null) g.tick();
}

pub fn testDuel(kind: data.HeroKind) !*Game {
    const g = try Game.create(std.testing.allocator, .{ .player = kind, .sandbox = true });
    while (g.w.get(g.player, .hero).?.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.teleport(g.player, .{ .x = 6400, .y = 7000 });
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    for (g.heroes) |t| for (t) |e| if (!e.eql(g.player)) {
        if (g.w.get(e, .bot)) |b| b.think = 1e9;
    };
    g.tick();
    return g;
}
