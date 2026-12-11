const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const effect = @import("effect.zig");
const kit_api = @import("kit_api.zig");
const kits = @import("kits.zig");

const Game = game.Game;
const Entity = types.Entity;
const Vec2 = math.Vec2;
const Ability = data.Ability;
const dt = types.dt;
const tune = data.mordekaiser;

const w_shield_tag: f32 = 8102.0;

pub const State = struct {
    stacks: u8 = 0,
    stack_t: f32 = 0,
    aura_t: f32 = 0,
    aura_tick: f32 = 0,
    pool: f32 = 0,
    pool_hold_t: f32 = 0,
    w_shield_t: f32 = 0,
    w_shield_val: f32 = 0,
    w_rank: u8 = 1,
    realm_t: f32 = 0,
    realm_dst: Entity = .none,
    realm_center: Vec2 = .{},
    steal_dst: Entity = .none,
    steal_stats: data.Stats = .{},
    echo_t: f32 = 0,
    echo_tick: f32 = 0,
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kind != .mordekaiser) return;
    const k = &h.kit.mordekaiser;
    if (h.rank[2] > 0) {
        const ri = std.math.clamp(h.rank[2], 1, 5) - 1;
        s.magic_pen = @min(0.95, s.magic_pen + tune.e_pen[ri]);
    }
    if (k.aura_t > 0) s.ms *= 1.0 + tune.aura_ms;
    s.addScaled(k.steal_stats, 1);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *const comp.Hero) kits.BasicAttackMod {
    if (h.kit.mordekaiser.aura_t <= 0) return .{};
    const st = g.w.get(e, .stats).?.*;
    return .{ .magic_bonus = 0.40 * st.ap };
}

fn addStack(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.mordekaiser;
    if (k.aura_t > 0) {
        k.aura_t = tune.stack_dur;
        return;
    }
    k.stacks = @min(tune.stack_cap, k.stacks + 1);
    k.stack_t = tune.stack_dur;
    if (k.stacks >= tune.stack_cap) {
        k.stacks = 0;
        k.stack_t = 0;
        k.aura_t = tune.stack_dur;
        k.aura_tick = 0.01;
        g.emit(.{ .kit = .{ .src = e, .tag = .mordekaiser_aura, .p = g.w.get(e, .pos).?.p } });
    }
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kind != .mordekaiser) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind == .hero or kits.aatrox.isBigWild(tu.kind)) addStack(g, e, h);
}

fn storePool(h: *comp.Hero, max_hp: f32, amount: f32) void {
    const k = &h.kit.mordekaiser;
    if (k.w_shield_t > 0 or amount <= 0 or max_hp <= 0) return;
    k.pool_hold_t = tune.pool_decay_delay;
    k.pool = @min(max_hp * tune.pool_max_pct, k.pool + amount);
}

fn syncShield(b: *const comp.Buffs, hp: *comp.Health) void {
    var total: f32 = 0;
    for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
        total += x.value;
    };
    hp.shield = total;
}

pub fn onHurt(h: *comp.Hero, max_hp: f32, dealt: f32, src: ?*const comp.Unit) void {
    if (h.kind != .mordekaiser or dealt <= 0) return;
    var ratio = tune.pool_pct;
    if (src) |su| if (su.kind == .melee or su.kind == .ranged or su.kind == .siege or su.kind == .summon) {
        ratio *= tune.pool_non_hero_scale;
    };
    storePool(h, max_hp, dealt * ratio);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dst;
    _ = flags;
    if (h.kind != .mordekaiser or dealt <= 0) return;
    if (tu.kind.structure()) return;
    const hp = g.w.get(src, .health) orelse return;
    const scale: f32 = if (tu.kind == .hero) 1.0 else tune.pool_non_hero_scale;
    storePool(h, hp.max, dealt * tune.pool_dealt_pct * scale);
}

pub fn onKill(g: *Game, e: Entity, h: *comp.Hero, victim: Entity) void {
    if (h.kind != .mordekaiser) return;
    const k = &h.kit.mordekaiser;
    if (k.realm_t > 0 and k.realm_dst.eql(victim)) {
        k.realm_t = 0;
        k.realm_dst = .none;
        const vst = g.w.get(victim, .stats).?.*;
        k.steal_dst = victim;
        k.steal_stats = .{
            .hp = vst.hp * tune.r_steal,
            .ad = vst.ad * tune.r_steal,
            .ap = vst.ap * tune.r_steal,
            .armor = vst.armor * tune.r_steal,
            .mr = vst.mr * tune.r_steal,
            .as_pct = vst.as_pct * tune.r_steal,
        };
        k.echo_t = tune.r_dur;
        k.echo_tick = 0.01;
        _ = e;
    }
}

pub fn realmIsolated(g: *Game, a: Entity, b: Entity) bool {
    var q = g.w.query(&.{ .hero, .unit });
    while (q.next()) |r| {
        const sh = r.get(.hero);
        if (sh.kind != .mordekaiser or !r.get(.unit).alive) continue;
        const k = &sh.kit.mordekaiser;
        if (k.realm_t <= 0) continue;
        const a_in = a.eql(r.e) or a.eql(k.realm_dst);
        const b_in = b.eql(r.e) or b.eql(k.realm_dst);
        if (a_in != b_in) return true;
    }
    return false;
}

pub fn clampPos(g: *Game, e: Entity, p: Vec2) Vec2 {
    var q = g.w.query(&.{ .hero, .unit });
    while (q.next()) |r| {
        const sh = r.get(.hero);
        if (sh.kind != .mordekaiser or !r.get(.unit).alive) continue;
        const k = &sh.kit.mordekaiser;
        if (k.realm_t > 0 and (e.eql(r.e) or e.eql(k.realm_dst))) {
            const d = p.sub(k.realm_center);
            if (d.len() > tune.r_r) return g.nav.snap(k.realm_center.add(d.norm().mul(tune.r_r - 20.0)));
        }
    }
    return p;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const k = &h.kit.mordekaiser;
    const hp = g.w.get(e, .health).?;
    if (k.stack_t > 0) {
        k.stack_t -= dt;
        if (k.stack_t <= 0) {
            k.stack_t = 0;
            k.stacks = 0;
        }
    }
    if (k.aura_t > 0) {
        k.aura_t -= dt;
        k.aura_tick -= dt;
        if (k.aura_tick <= 0) {
            k.aura_tick += 0.5;
            const team = g.w.get(e, .unit).?.team;
            const pos = g.w.get(e, .pos).?.p;
            const st = g.w.get(e, .stats).?.*;
            const dmg = (5.0 + 0.30 * st.ap) * 0.5;
            const hits = effect.queryCircle(g, e, team, pos, tune.aura_r, .{});
            for (hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .proc = true } });
            }
        }
        if (k.aura_t <= 0) k.aura_t = 0;
    }

    const cap = hp.max * tune.pool_max_pct;
    const floor = hp.max * tune.pool_min_pct;
    if (k.pool > cap) k.pool = cap;
    if (k.pool_hold_t > 0) {
        k.pool_hold_t = @max(0, k.pool_hold_t - dt);
    } else if (k.w_shield_t <= 0 and k.pool > floor) {
        k.pool = @max(floor, k.pool - hp.max * tune.pool_decay_rate * dt);
    }

    if (k.w_shield_t > 0) {
        k.w_shield_t -= dt;
        const b = g.w.get(e, .buffs).?;
        if (k.w_shield_t < tune.w_shield_dur - 1.0) {
            for (&b.list) |*x| if (x.kind == .shield and x.src.eql(e) and x.dur == w_shield_tag) {
                x.value = @max(0, x.value - hp.max * tune.w_shield_decay_rate * dt);
                break;
            };
        }
        var cur_sh: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.src.eql(e) and x.dur == w_shield_tag) {
            cur_sh += x.value;
        };
        k.w_shield_val = cur_sh;
        syncShield(b, hp);
        if (k.w_shield_t <= 0 or cur_sh <= 0) {
            for (&b.list) |*x| if (x.kind == .shield and x.src.eql(e) and x.dur == w_shield_tag) {
                x.* = .{};
            };
            b.settle();
            syncShield(b, hp);
            k.w_shield_t = 0;
            k.w_shield_val = 0;
            const a = &data.hero(.mordekaiser).abilities[1];
            h.cd[1] = a.cooldown(k.w_rank, g.w.get(e, .stats).?.*);
            h.cd_max[1] = h.cd[1];
        }
    }

    if (k.realm_t > 0) {
        k.realm_t -= dt;
        if (g.aliveUnit(k.realm_dst) == null or k.realm_t <= 0) {
            k.realm_t = 0;
            k.realm_dst = .none;
        } else {
            for ([2]Entity{ e, k.realm_dst }) |re| {
                const rp = g.w.get(re, .pos).?;
                if (rp.p.dist(k.realm_center) > tune.r_r) rp.p = clampPos(g, re, rp.p);
            }
        }
    }

    if (!k.steal_dst.isNone()) {
        if (g.aliveUnit(k.steal_dst) != null) {
            k.steal_dst = .none;
            k.steal_stats = .{};
        }
    }

    if (k.echo_t > 0) {
        k.echo_t -= dt;
        k.echo_tick -= dt;
        if (k.echo_tick <= 0) {
            k.echo_tick += 1.0;
            const team = g.w.get(e, .unit).?.team;
            const pos = g.w.get(e, .pos).?.p;
            const st = g.w.get(e, .stats).?.*;
            const near = effect.nearestTarget(g, e, team, pos, 500.0, .{});
            if (!near.isNone()) {
                g.hit(.{ .src = e, .dst = near, .amount = 20.0 + 0.60 * st.ap, .dtype = .magic, .flags = .{ .proc = true }, .style = .mordekaiser_r });
            }
        }
        if (k.echo_t <= 0) k.echo_t = 0;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const k = &h.kit.mordekaiser;
    if (slot == 1 and k.w_shield_t > 0) {
        if (h.cd[1] > 0) return true;
        const b = g.w.get(e, .buffs).?;
        const hp = g.w.get(e, .health).?;
        var rem: f32 = 0;
        for (&b.list) |*x| if (x.kind == .shield and x.src.eql(e) and x.dur == w_shield_tag) {
            rem += x.value;
            x.* = .{};
        };
        b.settle();
        syncShield(b, hp);
        const ri = std.math.clamp(k.w_rank, 1, 5) - 1;
        const heal_v = rem * tune.w_heal[ri];
        _ = effect.healUnit(g, e, e, heal_v);
        k.w_shield_t = 0;
        k.w_shield_val = 0;
        const a = &data.hero(.mordekaiser).abilities[1];
        h.cd[1] = a.cooldown(k.w_rank, g.w.get(e, .stats).?.*);
        h.cd_max[1] = h.cd[1];
        g.emit(.{ .kit = .{ .src = e, .tag = .mordekaiser_w, .p = g.w.get(e, .pos).?.p, .seg = 1 } });
        return true;
    }
    return false;
}

pub fn special(ctx: kit_api.CastCtx) void {
    switch (ctx.spell.def.style) {
        .mordekaiser_q => castQ(ctx),
        .mordekaiser_w => castW1(ctx.g, ctx.e),
        .mordekaiser_e => castE(ctx),
        .mordekaiser_r => castR(ctx),
        else => {},
    }
}

fn castQ(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = ctx.cursor.sub(pos.p).norm();
    pos.face = dir.angle();
    const start = pos.p;

    const hits = effect.queryRect(g, e, u.team, start, pos.face, a.range, a.radius * 0.5, .{});
    var hero_or_big = false;
    for (hits.slice()) |dst| {
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero or kits.aatrox.isBigWild(tu.kind)) hero_or_big = true;
        }
    }
    const iso_mult: f32 = if (hits.len == 1) (1.25 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1))) else 1.0;
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg * iso_mult, .dtype = .magic, .flags = .{ .ability = true }, .style = .mordekaiser_q });
    }
    if (hero_or_big) addStack(g, e, h);
    g.emit(.{ .kit = .{ .src = e, .tag = .mordekaiser_q, .p = start, .to = dir, .seg = if (hits.len == 1) 1 else 0 } });
    g.emit(.{ .area = .{ .p = start.add(dir.mul(a.range * 0.5)), .dir = pos.face, .radius = a.range * 0.5, .a = a, .src = e } });
}

fn castW1(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero).?;
    const k = &h.kit.mordekaiser;
    const hp = g.w.get(e, .health).?;
    const sh = @max(k.pool, hp.max * tune.pool_min_pct);
    k.pool = 0;
    k.pool_hold_t = 0;
    k.w_rank = std.math.clamp(h.rank[1], 1, 5);
    k.w_shield_val = sh;
    k.w_shield_t = tune.w_shield_dur;
    h.cd[1] = 0.25;
    h.cd_max[1] = 0.25;
    const b = g.w.get(e, .buffs).?;
    var slot_idx: ?usize = null;
    for (b.list, 0..) |x, i| if (x.kind == .none) {
        slot_idx = i;
        break;
    };
    effect.shieldUnit(g, e, sh, tune.w_shield_dur);
    if (slot_idx) |i| if (b.list[i].kind == .shield) {
        b.list[i].dur = w_shield_tag;
        b.list[i].src = e;
        k.w_shield_val = b.list[i].value;
    };
    g.emit(.{ .kit = .{ .src = e, .tag = .mordekaiser_w, .p = g.w.get(e, .pos).?.p, .seg = 0 } });
}

fn castE(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const dir = ctx.cursor.sub(pos.p).norm();
    pos.face = dir.angle();
    const start = pos.p;

    const hits = effect.queryRect(g, e, u.team, start, pos.face, a.range, a.radius * 0.5, .{});
    var hero_or_big = false;
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .mordekaiser_e });
        effect.displaceUnit(g, dst, start, -tune.e_pull);
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero or kits.aatrox.isBigWild(tu.kind)) hero_or_big = true;
        }
    }
    if (hero_or_big) addStack(g, e, h);
    g.emit(.{ .kit = .{ .src = e, .tag = .mordekaiser_e, .p = start, .to = dir } });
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
    const fp = g.w.get(best, .pos).?.p;
    const center = pos.add(fp).mul(0.5);
    if (ctx.spell.is_override) {
        _ = g.fields.spawnRealmIsolate(e, best, u.team, center, tune.r_r, tune.r_dur);
    } else {
        const k = &h.kit.mordekaiser;
        k.realm_dst = best;
        k.realm_t = tune.r_dur;
        k.realm_center = center;
    }
    g.emit(.{ .kit = .{ .src = e, .tag = .mordekaiser_realm, .p = center } });
}
