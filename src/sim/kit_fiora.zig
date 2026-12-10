//! 甄 (Glint): 鉴瑕方位破绽、Q 点刺返冷却、W 卸势招架反晕、E 连刺减速必暴、R 四鉴回血阵。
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
const tune = data.fiora;

pub const State = struct {
    vital_dst: Entity = .none,
    vital_dir: u8 = 0, // 0..3 compass side on target
    vital_t: f32 = 0,
    parry_t: f32 = 0,
    parry_dir: f32 = 0,
    parried_cc: bool = false,
    e_hits: u8 = 0, // 2 -> slow hit, 1 -> crit hit
    e_t: f32 = 0,
    r_dst: Entity = .none,
    r_mask: u8 = 0, // bits 0..3 remaining
    r_t: f32 = 0,
    r_popped: u8 = 0,
    r_rank: u8 = 1,
    zone_p: Vec2 = .{},
    zone_t: f32 = 0,
    zone_tick: f32 = 0,
    zone_rank: u8 = 1,
};

fn sideAngle(idx: u8) f32 {
    return @as(f32, @floatFromInt(idx % 4)) * (std.math.pi * 0.5);
}

/// Half-angle (radians) of each vital's hittable arc (~48.7°, ~97° cone),
/// matching the 90° compass quadrant and 0.72 rad visual chevron with slight forgiveness.
const vital_half_angle: f32 = 0.85;

fn matchingVitalSide(k: *const State, pos: Vec2, face: f32, dst: Entity, dst_pos: Vec2) ?u8 {
    const delta = pos.sub(dst_pos);
    const ang = if (delta.len() > 1e-3) delta.angle() else face + std.math.pi;
    if (k.r_t > 0 and k.r_dst.eql(dst)) {
        if (k.r_mask == 0) return null;
        var best_side: ?u8 = null;
        var best_diff: f32 = vital_half_angle;
        var s: u8 = 0;
        while (s < 4) : (s += 1) {
            if ((k.r_mask & (@as(u8, 1) << @intCast(s))) == 0) continue;
            const diff = @abs(math.lerpAngle(0, ang - sideAngle(s), 1));
            if (diff <= best_diff) {
                best_diff = diff;
                best_side = s;
            }
        }
        return best_side;
    }
    if (k.vital_dst.eql(dst)) {
        if (@abs(math.lerpAngle(0, ang - sideAngle(k.vital_dir), 1)) <= vital_half_angle) {
            return k.vital_dir;
        }
    }
    return null;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.fiora;
    const p = g.w.get(e, .pos).?.p;
    const team = g.w.get(e, .unit).?.team;

    // Passive vital management on nearest enemy hero.
    if (k.vital_t > 0) k.vital_t -= dt;
    if (g.aliveUnit(k.vital_dst) == null or g.w.get(k.vital_dst, .pos).?.p.dist(p) > 1200 or k.vital_t <= 0) {
        var best: Entity = .none;
        var bd: f32 = 1000.0;
        for (g.heroes[1 - team]) |fe| {
            if (g.aliveUnit(fe) == null) continue;
            const d = g.w.get(fe, .pos).?.p.dist(p);
            if (d < bd) {
                bd = d;
                best = fe;
            }
        }
        k.vital_dst = best;
        if (!best.isNone()) {
            k.vital_dir = (k.vital_dir + 1) % 4;
            k.vital_t = tune.vital_refresh;
        }
    }

    // W Parry posture finish.
    if (k.parry_t > 0) {
        k.parry_t -= dt;
        if (k.parry_t <= 0) {
            k.parry_t = 0;
            fireParryStrike(g, e, h);
        }
    }

    if (k.e_t > 0) {
        k.e_t -= dt;
        if (k.e_t <= 0) {
            k.e_t = 0;
            k.e_hits = 0;
        }
    }

    if (k.r_t > 0) {
        if (g.aliveUnit(k.r_dst) == null) {
            if (k.r_popped >= 1) spawnHealZone(g, e, k, g.w.get(k.r_dst, .pos).?.p);
            k.r_t = 0;
            k.r_dst = .none;
            k.r_mask = 0;
        } else {
            k.r_t -= dt;
            if (k.r_t <= 0) {
                k.r_t = 0;
                k.r_dst = .none;
                k.r_mask = 0;
            }
        }
    }

    // Healing field tick.
    if (k.zone_t > 0) {
        k.zone_t -= dt;
        k.zone_tick -= dt;
        if (k.zone_tick <= 0) {
            k.zone_tick += 0.5;
            const st = g.w.get(e, .stats).?.*;
            const r_idx = std.math.clamp(k.zone_rank, 1, 3) - 1;
            const heal_amt = (tune.r_heal[r_idx] + 0.25 * st.ap) * 0.5;
            for (g.heroes[team]) |ae| {
                if (g.aliveUnit(ae) == null) continue;
                if (g.w.get(ae, .pos).?.p.dist(k.zone_p) <= 500.0) {
                    _ = effect.healUnit(g, e, ae, heal_amt);
                }
            }
        }
        if (k.zone_t <= 0) k.zone_t = 0;
    }
}

fn spawnHealZone(g: *Game, e: Entity, k: *State, center: Vec2) void {
    k.zone_p = center;
    k.zone_t = tune.r_zone_dur;
    k.zone_tick = 0.01;
    k.zone_rank = std.math.clamp(k.r_rank, 1, 3);
    g.emit(.{ .kit = .{ .src = e, .tag = .fiora_zone, .p = center } });
}

fn triggerVital(g: *Game, e: Entity, h: *comp.Hero, dst: Entity, side: u8) void {
    const k = &h.kit.fiora;
    const dhp = g.w.get(dst, .health) orelse return;
    if (g.w.get(e, .health) == null) return;
    const dpos = g.w.get(dst, .pos).?.p;

    const r_active = k.r_t > 0 and k.r_dst.eql(dst);
    const r_idx = std.math.clamp(k.r_rank, 1, 3) - 1;
    const pct = if (r_active) tune.r_vital_pct[r_idx] else tune.vital_dmg;
    const true_dmg = dhp.max * pct;
    g.hit(.{ .src = e, .dst = dst, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .fiora_q });

    const heal_v = 40.0 + 4.0 * @as(f32, @floatFromInt(h.level));
    _ = effect.healUnit(g, e, e, heal_v);

    const ms_amt = if (r_active) tune.vital_r_ms else tune.vital_ms;
    g.w.get(e, .buffs).?.add(.{ .kind = .ms, .value = ms_amt, .time = tune.vital_ms_dur });
    g.emit(.{ .kit = .{ .src = e, .tag = .fiora_vital, .p = dpos, .seg = side } });

    if (r_active) {
        const bit: u8 = @as(u8, 1) << @intCast(side & 3);
        if (k.r_mask & bit != 0) {
            k.r_mask &= ~bit;
            k.r_popped += 1;
            if (k.r_mask == 0) {
                spawnHealZone(g, e, k, dpos);
                k.r_t = 0;
                k.r_dst = .none;
            }
        }
    } else if (k.vital_dst.eql(dst)) {
        k.vital_dir = (k.vital_dir + 1) % 4;
        k.vital_t = tune.vital_refresh;
    }
}

fn hitVitalCheck(g: *Game, e: Entity, h: *comp.Hero, dst: Entity, approach_face: f32) bool {
    const p = g.w.get(e, .pos).?.p;
    const dp = g.w.get(dst, .pos).?.p;
    const side = matchingVitalSide(&h.kit.fiora, p, approach_face, dst, dp) orelse return false;
    triggerVital(g, e, h, dst, side);
    return true;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0) return 20.0 + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1));
    if (slot == 1) return 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1));
    return data.hero(.fiora).abilities[slot].mana;
}

pub fn blocksDamage(h: *const comp.Hero, src: Entity) bool {
    return h.kind == .fiora and h.kit.fiora.parry_t > 0 and !src.isNone();
}

pub fn onIncomingCc(h: *comp.Hero, cc: data.Cc) bool {
    if (h.kind != .fiora or h.kit.fiora.parry_t <= 0) return false;
    if (cc == .stun or cc == .root) h.kit.fiora.parried_cc = true;
    return true;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kits.BasicAttackMod {
    const k = &h.kit.fiora;
    if (k.e_hits == 0) return .{};
    _ = target;
    if (k.e_hits == 2) {
        k.e_hits = 1;
        return .{ .hit_style = .fiora_e };
    }
    k.e_hits = 0;
    k.e_t = 0;
    const st = g.w.get(e, .stats).?.*;
    // 150% AD crit + 30% AD bonus approximated as crit_mult=1.5 + scaled bonus
    return .{ .bonus = st.ad * 0.20, .force_crit = true, .crit_mult = 1.50, .hit_style = .fiora_e };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .fiora) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind == .hero) _ = hitVitalCheck(g, e, h, target, g.w.get(e, .pos).?.face);
    // Apply E first-hit slow right when e_hits transitioned 2 -> 1 (it was decremented in modifyBasicAttack).
    if (h.kit.fiora.e_hits == 1 and !tu.kind.structure()) {
        _ = effect.applyCc(g, e, target, .slow, tune.e_slow_dur, tune.e_slow);
    }
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .fiora_q => castQ(ctx),
        .fiora_w => castW(ctx.g, ctx.e, ctx.cursor),
        .fiora_e => castE(ctx),
        .fiora_r => castR(ctx),
        else => {},
    }
}

fn castQ(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = g.w.get(e, .pos).?;
    const m = g.w.get(e, .mover).?;
    const d = ctx.cursor.sub(pos.p);
    const dir = if (d.len() > 1e-3) d.norm() else Vec2.fromAngle(pos.face);
    pos.face = dir.angle();
    var l = @min(d.len(), a.range);
    if (l < 80) l = @min(a.range, 220);
    while (l > 40 and !g.nav.walkable(pos.p.add(dir.mul(l)))) l -= 25;
    const end = pos.p.add(dir.mul(l));
    if (l > 20) {
        movement.dashTo(m, pos.p, end, 1900, ctx.slot);
    } else {
        onQImpact(g, e, h, a, ctx.dmg);
    }
}

pub fn onQImpact(g: *Game, e: Entity, h: *comp.Hero, a: *const Ability, dmg: f32) void {
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;
    const pos = g.w.get(e, .pos).?;
    const end = pos.p;
    const k = &h.kit.fiora;

    // Target selection priority: vital hero > low HP / nearest target within 260 of end.
    const candidates = effect.queryCircle(g, e, u.team, end, a.radius, .{ .include_structures = true });
    var best: Entity = .none;
    var best_score: f32 = -1e9;
    for (candidates.slice()) |cand| {
        const tu = g.w.get(cand, .unit).?;
        const cp = g.w.get(cand, .pos).?.p;
        const dist = cp.dist(end) - tu.radius;
        var score: f32 = -dist;
        if (tu.kind == .hero) {
            score += 400;
            if (matchingVitalSide(k, end, pos.face, cand, cp) != null) score += 800;
        } else if (g.w.get(cand, .health).?.hp <= dmg) {
            score += 500;
        }
        if (score > best_score) {
            best_score = score;
            best = cand;
        }
    }
    if (!best.isNone()) {
        const bp = g.w.get(best, .pos).?.p;
        const approach_face = pos.face;
        const to_t = bp.sub(end);
        if (to_t.len() > 1e-3) pos.face = to_t.angle();
        var final_dmg = dmg;
        if (g.w.get(best, .unit).?.kind == .hero) {
            if (hitVitalCheck(g, e, h, best, approach_face)) final_dmg *= 2.0;
        }
        g.hit(.{ .src = e, .dst = best, .amount = final_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .fiora_q });
        h.cd[0] *= (1.0 - tune.q_refund);
        g.emit(.{ .kit = .{ .src = e, .tag = .fiora_q, .p = end, .to = bp, .seg = 1 } });
    } else {
        g.emit(.{ .kit = .{ .src = e, .tag = .fiora_q, .p = end, .to = end.add(Vec2.fromAngle(pos.face).mul(200)), .seg = 0 } });
    }
}

fn castW(g: *Game, e: Entity, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.fiora;
    const pos = g.w.get(e, .pos).?;
    k.parry_dir = cursor.sub(pos.p).norm().angle();
    pos.face = k.parry_dir;
    k.parry_t = tune.parry_dur;
    k.parried_cc = false;
    h.cast_lock = tune.parry_dur;
    movement.stop(g.w.get(e, .mover).?);
    g.emit(.{ .kit = .{ .src = e, .tag = .fiora_parry, .p = pos.p, .to = Vec2.fromAngle(k.parry_dir), .seg = 0 } });
}

fn fireParryStrike(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.fiora;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(.fiora).abilities[1];
    const dir = Vec2.fromAngle(k.parry_dir);
    const start = pos.p;
    const end = start.add(dir.mul(a.range));

    var first: Entity = .none;
    var best_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.targetable(fe, u.team) or kits.realmIsolated(g, e, fe)) continue;
        const fp = g.w.get(fe, .pos).?.p;
        const fr = g.w.get(fe, .unit).?.radius;
        if (Vec2.segDist(fp, start, end) <= 85 + fr) {
            const d = fp.dist(start);
            if (d < best_d) {
                best_d = d;
                first = fe;
            }
        }
    }
    if (!first.isNone()) {
        const dmg = a.damage(h.rank[1], st);
        g.hit(.{ .src = e, .dst = first, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .fiora_w });
        if (k.parried_cc) {
            _ = effect.applyCc(g, e, first, .stun, tune.parry_cc_dur, 1);
        } else {
            _ = effect.applyCc(g, e, first, .slow, tune.parry_cc_dur, tune.parry_slow);
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .fiora_parry, .p = start, .to = end, .seg = if (k.parried_cc) 2 else 1 } });
}

fn castE(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const k = &h.kit.fiora;
    const rk = std.math.clamp(ctx.spell.rank, 1, 5) - 1;
    g.w.get(e, .attack).?.cd = 0;
    k.e_hits = 2;
    k.e_t = 4.0;
    g.w.get(e, .buffs).?.add(.{ .kind = .stats, .stats = .{ .as_pct = tune.e_as[rk] }, .time = 1.5 });
}

fn castR(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const p = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var best: Entity = .none;
    var bd: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.targetable(fe, u.team) or kits.realmIsolated(g, e, fe)) continue;
        const fp = g.w.get(fe, .pos).?.p;
        if (fp.dist(p) > a.range + 100) continue;
        const d = fp.dist(ctx.cursor);
        if (d < bd) {
            bd = d;
            best = fe;
        }
    }
    if (best.isNone()) {
        if (!ctx.spell.is_override) {
            h.cd[3] = 0;
            h.mp += a.mana;
        }
        return;
    }
    const rank = std.math.clamp(ctx.spell.rank, 1, 3);
    const bp = g.w.get(best, .pos).?.p;
    if (ctx.spell.is_override) {
        const ri = rank - 1;
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .ms, .value = tune.vital_r_ms, .time = tune.r_dur });
        }
        if (g.w.get(best, .health)) |bhp| {
            const true_dmg = bhp.max * tune.r_vital_pct[ri] * 2.0;
            g.hit(.{ .src = e, .dst = best, .amount = true_dmg, .dtype = .true_damage, .flags = .{ .proc = true }, .style = .fiora_q });
            g.emit(.{ .kit = .{ .src = e, .tag = .fiora_vital, .p = bp, .seg = 0 } });
        }
        _ = effect.healUnit(g, e, e, 40.0 + 4.0 * @as(f32, @floatFromInt(h.level)));
        const regen_rate = tune.r_heal[ri] + 0.25 * ctx.stats.ap;
        for (g.heroes[u.team]) |ae| {
            if (g.aliveUnit(ae) == null) continue;
            if (g.w.get(ae, .pos).?.p.dist(bp) <= a.radius) {
                _ = effect.healUnit(g, e, ae, regen_rate * 0.5);
                if (g.w.get(ae, .buffs)) |ab| {
                    ab.add(.{ .kind = .regen, .value = regen_rate, .time = tune.r_zone_dur });
                }
            }
        }
        g.emit(.{ .kit = .{ .src = e, .tag = .fiora_zone, .p = bp } });
    } else {
        const k = &h.kit.fiora;
        k.r_dst = best;
        k.r_mask = 0b1111;
        k.r_t = tune.r_dur;
        k.r_popped = 0;
        k.r_rank = rank;
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .fiora_r, .p = bp, .to = p } });
}
