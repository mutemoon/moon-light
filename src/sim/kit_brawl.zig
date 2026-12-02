//! 魁 (Brawl): 蓄劲物理蓄盾、Q 连拳最大生命伤、W 轰劲护盾真伤拳、E 夹撞双侧眩晕、R 抱砸开团。
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const movement = @import("movement.zig");
const kits = @import("kits.zig");

const Game = game.Game;
const Entity = types.Entity;
const Vec2 = math.Vec2;
const Ability = data.Ability;
const dt = types.dt;
const tune = data.brawl;

pub const State = struct {
    grit: f32 = 0,
    q_hits: u8 = 0,
    q_t: f32 = 0,
    q_rank: u8 = 1,
    r_t: f32 = 0,
    r_target: Entity = .none,
    r_rank: u8 = 1,
    r_land: Vec2 = .{},
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .brawl) return;
    if (h.kit.brawl.q_t > 0) {
        const ri = std.math.clamp(h.kit.brawl.q_rank, 1, 5) - 1;
        s.ms *= 1.0 + tune.q_ms[ri] * 0.5;
    }
}

pub fn onHurt(h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    if (h.kind != .brawl or dtype != .physical) return;
    const cap = max_hp * tune.grit_cap_pct;
    h.kit.brawl.grit = @min(cap, h.kit.brawl.grit + dealt * tune.grit_store);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kits.BasicAttackMod {
    _ = e;
    const k = &h.kit.brawl;
    var m: kits.BasicAttackMod = .{};
    const tu = g.w.get(target, .unit) orelse return m;
    if (k.grit > 1.0) {
        const spend = k.grit * tune.grit_spend;
        k.grit -= spend;
        m.extra_phys += spend;
    }
    if (k.q_hits > 0 and k.q_t > 0) {
        k.q_hits -= 1;
        if (k.q_hits == 0) k.q_t = 0;
        m.hit_style = .brawl_q;
        if (!tu.kind.structure()) {
            const thp = g.w.get(target, .health).?;
            const ri = std.math.clamp(k.q_rank, 1, 5) - 1;
            var pct_dmg = thp.max * tune.q_pct[ri];
            if (tu.kind.wild()) pct_dmg = @min(pct_dmg, 250.0);
            m.extra_phys += pct_dmg;
        }
    }
    return m;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.brawl;
    const hp = g.w.get(e, .health).?;
    if (k.grit > 0) {
        const cap = hp.max * tune.grit_cap_pct;
        const rate: f32 = if (g.time - hp.last_hit > 3.0) 0.10 else 0.02;
        k.grit = @max(0, k.grit - cap * rate * dt);
    }
    if (k.q_t > 0) {
        k.q_t -= dt;
        if (k.q_t <= 0) {
            k.q_t = 0;
            k.q_hits = 0;
        }
    }
    if (k.r_t > 0) {
        k.r_t -= dt;
        if (g.aliveUnit(k.r_target) != null) {
            const tp = g.w.get(k.r_target, .pos).?;
            const myp = g.w.get(e, .pos).?.p;
            tp.p = myp;
            tp.prev = myp;
            if (g.w.get(k.r_target, .buffs)) |tb| tb.add(.{ .kind = .stun, .time = 0.25 });
        }
        if (k.r_t <= 0) {
            k.r_t = 0;
            landR(g, e, h);
        }
    }
}

pub fn special(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    switch (a.style) {
        .brawl_q => {
            const h = g.w.get(e, .hero).?;
            const ri = std.math.clamp(h.rank[0], 1, 5) - 1;
            h.kit.brawl.q_hits = 2;
            h.kit.brawl.q_t = tune.q_win;
            h.kit.brawl.q_rank = h.rank[0];
            g.w.get(e, .attack).?.cd = 0;
            g.w.get(e, .buffs).?.add(.{ .kind = .ms, .value = tune.q_ms[ri], .time = tune.q_ms_dur });
        },
        .brawl_w => castW(g, e, a, cursor),
        .brawl_e => castE(g, e, a, dmg, cursor),
        .brawl_r => castR(g, e, a, cursor),
        else => {},
    }
}

fn castW(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.brawl;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = cursor.sub(pos.p).norm();
    const side = Vec2.init(-dir.y, dir.x);
    pos.face = dir.angle();

    const spent = k.grit;
    k.grit = 0;
    if (spent > 0) g.w.get(e, .buffs).?.add(.{ .kind = .shield, .value = spent * tune.w_shield_ratio, .time = tune.w_shield_dur });

    const rk: f32 = @floatFromInt(h.rank[1] -| 1);
    const true_dmg = (60.0 + 20.0 * rk) + spent * 0.35;
    const phys_dmg = (40.0 + 15.0 * rk) + spent * 0.25;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        const rel = r.get(.pos).p.sub(pos.p);
        const fwd = rel.dot(dir);
        const lat = @abs(rel.dot(side));
        if (fwd < -tu.radius or fwd > a.range + tu.radius or lat > a.radius + tu.radius) continue;
        if (lat <= tune.w_center_w + tu.radius * 0.35) {
            g.hit(.{ .src = e, .dst = r.e, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .ability = true }, .style = .brawl_w });
        } else {
            g.hit(.{ .src = e, .dst = r.e, .amount = phys_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .brawl_w });
        }
    }
    const grit_pct: u8 = @intFromFloat(std.math.clamp(spent / @max(g.w.get(e, .health).?.max * tune.grit_cap_pct, 1.0) * 100.0, 0, 100));
    g.emit(.{ .kit = .{ .src = e, .tag = .brawl_w, .p = pos.p, .to = dir, .seg = grit_pct } });
}

fn castE(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = cursor.sub(pos.p).norm();
    const side = Vec2.init(-dir.y, dir.x);
    pos.face = dir.angle();

    var side_a = false;
    var side_b = false;
    var hits: [24]Entity = undefined;
    var n: usize = 0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        const rel = r.get(.pos).p.sub(pos.p);
        const fwd = rel.dot(dir);
        const lat = @abs(rel.dot(side));
        if (@abs(fwd) > a.range + tu.radius or lat > a.radius + tu.radius) continue;
        if (fwd >= 0) side_a = true else side_b = true;
        if (n < hits.len) {
            hits[n] = r.e;
            n += 1;
        }
    }
    const both = side_a and side_b;
    const stun_dur = tune.e_stun_base + tune.e_stun_per * @as(f32, @floatFromInt(h.rank[2] -| 1));
    for (hits[0..n]) |dst| {
        const dp = g.w.get(dst, .pos).?.p;
        kits.displace(g, dst, pos.p, -@max(0, dp.dist(pos.p) - 90.0));
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .brawl_e });
        if (g.w.get(dst, .buffs)) |tb| {
            if (both) tb.add(.{ .kind = .stun, .time = stun_dur }) else tb.add(.{ .kind = .slow, .value = tune.e_slow, .time = tune.e_slow_dur });
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .brawl_e, .p = pos.p, .to = dir, .seg = if (both) 1 else 0 } });
}

fn castR(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.brawl;
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var best: Entity = .none;
    var bd: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.targetable(fe, u.team)) continue;
        const fp = g.w.get(fe, .pos).?.p;
        if (fp.dist(pos) > a.range + 100) continue;
        const d = fp.dist(cursor);
        if (d < bd) {
            bd = d;
            best = fe;
        }
    }
    if (best.isNone()) {
        h.cd[3] = 0;
        return;
    }
    const dir = cursor.sub(pos).norm();
    var l = a.range;
    while (l > 60 and !g.nav.walkable(pos.add(dir.mul(l)))) l -= 25;
    const land = pos.add(dir.mul(l));
    k.r_target = best;
    k.r_rank = std.math.clamp(h.rank[3], 1, 3);
    k.r_t = tune.r_flight;
    k.r_land = land;
    movement.dashTo(g.w.get(e, .mover).?, pos, land, @max(l / tune.r_flight, 400), 255);
}

fn landR(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.brawl;
    const a = &data.hero(.brawl).abilities[3];
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const ri = std.math.clamp(k.r_rank, 1, 3) - 1;
    const dmg = a.damage(k.r_rank, st);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        if (r.get(.pos).p.dist(k.r_land) <= a.radius + tu.radius) {
            g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .brawl_r });
            if (g.w.get(r.e, .buffs)) |tb| tb.add(.{ .kind = .slow, .value = tune.r_slow[ri], .time = tune.r_slow_dur });
        }
    }
    k.r_target = .none;
    g.emit(.{ .kit = .{ .src = e, .tag = .brawl_r, .p = k.r_land } });
}
