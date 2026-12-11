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
const tune = data.irelia;

pub const State = struct {
    stacks: u8 = 0,
    stack_t: f32 = 0,
    w_t: f32 = 0,
    w_dir: f32 = 0,
    w_rank: u8 = 1,
    e1_p: Vec2 = .{},
    e1_t: f32 = 0,
    e1_rank: u8 = 1,
    e2_p: Vec2 = .{},
    e_snap_t: f32 = 0,
    e_snap_dmg: f32 = 0,
    e_snap_rank: u8 = 1,
    mark_dst: [4]Entity = @splat(.none),
    mark_t: [4]f32 = @splat(0),
    cage_p: Vec2 = .{},
    cage_t: f32 = 0,
    cage_rank: u8 = 1,
    cage_tick: f32 = 0,
};

fn tierIdx(level: u8) usize {
    return if (level >= 16) 3 else if (level >= 11) 2 else if (level >= 6) 1 else 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .irelia) return;
    const k = &h.kit.irelia;
    if (k.stacks == 0) return;
    const per = ([4]f32{ 0.08, 0.12, 0.16, 0.20 })[tierIdx(h.level)];
    s.as_pct += per * @as(f32, @floatFromInt(k.stacks));
    if (k.stacks >= tune.stack_cap) s.ms *= 1.08;
}

pub fn addStack(h: *comp.Hero) void {
    if (h.kind != .irelia) return;
    const k = &h.kit.irelia;
    k.stacks = @min(tune.stack_cap, k.stacks + 1);
    k.stack_t = tune.stack_dur;
}

pub fn modifyBasicAttack(h: *const comp.Hero) kits.BasicAttackMod {
    const k = &h.kit.irelia;
    if (k.stacks < tune.stack_cap) return .{};
    const on_hit = ([4]f32{ 30.0, 50.0, 70.0, 90.0 })[tierIdx(h.level)];
    return .{ .magic_bonus = on_hit };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .irelia) return;
    if (h.kit.irelia.stacks > 0) {
        const tu = g.w.get(target, .unit) orelse return;
        if (tu.kind == .hero) h.kit.irelia.stack_t = tune.stack_dur;
    }
}

pub fn markTarget(k: *State, dst: Entity) void {
    var empty: ?usize = null;
    for (&k.mark_dst, &k.mark_t, 0..) |*md, *mt, i| {
        if (md.eql(dst)) {
            mt.* = tune.mark_dur;
            return;
        }
        if ((md.isNone() or mt.* <= 0) and empty == null) empty = i;
    }
    if (empty) |idx| {
        k.mark_dst[idx] = dst;
        k.mark_t[idx] = tune.mark_dur;
    }
}

pub fn consumeMark(k: *State, dst: Entity) bool {
    for (&k.mark_dst, &k.mark_t) |*md, *mt| {
        if (md.eql(dst) and mt.* > 0) {
            md.* = .none;
            mt.* = 0;
            return true;
        }
    }
    return false;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    if (slot == 2) return h.kit.irelia.e_snap_t <= 0;
    if (slot == 0) {
        const pos = g.w.get(e, .pos).?.p;
        const u = g.w.get(e, .unit).?;
        const range = data.hero(.irelia).abilities[0].range;
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.aimable(r.e, u.team) or kits.realmIsolated(g, e, r.e)) continue;
            if (r.get(.pos).p.dist(pos) <= range + tu.radius) return true;
        }
        return false;
    }
    return true;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 0) return 20.0 + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1));
    if (slot == 1) {
        if (h.kit.irelia.w_t > 0) return 0;
        return 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1));
    }
    if (slot == 2 and h.kit.irelia.e1_t > 0) return 0;
    return data.hero(.irelia).abilities[slot].mana;
}

pub fn damageMult(h: *const comp.Hero, dtype: data.DamageType) f32 {
    if (h.kind != .irelia or h.kit.irelia.w_t <= 0) return 1.0;
    if (dtype == .true_damage) return 1.0;
    const rk = std.math.clamp(h.kit.irelia.w_rank, 1, 5) - 1;
    return 1.0 - tune.w_reduce[rk];
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.irelia;
    if (k.stack_t > 0) {
        k.stack_t -= dt;
        if (k.stack_t <= 0) {
            k.stack_t = 0;
            k.stacks = 0;
        }
    }
    for (&k.mark_dst, &k.mark_t) |*md, *mt| {
        if (mt.* > 0) {
            mt.* -= dt;
            if (mt.* <= 0) md.* = .none;
        }
    }
    if (k.w_t > 0) {
        k.w_t -= dt;
        if (k.w_t <= 0) {
            k.w_t = 0;
            releaseW(g, e, h, 1.0);
        }
    }
    if (k.e1_t > 0) {
        k.e1_t -= dt;
        if (k.e1_t <= 0) {
            k.e1_t = 0;
            const a = &data.hero(.irelia).abilities[2];
            const st = g.w.get(e, .stats).?.*;
            h.cd[2] = a.cooldown(k.e1_rank, st);
            h.cd_max[2] = h.cd[2];
        }
    }
    if (k.e_snap_t > 0) {
        k.e_snap_t -= dt;
        if (k.e_snap_t <= 0) {
            k.e_snap_t = 0;
            snapE(g, e, h);
        }
    }
    if (k.cage_t > 0) {
        k.cage_t -= dt;
        k.cage_tick -= dt;
        if (k.cage_tick <= 0) {
            k.cage_tick += 0.5;
            const team = g.w.get(e, .unit).?.team;
            const st = g.w.get(e, .stats).?.*;
            const ri = std.math.clamp(k.cage_rank, 1, 3) - 1;
            const zone_dmg = (tune.cage_dmg[ri] + 0.50 * st.ap) * 0.5;
            const hits = effect.queryCircle(g, e, team, k.cage_p, tune.cage_r, .{});
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = zone_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .irelia_r });
                _ = effect.applyCc(g, e, dst, .slow, tune.cage_slow_dur[ri], tune.cage_slow[ri]);
            }
        }
        if (k.cage_t <= 0) k.cage_t = 0;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const k = &h.kit.irelia;
    if (slot == 1 and k.w_t > 0) {
        const held = tune.w_max_hold - k.w_t;
        if (held < tune.w_min_hold) return true;
        k.w_dir = cursor.sub(g.w.get(e, .pos).?.p).norm().angle();
        k.w_t = 0;
        releaseW(g, e, h, std.math.clamp(held / 1.0, 0, 1));
        return true;
    }
    return false;
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .irelia_q => castQ(ctx),
        .irelia_w => beginW(ctx),
        .irelia_e => castE(ctx),
        else => {},
    }
}

fn castQ(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const k = &h.kit.irelia;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = ctx.stats;
    const m = g.w.get(e, .mover).?;

    const candidates = effect.queryCircle(g, e, u.team, pos.p, a.range, .{});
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
        h.cd[0] = 0;
        h.mp += manaCost(h, 0);
        return;
    }
    const tp = g.w.get(best, .pos).?.p;
    const tu = g.w.get(best, .unit).?;
    const end = g.nav.snap(tp);
    if (end.dist(pos.p) > 20) movement.dashTo(m, pos.p, end, 1900, 255);
    pos.face = tp.sub(pos.p).norm().angle();

    var final_dmg = ctx.dmg;
    if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) final_dmg *= 0.60;
    const thp = g.w.get(best, .health).?;
    const killed = thp.hp <= combatMitigateApprox(final_dmg, tu.kind, g.w.get(best, .stats).?.*, st);
    const marked = consumeMark(k, best);
    g.hit(.{ .src = e, .dst = best, .amount = final_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .irelia_q });
    addStack(h);

    _ = effect.healUnit(g, e, e, 15.0 + 0.20 * st.ap);

    if (killed or marked) h.cd[0] = 0;
}

fn combatMitigateApprox(amt: f32, uk: data.UnitKind, dst: data.Stats, src: data.Stats) f32 {
    _ = uk;
    const arm = @max(0, dst.armor * (1 - src.armor_pen) - src.lethality);
    return amt * 100.0 / (100.0 + arm);
}

fn beginW(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const k = &h.kit.irelia;
    const pos = g.w.get(e, .pos).?;
    k.w_dir = ctx.cursor.sub(pos.p).norm().angle();
    pos.face = k.w_dir;
    k.w_t = tune.w_max_hold;
    k.w_rank = std.math.clamp(ctx.spell.rank, 1, 5);
    h.cd[1] = tune.w_min_hold;
    h.cd_max[1] = tune.w_min_hold;
    h.cast_lock = tune.w_max_hold;
    movement.stop(g.w.get(e, .mover).?);
}

fn releaseW(g: *Game, e: Entity, h: *comp.Hero, frac: f32) void {
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const a = &data.hero(.irelia).abilities[1];
    h.cast_lock = a.recover;
    h.cd[1] = a.cooldown(h.kit.irelia.w_rank, st);
    h.cd_max[1] = h.cd[1];

    const dir = Vec2.fromAngle(h.kit.irelia.w_dir);
    const start = pos.p;
    const end = start.add(dir.mul(a.range));
    const dmg = a.damage(h.kit.irelia.w_rank, st) * (1.0 + frac);
    const hits = effect.queryRect(g, e, u.team, start, h.kit.irelia.w_dir, a.range, 120.0, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .irelia_w });
    }
    if (hits.len > 0) addStack(h);
    g.emit(.{ .release = .{ .src = e, .slot = 1, .p = start, .dir = h.kit.irelia.w_dir, .a = a } });
    g.emit(.{ .kit = .{ .src = e, .tag = .irelia_w, .p = start, .to = end, .seg = @intFromFloat(std.math.clamp(frac * 100.0, 0, 100)) } });
}

fn castE(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const k = &h.kit.irelia;
    const pos = g.w.get(e, .pos).?.p;
    const st = ctx.stats;
    const d = ctx.cursor.sub(pos);
    const pt = if (d.len() > a.range) pos.add(d.norm().mul(a.range)) else ctx.cursor;

    if (k.e1_t <= 0) {
        k.e1_p = pt;
        k.e1_t = tune.e_win;
        k.e1_rank = std.math.clamp(ctx.spell.rank, 1, 5);
        h.cd[2] = 0.15;
        h.cd_max[2] = 0.15;
        g.emit(.{ .kit = .{ .src = e, .tag = .irelia_e, .p = pt, .seg = 0 } });
        return;
    }

    const p1 = k.e1_p;
    const p2 = pt;
    k.e1_t = 0;
    k.e2_p = p2;
    k.e_snap_rank = std.math.clamp(k.e1_rank, 1, 5);
    k.e_snap_dmg = a.damage(k.e_snap_rank, st);
    k.e_snap_t = tune.e_snap_delay;
    h.cd[2] = a.cooldown(k.e_snap_rank, st);
    h.cd_max[2] = h.cd[2];
    g.emit(.{ .kit = .{ .src = e, .tag = .irelia_e, .p = p2, .to = p1, .seg = 1 } });
}

fn snapE(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.irelia;
    const u = g.w.get(e, .unit) orelse return;
    const a = &data.hero(.irelia).abilities[2];
    const p1 = k.e1_p;
    const p2 = k.e2_p;
    const ri = std.math.clamp(k.e_snap_rank, 1, 5) - 1;
    const stun_dur = tune.e_stun[ri];

    const seg_d = p2.sub(p1);
    const seg_len = seg_d.len();
    const seg_ang = if (seg_len > 1e-5) seg_d.angle() else 0;
    const hits = effect.queryRect(g, e, u.team, p1, seg_ang, seg_len, a.radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = k.e_snap_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .irelia_e });
        _ = effect.applyCc(g, e, dst, .stun, stun_dur, 1);
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero or kits.aatrox.isBigWild(tu.kind)) markTarget(k, dst);
        }
    }
    if (hits.len > 0) addStack(h);
    g.emit(.{ .kit = .{ .src = e, .tag = .irelia_e, .p = p1, .to = p2, .seg = 2 } });
}

pub fn onRStrike(g: *Game, src: Entity, dst: Entity, dmg: f32) void {
    const h = g.w.get(src, .hero) orelse return;
    const tu = g.w.get(dst, .unit) orelse return;
    g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .irelia_r });
    if (h.kind == .irelia) {
        const k = &h.kit.irelia;
        addStack(h);
        if (tu.kind == .hero or kits.aatrox.isBigWild(tu.kind)) markTarget(k, dst);
        if (tu.kind == .hero and k.cage_t <= 0) {
            const rk = std.math.clamp(h.rank[3], 1, 3);
            k.cage_rank = rk;
            k.cage_p = g.w.get(dst, .pos).?.p;
            k.cage_t = tune.cage_dur[rk - 1];
            k.cage_tick = 0.01;
            g.emit(.{ .kit = .{ .src = src, .tag = .irelia_cage, .p = k.cage_p } });
        }
    } else if (tu.kind == .hero) {
        const has_zone = for (g.fields.list) |f| {
            if (f.kind == .ground_zone and f.owner.eql(src) and f.left > 0) break true;
        } else false;
        if (!has_zone) {
            const su = g.w.get(src, .unit) orelse return;
            const st = g.w.get(src, .stats).?.*;
            const ov_rank = if (h.spell.overrides[3].active and h.spell.overrides[3].origin_hero == .irelia)
                h.spell.overrides[3].rank
            else
                @max(1, h.rank[3]);
            const rk = std.math.clamp(ov_rank, 1, 3);
            const ri = rk - 1;
            const zp = g.w.get(dst, .pos).?.p;
            const zone_dmg = (tune.cage_dmg[ri] + 0.50 * st.ap) * 0.5;
            _ = g.fields.spawnGroundZone(src, su.team, zp, tune.cage_r, tune.cage_dur[ri], 0.5, zone_dmg, .magic);
            const hits = effect.queryCircle(g, src, su.team, zp, tune.cage_r, .{});
            for (hits.slice()) |zdst| {
                _ = effect.applyCc(g, src, zdst, .slow, tune.cage_slow_dur[ri], tune.cage_slow[ri]);
            }
            g.emit(.{ .kit = .{ .src = src, .tag = .irelia_cage, .p = zp } });
        }
    }
}
