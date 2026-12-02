//! 砺 (Grit): 渗裂五层流血与沸势、Q 旋斧内外圈回血、W 沉劈返蓝减冷、E 拽斧拉扯、R 断坯真伤重施。
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const kits = @import("kits.zig");

const Game = game.Game;
const Entity = types.Entity;
const Vec2 = math.Vec2;
const Ability = data.Ability;
const dt = types.dt;
const tune = data.grit;

pub const Bleed = struct {
    dst: Entity = .none,
    stacks: u8 = 0,
    t: f32 = 0,
    tick_t: f32 = 0,
};

pub const State = struct {
    bleeds: [8]Bleed = @splat(.{}),
    wrath_t: f32 = 0,
    w_ready: bool = false,
    w_t: f32 = 0,
    w_last_dst: Entity = .none,
    w_kill_t: f32 = 0,
    r_win: f32 = 0,
    r_full_cd: f32 = 0,
    r_last_dst: Entity = .none,
    r_kill_t: f32 = 0,
};

pub fn extraRange(h: *const comp.Hero) f32 {
    return if (h.kind == .grit and h.kit.grit.w_ready) 125.0 else 0;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot == 3) {
        if (h.kit.grit.r_win > 0 or h.rank[3] >= 3) return 0;
    }
    return data.hero(.grit).abilities[slot].mana;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .grit) return;
    if (h.rank[2] > 0) {
        const ri = std.math.clamp(h.rank[2], 1, 5) - 1;
        s.armor_pen = @min(0.95, s.armor_pen + tune.e_pen[ri]);
    }
    if (h.kit.grit.wrath_t > 0) s.ad *= 1.0 + tune.wrath_ad_pct;
}

pub fn bleedStacks(k: *const State, dst: Entity) u8 {
    for (k.bleeds) |b| if (b.dst.eql(dst) and b.t > 0) return b.stacks;
    return 0;
}

pub fn applyBleed(g: *Game, e: Entity, h: *comp.Hero, dst: Entity) void {
    if (h.kind != .grit) return;
    const tu = g.aliveUnit(dst) orelse return;
    if (tu.kind.structure()) return;
    const k = &h.kit.grit;
    const add_n: u8 = if (k.wrath_t > 0 and tu.kind == .hero) tune.bleed_cap else 1;
    var empty: ?usize = null;
    for (&k.bleeds, 0..) |*b, i| {
        if (b.dst.eql(dst) and b.t > 0) {
            b.stacks = @min(tune.bleed_cap, b.stacks + add_n);
            b.t = tune.bleed_dur;
            if (tu.kind == .hero and b.stacks >= tune.bleed_cap) k.wrath_t = tune.wrath_dur;
            return;
        }
        if ((b.dst.isNone() or b.t <= 0) and empty == null) empty = i;
    }
    if (empty) |idx| {
        k.bleeds[idx] = .{ .dst = dst, .stacks = add_n, .t = tune.bleed_dur, .tick_t = 0.5 };
        if (tu.kind == .hero and add_n >= tune.bleed_cap) k.wrath_t = tune.wrath_dur;
        _ = e;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.grit;
    if (k.wrath_t > 0) k.wrath_t = @max(0, k.wrath_t - dt);
    if (k.w_kill_t > 0) k.w_kill_t = @max(0, k.w_kill_t - dt);
    if (k.r_kill_t > 0) k.r_kill_t = @max(0, k.r_kill_t - dt);
    if (k.w_t > 0) {
        k.w_t -= dt;
        if (k.w_t <= 0) {
            k.w_t = 0;
            k.w_ready = false;
        }
    }
    if (k.r_win > 0) {
        k.r_win -= dt;
        if (k.r_win <= 0) {
            k.r_win = 0;
            h.cd[3] = k.r_full_cd;
            h.cd_max[3] = k.r_full_cd;
        }
    }
    for (&k.bleeds) |*b| {
        if (b.t <= 0 or b.dst.isNone()) continue;
        if (g.aliveUnit(b.dst) == null) {
            b.* = .{};
            continue;
        }
        b.t -= dt;
        b.tick_t -= dt;
        if (b.tick_t <= 0) {
            b.tick_t += 0.5;
            const dmg = @as(f32, @floatFromInt(b.stacks)) * tune.bleed_dps * 0.5;
            g.hit(.{ .src = e, .dst = b.dst, .amount = dmg, .dtype = .physical, .flags = .{ .proc = true } });
        }
        if (b.t <= 0) b.* = .{};
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kits.BasicAttackMod {
    const k = &h.kit.grit;
    if (!k.w_ready) return .{};
    k.w_ready = false;
    k.w_t = 0;
    k.w_last_dst = target;
    k.w_kill_t = 0.25;
    const st = g.w.get(e, .stats).?.*;
    const ri = std.math.clamp(h.rank[1], 1, 5) - 1;
    if (g.w.get(target, .buffs)) |tb| tb.add(.{ .kind = .slow, .value = 0.50, .time = 1.0 });
    return .{ .bonus = st.ad * tune.w_ad_bonus[ri], .hit_style = .grit_w };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .grit) return;
    applyBleed(g, e, h, target);
}

pub fn onKill(g: *Game, e: Entity, h: *comp.Hero, victim: Entity) void {
    if (h.kind != .grit) return;
    const k = &h.kit.grit;
    if (k.w_kill_t > 0 and k.w_last_dst.eql(victim)) {
        k.w_kill_t = 0;
        const a = &data.hero(.grit).abilities[1];
        const max_mp = g.w.get(e, .stats).?.mp;
        h.mp = @min(h.mp + a.mana, max_mp);
        h.cd[1] *= 0.5;
    }
    if (k.r_kill_t > 0 and k.r_last_dst.eql(victim)) {
        k.r_kill_t = 0;
        if (h.rank[3] >= 3) {
            k.r_win = 0;
            h.cd[3] = 0;
        } else {
            k.r_win = tune.r_recast_win;
            h.cd[3] = 0.25;
            h.cd_max[3] = 0.25;
        }
        g.emit(.{ .kit = .{ .src = e, .tag = .grit_r, .p = g.w.get(e, .pos).?.p, .seg = 1 } });
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot == 3 and abilities.ready(h, 3) and h.kit.grit.r_win <= 0) {
        h.kit.grit.r_full_cd = data.hero(.grit).abilities[3].cooldown(h.rank[3], g.w.get(e, .stats).?.*);
    }
    return false;
}

pub fn special(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    switch (a.style) {
        .grit_q => castQ(g, e, a, dmg),
        .grit_w => {
            const h = g.w.get(e, .hero).?;
            h.kit.grit.w_ready = true;
            h.kit.grit.w_t = 4.0;
            g.w.get(e, .attack).?.cd = 0;
        },
        .grit_e => castE(g, e, a, cursor),
        .grit_r => castR(g, e, a, dmg, cursor),
        else => {},
    }
}

fn castQ(g: *Game, e: Entity, a: *const Ability, dmg: f32) void {
    const h = g.w.get(e, .hero).?;
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var hero_hits: u8 = 0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        const d = r.get(.pos).p.dist(pos);
        if (d > a.radius + tu.radius) continue;
        if (d <= tune.q_inner_r) {
            g.hit(.{ .src = e, .dst = r.e, .amount = dmg * 0.5, .dtype = .physical, .flags = .{ .ability = true }, .style = .grit_q });
        } else {
            g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .grit_q });
            applyBleed(g, e, h, r.e);
            if (tu.kind == .hero and hero_hits < 3) hero_hits += 1;
        }
    }
    if (hero_hits > 0) {
        const hp = g.w.get(e, .health).?;
        const missing = @max(0, hp.max - hp.hp);
        const heal_v = missing * tune.q_heal_pct * @as(f32, @floatFromInt(hero_hits));
        hp.hp = @min(hp.max, hp.hp + heal_v);
        g.emit(.{ .heal = .{ .p = pos, .amount = heal_v } });
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .grit_q, .p = pos } });
}

fn castE(g: *Game, e: Entity, a: *const Ability, cursor: Vec2) void {
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = cursor.sub(pos.p).norm();
    pos.face = dir.angle();
    const pull_spot = pos.p.add(dir.mul(105.0));

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team)) continue;
        const d = r.get(.pos).p.sub(pos.p);
        if (d.len() > a.range + tu.radius) continue;
        if (d.len() > 80 and @abs(math.lerpAngle(0, d.angle() - pos.face, 1)) > a.radius) continue;
        if (g.w.get(r.e, .hero)) |th| th.cast = .{};
        kits.displace(g, r.e, pull_spot, -r.get(.pos).p.dist(pull_spot));
        if (g.w.get(r.e, .buffs)) |tb| {
            tb.add(.{ .kind = .stun, .time = a.cc_dur });
            tb.add(.{ .kind = .slow, .value = 0.40, .time = 1.0 });
        }
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .grit_e, .p = pos.p, .to = dir } });
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = a.range, .a = a, .src = e } });
}

fn castR(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.grit;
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
        if (k.r_win <= 0) {
            h.cd[3] = 0;
            h.mp += manaCost(h, 3);
        }
        return;
    }
    if (g.w.get(best, .hero)) |th| th.cast = .{};
    const stacks = bleedStacks(k, best);
    const total = dmg * (1.0 + tune.r_per_stack * @as(f32, @floatFromInt(stacks)));
    k.r_last_dst = best;
    k.r_kill_t = 0.25;
    if (k.r_win > 0) {
        k.r_win = 0;
        h.cd[3] = k.r_full_cd;
        h.cd_max[3] = k.r_full_cd;
    }
    g.hit(.{ .src = e, .dst = best, .amount = total, .dtype = .true_damage, .flags = .{ .ability = true }, .style = .grit_r });
    g.emit(.{ .kit = .{ .src = e, .tag = .grit_r, .p = pos, .to = g.w.get(best, .pos).?.p } });
}
