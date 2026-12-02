//! 霆 (Storm): 涌息续航、Q 奔雷加速眩晕、W 重啮二段标记回血、E 落霆延迟落雷护盾、R 天倾跃砸熄塔。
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
const tune = data.storm;

pub const State = struct {
    passive_icd: f32 = 0,
    q_t: f32 = 0,
    q_rank: u8 = 1,
    w_mark_dst: Entity = .none,
    w_mark_t: f32 = 0,
    e_p: Vec2 = .{},
    e_t: f32 = 0,
    e_rank: u8 = 1,
    r_t: f32 = 0,
    r_rank: u8 = 1,
    r_leap_t: f32 = 0,
    r_land: Vec2 = .{},
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .storm) return;
    const k = &h.kit.storm;
    if (k.q_t > 0) {
        const ri = std.math.clamp(k.q_rank, 1, 5) - 1;
        s.ms *= 1.0 + tune.q_ms[ri];
    }
    if (k.r_t > 0) {
        const ri = std.math.clamp(k.r_rank, 1, 3) - 1;
        s.hp += tune.r_hp[ri];
    }
}

fn pulseHeal(g: *Game, e: Entity, h: *comp.Hero, pct: f32) void {
    const k = &h.kit.storm;
    if (k.passive_icd > 0) return;
    k.passive_icd = tune.passive_icd;
    const hp = g.w.get(e, .health) orelse return;
    const heal_v = hp.max * pct;
    hp.hp = @min(hp.max, hp.hp + heal_v);
    g.emit(.{ .heal = .{ .p = g.w.get(e, .pos).?.p, .amount = heal_v } });
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kind != .storm) return;
    pulseHeal(g, e, h, tune.passive_hit_pct);
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .storm) return;
    pulseHeal(g, e, h, tune.passive_atk_pct);
    const k = &h.kit.storm;
    if (k.q_t > 0) {
        k.q_t = 0;
        const ri = std.math.clamp(k.q_rank, 1, 5) - 1;
        if (g.w.get(target, .buffs)) |tb| tb.add(.{ .kind = .stun, .time = tune.q_stun[ri] });
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *const comp.Hero) kits.BasicAttackMod {
    const k = &h.kit.storm;
    if (k.q_t <= 0) return .{};
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(.storm).abilities[0];
    return .{ .bonus = a.damage(k.q_rank, st), .hit_style = .storm_q };
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.storm;
    if (k.passive_icd > 0) k.passive_icd = @max(0, k.passive_icd - dt);
    if (k.q_t > 0) k.q_t = @max(0, k.q_t - dt);
    if (k.r_t > 0) k.r_t = @max(0, k.r_t - dt);
    if (k.w_mark_t > 0) {
        k.w_mark_t -= dt;
        if (k.w_mark_t <= 0) {
            k.w_mark_t = 0;
            k.w_mark_dst = .none;
        }
    }
    if (k.e_t > 0) {
        k.e_t -= dt;
        if (k.e_t <= 0) {
            k.e_t = 0;
            landE(g, e, h);
        }
    }
    if (k.r_leap_t > 0) {
        k.r_leap_t -= dt;
        if (k.r_leap_t <= 0) {
            k.r_leap_t = 0;
            landR(g, e, h);
        }
    }
}

pub fn special(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    switch (a.style) {
        .storm_q => {
            const h = g.w.get(e, .hero).?;
            h.kit.storm.q_t = tune.q_dur;
            h.kit.storm.q_rank = std.math.clamp(h.rank[0], 1, 5);
            g.w.get(e, .attack).?.cd = 0;
        },
        .storm_w => castW(g, e, a, dmg, cursor),
        .storm_e => castE(g, e, a, cursor),
        .storm_r => castR(g, e, a, cursor),
        else => {},
    }
}

fn castW(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.storm;
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var best: Entity = .none;
    var bd: f32 = 1e9;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) > a.range + tu.radius) continue;
        const cd = tp.dist(cursor);
        if (cd < bd) {
            bd = cd;
            best = r.e;
        }
    }
    if (best.isNone()) {
        h.cd[1] = 0;
        h.mp += a.mana;
        return;
    }
    g.w.get(e, .attack).?.cd = 0;
    const marked = k.w_mark_t > 0 and k.w_mark_dst.eql(best);
    const bp = g.w.get(best, .pos).?.p;
    if (marked) {
        g.hit(.{ .src = e, .dst = best, .amount = dmg * 2.0, .dtype = .physical, .flags = .{ .ability = true }, .style = .storm_w });
        const hp = g.w.get(e, .health).?;
        hp.hp = @min(hp.max, hp.hp + dmg);
        g.emit(.{ .heal = .{ .p = pos, .amount = dmg } });
        k.w_mark_dst = .none;
        k.w_mark_t = 0;
    } else {
        g.hit(.{ .src = e, .dst = best, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .storm_w });
        k.w_mark_dst = best;
        k.w_mark_t = tune.w_mark_dur;
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .storm_w, .p = bp, .to = pos, .seg = if (marked) 1 else 0 } });
}

fn castE(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.storm;
    const pos = g.w.get(e, .pos).?.p;
    const d = cursor.sub(pos);
    k.e_p = if (d.len() > a.range) pos.add(d.norm().mul(a.range)) else cursor;
    k.e_t = tune.e_delay;
    k.e_rank = std.math.clamp(h.rank[2], 1, 5);
    g.emit(.{ .kit = .{ .src = e, .tag = .storm_e, .p = k.e_p, .seg = 0 } });
}

fn landE(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.storm;
    const a = &data.hero(.storm).abilities[2];
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const ri = std.math.clamp(k.e_rank, 1, 5) - 1;
    const dmg = a.damage(k.e_rank, st);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        if (r.get(.pos).p.dist(k.e_p) <= a.radius + tu.radius) {
            g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .storm_e });
            if (g.w.get(r.e, .buffs)) |tb| tb.add(.{ .kind = .slow, .value = tune.e_slow[ri], .time = 2.0 });
        }
    }
    if (g.w.get(e, .pos).?.p.dist(k.e_p) <= a.radius) {
        const sh = tune.e_shield[ri] + 0.80 * st.ad;
        g.w.get(e, .buffs).?.add(.{ .kind = .shield, .value = sh, .time = 3.0 });
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .storm_e, .p = k.e_p, .seg = 1 } });
}

fn castR(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.storm;
    const pos = g.w.get(e, .pos).?.p;
    const d = cursor.sub(pos);
    const dir = d.norm();
    var l = @min(d.len(), a.range);
    while (l > 40 and !g.nav.walkable(pos.add(dir.mul(l)))) l -= 25;
    const land = pos.add(dir.mul(l));
    k.r_land = land;
    k.r_rank = std.math.clamp(h.rank[3], 1, 3);
    k.r_leap_t = 0.35;
    movement.dashTo(g.w.get(e, .mover).?, pos, land, @max(l / 0.35, 300), 255);
}

fn landR(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.storm;
    const a = &data.hero(.storm).abilities[3];
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const ri = std.math.clamp(k.r_rank, 1, 3) - 1;
    const dmg = a.damage(k.r_rank, st);
    k.r_t = tune.r_dur;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!g.targetable(r.e, u.team)) continue;
        if (tu.kind == .tower) {
            if (r.get(.pos).p.dist(k.r_land) <= tune.r_tower_r) {
                if (g.w.get(r.e, .tower)) |tw| tw.disabled = @max(tw.disabled, tune.r_disable[ri]);
            }
            continue;
        }
        if (tu.kind.structure()) continue;
        if (r.get(.pos).p.dist(k.r_land) <= a.radius + tu.radius) {
            g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .storm_r });
            if (g.w.get(r.e, .buffs)) |tb| tb.add(.{ .kind = .slow, .value = tune.r_slow[ri], .time = 2.0 });
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .storm_r, .p = k.r_land } });
}
