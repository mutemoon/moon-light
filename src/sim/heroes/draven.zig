//! Draven (The Glorious Executioner): Adoration stacks & gold cash-in, catchable Spinning Axes resetting W, Blood Rush ghost, Stand Aside knock-aside, global Whirling Death execute.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const axe_hold_dur: f32 = 5.8;
const axe_max_held: u8 = 2;
const axe_pickup_radius: f32 = 75;
const axe_air_dur: f32 = 1.05;
const axe_ground_dur: f32 = 0.75;
const axe_pickup_tag: u8 = 71;
const axe_catch_dist: f32 = axe_pickup_radius + 55.0;
const blood_rush_ms_dur: f32 = 1.5;
const blood_rush_as_dur: f32 = 3.0;
const stand_aside_range: f32 = 1100;
const stand_aside_half_w: f32 = 130;
const stand_aside_speed: f32 = 1400;
const stand_aside_push: f32 = 180;
const whirling_lateral_off: f32 = 65;
const whirling_hit_turn_delay: f32 = 0.35;

pub const def: data.HeroDef = .{
    .name = "德莱文",
    .title = "荣耀行刑官",
    .role = "射手",
    .lore = "在聚光灯下挥舞双斧的处刑射手，接住回旋飞斧不断叠加崇拜并在击杀时兑现赏金。",
    .passive = .{
        "德莱文联盟",
        "接住旋转飞斧或击杀单位获得崇拜层数；击杀敌方英雄时消耗所有层数获得额外金币。",
    },
    .base = .{
        .hp = 675,
        .mp = 360,
        .hp_regen = 0.75,
        .mp_regen = 1.6,
        .ad = 62,
        .armor = 29,
        .mr = 30,
        .attack_speed = 0.679,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 104,
        .mp = 39,
        .hp_regen = 0.14,
        .mp_regen = 0.13,
        .ad = 3.6,
        .armor = 4.5,
        .mr = 1.3,
        .as_pct = 0.027,
    },
    .projectile_speed = 1700,
    .visual_base = .brawl,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .bloodthirster, .berserkers, .infinity_edge, .trinity_force, .eclipse, .bastionbreaker },
    .abilities = .{
        .{
            .name = "旋转飞斧",
            .desc = "强化下次普攻造成额外物理伤害并使斧头弹落地面，接住后刷新 W 冷却并最多维持两把飞斧。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 12,
            .cd_per = 1,
            .mana = 45,
            .dmg = 40,
            .dmg_per = 5,
            .dtype = .physical,
            .range = 550,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "血性冲刺",
            .desc = "获得衰减移动速度、攻击速度与幽灵状态；接住飞斧会立即重置本技能冷却。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 12,
            .cd_per = 0,
            .mana = 40,
            .dtype = .physical,
            .range = 550,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "开道利斧",
            .desc = "沿直线投出双斧，造成物理伤害并将命中敌人向两侧击退并减速 2 秒。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 18,
            .cd_per = 1,
            .mana = 70,
            .dmg = 75,
            .dmg_per = 35,
            .dtype = .physical,
            .range = stand_aside_range,
            .radius = stand_aside_half_w,
            .speed = 1400,
            .cc = .slow,
            .cc_amt = 0.2,
            .cc_dur = 2.0,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "冷血追猎",
            .desc = "向全图发射回旋双斧造成物理伤害，生命值低于崇拜层数的敌方英雄将被直接处决。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 10,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .dtype = .physical,
            .range = 14000,
            .radius = 120,
            .speed = 2200,
            .pierce = true,
            .windup = 0.4,
            .recover = 0.1,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r: f32 = @floatFromInt(if (slot < 4 and h.rank[slot] > 0) h.rank[slot] - 1 else 0);
    return switch (slot) {
        0 => 45.0,
        1 => @max(20.0, 40.0 - 5.0 * r),
        2 => 70.0,
        3 => 100.0,
        else => 0,
    };
}

pub fn ghost(h: *const comp.Hero) bool {
    return h.kit.dyn.f[1] > 0;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.kit.dyn.u[0] > 0 and h.kit.dyn.f[0] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[0] == 0 or h.kit.dyn.f[0] <= 0) return .{};
    h.kit.dyn.f[0] = axe_hold_dur;
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};

    const st = g.w.get(e, .stats).?.*;
    const rank = @max(1, h.rank[0]);
    const rk: f32 = @floatFromInt(rank - 1);
    const base_bonus = 40.0 + 5.0 * rk;
    const ad_ratio = 0.75 + 0.10 * rk;
    const bonus_dmg = base_bonus + ad_ratio * bonusAd(h, st);

    h.kit.dyn.u[0] -= 1;
    h.kit.dyn.u[1] +|= 1;
    return .{ .bonus = bonus_dmg, .hit_style = .arc_slash, .vfx_slot = 0, .vfx_variant = 0 };
}

fn spawnAxePickup(g: *Game, e: Entity, dst: Entity, h: *comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    const dst_pos = c.posOf(g, dst);
    const m = g.w.get(e, .mover);
    const raw_drop = if (m != null and m.?.moving) blk: {
        const dir = c.dirTo(pos, m.?.goal);
        break :blk pos.add(dir.mul(140.0));
    } else blk: {
        const angle = g.prng.random().float(f32) * std.math.pi * 2.0;
        break :blk pos.add(Vec2.fromAngle(angle).mul(55.0));
    };
    const drop_pos = g.nav.snap(raw_drop);
    const hit_dir = c.dirTo(pos, dst_pos);
    g.emit(.{ .area = .{ .p = dst_pos, .dir = hit_dir.angle(), .radius = 85, .a = &def.abilities[0], .src = e, .variant = 2 } });

    const bounce_dist = @max(10.0, dst_pos.dist(drop_pos));
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = dst_pos,
        .dir = c.dirTo(dst_pos, drop_pos),
        .speed = @max(80.0, bounce_dist / axe_air_dur),
        .range = bounce_dist,
        .width = 40,
        .dmg = 0,
        .dtype = .physical,
        .pierce = true,
        .ability = &def.abilities[0],
        .color = def.abilities[0].color,
        .size = 48,
        .blockable = false,
        .reflectable = false,
        .arc_h = 3.8,
        .no_collide = true,
        .vfx_variant = 1,
    });

    const slot_idx = g.fields.spawnGroundZone(e, u.team, drop_pos, axe_pickup_radius, axe_air_dur + 0.05, 0, 0, .physical) orelse return;
    g.fields.list[slot_idx].slot = 0;
    g.fields.list[slot_idx].tag = axe_pickup_tag;
    const track_i: usize = if (h.kit.dyn.u[4] == 0) 0 else if (h.kit.dyn.u[5] == 0) 1 else blk: {
        const next = h.kit.dyn.u[6] & 1;
        h.kit.dyn.u[6] ^= 1;
        break :blk next;
    };
    h.kit.dyn.u[4 + track_i] = @intCast(slot_idx + 1);
    h.kit.dyn.pt[track_i] = drop_pos;
    h.kit.dyn.f[2 + track_i] = axe_air_dur;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.basic and !flags.proc and h.kit.dyn.u[1] > 0) {
        h.kit.dyn.u[1] -= 1;
        spawnAxePickup(g, src, dst, h);
        return;
    }

    var is_e_hit = false;
    if (flags.ability and !flags.proc and !h.kit.dyn.ent[1].isNone()) {
        if (g.w.get(h.kit.dyn.ent[1], .proj)) |ep| {
            if (ep.nhits > h.kit.dyn.u[7] and ep.hits[ep.nhits - 1].eql(dst)) {
                h.kit.dyn.u[7] = ep.nhits;
                is_e_hit = true;
                const dir = ep.dir;
                const perp = Vec2.init(-dir.y, dir.x);
                const dp = c.posOf(g, dst);
                const src_p = c.posOf(g, src);
                const along = dp.sub(src_p).dot(dir);
                const on_line = src_p.add(dir.mul(along));
                const push_origin = if (dp.dist(on_line) < 5.0) on_line.sub(perp.mul(10.0)) else on_line;
                c.effect.displaceUnit(g, dst, push_origin, stand_aside_push);
                const e_rk: f32 = @floatFromInt(@max(1, h.rank[2]) - 1);
                _ = c.effect.applyCc(g, src, dst, .slow, 2.0, 0.20 + 0.05 * e_rk);
            }
        }
    }

    if (!is_e_hit and flags.ability and !flags.proc and tu.kind == .hero and h.kit.dyn.f[4] > 0) {
        if (h.kit.dyn.f[6] <= 0) {
            if (!h.kit.dyn.ent[0].isNone()) {
                if (g.w.get(h.kit.dyn.ent[0], .proj)) |rp| {
                    if (rp.mode == .boomerang_out) h.kit.dyn.f[6] = whirling_hit_turn_delay;
                }
            }
        }
        if (h.kit.dyn.perm_u > 0) {
            const dhp = g.w.get(dst, .health) orelse return;
            const thresh: f32 = @floatFromInt(h.kit.dyn.perm_u);
            if (dhp.hp > 0 and dhp.hp <= thresh) {
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = dhp.hp + dhp.shield + 100.0,
                    .dtype = .true_damage,
                    .flags = .{ .ability = true, .proc = true },
                    .style = .ult_burst,
                });
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    switch (victim_kind) {
        .hero => {
            const stacks: f32 = @floatFromInt(kh.kit.dyn.perm_u);
            const bonus_gold = 25.0 + 2.0 * stacks;
            const at: ?Vec2 = if (g.w.get(victim, .pos)) |vp| vp.p else if (g.w.get(killer, .pos)) |kp| kp.p else null;
            g.giveGold(killer, bonus_gold, at);
            kh.kit.dyn.perm_u = 0;
        },
        .melee, .ranged, .siege, .tower, .barracks => kh.kit.dyn.perm_u +|= 1,
        else => if (victim_kind.wild()) {
            kh.kit.dyn.perm_u +|= 1;
        },
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.perm_u /= 2;
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.u[2] = 0;
    h.kit.dyn.u[3] = 0;
    h.kit.dyn.f[0] = 0;
    h.kit.dyn.f[1] = 0;
    h.kit.dyn.f[4] = 0;
    h.kit.dyn.f[6] = 0;
    h.kit.dyn.ent[0] = .none;
    h.kit.dyn.ent[1] = .none;
    h.kit.dyn.ent[2] = .none;
    h.kit.dyn.ent[3] = .none;
    g.fields.clearSlot(g, e, 0);
}

fn catchAxe(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2) void {
    h.kit.dyn.u[0] = @min(axe_max_held, h.kit.dyn.u[0] + 1);
    h.kit.dyn.f[0] = axe_hold_dur;
    h.kit.dyn.perm_u +|= 1;
    h.cd[1] = 0;
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = axe_pickup_radius, .a = &def.abilities[0], .src = e, .variant = 1 } });
}

fn reverseWhirlingDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.ent[0].isNone()) return;
    const main_p = g.w.get(h.kit.dyn.ent[0], .proj) orelse return;
    if (main_p.mode != .boomerang_out) return;
    const turn_p = c.posOf(g, h.kit.dyn.ent[0]);
    const dir_ang = main_p.dir.angle();
    for ([_]usize{ 0, 2, 3 }) |idx| {
        if (h.kit.dyn.ent[idx].isNone()) continue;
        if (g.w.get(h.kit.dyn.ent[idx], .proj)) |p| {
            if (p.mode == .boomerang_out) {
                p.mode = .boomerang_back;
                p.pierce = true;
                p.nhits = 0;
                p.hits = @splat(.none);
                p.dmg = if (p.return_dmg > 0) p.return_dmg else p.dmg;
                p.dtype = p.return_dtype;
            }
        }
    }
    h.kit.dyn.u[2] = 1;
    h.kit.dyn.f[6] = 0;
    g.emit(.{ .area = .{ .p = turn_p, .dir = dir_ang, .radius = 160, .a = &def.abilities[3], .src = e, .variant = 1 } });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const pos = c.posOf(g, e);
    const alive = g.aliveUnit(e) != null;

    if (h.cast.slot == 2) {
        if (h.kit.dyn.u[3] != 1) {
            h.kit.dyn.u[3] = 1;
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = stand_aside_range,
                .width = stand_aside_half_w,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(stand_aside_range)),
                .team = c.teamOf(g, e),
                .color = def.abilities[2].color,
            });
        }
    } else if (h.cast.slot == 3) {
        if (h.kit.dyn.u[3] != 2) {
            h.kit.dyn.u[3] = 2;
            const dir = c.dirTo(pos, h.cast.at);
            const vis_range = @min(std.math.clamp(h.cast.at.dist(pos) + 800.0, 2200.0, 14000.0), 3600.0);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = vis_range,
                .width = 120.0,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(vis_range)),
                .team = c.teamOf(g, e),
                .color = def.abilities[3].color,
            });
        }
    } else {
        h.kit.dyn.u[3] = 0;
    }

    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = @max(0.0, h.kit.dyn.f[1] - c.dt);
    }

    if (h.kit.dyn.u[0] > 0) {
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.f[0] = 0;
        }
    }

    if (!h.kit.dyn.ent[1].isNone() and g.w.get(h.kit.dyn.ent[1], .proj) == null) {
        h.kit.dyn.ent[1] = .none;
        h.kit.dyn.u[7] = 0;
    }

    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        if (h.kit.dyn.ent[0].isNone() or g.w.get(h.kit.dyn.ent[0], .proj) == null) {
            for ([_]usize{ 2, 3 }) |idx| {
                if (!h.kit.dyn.ent[idx].isNone() and g.w.get(h.kit.dyn.ent[idx], .proj) != null) {
                    g.w.kill(h.kit.dyn.ent[idx]);
                }
                h.kit.dyn.ent[idx] = .none;
            }
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.f[6] = 0;
            h.kit.dyn.u[2] = 0;
        } else if (g.w.get(h.kit.dyn.ent[0], .proj)) |rp| {
            if (rp.mode == .boomerang_back and h.kit.dyn.u[2] == 0) {
                for ([_]usize{ 2, 3 }) |idx| {
                    if (!h.kit.dyn.ent[idx].isNone()) {
                        if (g.w.get(h.kit.dyn.ent[idx], .proj)) |sp| {
                            sp.mode = .boomerang_back;
                            sp.pierce = true;
                        }
                    }
                }
                h.kit.dyn.u[2] = 1;
                h.kit.dyn.f[6] = 0;
                g.emit(.{ .area = .{ .p = c.posOf(g, h.kit.dyn.ent[0]), .dir = rp.dir.angle(), .radius = 160, .a = &def.abilities[3], .src = e, .variant = 1 } });
            } else if (rp.mode == .boomerang_out and h.kit.dyn.f[6] > 0) {
                h.kit.dyn.f[6] -= c.dt;
                if (h.kit.dyn.f[6] <= 0) {
                    reverseWhirlingDeath(g, e, h);
                }
            }
        }
    }

    for (0..2) |i| {
        const slot_plus1 = h.kit.dyn.u[4 + i];
        if (slot_plus1 == 0) continue;
        const idx: usize = slot_plus1 - 1;
        const fld = &g.fields.list[idx];
        if (fld.kind == .ground_zone and fld.owner.eql(e) and fld.tag == axe_pickup_tag) {
            h.kit.dyn.f[2 + i] -= c.dt;
            if (h.kit.dyn.f[2 + i] <= 0) {
                const drop_pos = h.kit.dyn.pt[i];
                const team = fld.team;
                fld.* = .{};
                if (alive and pos.dist(drop_pos) <= axe_catch_dist) {
                    catchAxe(g, e, h, pos);
                    h.kit.dyn.u[4 + i] = 0;
                    h.kit.dyn.f[2 + i] = 0;
                    h.kit.dyn.pt[i] = .{};
                } else if (g.fields.spawnPickup(e, team, drop_pos, axe_pickup_radius, axe_ground_dur, 0, 1, 1.0, axe_pickup_tag)) |pidx| {
                    g.fields.list[pidx].slot = 0;
                    h.kit.dyn.u[4 + i] = @intCast(pidx + 1);
                    h.kit.dyn.f[2 + i] = axe_ground_dur;
                } else {
                    h.kit.dyn.u[4 + i] = 0;
                    h.kit.dyn.f[2 + i] = 0;
                    h.kit.dyn.pt[i] = .{};
                }
            }
        } else if (fld.kind == .pickup and fld.owner.eql(e) and fld.tag == axe_pickup_tag) {
            h.kit.dyn.f[2 + i] = fld.left;
        } else {
            if (alive and h.kit.dyn.f[2 + i] > c.dt * 1.5 and pos.dist(h.kit.dyn.pt[i]) <= axe_catch_dist) {
                catchAxe(g, e, h, pos);
            }
            h.kit.dyn.u[4 + i] = 0;
            h.kit.dyn.f[2 + i] = 0;
            h.kit.dyn.pt[i] = .{};
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 3 or h.kit.dyn.ent[0].isNone()) return false;
    const p = g.w.get(h.kit.dyn.ent[0], .proj) orelse return false;
    if (p.mode != .boomerang_out) return false;
    reverseWhirlingDeath(g, e, h);
    return true;
}

fn applyBloodRushStats(b: *comp.Buffs, src: Entity, as_bonus: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.stats.as_pct > 0) {
            x.stats.as_pct = as_bonus;
            x.time = blood_rush_as_dur;
            return;
        }
    }
    b.add(.{
        .kind = .stats,
        .stats = .{ .as_pct = as_bonus },
        .time = blood_rush_as_dur,
        .src = src,
    });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const rank = @max(1, ctx.spell.rank);
    const rk: f32 = @floatFromInt(rank - 1);
    const b_ad = bonusAd(h, ctx.stats);

    switch (ctx.slot) {
        0 => {
            h.kit.dyn.u[0] = @min(axe_max_held, h.kit.dyn.u[0] + 1);
            h.kit.dyn.f[0] = axe_hold_dur;
        },
        1 => {
            const b = g.w.get(e, .buffs) orelse return;
            const ms_bonus = 0.50 + 0.05 * rk;
            const as_bonus = 0.20 + 0.05 * rk;
            b.add(.{ .kind = .ms, .value = ms_bonus, .time = blood_rush_ms_dur, .dur = blood_rush_ms_dur });
            applyBloodRushStats(b, e, as_bonus);
            h.kit.dyn.f[1] = blood_rush_ms_dur;
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const e_dmg = 75.0 + 35.0 * rk + 0.50 * b_ad;
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = stand_aside_speed,
                .range = stand_aside_range,
                .width = stand_aside_half_w,
                .dmg = e_dmg,
                .dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 64,
            });
            h.kit.dyn.ent[1] = proj;
            h.kit.dyn.u[7] = 0;
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const perp = Vec2.init(-dir.y, dir.x);
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const ad_ratio = 1.10 + 0.20 * rk;
            const r_dmg = 200.0 + 100.0 * rk + ad_ratio * b_ad;
            const travel_range = std.math.clamp(ctx.cursor.dist(pos) + 800.0, 2200.0, 14000.0);
            const start = pos.add(dir.mul(rad));
            const proj = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = 2200,
                .range = travel_range,
                .width = 120,
                .dmg = r_dmg,
                .return_dmg = r_dmg,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 64,
                .vfx_variant = 0,
            });
            const proj_l = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = team,
                .start = start.add(perp.mul(whirling_lateral_off)),
                .dir = dir,
                .speed = 2200,
                .range = travel_range,
                .width = 60,
                .dmg = 0,
                .return_dmg = 0,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 64,
                .blockable = false,
                .reflectable = false,
                .vfx_variant = 1,
            });
            if (g.w.get(proj_l, .proj)) |pl| pl.no_collide = true;
            const proj_r = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = team,
                .start = start.sub(perp.mul(whirling_lateral_off)),
                .dir = dir,
                .speed = 2200,
                .range = travel_range,
                .width = 60,
                .dmg = 0,
                .return_dmg = 0,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 64,
                .blockable = false,
                .reflectable = false,
                .vfx_variant = 1,
            });
            if (g.w.get(proj_r, .proj)) |pr| pr.no_collide = true;
            h.kit.dyn.ent[0] = proj;
            h.kit.dyn.ent[2] = proj_l;
            h.kit.dyn.ent[3] = proj_r;
            h.kit.dyn.f[4] = 15.0;
            h.kit.dyn.f[6] = 0;
            h.kit.dyn.u[2] = 0;
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *comp.Hero,
    st: *data.Stats,
    p: Vec2,
    slot: u8,
    a: *const data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const comp.Health,
) bool {
    _ = st;
    switch (slot) {
        0 => if (h.kit.dyn.u[0] < axe_max_held and dist <= 850) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        1 => if (dist <= 750) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        3 => if (dist <= 3200 and ehp.hp < ehp.max * 0.65) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.3)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "draven kit: Q spinning axe + catch resets W + Adoration cash-in, E knock-aside, R boomerang execute" {
    if (comptime !@hasField(data.HeroKind, "draven")) return;
    const g = try c.testDuel(@field(data.HeroKind, "draven"));
    defer g.destroy();

    const enemy = g.heroes[1][0];
    while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
    g.teleport(enemy, .{ .x = 6700, .y = 7000 });
    g.tick();

    const ph = g.w.get(g.player, .hero).?;

    // Q empowers attack, W put on CD; hitting target launches parabolic bounce axe + catch zone; catching resets W CD and grants Adoration
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    try std.testing.expect(empoweredAttack(ph));
    try std.testing.expect(ph.cd[1] > 0);

    g.command(g.player, .{ .attack = enemy });
    c.runSim(g, 0.30);
    var saw_q_proj = false;
    var pq0 = g.w.query(&.{ .proj });
    while (pq0.next()) |pr| {
        if (pr.get(.proj).src.eql(g.player) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).vfx_variant == 0) {
            saw_q_proj = true;
        }
    }
    try std.testing.expect(saw_q_proj);
    c.runSim(g, 0.40);
    var saw_bounce = false;
    var pq = g.w.query(&.{ .proj });
    while (pq.next()) |pr| {
        if (pr.get(.proj).src.eql(g.player) and pr.get(.proj).arc_h > 2.0 and pr.get(.proj).vfx_variant == 1) {
            saw_bounce = true;
        }
    }
    try std.testing.expect(saw_bounce);

    c.runSim(g, 1.1);
    try std.testing.expect(ph.kit.dyn.perm_u >= 1);
    try std.testing.expectEqual(@as(f32, 0), ph.cd[1]);

    // E emits telegraph_rect during windup, fires projectile, knocks aside and slows
    const ep0 = c.posOf(g, enemy);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = ep0 } });
    c.runSim(g, 0.10);
    var saw_e_rect = false;
    var fq_e = g.w.query(&.{ .fx });
    while (fq_e.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == stand_aside_half_w) saw_e_rect = true;
    }
    try std.testing.expect(saw_e_rect);
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

    // R emits telegraph_rect during windup, fires twin boomerangs, executes + Adoration gold cash-in
    ph.kit.dyn.perm_u = 100;
    const gold0 = ph.gold;
    g.w.get(enemy, .health).?.hp = 80;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 0.10);
    var saw_r_rect = false;
    var fq_r = g.w.query(&.{ .fx });
    while (fq_r.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == 120.0) saw_r_rect = true;
    }
    try std.testing.expect(saw_r_rect);
    c.runSim(g, 0.90);
    try std.testing.expect(!g.w.get(enemy, .unit).?.alive);
    try std.testing.expectEqual(@as(u16, 0), ph.kit.dyn.perm_u);
    try std.testing.expect(ph.gold > gold0 + 200);
}
