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
const tune = data.riven;

pub const State = struct {
    passive_stacks: u8 = 0,
    passive_t: f32 = 0,
    q_stage: u8 = 0,
    q_win: f32 = 0,
    q_full_cd: f32 = 0,
    q_target: Entity = .none,
    q3_start: Vec2 = .{},
    q3_active: bool = false,
    ult_t: f32 = 0,
    ult_rank: u8 = 1,
    r2_used: bool = false,
    r_cd_left: f32 = 0,
    r_full_cd: f32 = 0,
};

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (h.kind == .riven and h.kit.riven.ult_t > 0) tune.r_range_bonus else 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .riven or h.kit.riven.ult_t <= 0) return;
    s.ad *= 1.0 + tune.r_ad_pct;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return h.kind == .riven and slot <= 3;
}

pub fn castWindup(h: *const comp.Hero, slot: u8) ?f32 {
    if (h.kind == .riven and slot == 0 and h.kit.riven.q_stage == 2) return tune.q3_windup;
    return null;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    if (h.kind == .riven and slot == 0) return h.kit.riven.q_stage;
    return 0;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    addStack(h);
    if (slot == 0 and h.kit.riven.q_stage == 2) {
        startQ3Leap(g, e, h, &data.hero(.riven).abilities[0], h.cast.at);
    }
}

pub fn addStack(h: *comp.Hero) void {
    if (h.kind != .riven) return;
    const k = &h.kit.riven;
    k.passive_stacks = @min(tune.stack_cap, k.passive_stacks + 1);
    k.passive_t = tune.stack_dur;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kits.BasicAttackMod {
    const tu = g.w.get(target, .unit) orelse return .{};
    const st = g.w.get(e, .stats).?.*;
    const b = takeBasicBonus(h, st, tu);
    return .{ .bonus = b, .hit_style = if (b > 0) .riven_q else null };
}

pub fn takeBasicBonus(h: *comp.Hero, st: data.Stats, target: *const comp.Unit) f32 {
    const k = &h.kit.riven;
    if (k.passive_stacks == 0) return 0;
    k.passive_stacks -= 1;
    if (k.passive_stacks == 0) k.passive_t = 0;
    const pct = effect.levelLerp(h.level, tune.passive_ad_min, tune.passive_ad_max);
    var bonus = st.ad * pct;
    if (target.kind.structure()) bonus *= 0.5 else if (target.kind.wild()) bonus += tune.passive_wild_bonus;
    return bonus;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    _ = g;
    _ = e;
    const k = &h.kit.riven;
    if (k.q3_active and h.cast.slot != 0) k.q3_active = false;
    if (k.passive_t > 0) {
        k.passive_t -= dt;
        if (k.passive_t <= 0) {
            k.passive_t = 0;
            k.passive_stacks = 0;
        }
    }
    if (k.q_win > 0 and h.cast.slot != 0) {
        k.q_win -= dt;
        if (k.q_win <= 0) {
            k.q_win = 0;
            k.q_stage = 0;
            h.cd[0] = k.q_full_cd;
            h.cd_max[0] = k.q_full_cd;
        }
    }
    if (k.r_cd_left > 0) k.r_cd_left = @max(0, k.r_cd_left - dt);
    if (k.ult_t > 0) {
        k.ult_t -= dt;
        if (k.ult_t <= 0) {
            k.ult_t = 0;
            if (!k.r2_used) {
                h.cd[3] = k.r_cd_left;
                h.cd_max[3] = k.r_full_cd;
            }
            k.r2_used = false;
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const k = &h.kit.riven;
    if (slot == 0 and abilities.ready(h, 0) and h.cast.slot != 0) {
        if (k.q_stage == 0) {
            k.q_full_cd = data.hero(.riven).abilities[0].cooldown(h.rank[0], g.w.get(e, .stats).?.*);
        }
        k.q_target = pickQTarget(g, e, g.w.get(e, .unit).?.team, cursor);
        return false;
    }
    if (slot == 2) return castE(g, e, h, cursor);
    return false;
}

fn castE(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) bool {
    if (!abilities.ready(h, 2)) return false;
    const b = g.w.get(e, .buffs).?;
    if (b.has(.stun) or b.has(.root)) return false;
    const a = &data.hero(.riven).abilities[2];
    const st = g.w.get(e, .stats).?.*;
    const pos = g.w.get(e, .pos).?;
    const m = g.w.get(e, .mover).?;
    const dir = cursor.sub(pos.p).norm();
    var dist = @min(cursor.sub(pos.p).len(), a.range);
    if (dist < 100) dist = a.range;
    var l: f32 = 25;
    var walk_l: f32 = 0;
    while (l <= dist) : (l += 25) {
        if (!g.nav.walkable(pos.p.add(dir.mul(l)))) break;
        walk_l = l;
    }
    const end = pos.p.add(dir.mul(walk_l));
    if (walk_l > 20) movement.dashTo(m, pos.p, end, 1500, 255);
    const rk: f32 = @floatFromInt(h.rank[2] -| 1);
    const sh = a.shield + a.shield_per * rk + bonusAd(h, st) * 1.10;
    b.add(.{ .kind = .shield, .value = sh, .time = 1.0 });
    g.w.get(e, .unit).?.reveal = 1.2;
    h.recall = 0;
    h.cd[2] = a.cooldown(h.rank[2], st);
    h.cd_max[2] = h.cd[2];
    pos.face = dir.angle();
    addStack(h);
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos.p, .dir = pos.face, .a = a } });
    return true;
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .riven_q => castQ(ctx.g, ctx.e, ctx.spell.def, ctx.cursor),
        .riven_w => castW(ctx.g, ctx.e, ctx.spell.def),
        .riven_r => castR(ctx),
        else => {},
    }
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(.riven);
    const base_ad = d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0, st.ad - base_ad);
}

fn pickQTarget(g: *Game, self: Entity, team: u8, cursor: Vec2) Entity {
    var best: Entity = .none;
    var best_edge: f32 = 75.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or kits.realmIsolated(g, self, r.e)) continue;
        const edge = cursor.dist(r.get(.pos).p) - tu.radius;
        if (edge <= best_edge) {
            best_edge = edge;
            best = r.e;
        }
    }
    return best;
}

fn computeQTrajectory(g: *Game, e: Entity, stage: u8, a: *const Ability, cursor: Vec2) struct { start: Vec2, end: Vec2, dir: Vec2 } {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.riven;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;

    var tgt = k.q_target;
    k.q_target = .none;
    if (tgt.isNone() or !g.aimable(tgt, u.team) or kits.realmIsolated(g, e, tgt)) {
        tgt = pickQTarget(g, e, u.team, cursor);
    }

    const fixed_dist: f32 = if (stage < 2) a.range else a.range + 40.0;
    var dir: Vec2 = undefined;
    var max_dist: f32 = fixed_dist;
    if (!tgt.isNone()) {
        const tpos = g.w.get(tgt, .pos).?.p;
        const tu = g.w.get(tgt, .unit).?;
        const to_t = tpos.sub(pos.p);
        const dist_t = to_t.len();
        dir = if (dist_t > 1e-3) to_t.mul(1.0 / dist_t) else Vec2.fromAngle(pos.face);
        const min_sep = u.radius + tu.radius + 2.0;
        max_dist = @min(fixed_dist, @max(0.0, dist_t - min_sep));
    } else {
        const raw_d = cursor.sub(pos.p);
        dir = if (raw_d.len() > 1e-3) raw_d.norm() else Vec2.fromAngle(pos.face);
    }
    pos.face = dir.angle();

    const start = pos.p;
    var end = start;
    if (max_dist > 0) {
        if (stage < 2) {
            var blocked = false;
            var l: f32 = 25;
            while (l < max_dist) : (l += 25) {
                const p = start.add(dir.mul(l));
                if (!g.nav.walkable(p)) {
                    blocked = true;
                    break;
                }
                end = p;
            }
            if (!blocked) {
                const final_p = start.add(dir.mul(max_dist));
                if (g.nav.walkable(final_p)) end = final_p;
            }
        } else {
            var l: f32 = max_dist;
            while (l > 0) : (l -= 25) {
                const p = start.add(dir.mul(l));
                if (g.nav.walkable(p)) {
                    end = p;
                    break;
                }
            }
        }
    }
    return .{ .start = start, .end = end, .dir = dir };
}

fn startQ3Leap(g: *Game, e: Entity, h: *comp.Hero, a: *const Ability, cursor: Vec2) void {
    const k = &h.kit.riven;
    const m = g.w.get(e, .mover).?;
    const traj = computeQTrajectory(g, e, 2, a, cursor);
    k.q3_start = traj.start;
    k.q3_active = true;
    const leap_dur: f32 = 0.30;
    movement.dashTo(m, traj.start, traj.end, 1.0, 255);
    m.dash_t = leap_dur;
    m.dash_dur = leap_dur;
    m.dash_vel = traj.end.sub(traj.start).mul(1.0 / leap_dur);
    m.dash_arc_h = tune.q3_arc_h;
}

fn castQ(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.riven;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const m = g.w.get(e, .mover).?;
    const stage = k.q_stage;

    var start: Vec2 = undefined;
    var end: Vec2 = undefined;
    if (stage >= 2 and k.q3_active) {
        k.q3_active = false;
        if (m.dash_t > 0 and m.dash_arc_h > 0) {
            if (m.dash_t <= dt * 1.5) {
                pos.p = kits.clampPos(g, e, g.nav.snap(pos.p.add(m.dash_vel.mul(m.dash_t))));
            }
            m.dash_t = 0;
            m.dash_dur = 0;
            m.dash_arc_h = 0;
            m.dash_hide_body = false;
            m.dash_surf_y = 0;
        }
        start = k.q3_start;
        end = pos.p;
    } else {
        const traj = computeQTrajectory(g, e, stage, a, cursor);
        start = traj.start;
        end = traj.end;
        if (end.dist(start) > 4.0) movement.dashTo(m, start, end, 1450, 255);
    }
    g.w.get(e, .attack).?.cd = 0;

    const rk: f32 = @floatFromInt(h.rank[0] -| 1);
    const ratio = a.ad + 0.05 * rk;
    const q_dmg = a.dmg + a.dmg_per * rk + bonusAd(h, st) * ratio;
    const mult: f32 = if (k.ult_t > 0) 1.25 else 1.0;
    const hit_r = (if (stage == 2) a.radius + 60.0 else a.radius) * mult;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        if (Vec2.segDist(r.get(.pos).p, start, end) > hit_r + tu.radius) continue;
        g.hit(.{ .src = e, .dst = r.e, .amount = q_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .riven_q });
        if (stage == 2) {
            kits.displace(g, r.e, end, tune.q_knockback);
            _ = effect.applyCc(g, e, r.e, .knockup, a.cc_dur, 0);
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .riven_q, .p = start, .to = end, .seg = stage } });

    if (stage < 2) {
        k.q_stage = stage + 1;
        k.q_win = tune.q_window;
        h.cd[0] = tune.q_recast_lock;
        h.cd_max[0] = tune.q_recast_lock;
    } else {
        k.q_stage = 0;
        k.q_win = 0;
        h.cd[0] = k.q_full_cd;
        h.cd_max[0] = k.q_full_cd;
    }
}

fn castW(g: *Game, e: Entity, a: *const Ability) void {
    const h = g.w.get(e, .hero).?;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const rk: f32 = @floatFromInt(h.rank[1] -| 1);
    const dmg = a.dmg + a.dmg_per * rk + bonusAd(h, st) * a.ad;
    const rad: f32 = if (h.kit.riven.ult_t > 0) 360.0 else a.radius;
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = rad, .a = a, .src = e } });
    abilities.circle(g, e, u.team, pos.p, rad, a, dmg, 0);
}

fn castR(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const k = &h.kit.riven;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = ctx.stats;
    const rank = std.math.clamp(ctx.spell.rank, 1, 3);
    if (k.ult_t <= 0) {
        if (ctx.spell.is_override) {
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .stats = .{ .ad = st.ad * tune.r_ad_pct }, .time = tune.r_dur });
            }
            const ov_active = ctx.slot < 4 and h.spell.overrides[ctx.slot].active;
            if (!ov_active or h.spell.overrides[ctx.slot].uses_left > 1) {
                k.ult_rank = rank;
                k.ult_t = tune.r_dur;
                k.r2_used = false;
            }
        } else {
            k.ult_rank = rank;
            k.ult_t = tune.r_dur;
            k.r2_used = false;
            k.r_full_cd = a.cooldown(rank, st);
            k.r_cd_left = k.r_full_cd;
            h.cd[3] = 0.5;
            h.cd_max[3] = 0.5;
        }
        g.emit(.{ .kit = .{ .src = e, .tag = .riven_r, .p = pos.p, .seg = 0 } });
        return;
    }
    k.r2_used = true;
    k.ult_t = 0;
    if (!ctx.spell.is_override) {
        h.cd[3] = k.r_cd_left;
        h.cd_max[3] = k.r_full_cd;
    }
    const dir = ctx.cursor.sub(pos.p).norm();
    pos.face = dir.angle();
    const base_dmg = if (ctx.spell.is_override) ctx.dmg else blk: {
        const rk: f32 = @floatFromInt(k.ult_rank -| 1);
        break :blk a.dmg + a.dmg_per * rk + bonusAd(h, st) * a.ad;
    };

    const targets = effect.queryCone(g, e, u.team, pos.p, pos.face, a.range, tune.r_angle, .{});
    for (targets.slice()) |te| {
        const hp = g.w.get(te, .health).?;
        const missing = std.math.clamp(1.0 - hp.hp / @max(hp.max, 1), 0, 1);
        const total = base_dmg * (1.0 + 2.0 * missing);
        g.hit(.{ .src = e, .dst = te, .amount = total, .dtype = .physical, .flags = .{ .ability = true }, .style = .riven_r });
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .riven_r, .p = pos.p, .to = dir, .seg = 1 } });
}
