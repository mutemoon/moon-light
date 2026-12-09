//! 魁 (Brawl): 蓄劲物理蓄盾、Q 连拳最大生命伤、W 轰劲护盾真伤拳、E 夹撞双侧眩晕、R 抱砸开团。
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

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.kit.brawl.q_hits > 0 and h.kit.brawl.q_t > 0;
}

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
            _ = effect.applyCc(g, e, k.r_target, .stun, 0.25, 1);
        }
        if (k.r_t <= 0) {
            k.r_t = 0;
            landR(g, e, h);
        }
    }
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .brawl_q => {
            const ri = std.math.clamp(ctx.spell.rank, 1, 5) - 1;
            ctx.h.kit.brawl.q_hits = 2;
            ctx.h.kit.brawl.q_t = tune.q_win;
            ctx.h.kit.brawl.q_rank = ctx.spell.rank;
            ctx.g.w.get(ctx.e, .attack).?.cd = 0;
            ctx.g.w.get(ctx.e, .buffs).?.add(.{ .kind = .ms, .value = tune.q_ms[ri], .time = tune.q_ms_dur });
        },
        .brawl_w => castW(ctx),
        .brawl_e => castE(ctx),
        .brawl_r => castR(ctx),
        else => {},
    }
}

fn castW(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const k = &h.kit.brawl;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = ctx.cursor.sub(pos.p).norm();
    const side = Vec2.init(-dir.y, dir.x);
    pos.face = dir.angle();

    const spent = k.grit;
    k.grit = 0;
    if (spent > 0) effect.shieldUnit(g, e, spent * tune.w_shield_ratio, tune.w_shield_dur);

    const rk: f32 = @floatFromInt(ctx.spell.rank -| 1);
    const true_dmg = (60.0 + 20.0 * rk) + spent * 0.35;
    const phys_dmg = (40.0 + 15.0 * rk) + spent * 0.25;

    const hits = effect.queryRect(g, e, u.team, pos.p, pos.face, a.range, a.radius, .{});
    for (hits.slice()) |dst| {
        const tu = g.w.get(dst, .unit).?;
        const lat = @abs(g.w.get(dst, .pos).?.p.sub(pos.p).dot(side));
        if (lat <= tune.w_center_w + tu.radius * 0.35) {
            g.hit(.{ .src = e, .dst = dst, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .ability = true }, .style = .brawl_w });
        } else {
            g.hit(.{ .src = e, .dst = dst, .amount = phys_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .brawl_w });
        }
    }
    const grit_pct: u8 = @intFromFloat(std.math.clamp(spent / @max(g.w.get(e, .health).?.max * tune.grit_cap_pct, 1.0) * 100.0, 0, 100));
    g.emit(.{ .kit = .{ .src = e, .tag = .brawl_w, .p = pos.p, .to = dir, .seg = grit_pct } });
}

fn castE(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const a = ctx.spell.def;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = ctx.cursor.sub(pos.p).norm();
    pos.face = dir.angle();

    const hits = effect.queryRect(g, e, u.team, pos.p.sub(dir.mul(a.range)), pos.face, a.range * 2.0, a.radius, .{});
    var side_a = false;
    var side_b = false;
    for (hits.slice()) |dst| {
        if (g.w.get(dst, .pos).?.p.sub(pos.p).dot(dir) >= 0) side_a = true else side_b = true;
    }
    const both = side_a and side_b;
    const stun_dur = tune.e_stun_base + tune.e_stun_per * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
    for (hits.slice()) |dst| {
        const dp = g.w.get(dst, .pos).?.p;
        effect.displaceUnit(g, dst, pos.p, -@max(0, dp.dist(pos.p) - 90.0));
        g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .brawl_e });
        if (both) {
            _ = effect.applyCc(g, e, dst, .stun, stun_dur, 1);
        } else {
            _ = effect.applyCc(g, e, dst, .slow, tune.e_slow_dur, tune.e_slow);
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .brawl_e, .p = pos.p, .to = dir, .seg = if (both) 1 else 0 } });
}

fn castR(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var best: Entity = .none;
    var bd: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.targetable(fe, u.team) or kits.realmIsolated(g, e, fe)) continue;
        const fp = g.w.get(fe, .pos).?.p;
        if (fp.dist(pos) > a.range + 100) continue;
        const d = fp.dist(ctx.cursor);
        if (d < bd) {
            bd = d;
            best = fe;
        }
    }
    if (best.isNone()) {
        if (!ctx.spell.is_override) h.cd[3] = 0;
        return;
    }
    const dir = ctx.cursor.sub(pos).norm();
    var l = a.range;
    while (l > 60 and !g.nav.walkable(pos.add(dir.mul(l)))) l -= 25;
    const land = kits.clampPos(g, e, pos.add(dir.mul(l)));
    const rank = std.math.clamp(ctx.spell.rank, 1, 3);
    movement.dashTo(g.w.get(e, .mover).?, pos, land, @max(l / tune.r_flight, 400), 255);
    if (ctx.spell.is_override) {
        const tp = g.w.get(best, .pos).?.p;
        effect.displaceUnit(g, best, land, -tp.dist(land));
        var total_dmg = ctx.dmg;
        if (g.w.get(best, .hero)) |bh| {
            if (g.w.get(best, .health)) |bhp| {
                const bd_def = data.hero(bh.kind);
                const base_hp = bd_def.base.hp + bd_def.per.hp * @as(f32, @floatFromInt(bh.level -| 1));
                const bonus_hp = @max(0.0, bhp.max - base_hp);
                total_dmg += bonus_hp * (0.40 + 0.10 * @as(f32, @floatFromInt(rank - 1)));
            }
        }
        applyRSlam(g, e, a, land, rank, total_dmg);
    } else {
        const k = &h.kit.brawl;
        k.r_target = best;
        k.r_rank = rank;
        k.r_t = tune.r_flight;
        k.r_land = land;
    }
}

fn landR(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.brawl;
    const a = &data.hero(.brawl).abilities[3];
    const st = g.w.get(e, .stats).?.*;
    const dmg = a.damage(k.r_rank, st);
    applyRSlam(g, e, a, k.r_land, k.r_rank, dmg);
    k.r_target = .none;
}

fn applyRSlam(g: *Game, e: Entity, a: *const Ability, land: Vec2, rank: u8, dmg: f32) void {
    const u = g.w.get(e, .unit).?;
    const ri = std.math.clamp(rank, 1, 3) - 1;
    const hits = effect.queryCircle(g, e, u.team, land, a.radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .brawl_r });
        _ = effect.applyCc(g, e, dst, .slow, tune.r_slow_dur, tune.r_slow[ri]);
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .brawl_r, .p = land } });
}
