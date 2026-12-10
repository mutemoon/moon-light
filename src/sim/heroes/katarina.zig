//! Katarina (不祥之刃·卡特琳娜): Voracity & Sinister Steel, Bouncing Blade, Preparation, Shunpo, Death Lotus.
const c = @import("common.zig");
const style = @import("../../style.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const std = c.std;

const dagger_tag: u8 = 77;
const dagger_dur: f32 = 4.0;
const dagger_pickup_r: f32 = 100;
const sinister_steel_r: f32 = 340;
const q_range: f32 = 625;
const q_bounce_r: f32 = 450;
const q_speed: f32 = 1600;
const q_drop_behind: f32 = 350;
const q_drop_air_dur: f32 = 0.65;
const q_dagger_ring_r: f32 = 140;
const w_air_dur: f32 = 1.25;
const e_range: f32 = 725;
const e_dmg_r: f32 = 250;
const r_range: f32 = 550;
const r_dur: f32 = 2.5;
const r_pulse_interval: f32 = 2.4 / 14.0;
const r_dagger_speed: f32 = 2400;
const r_grievous_dur: f32 = 3.0;
const r_grievous_amt: f32 = 0.60;

pub const def: data.HeroDef = .{
    .name = "卡特琳娜",
    .title = "不祥之刃",
    .role = "刺客",
    .lore = "诺克萨斯最致命的刺客，拾起旋转落地的匕首在敌阵中瞬间收割。",
    .passive = .{ "贪婪", "参与击杀英雄使所有技能当前冷却减少 15 秒；拾取匕首横扫周围造成魔法伤害并大幅返还瞬步冷却。" },
    .base = .{
        .hp = 672,
        .mp = 0,
        .hp_regen = 1.5,
        .mp_regen = 0,
        .armor = 28,
        .ad = 58,
        .mr = 32,
        .ms = 335,
        .range = 125,
        .attack_speed = 0.658,
    },
    .per = .{
        .hp = 108,
        .mp = 0,
        .hp_regen = 0.14,
        .mp_regen = 0,
        .armor = 4.7,
        .ad = 3.2,
        .mr = 2.05,
        .as_pct = 0.0274,
    },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .liandrys, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "弹射之刃",
            .desc = "向目标敌人投掷匕首造成 80/115/150/185/220(+40% AP) 魔法伤害，弹射至多 2 名额外敌人，并在首个目标后方落下一把匕首。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 1,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 35,
            .ap = 0.40,
            .dtype = .magic,
            .range = q_range,
            .radius = q_bounce_r,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.08,
        },
        .{
            .name = "准备",
            .desc = "向空中抛出一把匕首，获得 1.25 秒持续衰减的 50/60/70/80/90% 移速与幽灵状态，1.25 秒后匕首落地。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 15,
            .cd_per = 1,
            .mana = 0,
            .ms_pct = 0.50,
            .buff_dur = w_air_dur,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "瞬步",
            .desc = "闪烁至匕首、敌人或友军位置，重置普攻并对最近敌人造成 20/30/40/50/60(+40% AD)(+25% AP) 魔法伤害并触发攻击特效。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 12,
            .cd_per = 1,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 10,
            .ad = 0.40,
            .ap = 0.25,
            .dtype = .magic,
            .range = e_range,
            .radius = e_dmg_r,
            .windup = 0.06,
            .recover = 0.05,
        },
        .{
            .name = "死亡莲花",
            .desc = "原地引导 2.5 秒向周围至多 3 名敌方英雄急速投掷匕首，造成魔法、额外攻速物理与攻击特效伤害，并施加 60% 重伤 3 秒。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 75,
            .cd_per = 15,
            .mana = 0,
            .dmg = 25,
            .dmg_per = 12.5,
            .ap = 0.19,
            .dtype = .magic,
            .range = r_range,
            .radius = r_range,
            .windup = 0,
            .recover = 0,
        },
    },
};

fn abilityDef(h: *const comp.Hero, slot: u8) *const data.Ability {
    return &data.hero(h.kind).abilities[slot];
}

fn eRefundFrac(level: u8) f32 {
    return if (level >= 16) 0.96 else if (level >= 11) 0.90 else if (level >= 6) 0.84 else 0.78;
}

fn bonusAdOf(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const lv_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level - 1));
    return @max(0, st.ad - lv_ad);
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    for (h.cd[0..4]) |*cd| cd.* = @max(0, cd.* - 15.0);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    const d = c.dyn(h);
    if (slot != 3 and d.channel.active and d.channel.slot == 3) {
        d.channel = .{};
        d.u[3] = 0;
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    _ = p;
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    if (d.channel.active and d.channel.slot == 3) {
        d.channel = .{};
        d.u[3] = 0;
    }
    return false;
}

fn spawnDagger(g: *Game, e: Entity, h: *comp.Hero, at: Vec2) void {
    const d = c.dyn(h);
    const pos = g.nav.snap(at);
    const my_team = c.teamOf(g, e);
    const idx = g.fields.spawnPickup(e, my_team, pos, dagger_pickup_r, dagger_dur, 0, 2, eRefundFrac(h.level), dagger_tag) orelse return;
    g.fields.list[idx].slot = 0;

    var slot: usize = d.u[7];
    for (0..3) |i| {
        if (d.u[4 + i] == 0) {
            slot = i;
            break;
        }
    }
    d.u[4 + slot] = @intCast(idx + 1);
    d.f[3 + slot] = g.time + dagger_dur - 0.02;
    d.f[6 + 2 * slot] = pos.x;
    d.f[7 + 2 * slot] = pos.y;
    d.u[7] = @intCast((slot + 1) % 3);
}

fn spawnVisualDaggerBolt(g: *Game, e: Entity, team: u8, from: Vec2, target: Entity, speed: f32, vfx_slot: u8, a: *const data.Ability) void {
    _ = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = team,
        .start = from,
        .target = target,
        .speed = speed,
        .dmg = 0,
        .flags = .{},
        .ability = a,
        .color = a.color,
        .size = 22,
        .blockable = false,
        .reflectable = false,
        .no_collide = true,
        .vfx_slot = vfx_slot,
        .vfx_variant = 0,
    });
}

fn spinSinisterSteel(g: *Game, e: Entity, h: *comp.Hero, center: Vec2) void {
    const st = g.w.get(e, .stats).?.*;
    const ap_ratio: f32 = if (h.level >= 16) 1.0 else if (h.level >= 11) 0.9 else if (h.level >= 6) 0.8 else 0.7;
    const base_dmg = c.effect.levelLerp(h.level, 68.0, 275.0);
    const dmg = base_dmg + 0.60 * bonusAdOf(h, st) + ap_ratio * st.ap;
    const a = abilityDef(h, 0);
    const my_team = c.teamOf(g, e);

    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = sinister_steel_r, .a = a, .src = e, .variant = 2 } });
    const targets = c.effect.queryCircle(g, e, my_team, center, sinister_steel_r, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const tu = g.w.get(dst, .unit) orelse continue;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true, .basic = (tu.kind == .hero) },
            .style = .arc_slash,
        });
    }
}

fn findQTarget(g: *Game, e: Entity, pos: Vec2, cursor: ?Vec2) Entity {
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > q_range) continue;
        const score = if (cursor) |cur| tp.dist(cur) else tp.dist(pos);
        if (score < best_d) {
            best_d = score;
            best = r.e;
        }
    }
    return best;
}

const ShunpoTarget = struct {
    kind: enum { none, dagger, unit },
    pos: Vec2 = .{},
    field_idx: usize = 0,
};

fn findShunpoTarget(g: *Game, e: Entity, pos: Vec2, cursor: Vec2) ShunpoTarget {
    const my_team = c.teamOf(g, e);
    var best_dagger: ?usize = null;
    var best_dagger_d: f32 = std.math.floatMax(f32);
    for (g.fields.list, 0..) |f, i| {
        if (f.kind != .pickup or f.left <= 0 or !f.owner.eql(e) or f.tag != dagger_tag) continue;
        if (f.p.dist(pos) > e_range) continue;
        const d = f.p.dist(cursor);
        if (d < best_dagger_d) {
            best_dagger_d = d;
            best_dagger = i;
        }
    }

    var best_hero: Entity = .none;
    var best_hero_d: f32 = std.math.floatMax(f32);
    var best_enemy: Entity = .none;
    var best_enemy_d: f32 = std.math.floatMax(f32);
    var best_ally: Entity = .none;
    var best_ally_d: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or r.e.eql(e)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > e_range) continue;
        const d = tp.dist(cursor);
        if (u.team != my_team) {
            if (!g.aimable(r.e, my_team)) continue;
            if (u.kind == .hero) {
                if (d < best_hero_d) {
                    best_hero_d = d;
                    best_hero = r.e;
                }
            } else if (d < best_enemy_d) {
                best_enemy_d = d;
                best_enemy = r.e;
            }
        } else if (d < best_ally_d) {
            best_ally_d = d;
            best_ally = r.e;
        }
    }

    if (best_dagger) |idx| {
        if (best_dagger_d <= 220 or (best_hero.isNone() and best_enemy.isNone() and best_ally.isNone())) {
            return .{ .kind = .dagger, .pos = g.fields.list[idx].p, .field_idx = idx };
        }
    }
    if (!best_hero.isNone() and (best_hero_d <= 220 or (best_enemy.isNone() and best_ally.isNone()))) {
        return .{ .kind = .unit, .pos = c.posOf(g, best_hero) };
    }
    if (!best_enemy.isNone() and (best_enemy_d <= 220 or best_ally.isNone())) {
        return .{ .kind = .unit, .pos = c.posOf(g, best_enemy) };
    }
    if (!best_ally.isNone()) {
        return .{ .kind = .unit, .pos = c.posOf(g, best_ally) };
    }
    if (best_dagger) |idx| return .{ .kind = .dagger, .pos = g.fields.list[idx].p, .field_idx = idx };
    if (!best_hero.isNone()) return .{ .kind = .unit, .pos = c.posOf(g, best_hero) };
    if (!best_enemy.isNone()) return .{ .kind = .unit, .pos = c.posOf(g, best_enemy) };
    return .{ .kind = .none };
}

fn hasEnemyHeroInRange(g: *Game, e: Entity, range: f32) bool {
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    for (g.heroes[1 - my_team]) |fe| {
        if (c.kits.realmIsolated(g, e, fe)) continue;
        if (!g.targetable(fe, my_team)) continue;
        if (c.posOf(g, fe).dist(pos) <= range) return true;
    }
    return false;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    const pos = c.posOf(g, e);
    return switch (slot) {
        0 => !findQTarget(g, e, pos, cursor).isNone(),
        2 => blk: {
            if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) break :blk false;
            break :blk findShunpoTarget(g, e, pos, cursor orelse pos).kind != .none;
        },
        3 => hasEnemyHeroInRange(g, e, r_range),
        else => true,
    };
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const target = findQTarget(g, e, pos, ctx.cursor);
            if (target.isNone()) return;
            const my_team = c.teamOf(g, e);
            d.u[0] = 1;
            d.u[1] = 0;
            d.u[2] = 1;
            d.f[2] = ctx.dmg;
            d.pt[0] = pos;
            d.pt[1] = pos;
            d.ent[0] = target;
            d.ent[1] = .none;
            d.ent[2] = .none;
            d.ent[3] = target;
            spawnVisualDaggerBolt(g, e, my_team, pos, target, q_speed, 0, ctx.spell.def);
        },
        1 => {
            const my_team = c.teamOf(g, e);
            d.f[0] = w_air_dur;
            d.pt[2] = pos;
            const r = @as(f32, @floatFromInt(std.math.clamp(h.rank[1], 1, 5) - 1));
            const ms_pct: f32 = 0.50 + 0.10 * r;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = ms_pct, .time = w_air_dur, .dur = w_air_dur });
            }
            g.fx(pos, .{
                .kind = .telegraph_ring,
                .dur = w_air_dur,
                .radius = q_dagger_ring_r,
                .team = my_team,
                .color = style.vfx_pal.blood,
            });
            const toss_range: f32 = 8.0;
            const toss_dir = if (g.w.get(e, .pos)) |ps| Vec2.fromAngle(ps.face) else Vec2.init(1, 0);
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = my_team,
                .start = pos,
                .dir = toss_dir,
                .speed = toss_range / w_air_dur,
                .range = toss_range,
                .width = 16,
                .dmg = 0,
                .flags = .{},
                .ability = ctx.spell.def,
                .color = style.vfx_pal.blood,
                .blockable = false,
                .reflectable = false,
                .arc_h = 3.2,
                .no_collide = true,
                .vfx_slot = 1,
                .vfx_variant = 0,
            });
        },
        2 => {
            const tgt = findShunpoTarget(g, e, pos, ctx.cursor);
            if (tgt.kind == .none) return;
            _ = c.effect.dashUnit(g, e, .{
                .cursor = tgt.pos,
                .range = 775,
                .speed = 30000,
                .wall_mode = .cross_if_landable,
            });
            const m = g.w.get(e, .mover).?;
            const land = if (m.dash_t > 0) pos.add(m.dash_vel.mul(m.dash_t)) else pos;
            const delta = land.sub(pos);
            const blink_dist = delta.len();
            const blink_dir = if (blink_dist > 1.0) delta.angle() else g.w.get(e, .pos).?.face;
            if (blink_dist > 200.0) {
                g.emit(.{ .area = .{ .p = pos, .dir = blink_dir, .radius = blink_dist, .a = ctx.spell.def, .src = e, .variant = 1 } });
            }
            g.emit(.{ .area = .{ .p = land, .dir = blink_dir, .radius = e_dmg_r, .a = ctx.spell.def, .src = e, .variant = 0 } });
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
            const nearest = c.nearestHero(g, e, land, e_dmg_r);
            const hit_tgt = if (!nearest.isNone()) nearest else c.nearestEnemy(g, e, land, e_dmg_r);
            if (!hit_tgt.isNone()) {
                const tu = g.w.get(hit_tgt, .unit).?;
                g.hit(.{
                    .src = e,
                    .dst = hit_tgt,
                    .amount = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true, .basic = (tu.kind == .hero) },
                    .style = .dash_strike,
                });
            }
            if (tgt.kind == .dagger) {
                const idx = tgt.field_idx;
                if (idx < g.fields.list.len and g.fields.list[idx].kind == .pickup and g.fields.list[idx].owner.eql(e) and g.fields.list[idx].tag == dagger_tag) {
                    const dp = g.fields.list[idx].p;
                    g.fields.list[idx] = .{};
                    for (0..3) |i| {
                        if (d.u[4 + i] == idx + 1) d.u[4 + i] = 0;
                    }
                    h.cd[2] = @max(0, h.cd[2] - h.cd_max[2] * eRefundFrac(h.level));
                    spinSinisterSteel(g, e, h, dp);
                }
            }
        },
        3 => {
            c.startChannel(h, 3, r_dur, ctx.cursor, .none, false);
            d.u[3] = 0;
            d.f[1] = 0;
            fireDeathLotusPulse(g, e, h);
        },
        else => {},
    }
}

fn findNextQTarget(g: *Game, e: Entity, d: *const c.kits.DynState, from: Vec2) Entity {
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, my_team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const seen = for (d.ent[0..d.u[2]]) |hit_e| {
            if (hit_e.eql(r.e)) break true;
        } else false;
        if (seen) continue;
        const dist = r.get(.pos).p.dist(from) - u.radius;
        if (dist <= q_bounce_r and dist < best_d) {
            best_d = dist;
            best = r.e;
        }
    }
    return best;
}

fn fireDeathLotusPulse(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const st = g.w.get(e, .stats).?.*;
    const a = abilityDef(h, 3);
    const mag_dmg = a.damage(@max(1, h.rank[3]), st);
    const bonus_ad = bonusAdOf(h, st);
    const phys_dmg = bonus_ad * (0.16 + 0.50 * st.as_pct);
    const apply_onhit = (d.u[3] % 3) == 0;
    d.u[3] +|= 1;

    const Pick = struct { e: Entity = .none, d: f32 = std.math.floatMax(f32) };
    var chosen: [3]Pick = @splat(.{});
    var count: usize = 0;

    for (g.heroes[1 - my_team]) |fe| {
        if (!g.targetable(fe, my_team) or c.kits.realmIsolated(g, e, fe)) continue;
        const dist = c.posOf(g, fe).dist(pos);
        if (dist > r_range) continue;
        var insert_at: ?usize = null;
        if (count < 3) {
            insert_at = count;
            count += 1;
        } else {
            var worst: usize = 0;
            for (1..3) |j| if (chosen[j].d > chosen[worst].d) {
                worst = j;
            };
            if (dist < chosen[worst].d) insert_at = worst;
        }
        if (insert_at) |idx| chosen[idx] = .{ .e = fe, .d = dist };
    }

    if (count == 0) return;
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_range, .a = a, .src = e } });
    for (chosen[0..count]) |pick| {
        const dst = pick.e;
        spawnVisualDaggerBolt(g, e, my_team, pos, dst, r_dagger_speed, 3, a);
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = mag_dmg,
            .dtype = .magic,
            .flags = .{ .ability = true, .basic = (apply_onhit and phys_dmg <= 0) },
            .style = .ult_burst,
        });
        if (phys_dmg > 0) {
            g.hit(.{
                .src = e,
                .dst = dst,
                .amount = phys_dmg,
                .dtype = .physical,
                .flags = .{ .ability = true, .basic = apply_onhit },
                .style = .ult_burst,
            });
        }
        if (g.w.get(dst, .buffs)) |tb| {
            tb.add(.{ .kind = .grievous, .value = r_grievous_amt, .time = r_grievous_dur, .src = e });
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    // 1. W airborne dagger landing
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            spawnDagger(g, e, h, d.pt[2]);
            g.emit(.{ .area = .{ .p = d.pt[2], .dir = 0, .radius = q_dagger_ring_r, .a = abilityDef(h, 1), .src = e } });
        }
    }

    // 1b. Q airborne dagger drop landing
    if (d.perm_f > 0) {
        d.perm_f -= c.dt;
        if (d.perm_f <= 0) {
            d.perm_f = 0;
            spawnDagger(g, e, h, d.pt[3]);
            g.emit(.{ .area = .{ .p = d.pt[3], .dir = 0, .radius = q_dagger_ring_r, .a = abilityDef(h, 0), .src = e, .variant = 1 } });
        }
    }

    // 2. Check ground daggers picked up by walking over them
    for (0..3) |i| {
        const tag_idx = d.u[4 + i];
        if (tag_idx == 0) continue;
        const idx: usize = tag_idx - 1;
        const f = g.fields.list[idx];
        if (f.kind == .pickup and f.owner.eql(e) and f.tag == dagger_tag) continue;
        d.u[4 + i] = 0;
        const dp = Vec2.init(d.f[6 + 2 * i], d.f[7 + 2 * i]);
        if (g.time < d.f[3 + i] and pos.dist(dp) <= dagger_pickup_r + 65) {
            spinSinisterSteel(g, e, h, dp);
        }
    }

    // 3. Q bouncing blade flight
    if (d.u[0] != 0) {
        const tgt = d.ent[3];
        if (g.aliveUnit(tgt) == null) {
            d.u[0] = 0;
        } else {
            const tp = c.posOf(g, tgt);
            const from = d.pt[0];
            const dist = tp.dist(from);
            const step = q_speed * c.dt;
            const next_p = if (dist <= step) tp else from.add(c.dirTo(from, tp).mul(step));

            if (g.fields.checkProjectile(my_team, from, next_p, 20)) |hit| {
                if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                    d.u[0] = 0;
                }
            }
            if (d.u[0] != 0) {
                d.pt[0] = next_p;
                if (dist <= step) {
                    const a0 = abilityDef(h, 0);
                    g.hit(.{ .src = e, .dst = tgt, .amount = d.f[2], .dtype = .magic, .flags = .{ .ability = true }, .style = .bolt_magic });
                    if (d.u[0] == 1) {
                        const drop_p = g.nav.snap(tp.add(c.dirTo(d.pt[1], tp).mul(q_drop_behind)));
                        if (d.perm_f > 0) spawnDagger(g, e, h, d.pt[3]);
                        d.pt[3] = drop_p;
                        d.perm_f = q_drop_air_dur;
                        g.fx(drop_p, .{
                            .kind = .telegraph_ring,
                            .dur = q_drop_air_dur,
                            .radius = q_dagger_ring_r,
                            .team = my_team,
                            .color = style.vfx_pal.blood,
                        });
                        const drop_dist = @max(1.0, drop_p.dist(tp));
                        _ = c.projectile.spawnLinear(g, .{
                            .src = e,
                            .team = my_team,
                            .start = tp,
                            .dir = c.dirTo(tp, drop_p),
                            .speed = drop_dist / q_drop_air_dur,
                            .range = drop_dist,
                            .width = 20,
                            .dmg = 0,
                            .flags = .{},
                            .ability = a0,
                            .color = style.vfx_pal.blood,
                            .blockable = false,
                            .reflectable = false,
                            .arc_h = 2.6,
                            .no_collide = true,
                            .vfx_slot = 0,
                            .vfx_variant = 1,
                        });
                    }
                    if (d.u[1] < 2 and d.u[2] < 3) {
                        const next = findNextQTarget(g, e, d, tp);
                        if (!next.isNone()) {
                            d.ent[d.u[2]] = next;
                            d.u[2] += 1;
                            d.u[1] += 1;
                            d.u[0] = 2;
                            d.ent[3] = next;
                            spawnVisualDaggerBolt(g, e, my_team, tp, next, q_speed, 0, a0);
                        } else {
                            d.u[0] = 0;
                        }
                    } else {
                        d.u[0] = 0;
                    }
                }
            }
        }
    }

    // 4. R Death Lotus stationary channel
    if (d.channel.active and d.channel.slot == 3) {
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .attack)) |at| at.windup = 0;
        g.w.get(e, .unit).?.reveal = 1.2;
        d.f[1] += c.dt;
        while (d.f[1] >= r_pulse_interval) {
            d.f[1] -= r_pulse_interval;
            fireDeathLotusPulse(g, e, h);
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const d = c.dynConst(ctx.h);
    if (d.channel.active and d.channel.slot == 3) return false;
    switch (ctx.slot) {
        0 => if (dist <= q_range) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= 450) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= e_range and ehp.hp < ehp.max * 0.85) {
            var aim_p = tp;
            for (g.fields.list) |f| {
                if (f.kind == .pickup and f.left > 0 and f.owner.eql(e) and f.tag == dagger_tag) {
                    if (f.p.dist(p) <= e_range and f.p.dist(tp) <= sinister_steel_r) {
                        aim_p = f.p;
                        break;
                    }
                }
            }
            g.command(e, .{ .cast = .{ .slot = 2, .at = aim_p } });
            return true;
        },
        3 => if (dist <= 480 and ehp.hp < ehp.max * 0.80) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "Katarina Q bounces, drops Dagger, and E Shunpo + Sinister Steel refunds E CD" {
    const g = try c.testDuel(.katarina);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(f32, 0), h.mp);

    const start = c.posOf(g, p);
    g.teleport(foe, start.add(.{ .x = 300, .y = 0 }));
    const m2 = g.spawnMinion(.melee, 1, 1, start.add(.{ .x = 450, .y = 0 }), false);
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const m2_hp0 = g.w.get(m2, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(m2, .health).?.hp < m2_hp0);

    var saw_q_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == q_dagger_ring_r) {
            saw_q_ring = true;
            break;
        }
    }
    try std.testing.expect(saw_q_ring);

    c.runSim(g, 0.65);

    var dagger_pos: ?Vec2 = null;
    for (g.fields.list) |f| if (f.kind == .pickup and f.owner.eql(p)) {
        try std.testing.expectEqual(@as(u8, 0), f.slot);
        dagger_pos = f.p;
        break;
    };
    try std.testing.expect(dagger_pos != null);

    // Move foe near dagger and Shunpo onto the dagger
    g.teleport(foe, dagger_pos.?.add(.{ .x = 80, .y = 0 }));
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = dagger_pos.? } });
    c.runSim(g, 0.25);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp1);
    try std.testing.expect(h.cd[2] < 2.0);
}

test "Katarina W ghost/MS, R Grievous Wounds, and Voracity takedown reset" {
    const g = try c.testDuel(.katarina);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const h = g.w.get(p, .hero).?;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    g.tick();
    try std.testing.expect(c.kits.ghost(h));
    c.runSim(g, 1.35);
    try std.testing.expect(!c.kits.ghost(h));

    // R Death Lotus applies damage and 60% Grievous Wounds
    g.teleport(foe, c.posOf(g, p).add(.{ .x = 200, .y = 0 }));
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 1.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.grievous));

    // Voracity reduces Q/W/E/R cooldowns by 15s immediately on takedown
    h.cd = .{ 16, 16, 16, 30 };
    c.kits.onHeroTakedown(g, p, foe);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), h.cd[0], 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 15.0), h.cd[3], 0.01);
}
