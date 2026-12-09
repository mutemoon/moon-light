//! Pantheon (潘森) — The Unbreakable Spear: 5-stack Mortal Will, Q tap/charged spear, W leap stun + 3-hit empower, E directional damage immunity + cone slam, R Grand Starfall.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const f_q_charge_t: usize = 0;
const f_q_thrown_dmg: usize = 1;
const f_emp_w_t: usize = 2;
const f_e_tick_acc: usize = 3;
const f_e_dmg_frac: usize = 4;
const f_r_t: usize = 5;
const f_r_dmg: usize = 6;
const f_r_skid_t: usize = 7;
const f_e_ms_t: usize = 8;
const f_w_leap_t: usize = 9;
const f_r_air_t: usize = 10;

const u_init_done: usize = 0;
const u_was_recalling: usize = 1;
const u_stacks: usize = 2;
const u_q_charge: usize = 3; // 0=idle, 1=charging_early, 2=releasing_auto, 3=charging_ready
const u_q_mode: usize = 4; // 0=none, 1=quick_thrust, 2=charged_throw
const u_q_emp: usize = 5;
const u_q_thrown_hits: usize = 6;
const u_flags: usize = 7;

const flag_w_dashing: u8 = 1 << 0;
const flag_w_emp: u8 = 1 << 1;
const flag_e_emp: u8 = 1 << 2;
const flag_r_active: u8 = 1 << 3;
const r_rank_shift: u3 = 4;
const r_rank_mask: u8 = 0b0011_0000;
const flag_r_spear_dropped: u8 = 1 << 6;
const flag_r_meteor_dropped: u8 = 1 << 7;

const pt_q_cursor: usize = 0;
const pt_r_land: usize = 1;
const pt_r_crash: usize = 2;

const ent_w_target: usize = 0;

const cone_half_angle: f32 = std.math.pi / 6.0; // 60 deg full cone -> 30 deg half-angle
const r_descent_dur: f32 = 0.90;
const r_skid_dist: f32 = 300.0;

pub const def: c.data.HeroDef = .{
    .name = "潘森",
    .title = "不灭之矛",
    .role = "近战 · 战士 / 刺客",
    .lore = "阿崔斯承受星灵坠落之痛却未曾屈膝，以凡人之躯挥起不灭之矛。",
    .passive = .{ "不死之志", "普攻或施放技能获得 1 层斗志（上限 5 层）；满层时强化下一个基础技能；开局、回城与重生时回满" },
    .base = .{
        .hp = 650,
        .mp = 317,
        .hp_regen = 1.5,
        .mp_regen = 1.5,
        .ad = 64,
        .armor = 40,
        .mr = 28,
        .attack_speed = 0.658,
        .ms = 345,
        .range = 175,
    },
    .per = .{
        .hp = 109,
        .mp = 31,
        .hp_regen = 0.13,
        .mp_regen = 0.09,
        .ad = 3.3,
        .armor = 4.95,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .style = .arc_slash,
            .windup = 0.25,
            .recover = 0.10,
            .name = "彗星矛",
            .desc = "瞬按突刺返还 60% 冷却；蓄力投掷长矛对低血目标增伤（穿透后续减半）；满斗志附加额外物理伤害",
            .kind = .special,
            .cd = 11,
            .cd_per = 0.75,
            .mana = 25,
            .dmg = 70,
            .dmg_per = 30,
            .ap = 0.50,
            .dtype = .physical,
            .range = 1200,
            .radius = 60,
            .speed = 2200,
        },
        .{
            .style = .vault,
            .windup = 0,
            .recover = 0.12,
            .name = "盾牌跃击",
            .desc = "跃向目标造成最大生命百分比物理伤害并眩晕 1 秒，重置普攻；满斗志使下次普攻连击 3 次",
            .kind = .special,
            .cd = 13,
            .cd_per = 1,
            .mana = 55,
            .dtype = .physical,
            .range = 600,
            .cc = .stun,
            .cc_amt = 1,
            .cc_dur = 1.0,
        },
        .{
            .style = .wall_field,
            .windup = 0,
            .recover = 0.10,
            .name = "圣盾庇护",
            .desc = "举盾引导 1.5 秒免疫正面非塔伤害并持续扇形打击（总伤上限 100% 攻击）；可提前再按结束并猛击",
            .kind = .special,
            .cd = 22,
            .cd_per = 1,
            .mana = 80,
            .dtype = .physical,
            .range = 525,
            .radius = cone_half_angle,
        },
        .{
            .style = .ult_burst,
            .windup = 0.50,
            .recover = 0.20,
            .name = "天崩地裂",
            .desc = "标记目标区域后飞跃降落，对范围内敌人造成魔法伤害并减速 40%–60%（2 秒）",
            .kind = .special,
            .cd = 160,
            .cd_per = 20,
            .mana = 100,
            .dmg = 250,
            .dmg_per = 150,
            .ap = 0.80,
            .dtype = .magic,
            .range = 5500,
            .radius = 350,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .boots,
        .eclipse,
        .merc_treads,
        .sundered_sky,
        .black_cleaver,
        .deaths_dance,
        .steraks_gage,
    },
};

fn baseAdAtLevel(level: u8) f32 {
    const lv: f32 = @floatFromInt(level -| 1);
    return def.base.ad + def.per.ad * lv;
}

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - baseAdAtLevel(h.level));
}

fn hasFlag(h: *const c.comp.Hero, flag: u8) bool {
    return (c.dynConst(h).u[u_flags] & flag) != 0;
}

fn setFlag(h: *c.comp.Hero, flag: u8, on: bool) void {
    const d = c.dyn(h);
    if (on) d.u[u_flags] |= flag else d.u[u_flags] &= ~flag;
}

fn getRRank(h: *const c.comp.Hero) u8 {
    return @max(1, (c.dynConst(h).u[u_flags] & r_rank_mask) >> r_rank_shift);
}

fn setRRank(h: *c.comp.Hero, rank: u8) void {
    const d = c.dyn(h);
    const clamped: u8 = @intCast(std.math.clamp(rank, 1, 3));
    d.u[u_flags] = (d.u[u_flags] & ~r_rank_mask) | (clamped << r_rank_shift);
}

fn addStacks(h: *c.comp.Hero, n: u8) void {
    const d = c.dyn(h);
    d.u[u_stacks] = @min(5, d.u[u_stacks] +| n);
}

fn consumeOrGainStack(h: *c.comp.Hero) bool {
    const d = c.dyn(h);
    if (d.u[u_stacks] >= 5) {
        d.u[u_stacks] = 0;
        return true;
    }
    addStacks(h, 1);
    return false;
}

fn findWEnemy(g: *Game, e: Entity, pos: Vec2, cursor: Vec2) Entity {
    const my_team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, my_team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > 600.0) continue;
        const score = tp.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn findWWard(g: *const Game, pos: Vec2, cursor: Vec2) ?Vec2 {
    var best: ?Vec2 = null;
    var best_score: f32 = std.math.floatMax(f32);
    for (g.wards.list) |w| {
        if (!w.active) continue;
        if (w.p.dist(pos) > 600.0) continue;
        const score = w.p.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = w.p;
        }
    }
    return best;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 1) {
        const pos = c.posOf(g, e);
        const cur = cursor orelse pos;
        if (!findWEnemy(g, e, pos, cur).isNone()) return true;
        return findWWard(g, pos, cur) != null;
    }
    return true;
}

fn isQCharging(d: *const c.kits.DynState) bool {
    return d.u[u_q_charge] == 1 or d.u[u_q_charge] == 3;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (isQCharging(d)) {
        d.pt[pt_q_cursor] = p;
        if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, p).angle();
    }
}

pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    if (slot == 0) return if (c.dynConst(h).u[u_q_mode] == 2) 1 else 0;
    return 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    const d = c.dynConst(h);
    return hasFlag(h, flag_r_active) and d.f[f_r_t] > 0 and d.f[f_r_t] <= 0.60;
}

pub fn blocksDamage(g: *const Game, dst: Entity, h: *const c.comp.Hero, src: Entity) bool {
    const d = c.dynConst(h);
    if (!d.channel.active or d.channel.slot != 2) return false;
    if (src.isNone()) return false;
    if (g.w.get(src, .unit)) |su| {
        if (su.kind == .tower) return false;
    }
    const dp = c.posOf(g, dst);
    const sp = c.posOf(g, src);
    if (sp.dist(dp) < 1e-3) return false;
    const shield_dir = c.dirTo(dp, d.channel.cursor);
    const to_src = c.dirTo(dp, sp);
    return shield_dir.dot(to_src) > 0.0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).f[f_emp_w_t] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dynConst(h);
    if (d.f[f_emp_w_t] <= 0) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const frac = c.effect.levelLerp(h.level, 0.40, 0.55);
    return .{
        .bonus = -st.ad * (1.0 - frac),
        .hit_style = .arc_slash,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    addStacks(h, 1);

    if (d.f[f_emp_w_t] > 0) {
        d.f[f_emp_w_t] = 0.0;
        const pos = c.posOf(g, e);
        if (g.aliveUnit(target) != null) {
            const ang = c.dirTo(pos, c.posOf(g, target)).angle();
            g.emit(.{ .area = .{ .p = pos, .dir = ang, .radius = 220.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
        }
        const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
        const frac = c.effect.levelLerp(h.level, 0.40, 0.55);
        const hit_dmg = st.ad * frac;
        for (0..2) |_| {
            if (g.aliveUnit(target) == null) break;
            g.hit(.{
                .src = e,
                .dst = target,
                .amount = hit_dmg,
                .dtype = .physical,
                .flags = .{ .basic = true },
                .style = .arc_slash,
            });
            addStacks(h, 1);
        }
    }
}

fn endEChannel(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const cursor = d.channel.cursor;
    d.channel = .{};
    const pos = c.posOf(g, e);
    const angle = c.dirTo(pos, cursor).angle();
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const rem_frac = @max(0.0, @min(0.20, 1.00 - d.f[f_e_dmg_frac]));
    if (rem_frac > 0.001) {
        dealEConeDamage(g, e, pos, angle, st.ad * rem_frac);
        d.f[f_e_dmg_frac] = @min(1.00, d.f[f_e_dmg_frac] + rem_frac);
    }
    if (hasFlag(h, flag_e_emp)) {
        setFlag(h, flag_e_emp, false);
        d.f[f_e_ms_t] = 1.5;
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .ms, .value = 0.60, .time = 1.5, .dur = 1.5 });
        }
    }
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = 525, .a = &def.abilities[2], .src = e, .variant = 0 } });
}

fn dealEConeDamage(g: *Game, e: Entity, pos: Vec2, angle: f32, full_dmg: f32) void {
    if (full_dmg <= 0) return;
    const my_team = c.teamOf(g, e);
    const targets = c.effect.queryCone(g, e, my_team, pos, angle, 525.0, cone_half_angle, .{});
    for (targets.slice()) |dst| {
        const tu = g.w.get(dst, .unit) orelse continue;
        const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
        const dmg = if (is_minion) full_dmg * 0.50 else full_dmg;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .style = .cleave,
        });
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 2) {
        endEChannel(g, e, h);
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 0) {
        if (d.u[u_q_charge] == 0) {
            if (!c.abilities.ready(h, 0) or h.cast_lock > 0 or h.cast.slot < 4) return false;
            d.u[u_q_charge] = 1;
            d.f[f_q_charge_t] = 0.0;
            d.pt[pt_q_cursor] = cursor;
            if (g.w.get(e, .pos)) |pos| pos.face = c.dirTo(pos.p, cursor).angle();
            return true;
        } else if (isQCharging(d)) {
            d.u[u_q_mode] = if (d.f[f_q_charge_t] <= 0.35) 1 else 2;
            d.u[u_q_charge] = 0;
            d.pt[pt_q_cursor] = cursor;
            return false;
        } else if (d.u[u_q_charge] == 2) {
            d.u[u_q_mode] = 2;
            d.u[u_q_charge] = 0;
            return false;
        }
    }
    if (slot == 2 and d.channel.active and d.channel.slot == 2) {
        endEChannel(g, e, h);
        return true;
    }
    return false;
}

fn resolveWImpact(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    setFlag(h, flag_w_dashing, false);
    d.f[f_w_leap_t] = 0.0;
    const emp = hasFlag(h, flag_w_emp);
    setFlag(h, flag_w_emp, false);

    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0.0;
    const target = d.ent[ent_w_target];
    d.ent[ent_w_target] = .none;
    var impact_p = pos;
    if (!target.isNone() and g.aliveUnit(target) != null) {
        const tpos = c.posOf(g, target);
        impact_p = tpos;
        if (pos.dist(tpos) <= 800.0) {
            const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
            const r_idx = c.rankIdx(h.rank[1], 5);
            const pct = 0.06 + 0.005 * @as(f32, @floatFromInt(r_idx)) + 0.01 * (st.ap / 100.0);
            if (g.w.get(target, .health)) |thp| {
                if (g.w.get(target, .unit)) |tu| {
                    var dmg = thp.max * pct;
                    if (tu.kind != .hero) {
                        dmg = std.math.clamp(dmg, 60.0, 150.0);
                    }
                    g.hit(.{
                        .src = e,
                        .dst = target,
                        .amount = dmg,
                        .dtype = .physical,
                        .flags = .{ .ability = true },
                        .style = def.abilities[1].style,
                    });
                    _ = c.effect.applyCc(g, e, target, .stun, 1.0, 1.0);
                }
            }
        }
    }
    g.emit(.{ .area = .{ .p = impact_p, .dir = face, .radius = 180.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
    if (g.w.get(e, .attack)) |at| {
        at.cd = 0;
        at.windup = 0;
    }
    if (emp) {
        d.f[f_emp_w_t] = 4.0;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => {
            // Q - Comet Spear
            const emp = consumeOrGainStack(ctx.h);
            const bad = bonusAd(ctx.h, ctx.stats);
            const emp_bonus = if (emp) c.effect.levelLerp(ctx.h.level, 20.0, 265.88) + 1.15 * bad else 0.0;
            const total_base_dmg = ctx.dmg + 1.15 * bad + emp_bonus;
            const dir = c.dirTo(pos, ctx.cursor);
            const mode = if (d.u[u_q_mode] != 0) d.u[u_q_mode] else 1;
            d.u[u_q_mode] = 0;

            if (mode == 1) {
                // Quick thrust: 60% CD refund, full damage to all enemies in line
                ctx.h.cd[0] *= 0.40;
                const targets = c.effect.queryRect(ctx.g, ctx.e, team, pos, dir.angle(), 575.0, 60.0, .{});
                for (targets.slice()) |dst| {
                    var dmg = total_base_dmg;
                    if (ctx.g.w.get(dst, .health)) |dhp| {
                        if (dhp.hp <= dhp.max * 0.25) dmg *= 1.5;
                    }
                    ctx.g.hit(.{
                        .src = ctx.e,
                        .dst = dst,
                        .amount = dmg,
                        .dtype = .physical,
                        .flags = .{ .ability = true },
                        .style = ctx.spell.def.style,
                    });
                }
                ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = 575, .a = ctx.spell.def, .src = ctx.e, .variant = 0 } });
            } else {
                // Charged throw: piercing spear, 50% falloff after 1st target
                d.f[f_q_thrown_dmg] = total_base_dmg;
                d.u[u_q_emp] = if (emp) 1 else 0;
                d.u[u_q_thrown_hits] = 0;
                const u_rad: f32 = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 65.0;
                _ = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = team,
                    .start = pos.add(dir.mul(u_rad * 0.5)),
                    .dir = dir,
                    .speed = 2200.0,
                    .range = 1200.0,
                    .width = 55.0,
                    .dmg = 1.0,
                    .dtype = .physical,
                    .flags = .{ .ability = true, .proc = true },
                    .pierce = true,
                    .ability = null,
                    .vfx_slot = 0,
                    .vfx_variant = if (emp) 1 else 0,
                    .color = ctx.spell.def.color,
                });
            }
        },
        1 => {
            // W - Shield Vault
            const emp = consumeOrGainStack(ctx.h);
            const tgt = findWEnemy(ctx.g, ctx.e, pos, ctx.cursor);
            if (!tgt.isNone()) {
                const tpos = c.posOf(ctx.g, tgt);
                d.ent[ent_w_target] = tgt;
                setFlag(ctx.h, flag_w_emp, emp);
                const dashed = c.effect.dashUnit(ctx.g, ctx.e, .{
                    .cursor = tpos,
                    .range = 600.0,
                    .speed = 1800.0,
                    .slot = 1,
                    .arc_h = 1.75,
                    .wall_mode = .cross_if_landable,
                });
                if (dashed) {
                    setFlag(ctx.h, flag_w_dashing, true);
                    d.f[f_w_leap_t] = 1.0;
                } else {
                    resolveWImpact(ctx.g, ctx.e, ctx.h);
                }
            } else if (findWWard(ctx.g, pos, ctx.cursor)) |wp| {
                d.ent[ent_w_target] = .none;
                setFlag(ctx.h, flag_w_emp, emp);
                const dashed = c.effect.dashUnit(ctx.g, ctx.e, .{
                    .cursor = wp,
                    .range = 600.0,
                    .speed = 1800.0,
                    .slot = 1,
                    .arc_h = 1.75,
                    .wall_mode = .cross_if_landable,
                });
                if (dashed) {
                    setFlag(ctx.h, flag_w_dashing, true);
                    d.f[f_w_leap_t] = 1.0;
                } else if (emp) {
                    d.f[f_emp_w_t] = 4.0;
                    setFlag(ctx.h, flag_w_emp, false);
                }
            }
        },
        2 => {
            // E - Aegis Assault
            const emp = consumeOrGainStack(ctx.h);
            setFlag(ctx.h, flag_e_emp, emp);
            d.f[f_e_tick_acc] = 0.0;
            d.f[f_e_dmg_frac] = 0.0;
            const e_ang = c.dirTo(pos, ctx.cursor).angle();
            if (ctx.g.w.get(ctx.e, .pos)) |p| p.face = e_ang;
            c.startChannel(ctx.h, 2, 1.5, ctx.cursor, .none, true);
            ctx.g.fx(pos, .{
                .kind = .telegraph_cone,
                .dur = 0.36,
                .radius = 525.0,
                .width = cone_half_angle,
                .dir = e_ang,
                .team = team,
                .color = style.vfx_pal.ember,
            });
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = e_ang, .radius = 525.0, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        3 => {
            // R - Grand Starfall
            addStacks(ctx.h, 1);
            const delta = ctx.cursor.sub(pos);
            const dist = @min(5500.0, delta.len());
            const r_dir = c.dirTo(pos, ctx.cursor);
            const land_p = ctx.g.nav.snap(pos.add(r_dir.mul(dist)));
            const crash_p = if (pos.dist(land_p) > r_skid_dist + 100.0)
                ctx.g.nav.snap(land_p.sub(r_dir.mul(r_skid_dist)))
            else
                land_p;
            d.pt[pt_r_land] = land_p;
            d.pt[pt_r_crash] = crash_p;
            d.f[f_r_t] = r_descent_dur;
            d.f[f_r_dmg] = ctx.dmg;
            d.f[f_r_air_t] = 0.0;
            setRRank(ctx.h, ctx.spell.rank);
            setFlag(ctx.h, flag_r_active, true);
            setFlag(ctx.h, flag_r_spear_dropped, false);
            setFlag(ctx.h, flag_r_meteor_dropped, false);
            if (ctx.g.w.get(ctx.e, .pos)) |p| p.face = r_dir.angle();
            ctx.g.fx(land_p, .{
                .kind = .telegraph_ring,
                .dur = r_descent_dur + 0.10,
                .radius = 350.0,
                .inner = 160.0,
                .team = team,
                .color = style.vfx_pal.ember,
            });
            if (crash_p.dist(land_p) > 40.0) {
                const skid_ang = c.dirTo(crash_p, land_p).angle();
                ctx.g.fx(crash_p, .{
                    .kind = .telegraph_rect,
                    .dur = r_descent_dur + 0.10,
                    .radius = crash_p.dist(land_p),
                    .width = 115.0,
                    .dir = skid_ang,
                    .to = land_p,
                    .team = team,
                    .color = style.vfx_pal.ember,
                });
            }
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = tu;
    _ = dealt;
    if (!flags.ability or !flags.proc) return;
    const d = c.dyn(h);
    var dmg = d.f[f_q_thrown_dmg];
    if (g.w.get(dst, .health)) |dhp| {
        if (dhp.hp <= dhp.max * 0.25) dmg *= 1.5;
    }
    if (d.u[u_q_thrown_hits] > 0) dmg *= 0.50;
    d.u[u_q_thrown_hits] +|= 1;
    g.hit(.{
        .src = src,
        .dst = dst,
        .amount = @max(0.0, dmg - 1.0),
        .dtype = .physical,
        .flags = .{ .ability = true },
        .style = .arc_slash,
    });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);

    // Passive initialization on game start & respawn
    if (d.u[u_init_done] == 0) {
        d.u[u_init_done] = 1;
        d.u[u_stacks] = 5;
    }

    // Grant max stacks upon recall completion
    if (h.recall > 0) {
        d.u[u_was_recalling] = 1;
    } else if (d.u[u_was_recalling] == 1) {
        d.u[u_was_recalling] = 0;
        if (g.inFountain(e)) d.u[u_stacks] = 5;
    }

    // Q charge timer, live telegraph, & auto-release at 4s
    if (isQCharging(d)) {
        d.f[f_q_charge_t] += c.dt;
        const pos = c.posOf(g, e);
        const q_dir = c.dirTo(pos, d.pt[pt_q_cursor]);
        const is_thrown = d.f[f_q_charge_t] > 0.35;
        d.u[u_q_charge] = if (is_thrown) 3 else 1;
        const q_range: f32 = if (is_thrown) 1200.0 else 575.0;
        const q_hw: f32 = if (is_thrown) 55.0 else 60.0;
        g.fx(pos, .{
            .kind = .telegraph_rect,
            .dur = c.dt * 1.15,
            .radius = q_range,
            .width = q_hw,
            .dir = q_dir.angle(),
            .to = pos.add(q_dir.mul(q_range)),
            .team = c.teamOf(g, e),
            .color = if (is_thrown) style.gold else style.vfx_pal.ice,
        });
        if (d.f[f_q_charge_t] >= 4.0) {
            d.u[u_q_charge] = 2;
            c.abilities.cast(g, e, 0, d.pt[pt_q_cursor]);
        }
    }

    // Q windup telegraph
    if (h.cast.slot == 0 and h.cast.t > 0) {
        const pos = c.posOf(g, e);
        const q_dir = c.dirTo(pos, h.cast.at);
        const is_thrown = d.u[u_q_mode] == 2;
        const q_range: f32 = if (is_thrown) 1200.0 else 575.0;
        const q_hw: f32 = if (is_thrown) 55.0 else 60.0;
        g.fx(pos, .{
            .kind = .telegraph_rect,
            .dur = c.dt * 1.15,
            .radius = q_range,
            .width = q_hw,
            .dir = q_dir.angle(),
            .to = pos.add(q_dir.mul(q_range)),
            .team = c.teamOf(g, e),
            .color = style.gold,
        });
    }

    // Empowered W window decay
    if (d.f[f_emp_w_t] > 0) {
        d.f[f_emp_w_t] = @max(0.0, d.f[f_emp_w_t] - c.dt);
    }

    // Empowered E MS aura & R skid timers
    if (d.f[f_e_ms_t] > 0) {
        d.f[f_e_ms_t] = @max(0.0, d.f[f_e_ms_t] - c.dt);
    }
    if (d.f[f_r_skid_t] > 0) {
        d.f[f_r_skid_t] = @max(0.0, d.f[f_r_skid_t] - c.dt);
    }

    // W dash landing
    if (hasFlag(h, flag_w_dashing)) {
        if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) resolveWImpact(g, e, h);
        }
    } else if (d.f[f_w_leap_t] > 0) {
        d.f[f_w_leap_t] = 0.0;
    }

    // E channel periodic damage ticks + locked facing
    if (d.channel.active and d.channel.slot == 2) {
        const pos = c.posOf(g, e);
        const angle = c.dirTo(pos, d.channel.cursor).angle();
        if (g.w.get(e, .pos)) |p| p.face = angle;
        d.f[f_e_tick_acc] += c.dt;
        while (d.f[f_e_tick_acc] >= 0.125) {
            d.f[f_e_tick_acc] -= 0.125;
            const step_frac = @max(0.0, @min(0.08, 1.00 - d.f[f_e_dmg_frac]));
            if (step_frac > 0.001) {
                const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
                dealEConeDamage(g, e, pos, angle, st.ad * step_frac);
                d.f[f_e_dmg_frac] += step_frac;
                const tick_n: u32 = @intFromFloat(@round(d.f[f_e_dmg_frac] / 0.08));
                if ((tick_n & 1) == 0) {
                    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = 525.0, .a = &def.abilities[2], .src = e, .variant = 1 } });
                }
            }
        }
    }

    // R Grand Starfall arrival
    if (hasFlag(h, flag_r_active)) {
        // Interruptible by hard CC before becoming airborne
        if (d.f[f_r_t] > 0.60) {
            if (g.w.get(e, .buffs)) |b| {
                if (c.effect.blocksCast(b)) {
                    setFlag(h, flag_r_active, false);
                    d.f[f_r_t] = 0.0;
                    d.f[f_r_air_t] = 0.0;
                    g.emit(.{ .cancel = .{ .src = e } });
                    return;
                }
            }
        }
        d.f[f_r_t] -= c.dt;
        if (d.f[f_r_t] <= 0.60 and d.f[f_r_t] > 0) {
            d.f[f_r_air_t] = d.f[f_r_t];
            const crash_p = d.pt[pt_r_crash];
            const land_p = d.pt[pt_r_land];
            const r_dir = c.dirTo(crash_p, land_p);
            if (!hasFlag(h, flag_r_spear_dropped)) {
                setFlag(h, flag_r_spear_dropped, true);
                g.fx(crash_p, .{
                    .kind = .sky_drop,
                    .dur = 0.28,
                    .to = crash_p.sub(r_dir.mul(160.0)),
                    .up = 11.5,
                    .radius = 28.0,
                    .color = style.gold,
                });
                g.emit(.{ .area = .{ .p = crash_p, .dir = r_dir.angle(), .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
            }
            if (d.f[f_r_t] <= 0.40 and !hasFlag(h, flag_r_meteor_dropped)) {
                setFlag(h, flag_r_meteor_dropped, true);
                g.fx(crash_p, .{
                    .kind = .sky_drop,
                    .dur = 0.48,
                    .to = crash_p.sub(r_dir.mul(480.0)),
                    .up = 14.0,
                    .radius = 160.0,
                    .color = style.vfx_pal.ember,
                });
            }
        }
        if (d.f[f_r_t] <= 0) {
            setFlag(h, flag_r_active, false);
            d.f[f_r_air_t] = 0.0;
            const crash_p = d.pt[pt_r_crash];
            const land_p = d.pt[pt_r_land];
            const r_ang = c.dirTo(crash_p, land_p).angle();
            if (g.w.get(e, .pos)) |p| {
                p.p = crash_p;
                p.prev = crash_p;
                p.face = r_ang;
            }
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (crash_p.dist(land_p) > 20.0) {
                if (c.effect.dashUnit(g, e, .{
                    .cursor = land_p,
                    .range = r_skid_dist + 80.0,
                    .speed = 1500.0,
                    .slot = 3,
                    .wall_mode = .cross_if_landable,
                })) {
                    d.f[f_r_skid_t] = 0.28;
                } else if (g.w.get(e, .pos)) |p| {
                    p.p = land_p;
                    p.prev = land_p;
                }
            }
            const r_idx = c.rankIdx(getRRank(h), 3);
            const slow_amt = 0.40 + 0.10 * @as(f32, @floatFromInt(r_idx));
            _ = c.circleHit(g, e, land_p, 350.0, &def.abilities[3], d.f[f_r_dmg], .{ .kind = .slow, .dur = 2.0, .amt = slow_amt }, .{});
            g.emit(.{ .area = .{ .p = crash_p.lerp(land_p, 0.45), .dir = r_ang, .radius = 350.0, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const d = c.dynConst(ctx.h);
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        0 => {
            if (isQCharging(d)) {
                if (dist <= 575.0 and d.f[f_q_charge_t] < 0.35) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                    return true;
                } else if (dist <= 1150.0 and d.f[f_q_charge_t] >= 0.40) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.20)) } });
                    return true;
                }
                return true;
            }
            if (dist <= 1100.0) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.15)) } });
                return true;
            }
        },
        1 => if (dist <= 600.0) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (!d.channel.active and dist <= 500.0 and (my_hp.hp < my_hp.max * 0.75 or ehp.hp < ehp.max * 0.60)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist > 800.0 and dist <= 5000.0 and ehp.hp < ehp.max * 0.60 and ctx.p.dist(tp) > 800.0) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

// ----------------------------------------------------------------------- tests

fn setupDummy(g: *Game, foe: Entity, p: Vec2) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, p);
    g.tick();
    c.runSim(g, 0.05);
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const fh = g.w.get(foe, .hero).?;
    fh.mp = g.w.get(foe, .stats).?.mp;
}

test "pantheon passive starts at 5 stacks, consumes on empower, and rebuilds via attacks" {
    const g = try c.testDuel(.pantheon);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, .{ .x = 6560, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    try std.testing.expectEqual(@as(u8, 5), c.dynConst(h).u[u_stacks]);

    // Empowered Q tap consumes 5 stacks
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6560, .y = 7000 } } });
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6560, .y = 7000 } } });
    c.runSim(g, 0.40);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[u_stacks]);

    // Basic attacks build stacks up to 5
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    g.command(p, .stop);
    try std.testing.expect(c.dynConst(h).u[u_stacks] >= 2);
}

test "pantheon Q quick tap refunds 60% CD and charged throw deals reduced secondary damage" {
    const g = try c.testDuel(.pantheon);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, .{ .x = 6750, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const hp0 = g.w.get(foe, .health).?.hp;

    // Quick tap (< 0.35s)
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.10);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.40);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(h.cd[0] < 4.0);

    // Wait for Q CD, then test charged throw piercing two targets with 50% falloff
    c.runSim(g, 4.0);
    const foe2 = g.heroes[1][1];
    setupDummy(g, foe2, .{ .x = 7100, .y = 7000 });
    const f1_before = g.w.get(foe, .health).?.hp;
    const f2_before = g.w.get(foe2, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.45);
    var saw_q_tele = false;
    var qfq = g.w.query(&.{.fx});
    while (qfq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.85);

    const f1_dmg = f1_before - g.w.get(foe, .health).?.hp;
    const f2_dmg = f2_before - g.w.get(foe2, .health).?.hp;
    try std.testing.expect(f1_dmg > 50.0);
    try std.testing.expect(f2_dmg > 15.0);
    try std.testing.expect(f2_dmg < f1_dmg * 0.70);
}

test "pantheon empowered W leaps, stuns 1s, and triggers 3-hit attack granting 3 stacks" {
    const g = try c.testDuel(.pantheon);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    setupDummy(g, foe, .{ .x = 6750, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const hp0 = g.w.get(foe, .health).?.hp;

    try std.testing.expectEqual(@as(u8, 5), c.dynConst(h).u[u_stacks]);

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    c.runSim(g, 0.30);

    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[u_stacks]);
    try std.testing.expect(c.dynConst(h).f[f_emp_w_t] > 0.0);

    // Next basic attack triggers 3-hit empowering strike and grants 3 Mortal Will stacks
    const hp_after_w = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.60);
    g.command(p, .stop);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_w);
    try std.testing.expectEqual(@as(u8, 3), c.dynConst(h).u[u_stacks]);
}

test "pantheon E blocks frontal damage, ignores rear damage, and slams cone" {
    const g = try c.testDuel(.pantheon);
    defer g.destroy();
    const p = g.player;
    const front_foe = g.heroes[1][0];
    const rear_foe = g.heroes[1][1];
    setupDummy(g, front_foe, .{ .x = 6650, .y = 7000 });
    setupDummy(g, rear_foe, .{ .x = 6150, .y = 7000 });
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const my_hp = g.w.get(p, .health).?;
    const front_hp0 = g.w.get(front_foe, .health).?.hp;

    // Raise E shield facing east (+x, toward front_foe)
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.25);
    var saw_e_cone = false;
    var efq = g.w.query(&.{.fx});
    while (efq.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone) {
        saw_e_cone = true;
    };
    try std.testing.expect(saw_e_cone);

    // Damage from front_foe is blocked
    const hp_before_front = my_hp.hp;
    g.hit(.{ .src = front_foe, .dst = p, .amount = 300.0, .dtype = .physical, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    try std.testing.expect(my_hp.hp >= hp_before_front - 1.0);

    // Damage from rear_foe goes through
    const hp_before_rear = my_hp.hp;
    g.hit(.{ .src = rear_foe, .dst = p, .amount = 300.0, .dtype = .physical, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    try std.testing.expect(my_hp.hp < hp_before_rear - 50.0);

    // Recast E to end early and slam front cone
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.10);
    try std.testing.expect(g.w.get(front_foe, .health).?.hp < front_hp0);
}

test "pantheon R teleports across long range, deals magic damage, and slows" {
    const g = try c.testDuel(.pantheon);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    const landing = Vec2.init(8000, 7000);
    setupDummy(g, foe, landing);
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = landing } });
    // Wait past 0.5s windup to launch, verify telegraph_ring & telegraph_rect
    c.runSim(g, 0.60);
    var saw_r_ring = false;
    var saw_r_rect = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring) saw_r_ring = true;
        if (fr.get(.fx).kind == .telegraph_rect) saw_r_rect = true;
    }
    try std.testing.expect(saw_r_ring);
    try std.testing.expect(saw_r_rect);
    // Advance into spear/meteor descent, verify sky_drop & untargetable
    c.runSim(g, 0.45);
    try std.testing.expect(c.kits.untargetable(g, p));
    var saw_sky_drop = false;
    var rfq2 = g.w.query(&.{.fx});
    while (rfq2.next()) |fr| if (fr.get(.fx).kind == .sky_drop) {
        saw_sky_drop = true;
    };
    try std.testing.expect(saw_sky_drop);
    // Wait past remaining descent + skid
    c.runSim(g, 0.70);

    try std.testing.expect(c.posOf(g, p).dist(landing) < 80.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 150.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}
