//! Shared imports, spatial/combat helpers, AI combo fallback, and test utilities for hero kits.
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

/// Returns a mutable pointer to the hero's dynamic per-kit state block.
pub fn dyn(h: *comp.Hero) *kits.DynState {
    return &h.kit.dyn;
}

/// Returns a const pointer to the hero's dynamic per-kit state block.
pub fn dynConst(h: *const comp.Hero) *const kits.DynState {
    return &h.kit.dyn;
}

/// Converts a 1-based ability rank into a clamped 0-based table index.
pub fn rankIdx(rank: u8, comptime max_r: usize) usize {
    return std.math.clamp(@as(usize, rank), 1, max_r) - 1;
}

/// Returns `e`'s unit team, or `255` when `e` has no `.unit` component.
pub fn teamOf(g: *const Game, e: Entity) u8 {
    return if (g.w.get(e, .unit)) |u| u.team else 255;
}

/// Returns `e`'s world position, or the origin when `e` has no `.pos` component.
pub fn posOf(g: *const Game, e: Entity) Vec2 {
    return if (g.w.get(e, .pos)) |p| p.p else .{};
}

/// Returns the unit direction vector from `from` toward `to` (defaults to `(1, 0)` if zero-length).
pub fn dirTo(from: Vec2, to: Vec2) Vec2 {
    return to.sub(from).norm();
}

/// Returns the closest valid enemy hero within `range` of `center`, or `.none`.
pub fn nearestHero(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    return effect.nearestTarget(g, src, teamOf(g, src), center, range, .{ .heroes_only = true });
}

/// Returns the closest valid non-structure enemy within `range` of `center`, or `.none`.
pub fn nearestEnemy(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    return effect.nearestTarget(g, src, teamOf(g, src), center, range, .{});
}

/// Returns the closest living non-structure ally on `team` within `range` of `center`, or `.none`.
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

/// Deals ability damage and applies optional CC to every non-isolated target in `targets`, returning hit count.
pub fn strikeList(g: *Game, src: Entity, targets: effect.TargetList, a: *const data.Ability, dmg: f32, cc: data.Cc, cc_dur: f32, cc_amt: f32) u8 {
    var count: u8 = 0;
    for (targets.slice()) |dst| {
        if (kits.realmIsolated(g, src, dst)) continue;
        if (dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
        if (cc != .none and cc_dur > 0) _ = effect.applyCc(g, src, dst, cc, cc_dur, cc_amt);
        count += 1;
    }
    return count;
}

/// Queries enemies inside `(center, radius)` and applies `strikeList`, returning hit count.
pub fn circleHit(g: *Game, src: Entity, center: Vec2, radius: f32, a: *const data.Ability, dmg: f32, cc: data.Cc, cc_dur: f32, cc_amt: f32, filter: effect.TargetFilter) u8 {
    return strikeList(g, src, effect.queryCircle(g, src, teamOf(g, src), center, radius, filter), a, dmg, cc, cc_dur, cc_amt);
}

/// Queries enemies inside a frontal cone `(origin, angle, range, half_angle)` and applies `strikeList`.
pub fn coneHit(g: *Game, src: Entity, origin: Vec2, angle: f32, range: f32, half_angle: f32, a: *const data.Ability, dmg: f32, cc: data.Cc, cc_dur: f32, cc_amt: f32) u8 {
    return strikeList(g, src, effect.queryCone(g, src, teamOf(g, src), origin, angle, range, half_angle, .{}), a, dmg, cc, cc_dur, cc_amt);
}

/// Queries enemies inside an oriented rectangle `(origin, angle, length, half_width)` and applies `strikeList`.
pub fn rectHit(g: *Game, src: Entity, origin: Vec2, angle: f32, length: f32, half_width: f32, a: *const data.Ability, dmg: f32, cc: data.Cc, cc_dur: f32, cc_amt: f32) u8 {
    return strikeList(g, src, effect.queryRect(g, src, teamOf(g, src), origin, angle, length, half_width, .{}), a, dmg, cc, cc_dur, cc_amt);
}

/// Spawns a linear skillshot projectile from `src` toward `cursor` using `a`'s metadata.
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

/// Dashes `e` toward `cursor` and strikes enemies swept within `radius` along the dash segment.
pub fn dashHit(g: *Game, e: Entity, cursor: Vec2, range: f32, speed: f32, radius: f32, a: *const data.Ability, dmg: f32, cc: data.Cc, cc_dur: f32, cc_amt: f32, wall_mode: effect.WallMode) u8 {
    const start = posOf(g, e);
    if (!effect.dashUnit(g, e, .{ .cursor = cursor, .range = range, .speed = speed, .wall_mode = wall_mode })) return 0;
    if (radius <= 0) return 0;
    const m = g.w.get(e, .mover) orelse return 0;
    const end = start.add(m.dash_vel.mul(m.dash_t));
    const delta = end.sub(start);
    return rectHit(g, e, start, delta.angle(), delta.len(), radius, a, dmg, cc, cc_dur, cc_amt);
}

/// Starts a tracked channel on `h.kit.dyn.channel`.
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

/// Returns the effective cast/engagement radius for point-blank or special abilities.
pub fn pointBlankRange(a: *const data.Ability) f32 {
    return if (a.range > 0) a.range else if (a.radius > 0) a.radius else 300;
}

/// Universal AI combo fallback for kits without custom bot logic in `ai_kits.zig`.
pub fn standardAiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = h;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (a.kind) {
        .self_buff => if (dist < @max(st.range + 150, 500) and (a.shield > 0 or my_hp.hp < my_hp.max * 0.8 or slot == 3)) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        .nova => if (dist <= a.radius * 0.9) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        },
        .cone => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        .dash => if (dist > st.range * 0.8 and dist <= a.range + 150) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        .bolt, .zone => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        .special => {
            const r = if (a.range > 0) a.range else if (a.radius > 0) a.radius else st.range + 150;
            const ok = if (slot == 3)
                dist <= r * 0.9 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)
            else
                dist <= r * 0.92;
            if (ok) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = tp.add(vel.mul(0.2)) } });
                return true;
            }
        },
    }
    return false;
}

/// Advances the simulation `g` for `sec` seconds or until a winner is decided.
pub fn runSim(g: *Game, sec: f32) void {
    const end = g.time + sec;
    while (g.time < end and g.winner == null) g.tick();
}

/// Spawns a level-18 sandbox duel match for `kind` at mid-lane with tower attacks disabled.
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
