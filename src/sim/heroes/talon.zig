//! Talon (泰隆) — 刀锋之影：被动三层伤口流血、Q 突刺/近战必爆、W 三连往返飞刀、E 翻越地形、R 隐身刃阵聚拢。
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const wound_cap: u8 = 3;
const wound_dur: f32 = 6.0;
const bleed_dur: f32 = 2.0;

const q_melee_range: f32 = 175.0; // edge-to-edge threshold for melee point-blank crit
const q_dash_speed: f32 = 1650.0;
const q_dash_arc_h: f32 = 1.4;

const w_speed: f32 = 2500.0;
const w_ret_speed: f32 = 3200.0;
const w_range: f32 = 900.0;
const w_width: f32 = 40.0;
const w_out_dur: f32 = w_range / w_speed;
const w_hover_dur: f32 = 0.58;
const w_ret_start: f32 = w_out_dur + w_hover_dur;
const w_total_win: f32 = 2.40;

const e_cast_range: f32 = 725.0;
const e_vault_max: f32 = 825.0;
const e_vault_speed: f32 = 1250.0;
const e_vault_arc_h: f32 = 2.4;
const e_wall_area_r: f32 = 350.0;

const r_dur: f32 = 2.5;
const r_radius: f32 = 550.0;
const r_blade_count: usize = 12;
const r_blade_out_speed: f32 = 3400.0;
const r_blade_ret_speed: f32 = 4400.0;

pub const def: data.HeroDef = .{
    .name = "泰隆",
    .title = "刀锋之影",
    .role = "刺客",
    .lore = "潜行于阴影与高墙之间的致命刺客，三道伤口即是死期。",
    .passive = .{
        "刀锋之末",
        "技能命中叠加至多3层伤口（持续6秒）；对3层伤口的敌人普攻引爆重度物理流血。",
    },
    .visual_base = .glint,
    .resource = .mana,
    .projectile_speed = 0,
    .base = .{
        .hp = 658,
        .mp = 400,
        .hp_regen = 1.7,
        .mp_regen = 1.5,
        .ad = 68,
        .armor = 30,
        .mr = 39,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 109,
        .mp = 37,
        .hp_regen = 0.15,
        .mp_regen = 0.16,
        .ad = 3.1,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.029,
    },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{
        .dorans_blade,
        .ionian_boots,
        .eclipse,
        .bastionbreaker,
        .deaths_dance,
        .bloodthirster,
    },
    .abilities = .{
        .{
            .name = "诺克萨斯外交",
            .desc = "突刺至目标造成物理伤害；近战贴身改为1.5倍必爆。击杀目标返还50%冷却并治疗自身。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 40,
            .dmg = 65,
            .dmg_per = 20,
            .dtype = .physical,
            .range = 575,
            .windup = 0.12,
            .recover = 0.08,
        },
        .{
            .name = "锄爪",
            .desc = "扇形掷出三枚飞刀，去程与返程均造成物理伤害；返程命中造成高额减速。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 9,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 50,
            .dmg_per = 10,
            .dtype = .physical,
            .range = w_range,
            .radius = w_width,
            .speed = w_speed,
            .pierce = true,
            .windup = 0.22,
            .recover = 0.08,
        },
        .{
            .name = "刺客之道",
            .desc = "翻越指针方向上的地形墙体；每段墙体在翻越后进入独立长冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 2,
            .mana = 0,
            .dtype = .physical,
            .range = e_cast_range,
            .windup = 0,
            .recover = 0.08,
        },
        .{
            .name = "暗影袭击",
            .desc = "散出刀阵造成伤害并进入2.5秒隐身与加速；普攻、Q或再次施放将刀阵聚拢至目标。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 20,
            .mana = 100,
            .dmg = 90,
            .dmg_per = 45,
            .dtype = .physical,
            .range = r_radius,
            .radius = r_radius,
            .ms_pct = 0.40,
            .buff_dur = r_dur,
            .windup = 0,
            .recover = 0.05,
        },
    },
};

fn baseAd(h: *const comp.Hero) f32 {
    const d = data.hero(h.kind);
    return d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level - 1));
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    return @max(0.0, st.ad - baseAd(h));
}

fn qDamage(rank: u8, bonus_ad: f32) f32 {
    return 65.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + bonus_ad;
}

fn wOutDamage(rank: u8, bonus_ad: f32) f32 {
    return 50.0 + 10.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * bonus_ad;
}

fn wReturnDamage(rank: u8, bonus_ad: f32) f32 {
    return 60.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.90 * bonus_ad;
}

fn wSlowAmt(rank: u8) f32 {
    return 0.40 + 0.05 * @as(f32, @floatFromInt(rank -| 1));
}

fn eTerrainCd(rank: u8, haste: f32) f32 {
    const base_cd = 160.0 - 25.0 * @as(f32, @floatFromInt(rank -| 1));
    return base_cd * 100.0 / (100.0 + haste);
}

fn rDamage(rank: u8, bonus_ad: f32) f32 {
    return 90.0 + 45.0 * @as(f32, @floatFromInt(rank -| 1)) + bonus_ad;
}

fn rMsBonus(rank: u8) f32 {
    return 0.40 + 0.15 * @as(f32, @floatFromInt(rank -| 1));
}

/// Finds a wall along `pos -> cursor` within cast range and a walkable landing spot on the other side.
fn findVault(g: *const Game, pos: Vec2, cursor: Vec2) ?struct { wall: Vec2, land: Vec2 } {
    const dir = c.dirTo(pos, cursor);
    var d: f32 = 25.0;
    while (d <= e_cast_range) : (d += 25.0) {
        const p = pos.add(dir.mul(d));
        if (!g.nav.walkable(p)) {
            const enter = p;
            var d2: f32 = d + 25.0;
            const limit = @min(d + e_vault_max, 1100.0);
            while (d2 <= limit) : (d2 += 25.0) {
                const land = pos.add(dir.mul(d2));
                if (g.nav.walkable(land)) {
                    const wall_mid = enter.lerp(pos.add(dir.mul(d2 - 25.0)), 0.5);
                    return .{ .wall = wall_mid, .land = land };
                }
            }
            return null;
        }
    }
    return null;
}

fn isWallOnCd(h: *const comp.Hero, wall: Vec2) bool {
    const dyn = c.dynConst(h);
    for (0..3) |i| {
        if (dyn.f[6 + i] > 0 and dyn.pt[1 + i].dist(wall) <= e_wall_area_r) return true;
    }
    return false;
}

fn recordWallCd(h: *comp.Hero, wall: Vec2, cd: f32) void {
    const dyn = c.dyn(h);
    var best: usize = 0;
    var min_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (dyn.f[6 + i] <= 0 or dyn.pt[1 + i].dist(wall) <= e_wall_area_r) {
            best = i;
            break;
        }
        if (dyn.f[6 + i] < min_t) {
            min_t = dyn.f[6 + i];
            best = i;
        }
    }
    dyn.pt[1 + best] = wall;
    dyn.f[6 + best] = cd;
}

fn findQTarget(g: *Game, e: Entity, pos: Vec2, cursor: ?Vec2, max_range: f32) Entity {
    const team = c.teamOf(g, e);
    if (cursor) |cur| {
        var best: Entity = .none;
        var best_score: f32 = std.math.floatMax(f32);
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
            const tp = r.get(.pos).p;
            if (tp.dist(pos) - tu.radius > max_range) continue;
            const cd = tp.dist(cur);
            if (cd < best_score) {
                best_score = cd;
                best = r.e;
            }
        }
        if (!best.isNone()) return best;
    }
    return c.nearestEnemy(g, e, pos, max_range);
}

fn syncWoundBuff(g: *Game, src: Entity, target: Entity, val: u8, dur: f32) void {
    const bf = g.w.get(target, .buffs) orelse return;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src)) {
            if (val == 0) {
                bx.kind = .none;
                bf.settle();
            } else {
                bx.value = @floatFromInt(val);
                bx.time = dur;
                bx.dur = 0;
            }
            return;
        }
    }
    if (val > 0) bf.add(.{ .kind = .stats, .value = @floatFromInt(val), .time = dur, .src = src });
}

fn addWound(g: *Game, src: Entity, h: *comp.Hero, target: Entity) void {
    const dyn = c.dyn(h);
    var free_idx: ?usize = null;
    var evict_idx: usize = 0;
    var lowest_score: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (dyn.ent[i].eql(target)) {
            if (dyn.u[i] == 4) return; // already bleeding
            dyn.u[i] = @min(wound_cap, dyn.u[i] + 1);
            dyn.f[i] = wound_dur;
            syncWoundBuff(g, src, target, dyn.u[i], wound_dur);
            return;
        }
        if (dyn.u[i] == 0 and free_idx == null) free_idx = i;
        const score: f32 = if (dyn.u[i] == 4) 1000.0 + dyn.f[i] else @as(f32, @floatFromInt(dyn.u[i])) * 10.0 + dyn.f[i];
        if (score < lowest_score) {
            lowest_score = score;
            evict_idx = i;
        }
    }
    const idx = free_idx orelse evict_idx;
    if (!dyn.ent[idx].isNone() and dyn.u[idx] > 0) syncWoundBuff(g, src, dyn.ent[idx], 0, 0);
    dyn.ent[idx] = target;
    dyn.u[idx] = 1;
    dyn.f[idx] = wound_dur;
    dyn.f[3 + idx] = 0;
    syncWoundBuff(g, src, target, 1, wound_dur);
}

fn findWoundSlot(h: *const comp.Hero, target: Entity) ?usize {
    const dyn = c.dynConst(h);
    for (0..3) |i| {
        if (dyn.u[i] > 0 and dyn.ent[i].eql(target)) return i;
    }
    return null;
}

fn convergeR2(g: *Game, e: Entity, h: *comp.Hero, converge_pos: Vec2, converge_target: Entity) void {
    const dyn = c.dyn(h);
    if (dyn.u[4] == 0) return;
    const rank = if (dyn.u[6] > 0) dyn.u[6] else @max(1, h.rank[3]);
    const r_center = dyn.pt[0];
    dyn.u[4] = 0;
    dyn.recast.reset();
    if (g.w.get(e, .unit)) |u| u.stealth = .none;
    if (g.w.get(e, .buffs)) |b| b.remove(.ms);

    const st = g.w.get(e, .stats).?.*;
    const dmg = rDamage(rank, bonusAd(h, st));
    const a = &data.hero(h.kind).abilities[3];
    const team = c.teamOf(g, e);
    dyn.f[9] = g.time;

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        const hit_target = tp.dist(converge_pos) <= 450.0 + tu.radius;
        const hit_ring = tp.dist(r_center) <= r_radius + tu.radius;
        const hit_path = Vec2.segDist(tp, r_center, converge_pos) <= 250.0 + tu.radius;
        if (hit_target or hit_ring or hit_path) {
            g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
        }
    }

    const track_target = !converge_target.isNone() and g.aliveUnit(converge_target) != null;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(e) or p.vfx_slot != 3) continue;
        p.no_collide = true;
        p.speed = r_blade_ret_speed;
        p.vfx_variant = 2;
        if (track_target) {
            p.mode = .homing;
            p.target = converge_target;
        } else {
            p.mode = .boomerang_back;
            p.target = .none;
        }
    }

    g.emit(.{ .area = .{ .p = converge_pos, .dir = 0, .radius = 450, .a = a, .src = e, .variant = 2 } });
}

fn deliverQHit(g: *Game, e: Entity, h: *comp.Hero, target: Entity, dmg: f32, is_crit: bool) void {
    const dyn = c.dyn(h);
    if (g.aliveUnit(target) == null or c.kits.realmIsolated(g, e, target)) return;
    const tp = c.posOf(g, target);
    const dir = c.dirTo(c.posOf(g, e), tp).angle();
    dyn.f[10] = g.time;
    dyn.ent[3] = target;
    g.hit(.{
        .src = e,
        .dst = target,
        .amount = dmg,
        .dtype = .physical,
        .flags = .{ .ability = true, .crit = is_crit },
        .style = if (is_crit) .arc_slash else .dash_strike,
    });
    g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 180, .a = &data.hero(h.kind).abilities[0], .src = e, .variant = if (is_crit) 2 else 1 } });
    if (g.w.get(e, .attack)) |at| at.cd = 0;
    if (dyn.u[4] > 0) convergeR2(g, e, h, tp, target);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    if (slot == 1) return 50.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1));
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    const pos = c.posOf(g, e);
    if (slot == 0) {
        const range = data.hero(h.kind).abilities[0].range;
        return !findQTarget(g, e, pos, cursor, range).isNone();
    }
    if (slot == 2) {
        const cur = cursor orelse return true;
        const v = findVault(g, pos, cur) orelse return false;
        return !isWallOnCd(h, v.wall);
    }
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const dyn = c.dyn(h);
    if (dyn.u[4] == 1 and (slot == 1 or slot == 2)) {
        dyn.u[4] = 2;
        if (g.w.get(e, .unit)) |u| u.stealth = .none;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 3) return false;
    const dyn = c.dyn(h);
    if (dyn.u[4] == 0) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    _ = cursor;
    convergeR2(g, e, h, c.posOf(g, e), .none);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const dyn = c.dyn(h);
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const b_ad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            const target = findQTarget(g, e, pos, ctx.cursor, ctx.spell.def.range);
            if (target.isNone()) return;
            const tp = c.posOf(g, target);
            const tu = g.w.get(target, .unit).?;
            const edge_dist = pos.dist(tp) - u.radius - tu.radius;
            const dmg = qDamage(ctx.spell.rank, b_ad);
            const stop_range = @min(ctx.spell.def.range, @max(pos.dist(tp) - u.radius - tu.radius * 0.55, 25.0));
            if (edge_dist <= q_melee_range) {
                deliverQHit(g, e, h, target, dmg * 1.5, true);
            } else if (c.effect.dashUnit(g, e, .{
                .cursor = tp,
                .range = stop_range,
                .speed = q_dash_speed,
                .slot = 0,
                .wall_mode = .cross_if_landable,
                .arc_h = q_dash_arc_h,
            })) {
                dyn.u[3] = ctx.spell.rank;
                dyn.ent[3] = target;
                dyn.f[11] = dmg;
            } else {
                deliverQHit(g, e, h, target, dmg, false);
            }
        },
        1 => {
            const out_dmg = wOutDamage(ctx.spell.rank, b_ad);
            const ret_dmg = wReturnDamage(ctx.spell.rank, b_ad);
            const base_ang = c.dirTo(pos, ctx.cursor).angle();
            const hue = data.hero(h.kind).color;
            const offsets = [3]f32{ -0.22, 0.0, 0.22 };
            for (offsets) |off| {
                const dir = Vec2.fromAngle(base_ang + off);
                _ = c.projectile.spawnBoomerang(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos.add(dir.mul(u.radius)),
                    .dir = dir,
                    .speed = w_speed,
                    .range = w_range,
                    .width = w_width,
                    .dmg = out_dmg,
                    .return_dmg = ret_dmg,
                    .dtype = .physical,
                    .return_dtype = .physical,
                    .pierce = true,
                    .ability = ctx.spell.def,
                    .color = hue,
                    .vfx_slot = 1,
                    .vfx_variant = 0,
                });
            }
            dyn.u[5] = ctx.spell.rank;
            dyn.u[7] = 0;
            dyn.stacks.timer = w_total_win;
        },
        2 => {
            if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return;
            const v = findVault(g, pos, ctx.cursor) orelse return;
            if (isWallOnCd(h, v.wall)) return;
            const m = g.w.get(e, .mover).?;
            c.movement.dashTo(m, pos, c.kits.clampPos(g, e, v.land), e_vault_speed, 2);
            m.dash_arc_h = e_vault_arc_h;
            g.w.get(e, .pos).?.face = v.land.sub(pos).angle();
            dyn.u[3] = 0;
            dyn.stacks.count = 1;
            const wall_cd = eTerrainCd(ctx.spell.rank, ctx.stats.haste);
            recordWallCd(h, v.wall, wall_cd);
            g.fx(v.wall, .{ .kind = .wall_contour, .dur = wall_cd, .radius = 880.0, .color = style.vfx_pal.blood });
        },
        3 => {
            const dmg = rDamage(ctx.spell.rank, b_ad);
            const hue = data.hero(h.kind).color;
            dyn.u[4] = 1;
            dyn.u[6] = ctx.spell.rank;
            dyn.pt[0] = pos;
            dyn.f[9] = g.time;
            dyn.recast.arm(h.cd[3], r_dur, 2);

            u.stealth = .invisible;
            u.reveal = 0;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = rMsBonus(ctx.spell.rank), .time = r_dur });
            }
            for (0..r_blade_count) |bi| {
                const ang = @as(f32, @floatFromInt(bi)) * (std.math.tau / @as(f32, @floatFromInt(r_blade_count)));
                const dir = Vec2.fromAngle(ang);
                const pe = c.projectile.spawnBoomerang(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos.add(dir.mul(u.radius)),
                    .dir = dir,
                    .speed = r_blade_out_speed,
                    .range = r_radius,
                    .width = 36,
                    .dmg = 0,
                    .return_dmg = 0,
                    .dtype = .physical,
                    .return_dtype = .physical,
                    .pierce = true,
                    .blockable = false,
                    .reflectable = false,
                    .ability = ctx.spell.def,
                    .color = hue,
                    .vfx_slot = 3,
                    .vfx_variant = 0,
                });
                if (g.w.get(pe, .proj)) |pr| pr.no_collide = true;
            }
            _ = c.circleHit(g, e, pos, r_radius, ctx.spell.def, dmg, .none, 0, 0, .{});
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = ctx.spell.def, .src = e, .variant = 1 } });
        },
        else => {},
    }
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const dyn = c.dyn(h);
    const tu = g.w.get(target, .unit) orelse return;
    if (!tu.kind.structure()) {
        if (findWoundSlot(h, target)) |idx| {
            if (dyn.u[idx] >= wound_cap and dyn.u[idx] < 4) {
                const st = g.w.get(e, .stats).?.*;
                const total = c.effect.levelLerp(h.level, 80.0, 303.0) + 2.10 * bonusAd(h, st);
                dyn.u[idx] = 4;
                dyn.f[idx] = bleed_dur;
                dyn.f[3 + idx] = total / bleed_dur;
                syncWoundBuff(g, e, target, 4, bleed_dur);
                g.fx(c.posOf(g, target), .{ .kind = .burst, .dur = 0.35, .radius = 120, .color = style.vfx_pal.blood });
            } else if (dyn.u[idx] < 4) {
                dyn.f[idx] = wound_dur;
                syncWoundBuff(g, e, target, dyn.u[idx], wound_dur);
            }
        }
    }
    if (dyn.u[4] > 0) convergeR2(g, e, h, c.posOf(g, target), target);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure() or dealt <= 0) return;

    const dyn = c.dyn(h);
    const is_r = dyn.f[9] > 0 and g.time - dyn.f[9] <= c.dt * 1.5;
    const is_q = dyn.f[10] > 0 and g.time - dyn.f[10] <= c.dt * 1.5;
    const is_non_w = is_r or is_q;
    const w_elapsed = w_total_win - dyn.stacks.timer;
    const w_is_return = w_elapsed >= w_ret_start - 0.02;
    if (!is_non_w and dyn.stacks.timer > 0 and dyn.u[5] > 0) {
        const phase_shift: u3 = if (w_is_return) 4 else 0;
        if (findWoundSlot(h, dst)) |slot| {
            const bit = @as(u8, 1) << (phase_shift + @as(u3, @intCast(slot)));
            if ((dyn.u[7] & bit) != 0) return;
            dyn.u[7] |= bit;
        }
        addWound(g, src, h, dst);
        if (findWoundSlot(h, dst)) |slot| {
            dyn.u[7] |= @as(u8, 1) << (phase_shift + @as(u3, @intCast(slot)));
        }
    } else {
        addWound(g, src, h, dst);
    }

    if (!is_non_w and dyn.stacks.timer > 0 and w_is_return and dyn.u[5] > 0) {
        _ = c.effect.applyCc(g, src, dst, .slow, 1.0, wSlowAmt(dyn.u[5]));
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim_kind;
    const dyn = c.dyn(kh);
    if (victim.eql(dyn.ent[3]) and g.time - dyn.f[10] <= 0.15) {
        kh.cd[0] *= 0.5;
        _ = c.effect.healUnit(g, killer, killer, c.effect.levelLerp(kh.level, 9.0, 60.0));
        dyn.ent[3] = .none;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const dyn = c.dyn(h);
    const caster_pos = c.posOf(g, e);

    // W return window countdown + apex hover pause before snap-back
    dyn.stacks.tick(c.dt);
    if (dyn.stacks.timer > 0 and dyn.u[5] > 0) {
        const w_elapsed = w_total_win - dyn.stacks.timer;
        const spin_cue_fire = w_elapsed >= w_ret_start - 0.22 and w_elapsed < w_ret_start and (dyn.u[7] & 0x08) == 0;
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |pr| {
            const p = pr.get(.proj);
            if (!p.src.eql(e) or p.vfx_slot != 1 or p.mode != .boomerang_back) continue;
            if (w_elapsed < w_ret_start) {
                p.speed = 0.0;
                p.no_collide = true;
                const is_hover = w_elapsed < w_ret_start - 0.22;
                p.vfx_variant = if (is_hover) 1 else 2;
                pr.get(.pos).face = p.dir.angle() + std.math.pi;
                if (spin_cue_fire) {
                    g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = pr.get(.pos).face, .radius = 56.0, .a = &data.hero(h.kind).abilities[1], .src = e, .variant = 2 } });
                }
            } else {
                p.speed = w_ret_speed;
                p.no_collide = false;
                p.vfx_variant = 3;
                if ((dyn.u[7] & 0x80) == 0 and pr.get(.pos).p.dist(caster_pos) <= 85.0) {
                    dyn.u[7] |= 0x80;
                    g.emit(.{ .area = .{ .p = caster_pos, .dir = pr.get(.pos).face, .radius = 120, .a = &data.hero(h.kind).abilities[1], .src = e, .variant = 1 } });
                }
            }
        }
        if (spin_cue_fire) dyn.u[7] |= 0x08;
    }

    // E per-wall terrain cooldowns + landing puff
    for (dyn.f[6..9]) |*t| t.* = @max(0.0, t.* - c.dt);
    if (dyn.stacks.count > 0) {
        const m = g.w.get(e, .mover).?;
        if (m.dash_t <= 0) {
            dyn.stacks.count = 0;
            g.emit(.{ .area = .{ .p = caster_pos, .dir = g.w.get(e, .pos).?.face, .radius = 120, .a = &data.hero(h.kind).abilities[2], .src = e, .variant = 1 } });
        }
    }

    // Q ranged leap landing
    if (dyn.u[3] > 0) {
        const m = g.w.get(e, .mover).?;
        if (m.dash_t <= 0) {
            const target = dyn.ent[3];
            const dmg = dyn.f[11];
            dyn.u[3] = 0;
            dyn.f[11] = 0;
            deliverQHit(g, e, h, target, dmg, false);
        }
    }

    // Passive Wound timers and physical Bleed DoT
    for (0..3) |i| {
        if (dyn.u[i] == 0) continue;
        const target = dyn.ent[i];
        if (g.aliveUnit(target) == null) {
            dyn.u[i] = 0;
            dyn.f[i] = 0;
            dyn.f[3 + i] = 0;
            dyn.ent[i] = .none;
            continue;
        }
        if (dyn.u[i] == 4) {
            const dps = dyn.f[3 + i];
            g.hit(.{ .src = e, .dst = target, .amount = dps * c.dt, .dtype = .physical, .flags = .{ .proc = true }, .style = .arc_slash });
        }
        dyn.f[i] -= c.dt;
        if (dyn.f[i] <= 0) {
            syncWoundBuff(g, e, target, 0, 0);
            dyn.u[i] = 0;
            dyn.f[i] = 0;
            dyn.f[3 + i] = 0;
            dyn.ent[i] = .none;
        }
    }

    // R stealth, outer blade ring hover, & automatic R2 convergence on expiry
    if (dyn.u[4] == 1) {
        if (g.w.get(e, .unit)) |u| {
            u.stealth = .invisible;
            u.reveal = 0;
        }
    }
    if (dyn.u[4] > 0) {
        const prev_r_t = dyn.recast.timer;
        const r_expired = dyn.recast.tick(c.dt) != null;
        const r_spin_cue = prev_r_t > 0.55 and dyn.recast.timer <= 0.55 and !r_expired;
        var rpq = g.w.query(&.{ .proj, .pos });
        while (rpq.next()) |pr| {
            const p = pr.get(.proj);
            if (p.src.eql(e) and p.vfx_slot == 3 and p.mode == .boomerang_back) {
                p.speed = 0.0;
                p.vfx_variant = if (dyn.recast.timer > 0.55) 1 else 3;
                if (r_spin_cue) {
                    g.emit(.{ .area = .{ .p = pr.get(.pos).p, .dir = pr.get(.pos).face, .radius = 48.0, .a = &data.hero(h.kind).abilities[3], .src = e, .variant = 3 } });
                }
            }
        }
        if (r_expired) {
            convergeR2(g, e, h, caster_pos, .none);
        }
    }
}

test "talon kit" {
    const g = try c.testDuel(.talon);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);

    const spot: Vec2 = .{ .x = 7000, .y = 7000 };
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 340, .y = 0 }));
    g.tick();

    const h = g.w.get(p, .hero).?;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    // 1. W Rake: outward + apex hover pause + return hits apply 2 Wound stacks and slow on return
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 1.65);
    const foe_hp_after_w = g.w.get(foe, .health).?.hp;
    try std.testing.expect(foe_hp_after_w < foe_hp0);
    const w_slot = findWoundSlot(h, foe).?;
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(h).u[w_slot]);

    // 2. Q Noxian Diplomacy (ranged leap) adds 3rd Wound stack, then basic attack pops physical bleed!
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expectEqual(@as(u8, 3), c.dynConst(h).u[findWoundSlot(h, foe).?]);
    const hp_before_pop = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 2.2);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_pop - 150.0);

    // 3. Q point-blank melee crit (1.5x)
    h.cd[0] = 0;
    h.mp = 400;
    g.teleport(p, spot);
    g.teleport(foe, spot.add(.{ .x = 120, .y = 0 }));
    g.tick();
    const hp_before_melee_q = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_melee_q - 100.0);

    // 4. R Shadow Assault: invisibility + MS + R2 convergence on recast
    g.w.get(foe, .health).?.hp = g.w.get(foe, .health).?.max;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
    const hp_before_r2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.2);
    try std.testing.expectEqual(comp.Stealth.none, g.w.get(p, .unit).?.stealth);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r2);

    // 5. E Assassin's Path: find a real map wall, vault across it, verify terrain cooldown blocks immediate re-vault
    var found_from: ?Vec2 = null;
    var found_cur: ?Vec2 = null;
    var y: f32 = 4000;
    search: while (y < 10000) : (y += 100) {
        var x: f32 = 4000;
        while (x < 10000) : (x += 100) {
            const cand = Vec2.init(x, y);
            const cur = Vec2.init(x + 600, y);
            if (g.nav.walkable(cand) and findVault(g, cand, cur) != null) {
                found_from = cand;
                found_cur = cur;
                break :search;
            }
        }
    }
    try std.testing.expect(found_from != null);
    g.teleport(p, found_from.?);
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 2, .at = found_cur.? } });
    c.runSim(g, 1.0);
    try std.testing.expect(c.posOf(g, p).dist(found_from.?) > 150.0);
    var saw_wall_contour = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .wall_contour) {
        saw_wall_contour = true;
    };
    try std.testing.expect(saw_wall_contour);
    // Immediate re-vault back across the same wall area is blocked by per-area terrain cooldown
    const after_vault = c.posOf(g, p);
    h.cd[2] = 0;
    g.command(p, .{ .cast = .{ .slot = 2, .at = found_from.? } });
    c.runSim(g, 0.25);
    try std.testing.expect(c.posOf(g, p).dist(after_vault) < 10.0);
}
