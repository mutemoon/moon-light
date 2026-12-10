//! 弦 (Cord): 应釉适应盾、Q 双切真伤转化、W 弧扫外圈最大生命吸血、E 悬索蹬壁突刺、R 月牢禁区。
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const movement = @import("movement.zig");
const kits = @import("kits.zig");
const effect = @import("effect.zig");
const kit_api = @import("kit_api.zig");

const Game = game.Game;
const Entity = types.Entity;
const Vec2 = math.Vec2;
const Ability = data.Ability;
const dt = types.dt;
const tune = data.camille;

pub const State = struct {
    shield_cd: f32 = 0,
    q_stage: u8 = 0, // 0=idle, 1=Q1 armed, 2=Q2 window/armed
    q_ready: bool = false,
    q_win: f32 = 0,
    q_elapsed: f32 = 0,
    q_full_cd: f32 = 0,
    e_wall_t: f32 = 0,
    e_aim: Vec2 = .{},
    e_dash_t: f32 = 0,
    e_dash_dir: Vec2 = .{},
    e_rank: u8 = 1,
    r_leap_t: f32 = 0,
    r_target: Entity = .none,
    r_center: Vec2 = .{},
    r_arena_t: f32 = 0,
    r_rank: u8 = 1,
};

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.kit.camille.q_ready;
}

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (h.kind == .camille and h.kit.camille.q_ready) 50.0 else 0;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0 and h.kit.camille.q_stage == 2) return 0;
    if (slot == 1) return 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1));
    if (slot == 2 and (h.kit.camille.e_wall_t > 0 or h.kit.camille.e_dash_t > 0)) return 0;
    return data.hero(.camille).abilities[slot].mana;
}

pub fn untargetable(h: *const comp.Hero) bool {
    return h.kind == .camille and h.kit.camille.r_leap_t > 0;
}

pub fn clampPos(g: *Game, e: Entity, p: Vec2) Vec2 {
    var q = g.w.query(&.{ .hero, .unit });
    while (q.next()) |r| {
        const ch = r.get(.hero);
        if (ch.kind != .camille or !r.get(.unit).alive) continue;
        const ck = &ch.kit.camille;
        if (ck.r_arena_t > 0 and ck.r_target.eql(e)) {
            const d = p.sub(ck.r_center);
            if (d.len() > tune.r_arena_r) {
                return g.nav.snap(ck.r_center.add(d.norm().mul(tune.r_arena_r - 15.0)));
            }
        }
    }
    return p;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.camille;
    if (k.shield_cd > 0) k.shield_cd = @max(0, k.shield_cd - dt);

    if (k.q_win > 0) {
        k.q_win -= dt;
        if (k.q_stage == 2) k.q_elapsed += dt;
        if (k.q_win <= 0) {
            k.q_win = 0;
            k.q_stage = 0;
            k.q_ready = false;
            h.cd[0] = k.q_full_cd;
            h.cd_max[0] = k.q_full_cd;
        }
    }

    if (k.e_wall_t > 0) {
        k.e_wall_t -= dt;
        h.cast_lock = k.e_wall_t;
        if (k.e_wall_t <= 0) launchE2(g, e, h, k.e_aim);
    }

    if (k.e_dash_t > 0) {
        k.e_dash_t -= dt;
        const pos = g.w.get(e, .pos).?.p;
        const u = g.w.get(e, .unit).?;
        const m = g.w.get(e, .mover).?;
        const a = &data.hero(.camille).abilities[2];
        for (g.heroes[1 - u.team]) |fe| {
            if (!g.targetable(fe, u.team)) continue;
            const fp = g.w.get(fe, .pos).?.p;
            const fr = g.w.get(fe, .unit).?.radius;
            if (fp.dist(pos) <= a.radius + fr) {
                k.e_dash_t = 0;
                m.dash_t = 0;
                movement.stop(m);
                const st = g.w.get(e, .stats).?.*;
                const ri = std.math.clamp(k.e_rank, 1, 5) - 1;
                abilities.strike(g, e, fe, a, a.damage(k.e_rank, st));
                g.w.get(e, .buffs).?.add(.{ .kind = .stats, .stats = .{ .as_pct = tune.e_as[ri] }, .time = tune.e_as_dur });
                g.emit(.{ .kit = .{ .src = e, .tag = .camille_hook, .p = pos, .seg = 2 } });
                break;
            }
        }
        if (k.e_dash_t <= 0) k.e_dash_t = 0;
    }

    if (k.r_leap_t > 0) {
        k.r_leap_t -= dt;
        if (k.r_leap_t <= 0) {
            k.r_leap_t = 0;
            landR(g, e, h);
        }
    }

    if (k.r_arena_t > 0) {
        k.r_arena_t -= dt;
        if (g.aliveUnit(k.r_target) == null or k.r_arena_t <= 0) {
            k.r_arena_t = 0;
            k.r_target = .none;
        } else {
            const tp = g.w.get(k.r_target, .pos).?;
            if (tp.p.dist(k.r_center) > tune.r_arena_r) {
                tp.p = clampPos(g, k.r_target, tp.p);
                movement.stop(g.w.get(k.r_target, .mover).?);
            }
        }
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kits.BasicAttackMod {
    const k = &h.kit.camille;
    const st = g.w.get(e, .stats).?.*;
    var m: kits.BasicAttackMod = .{};

    if (k.r_arena_t > 0 and k.r_target.eql(target)) {
        if (g.w.get(target, .health)) |thp| {
            const ri = std.math.clamp(k.r_rank, 1, 3) - 1;
            m.magic_bonus = thp.hp * tune.r_onhit[ri];
        }
    }

    if (k.q_ready) {
        k.q_ready = false;
        m.hit_style = .camille_q;
        const tp = if (g.w.get(target, .pos)) |p_| p_.p else g.w.get(e, .pos).?.p;
        if (k.q_stage == 1) {
            m.bonus = data.hero(.camille).abilities[0].damage(h.rank[0], st);
            g.w.get(e, .buffs).?.add(.{ .kind = .ms, .value = tune.q_ms, .time = tune.q_ms_dur });
            k.q_stage = 2;
            k.q_win = tune.q_win;
            k.q_elapsed = 0;
            h.cd[0] = 0;
            h.cd_max[0] = 1;
            g.emit(.{ .kit = .{ .src = e, .tag = .camille_q, .p = tp, .to = g.w.get(e, .pos).?.p, .seg = 1 } });
        } else {
            const rk = std.math.clamp(h.rank[0], 1, 5) - 1;
            const empowered = k.q_elapsed >= tune.q_true_delay;
            m.bonus = if (empowered) (tune.q2_base[rk] + 0.90 * st.ad) else data.hero(.camille).abilities[0].damage(h.rank[0], st);
            if (empowered) m.true_frac = tune.q_true_frac;
            k.q_stage = 0;
            k.q_win = 0;
            k.q_elapsed = 0;
            h.cd[0] = k.q_full_cd;
            h.cd_max[0] = k.q_full_cd;
            g.emit(.{ .kit = .{ .src = e, .tag = .camille_q, .p = tp, .to = g.w.get(e, .pos).?.p, .seg = if (empowered) 3 else 2 } });
        }
    }
    return m;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .camille) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind == .hero and h.kit.camille.shield_cd <= 0) {
        h.kit.camille.shield_cd = tune.shield_cd;
        const hp = g.w.get(e, .health).?;
        g.w.get(e, .buffs).?.add(.{ .kind = .shield, .value = hp.max * tune.shield_pct, .time = tune.shield_dur });
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const k = &h.kit.camille;
    if (slot == 0) {
        if (k.q_stage == 2 and !k.q_ready) {
            k.q_ready = true;
            g.w.get(e, .attack).?.cd = 0;
            g.w.get(e, .buffs).?.add(.{ .kind = .ms, .value = tune.q_ms, .time = tune.q_ms_dur });
            return true;
        }
        if (k.q_stage == 0 and abilities.ready(h, 0)) {
            k.q_full_cd = data.hero(.camille).abilities[0].cooldown(h.rank[0], g.w.get(e, .stats).?.*);
        }
    }
    if (slot == 2 and k.e_wall_t > 0) {
        launchE2(g, e, h, cursor);
        return true;
    }
    return false;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind == .camille and h.kit.camille.e_wall_t > 0) h.kit.camille.e_aim = p;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kind == .camille and h.kit.camille.e_wall_t > 0) {
        launchE2(g, e, h, p);
        return true;
    }
    return false;
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .camille_q => {
            ctx.h.kit.camille.q_stage = 1;
            ctx.h.kit.camille.q_ready = true;
            ctx.h.kit.camille.q_win = 3.0;
            ctx.h.cd[0] = 0.25;
            ctx.h.cd_max[0] = 0.25;
            ctx.g.w.get(ctx.e, .attack).?.cd = 0;
        },
        .camille_w => castW(ctx.g, ctx.e, ctx.spell.def, ctx.dmg, ctx.cursor),
        .camille_e => castE1(ctx.g, ctx.e, ctx.spell.def, ctx.cursor),
        .camille_r => castR(ctx),
        else => {},
    }
}

fn castW(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = cursor.sub(pos.p).norm();
    pos.face = dir.angle();
    const rk = std.math.clamp(h.rank[1], 1, 5) - 1;
    const pct = tune.w_outer_pct[rk];

    var hero_dmg_total: f32 = 0;
    const targets = effect.queryCone(g, e, u.team, pos.p, pos.face, a.range, a.radius, .{});
    for (targets.slice()) |te| {
        const tu = g.w.get(te, .unit).?;
        const dist = g.w.get(te, .pos).?.p.dist(pos.p);
        if (dist <= tune.w_inner_r) {
            g.hit(.{ .src = e, .dst = te, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .camille_w });
        } else {
            const thp = g.w.get(te, .health).?;
            const total = dmg + thp.max * pct;
            g.hit(.{ .src = e, .dst = te, .amount = total, .dtype = .physical, .flags = .{ .ability = true }, .style = .camille_w });
            if (g.w.get(te, .buffs)) |tb| tb.add(.{ .kind = .slow, .value = tune.w_slow, .time = tune.w_slow_dur });
            if (tu.kind == .hero) hero_dmg_total += total * 0.7; // post-mitigation approx heal
        }
    }
    if (hero_dmg_total > 0) {
        _ = effect.healUnit(g, e, e, hero_dmg_total * tune.w_heal_ratio);
    }
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = a.range, .a = a, .src = e } });
}

fn castE1(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.camille;
    const pos = g.w.get(e, .pos).?;
    const w = kits.ash.wallAhead(g, pos.p, cursor, a.range) orelse {
        h.cd[2] = 0;
        h.mp += manaCost(h, 2);
        return;
    };
    k.e_rank = std.math.clamp(h.rank[2], 1, 5);
    k.e_wall_t = tune.e_wall_hold;
    k.e_aim = cursor;
    pos.p = w.p;
    pos.face = w.n.angle();
    movement.stop(g.w.get(e, .mover).?);
    h.cd[2] = 0.15;
    h.cd_max[2] = 0.15;
    h.cast_lock = tune.e_wall_hold;
    g.emit(.{ .kit = .{ .src = e, .tag = .camille_hook, .p = pos.p, .to = w.p, .seg = 0 } });
}

fn launchE2(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) void {
    const k = &h.kit.camille;
    if (k.e_wall_t <= 0 and h.cast_lock > 0) return;
    k.e_wall_t = 0;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(.camille).abilities[2];
    h.cast_lock = a.recover;
    h.cd[2] = a.cooldown(k.e_rank, st);
    h.cd_max[2] = h.cd[2];

    const dir = cursor.sub(pos.p).norm();
    pos.face = dir.angle();
    var max_dist = a.range;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.aimable(fe, u.team)) continue;
        const fp = g.w.get(fe, .pos).?.p;
        if (fp.dist(pos.p) <= tune.e_hero_range and fp.sub(pos.p).norm().dot(dir) > 0.65) {
            max_dist = tune.e_hero_range;
            break;
        }
    }
    var l = max_dist;
    while (l > 50 and !g.nav.walkable(pos.p.add(dir.mul(l)))) l -= 25;
    const end = pos.p.add(dir.mul(l));
    movement.dashTo(g.w.get(e, .mover).?, pos.p, end, 2200, 255);
    k.e_dash_t = @max(l / 2200.0, dt);
    k.e_dash_dir = dir;
    g.emit(.{ .kit = .{ .src = e, .tag = .camille_hook, .p = pos.p, .to = end, .seg = 1 } });
}

fn knockAwayOthers(g: *Game, e: Entity, team: u8, target: Entity, center: Vec2) void {
    const others = effect.queryCircle(g, e, team, center, tune.r_arena_r, .{ .exclude = target });
    for (others.slice()) |oe| {
        const d = g.w.get(oe, .pos).?.p.dist(center);
        if (d < tune.r_arena_r) effect.displaceUnit(g, oe, center, tune.r_arena_r - d + 40.0);
    }
}

fn castR(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const cursor = ctx.cursor;
    const k = &h.kit.camille;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    var best: Entity = .none;
    var bd: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.targetable(fe, u.team) or kits.realmIsolated(g, e, fe)) continue;
        const fp = g.w.get(fe, .pos).?.p;
        if (fp.dist(pos.p) > a.range + 100) continue;
        const d = fp.dist(cursor);
        if (d < bd) {
            bd = d;
            best = fe;
        }
    }
    if (best.isNone()) {
        h.cd[ctx.slot] = 0;
        h.mp += if (ctx.spell.is_override and ctx.spell.free_mana) 0 else a.mana;
        return;
    }
    const tp = g.w.get(best, .pos).?.p;
    const rank = std.math.clamp(ctx.spell.rank, 1, 3);
    if (ctx.spell.is_override) {
        const dir = tp.sub(pos.p).norm();
        pos.p = kits.clampPos(g, e, g.nav.snap(tp.sub(dir.mul(60.0))));
        pos.prev = pos.p;
        pos.face = dir.angle();
        movement.stop(g.w.get(e, .mover).?);
        if (g.w.get(best, .hero)) |th| th.cast = .{};
        if (g.w.get(best, .attack)) |tat| tat.windup = 0;
        knockAwayOthers(g, e, u.team, best, tp);
        const r_dmg = ctx.dmg + (if (g.w.get(best, .health)) |thp| thp.hp * tune.r_onhit[rank - 1] else 0);
        if (r_dmg > 0) g.hit(.{ .src = e, .dst = best, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .camille_r });
        _ = g.fields.spawnArenaCage(e, best, u.team, tp, tune.r_arena_r, tune.r_arena_dur);
        g.emit(.{ .kit = .{ .src = e, .tag = .camille_cage, .p = tp } });
        return;
    }
    k.r_target = best;
    k.r_rank = rank;
    k.r_leap_t = tune.r_leap_dur;
    movement.dashTo(g.w.get(e, .mover).?, pos.p, g.nav.snap(tp), @max(tp.dist(pos.p) / tune.r_leap_dur, 400), 255);
}

fn landR(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.camille;
    if (g.aliveUnit(k.r_target) == null) {
        k.r_target = .none;
        return;
    }
    const tp = g.w.get(k.r_target, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    k.r_center = tp;
    k.r_arena_t = tune.r_arena_dur;
    // Interrupt target cast/windup and knock away other enemies.
    if (g.w.get(k.r_target, .hero)) |th| th.cast = .{};
    if (g.w.get(k.r_target, .attack)) |tat| tat.windup = 0;
    knockAwayOthers(g, e, u.team, k.r_target, tp);
    g.emit(.{ .kit = .{ .src = e, .tag = .camille_cage, .p = tp } });
}
