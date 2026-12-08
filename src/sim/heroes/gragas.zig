//! Gragas — AP bruiser/tank melee fighter with Happy Hour sustain, fermenting Q barrel, W DR + empowered strike, E Body Slam stun, and R Explosive Cask knockback.
const c = @import("common.zig");

const std = c.std;

const passive_heal_pct: f32 = 0.055;
const passive_cd: f32 = 8.0;

const q_barrel_dur: f32 = 4.0;
const q_ferment_time: f32 = 2.0;
const q_slow_dur: f32 = 2.0;
const q_slow = [5]f32{ 0.40, 0.45, 0.50, 0.55, 0.60 };

const w_channel_dur: f32 = 0.75;
const w_dr_dur: f32 = 2.5;
const w_empower_dur: f32 = 5.0;
const w_dr_base = [5]f32{ 0.10, 0.12, 0.14, 0.16, 0.18 };
const w_base_dmg = [5]f32{ 20, 50, 80, 110, 140 };
const w_pct_hp: f32 = 0.07;
const w_wild_cap: f32 = 300.0;
const w_splash_radius: f32 = 250.0;

const e_hit_radius: f32 = 85.0;
const e_hit_refund: f32 = 3.0;
const e_knockback: f32 = 90.0;

const dyn_passive_cd: usize = 0;
const dyn_q_life: usize = 1;
const dyn_q_ferment: usize = 2;
const dyn_q_dmg: usize = 3;
const dyn_w_dr_t: usize = 4;
const dyn_w_dr_val: usize = 5;
const dyn_w_emp_t: usize = 6;
const dyn_e_dmg: usize = 7;
const dyn_r_timer: usize = 8;
const dyn_r_dmg: usize = 9;

const dyn_q_active: usize = 0;
const dyn_q_rank: usize = 1;
const dyn_w_emp_ready: usize = 2;
const dyn_w_rank: usize = 3;
const dyn_e_dashing: usize = 4;
const dyn_e_rank: usize = 5;
const dyn_r_active: usize = 6;
const dyn_q_flags: usize = 7;

const q_flag_queued: u8 = 1;
const q_flag_fermented: u8 = 2;

pub const def: c.data.HeroDef = .{
    .name = "古拉加斯",
    .title = "酒桶",
    .role = "魔法 · 战士/坦克",
    .lore = "醉里乾坤大，一桶定风波；狂饮之后，撞碎千军阵。",
    .passive = .{ "欢乐时光", "施放技能后回复 5.5% 最大生命值（有内置冷却）" },
    .base = .{
        .hp = 640,
        .mp = 400,
        .hp_regen = 1.7,
        .mp_regen = 1.7,
        .ad = 64,
        .armor = 38,
        .mr = 32,
        .attack_speed = 0.675,
        .ms = 340,
        .range = 145,
    },
    .per = .{
        .hp = 115,
        .mp = 47,
        .hp_regen = 0.17,
        .mp_regen = 0.16,
        .ad = 3.5,
        .armor = 4.8,
        .mr = 2.05,
        .as_pct = 0.0205,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "滚动酒桶",
            .desc = "投掷酒桶至目标点，可再次激活引爆并减速 40-60%；发酵越久伤害越高",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .cd_per = 1,
            .mana = 80,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .range = 850,
            .radius = 250,
            .speed = 1000,
            .windup = 0.15,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = q_slow_dur,
        },
        .{
            .name = "醉酒狂暴",
            .desc = "引导 0.75 秒期间获得伤害减免，完成后强化下次普攻附带目标最大生命魔法伤害",
            .kind = .special,
            .style = .buff_shield,
            .cd = 5,
            .cd_per = 0,
            .mana = 30,
            .dmg = 20,
            .dmg_per = 30,
            .ap = 0.70,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
            .buff_dur = w_dr_dur,
        },
        .{
            .name = "肉弹冲击",
            .desc = "向前冲撞，命中首个敌人时停下并击飞眩晕周围敌人 1 秒，返还部分冷却",
            .kind = .special,
            .style = .dash_strike,
            .cd = 14,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 45,
            .ap = 0.60,
            .dtype = .magic,
            .range = 600,
            .radius = 180,
            .speed = 1150,
            .windup = 0,
            .recover = 0.15,
            .cc = .stun,
            .cc_amt = 1,
            .cc_dur = 1.0,
        },
        .{
            .name = "爆炸酒桶",
            .desc = "掷出巨型爆炸酒桶，对范围敌人造成高额魔法伤害并击退 900 距离",
            .kind = .special,
            .style = .ult_control,
            .cd = 100,
            .cd_per = 15,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .ap = 0.80,
            .dtype = .magic,
            .range = 1000,
            .radius = 350,
            .speed = 1800,
            .windup = 0.25,
            .recover = 0.15,
            .push = 900,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_ring,
        .boots,
        .riftmaker,
        .sorc_shoes,
        .zhonyas,
        .rabadons,
        .void_staff,
        .spirit_visage,
    },
};

fn clearTelegraphRing(g: *c.Game, team: u8, at: c.Vec2, radius: f32) void {
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| {
        const fc = fr.get(.fx);
        if (fc.kind == .telegraph_ring and fc.team == team and fc.radius == radius and fr.get(.pos).p.dist(at) < 5.0) {
            g.w.kill(fr.e);
        }
    }
}

fn armBarrel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = d.pt[0];
    d.ent[0] = .none;
    d.u[dyn_q_active] = 2;
    d.f[dyn_q_life] = q_barrel_dur;
    d.f[dyn_q_ferment] = 0;
    if ((d.u[dyn_q_flags] & q_flag_queued) != 0) {
        detonateBarrel(g, e, h);
        return;
    }
    const a = &def.abilities[0];
    const team = c.teamOf(g, e);
    g.fields.clearSlot(g, e, 0);
    if (g.fields.spawnGroundZone(e, team, pos, a.radius, q_barrel_dur, 0, 0, .magic)) |fidx| {
        g.fields.list[fidx].slot = 0;
    }
    g.fx(pos, .{ .kind = .telegraph_ring, .dur = q_ferment_time, .radius = a.radius, .team = team, .color = a.color });
}

fn detonateBarrel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[dyn_q_active] == 0) return;
    const pos = d.pt[0];
    const base_dmg = d.f[dyn_q_dmg];
    const ferment = std.math.clamp(d.f[dyn_q_ferment] / q_ferment_time, 0.0, 1.0);
    const rank = d.u[dyn_q_rank];
    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null) g.w.kill(d.ent[0]);
    d.ent[0] = .none;
    d.u[dyn_q_active] = 0;
    d.u[dyn_q_flags] = 0;
    d.f[dyn_q_life] = 0;
    d.f[dyn_q_ferment] = 0;
    d.f[dyn_q_dmg] = 0;

    const a = &def.abilities[0];
    const team = c.teamOf(g, e);
    g.fields.clearSlot(g, e, 0);
    clearTelegraphRing(g, team, pos, a.radius);
    const r = c.rankIdx(rank, 5);
    const mult = 1.0 + 0.50 * ferment;
    const slow = @min(0.80, q_slow[r] * mult);
    _ = c.circleHit(g, e, pos, a.radius, a, base_dmg * mult, .slow, q_slow_dur, slow, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = a.radius, .a = a, .src = e, .variant = 0 } });
}

fn resolveR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const land = d.pt[1];
    const dmg = d.f[dyn_r_dmg];
    const a = &def.abilities[3];
    const team = c.teamOf(g, e);
    if (!d.ent[1].isNone() and g.w.get(d.ent[1], .proj) != null) g.w.kill(d.ent[1]);
    d.ent[1] = .none;
    d.u[dyn_r_active] = 0;
    d.f[dyn_r_timer] = 0;
    d.f[dyn_r_dmg] = 0;
    clearTelegraphRing(g, team, land, a.radius);

    const targets = c.effect.queryCircle(g, e, team, land, a.radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = a.style,
        });
        c.kits.displace(g, dst, land, a.push);
        _ = c.effect.applyCc(g, e, dst, .knockup, 0.45, 0);
    }
    g.emit(.{ .area = .{ .p = land, .dir = 0, .radius = a.radius, .a = a, .src = e, .push = a.push } });
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[dyn_passive_cd] > 0) d.f[dyn_passive_cd] = @max(0.0, d.f[dyn_passive_cd] - c.dt);

    if (d.u[dyn_q_active] == 1) {
        const proj_alive = !d.ent[0].isNone() and g.w.get(d.ent[0], .proj) != null;
        d.f[dyn_q_life] -= c.dt;
        if (!proj_alive and d.f[dyn_q_life] > c.dt * 2.0) {
            d.u[dyn_q_active] = 0;
            d.u[dyn_q_flags] = 0;
            d.f[dyn_q_life] = 0;
            d.ent[0] = .none;
        } else if (d.f[dyn_q_life] <= 0 or !proj_alive) {
            if (proj_alive) g.w.kill(d.ent[0]);
            armBarrel(g, e, h);
        }
    } else if (d.u[dyn_q_active] == 2) {
        d.f[dyn_q_life] -= c.dt;
        d.f[dyn_q_ferment] = @min(q_ferment_time, d.f[dyn_q_ferment] + c.dt);
        if ((d.u[dyn_q_flags] & q_flag_fermented) == 0 and d.f[dyn_q_ferment] >= q_ferment_time) {
            d.u[dyn_q_flags] |= q_flag_fermented;
            const a = &def.abilities[0];
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = a.radius, .a = a, .src = e, .variant = 1 } });
        }
        if (d.f[dyn_q_life] <= 0) detonateBarrel(g, e, h);
    }

    if (d.f[dyn_w_dr_t] > 0) {
        d.f[dyn_w_dr_t] = @max(0.0, d.f[dyn_w_dr_t] - c.dt);
        if (d.f[dyn_w_dr_t] <= 0) d.f[dyn_w_dr_val] = 0;
    }

    if (d.f[dyn_w_emp_t] > 0) {
        d.f[dyn_w_emp_t] -= c.dt;
        if (d.f[dyn_w_emp_t] <= 0) {
            d.f[dyn_w_emp_t] = 0;
            d.u[dyn_w_emp_ready] = 0;
        }
    }

    if (d.u[dyn_e_dashing] == 1) {
        const pos = c.posOf(g, e);
        const team = c.teamOf(g, e);
        const near = c.effect.queryCircle(g, e, team, pos, e_hit_radius, .{});
        if (near.len > 0) {
            if (g.w.get(e, .mover)) |m| {
                c.movement.stop(m);
                m.dash_t = 0;
                m.dash_slot = 255;
            }
            const a = &def.abilities[2];
            const hits = c.effect.queryCircle(g, e, team, pos, a.radius, .{});
            for (hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = d.f[dyn_e_dmg],
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = a.style,
                });
                c.kits.displace(g, dst, pos, e_knockback);
                _ = c.effect.applyCc(g, e, dst, .stun, a.cc_dur, 1.0);
                _ = c.effect.applyCc(g, e, dst, .knockup, 0.35, 0);
            }
            h.cd[2] = @max(0.0, h.cd[2] - e_hit_refund);
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = a.radius, .a = a, .src = e } });
            d.u[dyn_e_dashing] = 0;
        } else if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) d.u[dyn_e_dashing] = 0;
        } else {
            d.u[dyn_e_dashing] = 0;
        }
    }

    if (d.u[dyn_r_active] == 1) {
        const proj_alive = !d.ent[1].isNone() and g.w.get(d.ent[1], .proj) != null;
        d.f[dyn_r_timer] -= c.dt;
        if (!d.ent[1].isNone() and !proj_alive and d.f[dyn_r_timer] > c.dt * 2.0) {
            clearTelegraphRing(g, c.teamOf(g, e), d.pt[1], def.abilities[3].radius);
            d.u[dyn_r_active] = 0;
            d.f[dyn_r_timer] = 0;
            d.f[dyn_r_dmg] = 0;
            d.ent[1] = .none;
        } else if (d.f[dyn_r_timer] <= 0) {
            resolveR(g, e, h);
        }
    }
}

pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    _ = slot;
    const d = c.dyn(h);
    if (d.f[dyn_passive_cd] > 0) return;
    const hp = g.w.get(e, .health) orelse return;
    _ = c.effect.healUnit(g, e, e, hp.max * passive_heal_pct);
    d.f[dyn_passive_cd] = passive_cd;
}

pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 and c.dynConst(h).u[dyn_q_active] != 0;
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    _ = cursor;
    if (slot == 0) {
        const active = c.dynConst(h).u[dyn_q_active];
        if (active == 2) {
            if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
            detonateBarrel(g, e, h);
            return true;
        } else if (active == 1) {
            if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
            c.dyn(h).u[dyn_q_flags] |= q_flag_queued;
            return true;
        }
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const p = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.spell.origin_slot) {
        0 => {
            if (d.u[dyn_q_active] != 0) detonateBarrel(ctx.g, ctx.e, ctx.h);
            const dist = @min(ctx.cursor.sub(p).len(), ctx.spell.def.range);
            const dir = c.dirTo(p, ctx.cursor);
            const land = p.add(dir.mul(dist));
            d.pt[0] = land;
            d.f[dyn_q_dmg] = ctx.dmg;
            d.u[dyn_q_rank] = ctx.spell.rank;
            d.u[dyn_q_flags] = 0;
            if (dist > 10.0) {
                const flight_t = dist / ctx.spell.def.speed;
                d.ent[0] = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = team,
                    .start = p,
                    .dir = dir,
                    .speed = ctx.spell.def.speed,
                    .range = dist,
                    .width = 65.0,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 55,
                    .blockable = true,
                    .reflectable = false,
                    .arc_h = 0.35,
                    .no_collide = true,
                });
                d.u[dyn_q_active] = 1;
                d.f[dyn_q_life] = flight_t;
            } else {
                armBarrel(ctx.g, ctx.e, ctx.h);
            }
        },
        1 => {
            const r = c.rankIdx(ctx.spell.rank, 5);
            const dr = @min(0.75, w_dr_base[r] + 0.0004 * ctx.stats.ap);
            d.f[dyn_w_dr_t] = w_dr_dur;
            d.f[dyn_w_dr_val] = dr;
            d.u[dyn_w_rank] = ctx.spell.rank;
            c.startChannel(ctx.h, ctx.slot, w_channel_dur, ctx.cursor, .none, true);
        },
        2 => {
            if (c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = ctx.cursor,
                .range = ctx.spell.def.range,
                .speed = ctx.spell.def.speed,
                .wall_mode = .cross_if_landable,
            })) {
                d.u[dyn_e_dashing] = 1;
                d.f[dyn_e_dmg] = ctx.dmg;
                d.u[dyn_e_rank] = ctx.spell.rank;
            }
        },
        3 => {
            const dist = @min(ctx.cursor.sub(p).len(), ctx.spell.def.range);
            const dir = c.dirTo(p, ctx.cursor);
            const land = p.add(dir.mul(dist));
            const flight_t = std.math.clamp(dist / 1200.0, 0.35, 0.55);
            if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face = dir.angle();
            if (!d.ent[1].isNone() and ctx.g.w.get(d.ent[1], .proj) != null) ctx.g.w.kill(d.ent[1]);
            clearTelegraphRing(ctx.g, team, d.pt[1], ctx.spell.def.radius);
            d.pt[1] = land;
            d.f[dyn_r_timer] = flight_t;
            d.f[dyn_r_dmg] = ctx.dmg;
            d.u[dyn_r_active] = 1;
            ctx.g.fx(land, .{
                .kind = .telegraph_ring,
                .dur = flight_t,
                .radius = ctx.spell.def.radius,
                .team = team,
                .color = ctx.spell.def.color,
            });
            if (dist >= 15.0) {
                d.ent[1] = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = team,
                    .start = p,
                    .dir = dir,
                    .speed = dist / flight_t,
                    .range = dist,
                    .width = 80.0,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 75,
                    .blockable = true,
                    .reflectable = false,
                    .arc_h = 3.8,
                    .no_collide = true,
                });
            } else {
                d.ent[1] = .none;
            }
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, target: c.Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 1) {
        const d = c.dyn(h);
        d.u[dyn_w_emp_ready] = 1;
        d.f[dyn_w_emp_t] = w_empower_dur;
        const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = face, .radius = 120.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
    }
}

pub fn damageMult(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    _ = g;
    _ = dst;
    if (dtype == .true_damage) return 1.0;
    const d = c.dynConst(h);
    return if (d.f[dyn_w_dr_t] > 0) @max(0.25, 1.0 - d.f[dyn_w_dr_val]) else 1.0;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[dyn_w_emp_ready] == 1 and d.f[dyn_w_emp_t] > 0;
}

fn wBonusDamage(ap: f32, rank: u8, max_hp: f32, wild: bool) f32 {
    const r = c.rankIdx(rank, 5);
    const pct = @min(if (wild) w_wild_cap else 1e9, max_hp * w_pct_hp);
    return w_base_dmg[r] + 0.70 * ap + pct;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.u[dyn_w_emp_ready] == 0 or d.f[dyn_w_emp_t] <= 0) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const thp = g.w.get(target, .health) orelse return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    return .{
        .magic_bonus = wBonusDamage(st.ap, d.u[dyn_w_rank], thp.max, tu.kind.wild()),
        .hit_style = .buff_shield,
    };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[dyn_w_emp_ready] == 0 or d.f[dyn_w_emp_t] <= 0) return;
    d.u[dyn_w_emp_ready] = 0;
    d.f[dyn_w_emp_t] = 0;

    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const my_pos = c.posOf(g, e);
    const tpos = c.posOf(g, target);
    const dir = c.dirTo(my_pos, tpos).angle();
    const others = c.effect.queryCircle(g, e, c.teamOf(g, e), tpos, w_splash_radius, .{ .exclude = target });
    for (others.slice()) |o| {
        const ohp = g.w.get(o, .health) orelse continue;
        const ou = g.w.get(o, .unit) orelse continue;
        g.hit(.{
            .src = e,
            .dst = o,
            .amount = wBonusDamage(st.ap, d.u[dyn_w_rank], ohp.max, ou.kind.wild()),
            .dtype = .magic,
            .flags = .{ .proc = true },
            .style = .buff_shield,
        });
    }
    g.emit(.{ .area = .{ .p = tpos, .dir = dir, .radius = w_splash_radius, .a = &def.abilities[1], .src = e, .variant = 0 } });
}

pub fn aiCombo(
    g: *c.Game,
    e: c.Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: c.Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: c.Vec2,
    vel: c.Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    _ = st;
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => {
            if (d.u[dyn_q_active] == 2) {
                const bd = tp.dist(d.pt[0]);
                if (bd <= a.radius * 0.9 or (d.f[dyn_q_life] < 0.25 and bd <= a.radius + 60)) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = d.pt[0] } });
                    return true;
                }
                return false;
            } else if (d.u[dyn_q_active] == 1) {
                return false;
            }
            if (dist <= a.range * 0.9) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
                return true;
            }
        },
        1 => if (dist <= 450 and d.u[dyn_w_emp_ready] == 0 and !d.channel.active) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.1)) } });
            return true;
        },
        3 => if (dist <= a.range * 0.92 and (ehp.hp < ehp.max * 0.70 or my_hp.hp < my_hp.max * 0.55)) {
            const away_or_insec = if (my_hp.hp < my_hp.max * 0.35)
                tp.sub(c.dirTo(p, tp).mul(120))
            else
                tp.add(c.dirTo(p, tp).mul(120));
            g.command(e, .{ .cast = .{ .slot = 3, .at = away_or_insec } });
            return true;
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------------- tests

fn setupDummy(g: *c.Game, foe: c.Entity, at: c.Vec2) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, at);
    c.runSim(g, 0.05);
    if (g.w.get(foe, .health)) |hp| hp.hp = hp.max;
    if (g.w.get(foe, .hero)) |fh| fh.mp = g.w.get(foe, .stats).?.mp;
    if (g.w.get(g.player, .health)) |hp| hp.hp = hp.max;
    if (g.w.get(g.player, .hero)) |ph| ph.mp = g.w.get(g.player, .stats).?.mp;
}

test "gragas passive heals 5.5% max hp on cast and respects cooldown" {
    const g = try c.testDuel(.gragas);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, c.posOf(g, p).add(.{ .x = 300, .y = 0 }));

    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.5;
    const before = hp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    try std.testing.expect(hp.hp > before + hp.max * 0.045);

    const after_first = hp.hp;
    hp.hp = hp.max * 0.5;
    const reset_hp = hp.hp;
    c.runSim(g, 0.85);
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.05);
    // Still on passive cooldown (< 8s), should only have minor hp_regen, not 5.5% burst
    try std.testing.expect(after_first > before + hp.max * 0.045);
    try std.testing.expect(hp.hp < reset_hp + hp.max * 0.02);
}

test "gragas Q rolls barrel, lands field + telegraph, ferments, and detonates on recast with slow" {
    const g = try c.testDuel(.gragas);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const foe_pos = c.posOf(g, p).add(.{ .x = 400, .y = 0 });
    setupDummy(g, foe, foe_pos);

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.30); // past windup -> barrel rolling in flight
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(g.w.get(p, .hero).?).u[dyn_q_active]);

    c.runSim(g, 0.35); // lands -> ground_zone field + telegraph_ring
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(g.w.get(p, .hero).?).u[dyn_q_active]);
    var saw_q_field = false;
    for (g.fields.list) |fl| if (fl.kind == .ground_zone and fl.owner.eql(p) and fl.slot == 0) {
        saw_q_field = true;
    };
    try std.testing.expect(saw_q_field);
    var saw_q_tele = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == def.abilities[0].radius) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);

    // Ferment for 1.2s then detonate via Q2 recast
    c.runSim(g, 1.2);
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(g.w.get(p, .hero).?).u[dyn_q_active]);
    try std.testing.expect(fhp.hp < hp0 - 150.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "gragas W reduces incoming damage during channel and empowers next basic attack" {
    const g = try c.testDuel(.gragas);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, c.posOf(g, p).add(.{ .x = 120, .y = 0 }));

    // Cast W -> immediate DR
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    const mult = damageMult(g, p, g.w.get(p, .hero).?, .magic);
    try std.testing.expect(mult < 0.85);

    // Wait past 0.75s channel -> empowered attack ready
    c.runSim(g, 0.80);
    try std.testing.expect(empoweredAttack(g.w.get(p, .hero).?));

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    c.runSim(g, 0.05);
    try std.testing.expect(!empoweredAttack(g.w.get(p, .hero).?));
    try std.testing.expect(fhp.hp < hp0 - 120.0);
}

test "gragas E Body Slam dashes, collides, deals damage, and stuns + knocks up" {
    const g = try c.testDuel(.gragas);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const foe_pos = c.posOf(g, p).add(.{ .x = 320, .y = 0 });
    setupDummy(g, foe, foe_pos);

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos.add(.{ .x = 200, .y = 0 }) } });
    c.runSim(g, 0.45);
    try std.testing.expect(fhp.hp < hp0 - 100.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "gragas R Explosive Cask arcs with telegraph, damages, and knocks back enemy" {
    const g = try c.testDuel(.gragas);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const p0 = c.posOf(g, p);
    const foe_pos = p0.add(.{ .x = 350, .y = 0 });
    setupDummy(g, foe, foe_pos);

    const fhp = g.w.get(foe, .health).?;
    const hp0 = fhp.hp;
    // Cast slightly in front of foe so knockback pushes foe further away (+X)
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos.add(.{ .x = -60, .y = 0 }) } });
    c.runSim(g, 0.35);
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == def.abilities[3].radius) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    var saw_r_proj = false;
    var pq_r = g.w.query(&.{.proj});
    while (pq_r.next()) |r| if (r.get(.proj).src.eql(p) and r.get(.proj).arc_h > 2.0) {
        saw_r_proj = true;
    };
    try std.testing.expect(saw_r_proj);

    c.runSim(g, 0.75);
    try std.testing.expect(fhp.hp < hp0 - 150.0);
    try std.testing.expect(c.posOf(g, foe).dist(foe_pos) > 300.0);
}
