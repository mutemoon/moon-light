//! 亚托克斯 (Aatrox) signature kit: 焦刃被动、Q 裂斩三段甜区、W 缚链拉回、E 掠步吸血与顺滑取消、R 焚躯。
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const movement = @import("movement.zig");
const abilities = @import("abilities.zig");
const combat = @import("combat.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const kits = @import("kits.zig");
const effect = @import("effect.zig");
const kit_api = @import("kit_api.zig");

const Game = game.Game;
const Entity = types.Entity;
const Vec2 = math.Vec2;
const Ability = data.Ability;
const dt = types.dt;

pub const State = struct {
    passive_cd: f32 = 0,
    q_stage: u8 = 0, // 0, 1, 2
    q_win: f32 = 0,
    q_full_cd: f32 = 0,
    q_dir: f32 = 0,
    tether_dst: Entity = .none,
    tether_p: Vec2 = .{},
    tether_dir: f32 = 0,
    tether_t: f32 = 0,
    tether_dmg: f32 = 0,
    ult_t: f32 = 0,
    ult_ms_t: f32 = 0,
    ult_rank: u8 = 1,
};

pub fn isBigWild(k: data.UnitKind) bool {
    return switch (k) {
        .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => true,
        else => false,
    };
}

pub fn passiveCooldown(level: u8) f32 {
    return effect.levelLerp(level, data.aatrox.passive_cd_max, data.aatrox.passive_cd_min);
}

pub fn healAmp(h: *const comp.Hero) f32 {
    if (h.kind != .aatrox or h.kit.aatrox.ult_t <= 0) return 1.0;
    const r = std.math.clamp(h.kit.aatrox.ult_rank, 1, 3);
    return 1.0 + data.aatrox.r_heal[r - 1];
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const k = &h.kit.aatrox;
    if (k.ult_t <= 0) return;
    const r = std.math.clamp(k.ult_rank, 1, 3);
    s.ad *= 1.0 + data.aatrox.r_ad[r - 1];
    const ms_frac = if (k.ult_ms_t > 0) k.ult_ms_t / data.aatrox.r_dur else 0;
    s.ms *= 1.0 + data.aatrox.r_ms[r - 1] * ms_frac;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.aatrox;
    if (k.passive_cd > 0) k.passive_cd = @max(0, k.passive_cd - dt);
    if (k.q_win > 0 and h.cast.slot != 0) {
        k.q_win -= dt;
        if (k.q_win <= 0) {
            k.q_win = 0;
            k.q_stage = 0;
            h.cd[0] = k.q_full_cd;
            h.cd_max[0] = k.q_full_cd;
        }
    }
    if (k.tether_t > 0) tickTether(g, e, k);
    if (k.ult_t > 0) {
        k.ult_t = @max(0, k.ult_t - dt);
        k.ult_ms_t = @max(0, k.ult_ms_t - dt);
    }
}

fn inTetherCage(center: Vec2, dir_ang: f32, pos: Vec2) bool {
    const dir = Vec2.fromAngle(dir_ang);
    const side = Vec2.init(-dir.y, dir.x);
    const rel = pos.sub(center);
    const fwd = rel.dot(dir);
    if (fwd < -210.0 or fwd > 260.0) return false;
    const u = (fwd + 210.0) / 470.0;
    const half_w = 160.0 + 115.0 * u;
    return @abs(rel.dot(side)) <= half_w;
}

fn tickTether(g: *Game, e: Entity, k: *State) void {
    const dst = k.tether_dst;
    if (g.aliveUnit(dst) == null) {
        k.tether_t = 0;
        k.tether_dst = .none;
        return;
    }
    const dpos = g.w.get(dst, .pos).?.p;
    if (!inTetherCage(k.tether_p, k.tether_dir, dpos)) {
        k.tether_t = 0;
        k.tether_dst = .none;
        return;
    }
    k.tether_t -= dt;
    if (k.tether_t <= 0) {
        k.tether_t = 0;
        k.tether_dst = .none;
        const a = &data.hero(.aatrox).abilities[1];
        const pull = dpos.dist(k.tether_p);
        kits.displace(g, dst, k.tether_p, -pull);
        g.hit(.{ .src = e, .dst = dst, .amount = k.tether_dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = .aatrox_w });
        g.emit(.{ .kit = .{ .src = e, .tag = .aatrox_pull, .p = k.tether_p, .to = dpos } });
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const k = &h.kit.aatrox;
    const b = g.w.get(e, .buffs).?;
    if (slot == 0) {
        // Capture Q direction before abilities.cast begins windup so E dash doesn't skew Q's blade.
        if (abilities.ready(h, 0) and h.cast_lock <= 0 and g.w.get(e, .mover).?.dash_t <= 0 and !b.has(.stun)) {
            const p = g.w.get(e, .pos).?.p;
            k.q_dir = cursor.sub(p).norm().angle();
            if (k.q_stage == 0) {
                k.q_full_cd = data.hero(.aatrox).abilities[0].cooldown(h.rank[0], g.w.get(e, .stats).?.*);
            }
        }
        return false;
    }
    if (slot == 2) return castE(g, e, h, cursor);
    if (slot == 3) return castR(g, e, h);
    return false;
}

fn castE(g: *Game, e: Entity, h: *comp.Hero, cursor: Vec2) bool {
    if (!abilities.ready(h, 2)) return false;
    const b = g.w.get(e, .buffs).?;
    const m = g.w.get(e, .mover).?;
    if (b.has(.stun) or b.has(.root) or m.dash_t > 0) return false;
    const a = &data.hero(.aatrox).abilities[2];
    const st = g.w.get(e, .stats).?.*;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const to = cursor.sub(pos.p);
    const dir = to.norm();
    const raw_d = std.math.clamp(to.len(), 75.0, a.range);
    var dist = raw_d;
    while (dist > 40 and !g.nav.walkable(pos.p.add(dir.mul(dist)))) dist -= 20;
    const speed: f32 = if (h.kit.aatrox.ult_t > 0) data.aatrox.e_ult_speed else data.aatrox.e_speed;
    const end = pos.p.add(dir.mul(dist));
    // Shift Q target cursor with the dash if E runs during Q windup.
    if (h.cast.slot == 0) h.cast.at = h.cast.at.add(end.sub(pos.p));
    movement.dashTo(m, pos.p, end, speed, 255);
    g.w.get(e, .attack).?.cd = 0; // Reset AA timer.
    u.reveal = 1.2;
    h.recall = 0;
    h.cd[2] = a.cooldown(h.rank[2], st);
    h.cd_max[2] = h.cd[2];
    if (h.cast.slot >= 4) pos.face = dir.angle();
    g.emit(.{ .release = .{ .src = e, .slot = 2, .p = pos.p, .dir = dir.angle(), .a = a } });
    return true;
}

fn castR(g: *Game, e: Entity, h: *comp.Hero) bool {
    if (!abilities.ready(h, 3)) return false;
    const b = g.w.get(e, .buffs).?;
    if (b.has(.stun)) return false;
    const a = &data.hero(.aatrox).abilities[3];
    const st = g.w.get(e, .stats).?.*;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    u.reveal = 1.2;
    h.recall = 0;
    h.cd[3] = a.cooldown(h.rank[3], st);
    h.cd_max[3] = h.cd[3];
    activateR(g, e, h, a, std.math.clamp(h.rank[3], 1, 3), false, st);
    g.emit(.{ .release = .{ .src = e, .slot = 3, .p = pos.p, .dir = pos.face, .a = a } });
    return true;
}

fn activateR(g: *Game, e: Entity, h: *comp.Hero, a: *const Ability, rank: u8, is_override: bool, st: data.Stats) void {
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const r = std.math.clamp(rank, 1, 3);
    if (is_override) {
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .stats, .stats = .{ .ad = st.ad * data.aatrox.r_ad[r - 1] }, .time = data.aatrox.r_dur });
            b.add(.{ .kind = .ms, .value = data.aatrox.r_ms[r - 1], .time = data.aatrox.r_dur, .dur = data.aatrox.r_dur });
        }
    } else {
        const k = &h.kit.aatrox;
        k.ult_rank = r;
        k.ult_t = data.aatrox.r_dur;
        k.ult_ms_t = data.aatrox.r_dur;
    }

    // Fear nearby minions & wild monsters and scatter them slightly outward.
    const targets = effect.queryCircle(g, e, u.team, pos.p, a.radius, .{});
    for (targets.slice()) |te| {
        if (g.w.get(te, .unit).?.kind == .hero) continue;
        _ = effect.applyCc(g, e, te, .fear, data.aatrox.r_fear_dur, 0);
        effect.displaceUnit(g, te, pos.p, 110);
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .aatrox_ult, .p = pos.p } });
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .aatrox_q => castQ(ctx.g, ctx.e, ctx.spell.def),
        .aatrox_r => activateR(ctx.g, ctx.e, ctx.h, ctx.spell.def, ctx.spell.rank, ctx.spell.is_override, ctx.stats),
        else => {},
    }
}

pub fn castQ(g: *Game, e: Entity, a: *const Ability) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.aatrox;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const rank = h.rank[0];
    const stage = k.q_stage;

    const dir_angle = k.q_dir;
    pos.face = dir_angle;
    const dir = Vec2.fromAngle(dir_angle);
    const side = Vec2.init(-dir.y, dir.x);
    const rk: f32 = @floatFromInt(rank -| 1);
    const base_dmg = (a.dmg + a.dmg_per * rk + (a.ad + 0.075 * rk) * st.ad) * (1.0 + 0.25 * @as(f32, @floatFromInt(stage)));
    const minion_mult = effect.levelLerp(h.level, 0.55, 0.70);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!g.targetable(r.e, u.team) or tu.kind.structure()) continue;
        const tp = r.get(.pos).p;
        const hit = switch (stage) {
            0 => hitQ1(pos.p, dir, side, tp, tu.radius),
            1 => hitQ2(pos.p, dir, side, tp, tu.radius),
            else => hitQ3(pos.p.add(dir.mul(200)), tp, tu.radius),
        };
        if (!hit.in) continue;
        var dmg = base_dmg;
        if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) dmg *= minion_mult;
        if (tu.kind.wild()) dmg += data.aatrox.q_wild_bonus;
        if (hit.sweet) {
            dmg *= 1.0 + data.aatrox.q_sweet_bonus;
            if (g.w.get(r.e, .buffs)) |tb| tb.add(.{ .kind = .stun, .time = data.aatrox.q_knockup });
            if (tu.kind == .hero or isBigWild(tu.kind)) {
                k.passive_cd = @max(0, k.passive_cd - (data.aatrox.passive_sweet_reduce - data.aatrox.passive_reduce));
            }
        }
        g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = .aatrox_q });
    }

    g.emit(.{ .kit = .{ .src = e, .tag = .aatrox_q, .p = pos.p, .to = dir, .seg = stage } });
    if (stage < 2) {
        k.q_stage = stage + 1;
        k.q_win = data.aatrox.q_window;
        h.cd[0] = data.aatrox.q_recast_lock;
        h.cd_max[0] = data.aatrox.q_recast_lock;
    } else {
        k.q_stage = 0;
        k.q_win = 0;
        h.cd[0] = k.q_full_cd;
        h.cd_max[0] = k.q_full_cd;
    }
}

const QHit = struct { in: bool, sweet: bool };

fn hitQ1(p: Vec2, dir: Vec2, side: Vec2, tp: Vec2, rad: f32) QHit {
    const rel = tp.sub(p);
    const fwd = rel.dot(dir);
    const lat = @abs(rel.dot(side));
    const in = fwd >= -rad and fwd <= data.aatrox.q_len + rad and lat <= data.aatrox.q_width * 0.5 + rad;
    const sweet = in and fwd >= 425.0 - rad * 0.4;
    return .{ .in = in, .sweet = sweet };
}

fn hitQ2(p: Vec2, dir: Vec2, side: Vec2, tp: Vec2, rad: f32) QHit {
    const rel = tp.sub(p);
    const fwd = rel.dot(dir);
    if (fwd < 20.0 - rad or fwd > 500.0 + rad) return .{ .in = false, .sweet = false };
    const t = std.math.clamp((fwd - 20.0) / 480.0, 0, 1);
    const half_w = 100.0 + 160.0 * t;
    const lat = @abs(rel.dot(side));
    const in = lat <= half_w + rad;
    const sweet = in and fwd >= 340.0 - rad * 0.4;
    return .{ .in = in, .sweet = sweet };
}

fn hitQ3(center: Vec2, tp: Vec2, rad: f32) QHit {
    const d = tp.dist(center);
    const in = d <= 300.0 + rad;
    const sweet = in and d <= 140.0 + rad * 0.5;
    return .{ .in = in, .sweet = sweet };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .aatrox) return;
    const k = &h.kit.aatrox;
    if (k.passive_cd > 0) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    const thp = g.w.get(target, .health) orelse return;
    const pct = effect.levelLerp(h.level, data.aatrox.passive_hp_min, data.aatrox.passive_hp_max);
    var bonus = thp.max * pct;
    if (tu.kind.wild()) {
        const cap = effect.levelLerp(h.level, data.aatrox.passive_wild_cap_min, data.aatrox.passive_wild_cap_max);
        bonus = @min(bonus, cap);
    }
    const st = g.w.get(e, .stats).?.*;
    const dst_st = (g.w.get(target, .stats) orelse return).*;
    const dealt_est = combat.mitigate(bonus, .magic, st, dst_st);
    const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
    _ = effect.healUnit(g, e, e, dealt_est * (if (is_minion) @as(f32, 0.25) else 1.0));
    k.passive_cd = passiveCooldown(h.level);
    g.hit(.{ .src = e, .dst = target, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .aatrox_q });
}

pub fn onDamageDealt(g: *Game, src: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (h.kind != .aatrox or flags.proc) return;
    const k = &h.kit.aatrox;
    if (tu.kind == .hero or isBigWild(tu.kind)) {
        k.passive_cd = @max(0, k.passive_cd - data.aatrox.passive_reduce);
    }
    if (tu.kind == .hero and h.rank[2] > 0) {
        const st = g.w.get(src, .stats).?.*;
        const d = data.hero(.aatrox);
        const base_hp = d.base.hp + d.per.hp * @as(f32, @floatFromInt(h.level -| 1));
        const bonus_hp = @max(0, st.hp - base_hp);
        const vamp = data.aatrox.e_vamp_base + data.aatrox.e_vamp_per_100hp * (bonus_hp / 100.0);
        _ = effect.healUnit(g, src, src, dealt * vamp);
    }
}

pub fn onWStrike(g: *Game, src: Entity, dst: Entity, dmg: f32) f32 {
    const h = g.w.get(src, .hero) orelse return dmg;
    if (h.kind != .aatrox) return dmg;
    const tu = g.w.get(dst, .unit) orelse return dmg;
    const rank = h.rank[1];
    if (g.w.get(dst, .buffs)) |b| {
        const slow = 0.25 + 0.025 * @as(f32, @floatFromInt(rank -| 1));
        b.add(.{ .kind = .slow, .value = slow, .time = 1.0 });
    }
    if (tu.kind == .hero or isBigWild(tu.kind)) {
        const dp = g.w.get(dst, .pos).?.p;
        const sp = g.w.get(src, .pos).?.p;
        const tdir = if (dp.dist(sp) > 0.1) dp.sub(sp).norm().angle() else g.w.get(src, .pos).?.face;
        tu.reveal = @max(tu.reveal, data.aatrox.w_tether_t);
        h.kit.aatrox.tether_dst = dst;
        h.kit.aatrox.tether_p = dp;
        h.kit.aatrox.tether_dir = tdir;
        h.kit.aatrox.tether_t = data.aatrox.w_tether_t;
        h.kit.aatrox.tether_dmg = dmg;
        g.emit(.{ .kit = .{ .src = src, .tag = .aatrox_tether, .p = dp, .to = Vec2.fromAngle(tdir) } });
    }
    return if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) dmg * 2.0 else dmg;
}

pub fn onHeroTakedown(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .aatrox) return;
    const k = &h.kit.aatrox;
    if (k.ult_t > 0) {
        k.ult_t = @min(data.aatrox.r_dur, k.ult_t + data.aatrox.r_extend);
        k.ult_ms_t = data.aatrox.r_dur;
    }
}
