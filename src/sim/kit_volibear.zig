//! 霆 (Storm): 涌息续航、Q 奔雷加速眩晕、W 重啮二段标记回血、E 落霆延迟落雷护盾、R 天倾跃砸熄塔。
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const movement = @import("movement.zig");
const effect = @import("effect.zig");
const kit_api = @import("kit_api.zig");
const kits = @import("kits.zig");

const Game = game.Game;
const Entity = types.Entity;
const Vec2 = math.Vec2;
const Ability = data.Ability;
const dt = types.dt;
const tune = data.volibear;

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

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.kit.volibear.q_t > 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .volibear) return;
    const k = &h.kit.volibear;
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
    const k = &h.kit.volibear;
    if (k.passive_icd > 0) return;
    k.passive_icd = tune.passive_icd;
    const hp = g.w.get(e, .health) orelse return;
    _ = effect.healUnit(g, e, e, hp.max * pct);
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kind != .volibear) return;
    pulseHeal(g, e, h, tune.passive_hit_pct);
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .volibear) return;
    pulseHeal(g, e, h, tune.passive_atk_pct);
    const k = &h.kit.volibear;
    if (k.q_t > 0) {
        k.q_t = 0;
        const ri = std.math.clamp(k.q_rank, 1, 5) - 1;
        _ = effect.applyCc(g, e, target, .stun, tune.q_stun[ri], 1);
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *const comp.Hero) kits.BasicAttackMod {
    const k = &h.kit.volibear;
    if (k.q_t <= 0) return .{};
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(.volibear).abilities[0];
    return .{ .bonus = a.damage(k.q_rank, st), .hit_style = .volibear_q };
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.volibear;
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

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .volibear_q => {
            ctx.h.kit.volibear.q_t = tune.q_dur;
            ctx.h.kit.volibear.q_rank = std.math.clamp(ctx.spell.rank, 1, 5);
            ctx.g.w.get(ctx.e, .attack).?.cd = 0;
        },
        .volibear_w => castW(ctx),
        .volibear_e => castE(ctx),
        .volibear_r => castR(ctx),
        else => {},
    }
}

fn castW(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const k = &h.kit.volibear;
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    const candidates = effect.queryCircle(g, e, u.team, pos, a.range, .{});
    var best: Entity = .none;
    var bd: f32 = 1e9;
    for (candidates.slice()) |cand| {
        const cd = g.w.get(cand, .pos).?.p.dist(ctx.cursor);
        if (cd < bd) {
            bd = cd;
            best = cand;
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
        g.hit(.{ .src = e, .dst = best, .amount = ctx.dmg * 2.0, .dtype = .physical, .flags = .{ .ability = true }, .style = .volibear_w });
        _ = effect.healUnit(g, e, e, ctx.dmg);
        k.w_mark_dst = .none;
        k.w_mark_t = 0;
    } else {
        g.hit(.{ .src = e, .dst = best, .amount = ctx.dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .volibear_w });
        k.w_mark_dst = best;
        k.w_mark_t = tune.w_mark_dur;
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .volibear_w, .p = bp, .to = pos, .seg = if (marked) 1 else 0 } });
}

fn castE(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const a = ctx.spell.def;
    const k = &ctx.h.kit.volibear;
    const pos = g.w.get(e, .pos).?.p;
    const d = ctx.cursor.sub(pos);
    k.e_p = if (d.len() > a.range) pos.add(d.norm().mul(a.range)) else ctx.cursor;
    k.e_t = tune.e_delay;
    k.e_rank = std.math.clamp(ctx.spell.rank, 1, 5);
    g.emit(.{ .kit = .{ .src = e, .tag = .volibear_e, .p = k.e_p, .seg = 0 } });
}

fn landE(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.volibear;
    const a = &data.hero(.volibear).abilities[2];
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const ri = std.math.clamp(k.e_rank, 1, 5) - 1;
    const dmg = a.damage(k.e_rank, st);

    const hits = effect.queryCircle(g, e, u.team, k.e_p, a.radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .volibear_e });
        _ = effect.applyCc(g, e, dst, .slow, 2.0, tune.e_slow[ri]);
    }
    if (g.w.get(e, .pos).?.p.dist(k.e_p) <= a.radius) {
        effect.shieldUnit(g, e, tune.e_shield[ri] + 0.80 * st.ad, 3.0);
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .volibear_e, .p = k.e_p, .seg = 1 } });
}

fn castR(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const a = ctx.spell.def;
    const pos = g.w.get(e, .pos).?.p;
    const d = ctx.cursor.sub(pos);
    const dir = d.norm();
    var l = @min(d.len(), a.range);
    while (l > 40 and !g.nav.walkable(pos.add(dir.mul(l)))) l -= 25;
    const land = kits.clampPos(g, e, pos.add(dir.mul(l)));
    const rank = std.math.clamp(ctx.spell.rank, 1, 3);
    movement.dashTo(g.w.get(e, .mover).?, pos, land, @max(l / 0.35, 300), 255);
    if (ctx.spell.is_override) {
        const ri = rank - 1;
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .stats, .stats = .{ .hp = tune.r_hp[ri] }, .time = tune.r_dur });
        }
        applyRSlam(g, e, a, land, rank, ctx.dmg);
    } else {
        const k = &ctx.h.kit.volibear;
        k.r_land = land;
        k.r_rank = rank;
        k.r_leap_t = 0.35;
    }
}

fn landR(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.volibear;
    const a = &data.hero(.volibear).abilities[3];
    const st = g.w.get(e, .stats).?.*;
    const dmg = a.damage(k.r_rank, st);
    k.r_t = tune.r_dur;
    applyRSlam(g, e, a, k.r_land, k.r_rank, dmg);
}

fn applyRSlam(g: *Game, e: Entity, a: *const Ability, land: Vec2, rank: u8, dmg: f32) void {
    const u = g.w.get(e, .unit).?;
    const ri = std.math.clamp(rank, 1, 3) - 1;

    const hits = effect.queryCircle(g, e, u.team, land, a.radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .volibear_r });
        _ = effect.applyCc(g, e, dst, .slow, 2.0, tune.r_slow[ri]);
    }

    var tq = g.w.query(&.{ .unit, .pos, .tower });
    while (tq.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .tower or !g.targetable(r.e, u.team) or kits.realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(land) <= tune.r_tower_r) {
            r.get(.tower).disabled = @max(r.get(.tower).disabled, tune.r_disable[ri]);
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .volibear_r, .p = land } });
}
