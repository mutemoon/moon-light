//! Ryze (瑞兹) — The Rune Mage: bonus-AP mana scaling, Q cooldown resets & Flux bounces, 2-Rune haste, W slow/root, E Flux spread, and R Realm Warp.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const flux_tag: u8 = 77;
const prison_tag: u8 = 78;
const warp_origin_tag: u8 = 79;
const warp_dest_tag: u8 = 80;
const warp_tether_tag: u8 = 81;

const flux_dur: f32 = 3.0;
const flux_spread_radius: f32 = 350;
const flux_field_radius: f32 = 85;
const q_bounce_radius: f32 = 400;

const q_speed: f32 = 1700;
const q_width: f32 = 55;
const e_speed: f32 = 3600;
const prison_root_dur: f32 = 1.5;
const prison_slow_dur: f32 = 1.5;
const prison_field_radius: f32 = 85;
const rune_dur: f32 = 4.0;

const warp_radius: f32 = 475;
const warp_channel_dur: f32 = 2.0;

pub const def: data.HeroDef = .{
    .name = "瑞兹",
    .title = "符文法师",
    .role = "法师 / 战士",
    .lore = "游走符文之地的远古奥术师瑞兹，以禁忌卷轴与瞬息连招驾驭澎湃法力，在战场间撕开曲境折跃。",
    .passive = .{ "奥术精通", "每 100 法术强度提升 10% 最大法力值；技能伤害随额外法力值提升" },
    .base = .{
        .hp = 645,
        .mp = 300,
        .hp_regen = 1.6,
        .mp_regen = 1.6,
        .ad = 58,
        .armor = 22,
        .mr = 32,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 550,
    },
    .per = .{
        .hp = 124,
        .mp = 70,
        .hp_regen = 0.16,
        .mp_regen = 0.20,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.021,
    },
    .projectile_speed = 2400,
    .abilities = .{
        .{
            .name = "超负荷",
            .desc = "被动：W/E 命中重置冷却并积攒符文；主动：发射符文弹造成 75/95/115/135/155 (+55% AP)(+2% 额外法力) 伤害，消耗 2 层符文提速并在涌动目标间弹射附加 R 增伤。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 5.0,
            .cd_per = 0.0,
            .mana = 40,
            .dmg = 75,
            .dmg_per = 20,
            .ap = 0.55,
            .dtype = .magic,
            .range = 1000,
            .radius = q_width,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "符文禁锢",
            .desc = "立即对目标造成 60/90/120/150/180 (+60% AP)(+3% 额外法力) 魔法伤害并减速 35%（1.5 秒）；若目标带有法术涌动，改为禁锢 1.5 秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 11.0,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.60,
            .dtype = .magic,
            .range = 550,
            .radius = 550,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "法术涌动",
            .desc = "对目标造成 60/90/120/150/180 (+50% AP)(+2% 额外法力) 魔法伤害，施加 3 秒法术涌动并向周围敌人扩散；被标记目标死亡时也会扩散。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 3.5,
            .cd_per = 0.25,
            .mana = 35,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.50,
            .dtype = .magic,
            .range = 550,
            .radius = flux_spread_radius,
            .speed = e_speed,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "曲境折跃",
            .desc = "被动：超负荷对涌动目标额外提升 40%/70%/100% 伤害；主动：标记传送信标并在 2 秒后将自己与附近友军传送至目标圆环。",
            .kind = .special,
            .style = .wall_field,
            .cd = 180.0,
            .cd_per = 20.0,
            .mana = 100,
            .range = 3000,
            .radius = warp_radius,
            .windup = 0.0,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .liandrys, .rabadons, .void_staff },
};

fn bonusMana(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_mp = hd.base.mp + hd.per.mp * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.mp - base_mp);
}

fn overloadMult(h: *const comp.Hero) f32 {
    return switch (h.rank[3]) {
        0 => 0.0,
        1 => 0.40,
        2 => 0.70,
        else => 1.00,
    };
}

fn findPointTarget(g: *Game, src: Entity, origin: Vec2, cursor: Vec2, range: f32) Entity {
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(origin) > range + tu.radius) continue;
        const score = tp.dist(cursor) - (if (tu.kind == .hero) @as(f32, 60.0) else @as(f32, 0.0));
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn hasFlux(g: *const Game, owner: Entity, dst: Entity) bool {
    if (dst.isNone()) return false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == flux_tag and f.left > 0 and f.owner.eql(owner) and f.target.eql(dst)) {
            return true;
        }
    }
    return false;
}

fn clearFlux(g: *Game, owner: Entity, dst: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == flux_tag and f.owner.eql(owner) and f.target.eql(dst)) {
            f.* = .{};
        }
    }
}

fn applyFlux(g: *Game, owner: Entity, team: u8, dst: Entity) void {
    if (dst.isNone() or g.aliveUnit(dst) == null) return;
    const p = c.posOf(g, dst);
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == flux_tag and f.owner.eql(owner) and f.target.eql(dst)) {
            f.p = p;
            f.radius = flux_field_radius;
            f.left = flux_dur;
            f.dur = flux_dur;
            f.slot = 2;
            f.follow_target = true;
            return;
        }
    }
    if (g.fields.spawnGroundZone(owner, team, p, flux_field_radius, flux_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].target = dst;
        g.fields.list[idx].tag = flux_tag;
        g.fields.list[idx].slot = 2;
        g.fields.list[idx].follow_target = true;
    }
}

fn applyPrison(g: *Game, owner: Entity, team: u8, dst: Entity, dur: f32) void {
    if (dst.isNone() or g.aliveUnit(dst) == null or dur <= 0) return;
    const p = c.posOf(g, dst);
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == prison_tag and f.owner.eql(owner) and f.target.eql(dst)) {
            f.p = p;
            f.radius = prison_field_radius;
            f.left = dur;
            f.dur = dur;
            f.slot = 1;
            f.follow_target = true;
            return;
        }
    }
    if (g.fields.spawnGroundZone(owner, team, p, prison_field_radius, dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].target = dst;
        g.fields.list[idx].tag = prison_tag;
        g.fields.list[idx].slot = 1;
        g.fields.list[idx].follow_target = true;
    }
}

fn clearWarpFields(g: *Game, owner: Entity, h: *comp.Hero) void {
    g.fields.clearSlot(g, owner, 3);
    g.fields.clearSlot(g, owner, 0);
    c.dyn(h).u[3] = 0;
}

fn syncWarpTethers(g: *Game, owner: Entity, team: u8, origin: Vec2, rem_dur: f32) void {
    for (&g.fields.list) |*f| {
        if (f.kind != .tether or f.tag != warp_tether_tag or !f.owner.eql(owner)) continue;
        if (f.target.isNone() or g.aliveUnit(f.target) == null or c.posOf(g, f.target).dist(origin) > warp_radius) {
            f.* = .{};
        } else {
            f.left = @max(rem_dur, c.dt);
        }
    }
    var q = g.w.query(&.{ .unit, .pos, .order, .mover });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure()) continue;
        const ap = r.get(.pos).p;
        if (ap.dist(origin) > warp_radius) continue;
        var exists = false;
        for (g.fields.list) |f| {
            if (f.kind == .tether and f.tag == warp_tether_tag and f.owner.eql(owner) and f.target.eql(r.e)) {
                exists = true;
                break;
            }
        }
        if (!exists) {
            if (g.fields.spawnTether(owner, r.e, team, ap, 0, @max(rem_dur, c.dt), 0, .magic)) |idx| {
                g.fields.list[idx].anchor_ent = r.e;
                g.fields.list[idx].tag = warp_tether_tag;
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].resolve_pull = false;
                g.fields.list[idx].dur = warp_channel_dur;
            }
        }
    }
}

fn spreadFluxAround(g: *Game, owner: Entity, team: u8, center: Vec2, exclude: Entity) void {
    const near = c.effect.queryCircle(g, owner, team, center, flux_spread_radius, .{ .exclude = exclude });
    for (near.slice()) |dst| {
        applyFlux(g, owner, team, dst);
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1);
    return switch (slot) {
        0 => 40.0 - 2.0 * r,
        1 => 50.0 + 10.0 * r,
        2 => 35.0 + 10.0 * r,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    _ = h;
    if (s.ap > 0) {
        s.mp *= 1.0 + 0.10 * (s.ap / 100.0);
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 1 or slot == 2) {
        const pos = c.posOf(g, e);
        const cur = cursor orelse pos;
        return !findPointTarget(g, e, pos, cur, 550).isNone();
    }
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot == 1 or slot == 2) {
        h.cd[0] = 0;
        _ = c.dyn(h).stacks.add(2, rune_dur);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (d.u[1] > 0) {
        d.u[1] -= 1;
        return;
    }
    for (g.w.dead.items) |de| {
        const pr = g.w.get(de, .proj) orelse continue;
        if (pr.src.eql(src) and pr.vfx_slot == 2 and pr.target.eql(dst)) {
            pr.vfx_slot = 254;
            const team = c.teamOf(g, src);
            const tp = c.posOf(g, dst);
            applyFlux(g, src, team, dst);
            spreadFluxAround(g, src, team, tp, dst);
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = flux_spread_radius, .a = &def.abilities[2], .src = src } });
            return;
        }
    }
    // This hit came from Q Overload bolt.
    if (!hasFlux(g, src, dst)) return;
    const mult = overloadMult(h);
    const q_dmg = d.f[0];
    clearFlux(g, src, dst);
    if (mult > 0) {
        g.hit(.{ .src = src, .dst = dst, .amount = q_dmg * mult, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
    }

    // Bounce onto all connected Spell Fluxed enemies.
    var queue: [32]Vec2 = undefined;
    var head: usize = 0;
    var tail: usize = 0;
    queue[tail] = c.posOf(g, dst);
    tail += 1;
    const bounce_dmg = q_dmg * (1.0 + mult);
    while (head < tail) {
        const cur_p = queue[head];
        head += 1;
        for (&g.fields.list) |*f| {
            if (f.kind != .ground_zone or f.tag != flux_tag or f.left <= 0 or !f.owner.eql(src)) continue;
            const target = f.target;
            if (target.isNone() or g.aliveUnit(target) == null) {
                f.* = .{};
                continue;
            }
            const tp = c.posOf(g, target);
            if (tp.dist(cur_p) <= q_bounce_radius) {
                f.* = .{};
                g.fx(cur_p, .{ .kind = .arc_bolt, .dur = 0.24, .radius = 45, .to = tp, .up = 1.05, .inner = 1.05, .color = style.vfx_pal.ice });
                g.hit(.{ .src = src, .dst = target, .amount = bounce_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .bolt_magic });
                if (tail < queue.len) {
                    queue[tail] = tp;
                    tail += 1;
                }
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim_kind;
    if (hasFlux(g, killer, victim)) {
        clearFlux(g, killer, victim);
        const vp = c.posOf(g, victim);
        spreadFluxAround(g, killer, c.teamOf(g, killer), vp, victim);
        g.emit(.{ .area = .{ .p = vp, .dir = 0, .radius = flux_spread_radius, .a = &def.abilities[2], .src = killer } });
    }
    _ = kh;
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    clearWarpFields(g, e, h);
    c.dyn(h).channel = .{};
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const b_mana = bonusMana(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            const total_dmg = ctx.dmg + b_mana * 0.02;
            const runes = d.stacks.consume(2);
            if (runes >= 2) {
                const rank_i: f32 = @floatFromInt(@max(@as(u8, 1), ctx.spell.rank) - 1);
                const ms_pct = 0.28 + 0.04 * rank_i;
                if (g.w.get(e, .buffs)) |b| {
                    b.add(.{ .kind = .ms, .value = ms_pct, .time = 2.0 });
                }
                d.f[1] = 2.0;
            }
            d.f[0] = total_dmg;
            d.ent[0] = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, total_dmg, q_speed, ctx.spell.def.range, q_width, false);
        },
        1 => {
            const tgt = findPointTarget(g, e, pos, ctx.cursor, 550);
            if (tgt.isNone()) return;
            const total_dmg = ctx.dmg + b_mana * 0.03;
            d.u[1] +|= 1;
            g.hit(.{ .src = e, .dst = tgt, .amount = total_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            if (hasFlux(g, e, tgt)) {
                clearFlux(g, e, tgt);
                _ = c.effect.applyCc(g, e, tgt, .root, prison_root_dur, 0);
                applyPrison(g, e, team, tgt, prison_root_dur);
            } else {
                _ = c.effect.applyCc(g, e, tgt, .slow, prison_slow_dur, 0.35);
                applyPrison(g, e, team, tgt, 1.0);
            }
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = 0, .radius = 120, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            const tgt = findPointTarget(g, e, pos, ctx.cursor, 550);
            if (tgt.isNone()) return;
            const total_dmg = ctx.dmg + b_mana * 0.02;
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const start = pos.add(c.dirTo(pos, c.posOf(g, tgt)).mul(rad));
            d.ent[1] = c.projectile.spawnHoming(g, .{
                .src = e,
                .team = team,
                .start = start,
                .target = tgt,
                .speed = e_speed,
                .dmg = total_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 32,
                .vfx_slot = 2,
                .hit_style = .zone_magic,
            });
        },
        3 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), ctx.spell.def.range);
            const dest = if (dist < 1.0) pos else g.nav.snap(pos.add(delta.norm().mul(dist)));
            clearWarpFields(g, e, h);
            d.pt[0] = pos;
            d.pt[1] = dest;
            d.u[3] = 1;
            c.startChannel(h, 3, warp_channel_dur, dest, .none, true);
            g.fx(pos, .{ .kind = .telegraph_ring, .dur = warp_channel_dur, .radius = warp_radius, .team = team, .color = style.vfx_pal.ice });
            g.fx(dest, .{ .kind = .telegraph_ring, .dur = warp_channel_dur, .radius = warp_radius, .team = team, .color = style.vfx_pal.ice });
            if (g.fields.spawnGroundZone(e, team, pos, warp_radius, warp_channel_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].tag = warp_origin_tag;
                g.fields.list[idx].charge_dur = warp_channel_dur;
                g.fields.list[idx].dir = dest.sub(pos).angle();
            }
            if (g.fields.spawnGroundZone(e, team, dest, warp_radius * 0.72, warp_channel_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].tag = warp_dest_tag;
                g.fields.list[idx].charge_dur = warp_channel_dur;
            }
            syncWarpTethers(g, e, team, pos, warp_channel_dur);
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot != 3 or g.aliveUnit(e) == null) return;
    clearWarpFields(g, e, h);
    const d = c.dyn(h);
    const origin = d.pt[0];
    const dest_center = d.pt[1];
    const my_team = c.teamOf(g, e);

    var to_warp: [32]Entity = undefined;
    var n: usize = 0;
    var q = g.w.query(&.{ .unit, .pos, .order, .mover });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind.structure()) continue;
        if (r.get(.pos).p.dist(origin) <= warp_radius) {
            if (n < to_warp.len) {
                to_warp[n] = r.e;
                n += 1;
            }
        }
    }
    g.fx(origin, .{ .kind = .ring, .dur = 0.36, .radius = warp_radius, .color = style.vfx_pal.ice });
    for (to_warp[0..n]) |ally| {
        const orig_p = c.posOf(g, ally);
        const rel = orig_p.sub(origin);
        const dest = c.kits.clampPos(g, ally, g.nav.snap(dest_center.add(rel)));
        g.fx(orig_p, .{ .kind = .ring, .dur = 0.24, .radius = 65, .color = style.vfx_pal.ice });
        g.teleport(ally, dest);
        g.fx(dest, .{ .kind = .sky_drop, .dur = 0.32, .radius = 46, .to = dest.add(.{ .x = 24, .y = -14 }), .up = 9.0, .color = style.gold });
        g.fx(dest, .{ .kind = .ring, .dur = 0.38, .radius = 90, .color = style.vfx_pal.ice });
    }
    g.emit(.{ .area = .{ .p = dest_center, .dir = 0, .radius = warp_radius, .a = &def.abilities[3], .src = e } });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    d.u[0] = d.stacks.count;
    d.f[1] = @max(0.0, d.f[1] - c.dt);
    d.u[1] = 0;
    if (d.u[3] != 0) {
        if (d.channel.active and d.channel.slot == 3) {
            syncWarpTethers(g, e, c.teamOf(g, e), d.pt[0], d.channel.t);
        } else {
            clearWarpFields(g, e, h);
        }
    }
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or !f.owner.eql(e)) continue;
        if (f.tag != flux_tag and f.tag != prison_tag) continue;
        if (f.target.isNone() or g.aliveUnit(f.target) == null) {
            f.* = .{};
        } else {
            f.p = c.posOf(g, f.target);
        }
    }
}

test "ryze W+E reset Q, grant 2-rune haste, and E+W roots" {
    const g = try c.testDuel(.ryze);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const base_ms = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.3);
    try std.testing.expect(h.cd[0] > 0);

    // E applies Flux (slot 2 field) and resets Q CD + grants 1 Rune stack.
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expectEqual(@as(f32, 0), h.cd[0]);
    try std.testing.expectEqual(@as(u8, 1), c.dyn(h).stacks.count);
    try std.testing.expect(hasFlux(g, p, foe));
    var saw_flux_slot = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == flux_tag and f.owner.eql(p) and f.slot == 2) {
        saw_flux_slot = true;
    };
    try std.testing.expect(saw_flux_slot);

    // W on Fluxed enemy roots for 1.5s, spawns prison field (slot 1), and grants 2nd Rune stack.
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.40);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expectEqual(@as(u8, 2), c.dyn(h).stacks.count);
    var saw_prison_slot = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.tag == prison_tag and f.owner.eql(p) and f.slot == 1) {
        saw_prison_slot = true;
    };
    try std.testing.expect(saw_prison_slot);

    // Q consumes 2 Rune stacks for MS burst.
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(p, .stats).?.ms > base_ms * 1.2);
}

test "ryze Q bounces across Fluxed enemies with R overload bonus and R warps allies" {
    const g = try c.testDuel(.ryze);
    defer g.destroy();
    const p = g.player;
    const foe1 = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    const ally = g.heroes[0][1];
    while (g.w.get(foe1, .hero).?.level < 18) g.giveXp(foe1, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe1, .{ .x = 6700, .y = 7000 });
    g.teleport(foe2, .{ .x = 6900, .y = 7000 });
    g.teleport(ally, .{ .x = 6480, .y = 7000 });
    g.tick();

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expect(hasFlux(g, p, foe1));
    try std.testing.expect(hasFlux(g, p, foe2));

    const hp2_before = g.w.get(foe2, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < hp2_before);

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7600, .y = 7000 } } });
    c.runSim(g, 0.5);
    var ring_count: u8 = 0;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == warp_radius) {
        ring_count += 1;
    };
    try std.testing.expectEqual(@as(u8, 2), ring_count);

    var saw_origin = false;
    var saw_dest = false;
    var saw_tether = false;
    for (g.fields.list) |f| {
        if (!f.owner.eql(p)) continue;
        if (f.kind == .ground_zone and f.tag == warp_origin_tag and f.slot == 3) saw_origin = true;
        if (f.kind == .ground_zone and f.tag == warp_dest_tag and f.slot == 0) saw_dest = true;
        if (f.kind == .tether and f.tag == warp_tether_tag and f.slot == 3) saw_tether = true;
    }
    try std.testing.expect(saw_origin and saw_dest and saw_tether);

    c.runSim(g, 1.7);
    try std.testing.expect(c.posOf(g, p).x > 7300);
    try std.testing.expect(c.posOf(g, ally).x > 7300);

    var saw_sky_drop = false;
    var fq2 = g.w.query(&.{.fx});
    while (fq2.next()) |fr| if (fr.get(.fx).kind == .sky_drop) {
        saw_sky_drop = true;
    };
    try std.testing.expect(saw_sky_drop);
}
