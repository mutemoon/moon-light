//! Rek'Sai (雷克塞) — Void Burrower fighter/jungler kit: Fury sustain, Burrow/Unburrow forms, Furious Bite, Void Rush.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const U_INIT = 0;
const U_Q_CHARGES = 1;
const U_Q_RANK = 2;
const U_R_ACTIVE = 3;
const U_R_RANK = 4;
const U_BURROW_VIS = 5;
const U_Q_SWING = 6;
const U_R_NO_MARK = 7;

const F_Q_TIMER = 0;
const F_FURY_IDLE = 1;
const F_R_TIMER = 2;
const F_R_DMG_BASE = 3;
const F_MARK_BASE = 4; // [4..7) = prey mark timers for dyn.ent[0..3)
const F_TREMOR_COUNT = 8;
const F_TREMOR_PING = 9;

const ENT_R_TARGET = 3; // dyn.ent[0..3) = prey marks; dyn.ent[3] = Void Rush target
const max_marks: usize = 3;

const fury_cap: f32 = 100.0;
const fury_gain_hit: f32 = 25.0;
const fury_idle_delay: f32 = 5.0;
const fury_decay_rate: f32 = 20.0;
const fury_burrow_drain_rate: f32 = 33.3334; // consumes 100 Fury over ~3s while healing
const mark_dur: f32 = 5.0;
const prey_mark_val: f32 = 51.0;
const tremor_range: f32 = 1500.0;
const tremor_ping_interval: f32 = 0.65;
const unburrow_radius: f32 = 225.0;
const bite_range: f32 = 225.0;
const q_splash_radius: f32 = 325.0;
const tunnel_range: f32 = 800.0;
const tunnel_speed: f32 = 1100.0;
const tunnel_radius: f32 = 75.0;
const tunnel_dur: f32 = 120.0;
const max_tunnels: usize = 8;
const tag_tunnel: u8 = 1;
const r_range: f32 = 1500.0;
const r_dive_dur: f32 = 0.55;
const r_leap_dur: f32 = 0.24;

pub const def: c.data.HeroDef = .{
    .name = "雷克塞",
    .title = "虚空遁地兽",
    .role = "战士 · 打野",
    .lore = "潜行于虚空沙海的掠食巨兽，循震动而动，破土夺命。",
    .passive = .{ "虚空之怒", "攻击与技能命中积攒怒气（上限100）；潜地时消耗怒气治疗 9%–21% 最大生命值" },
    .base = .{
        .hp = 640,
        .mp = 100,
        .hp_regen = 1.6,
        .mp_regen = 0,
        .ad = 64,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.67,
        .ms = 340,
        .range = 175,
    },
    .per = .{
        .hp = 104,
        .mp = 0,
        .hp_regen = 0.15,
        .mp_regen = 0,
        .ad = 3.8,
        .armor = 4.4,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .color = style.vfx_pal.violet,
    .visual_base = .brawl,
    .resource = .fury,
    .abilities = .{
        .{
            .name = "女皇之怒",
            .desc = "重置普攻并强化接下来 3 次普攻，提供 35% 攻速并造成额外 30/35/40/45/50% AD 范围物理伤害",
            .kind = .special,
            .style = .arc_slash,
            .color = style.vfx_pal.violet,
            .cd = 4.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 0,
            .ad = 0.30,
            .dtype = .physical,
            .range = q_splash_radius,
            .radius = q_splash_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "潜土",
            .desc = "潜入地下获得 5/10/15/20/25 移速加成，感知 1500 码内移动的敌人并消耗怒气治疗",
            .kind = .special,
            .style = .buff_haste,
            .color = style.vfx_pal.shadow,
            .cd = 4.0,
            .cd_per = 0,
            .mana = 0,
            .range = tremor_range,
            .radius = unburrow_radius,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "狂野之咬",
            .desc = "撕咬目标造成 80/108/136/164/192 (+64% 额外AD) 物理伤害；满怒消耗全部怒气造成 125% 真实伤害",
            .kind = .special,
            .style = .bolt_phys,
            .color = style.vfx_pal.magenta,
            .cd = 6.0,
            .cd_per = 0,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 28,
            .ad = 0.64,
            .dtype = .physical,
            .range = bite_range,
            .radius = bite_range,
            .windup = 0.14,
            .recover = 0.10,
        },
        .{
            .name = "虚空冲刺",
            .desc = "冲向带有「猎物标记」的目标，落地造成 150/250/350 (+100% 额外AD) (+15/20/25% 目标最大生命值) 物理伤害",
            .kind = .special,
            .style = .ult_burst,
            .color = style.vfx_pal.ice,
            .cd = 120.0,
            .cd_per = 20.0,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 100,
            .ad = 1.0,
            .dtype = .physical,
            .range = r_range,
            .radius = 250,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
    .alt_abilities = .{
        .{
            .name = "猎物搜寻",
            .desc = "潜地射出虚空冲击波，命中爆炸造成伤害并施加「猎物标记」",
            .kind = .special,
            .style = .bolt_magic,
            .color = style.vfx_pal.magenta,
            .cd = 10.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 35,
            .ad = 0.50,
            .ap = 0.70,
            .dtype = .magic,
            .range = 1500,
            .radius = 65,
            .speed = 1800,
            .explode = 160,
            .windup = 0.18,
            .recover = 0.12,
        },
        .{
            .name = "破土而出",
            .desc = "破土击飞周围敌人 1 秒并造成物理伤害，同时施加「猎物标记」",
            .kind = .special,
            .style = .ult_control,
            .color = style.vfx_pal.violet,
            .cd = 4.0,
            .cd_per = 0,
            .mana = 0,
            .dmg = 50,
            .dmg_per = 25,
            .ad = 0.50,
            .dtype = .physical,
            .range = unburrow_radius,
            .radius = unburrow_radius,
            .cc = .knockup,
            .cc_amt = 1,
            .cc_dur = 1.0,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "挖掘隧道",
            .desc = "潜地向前方掘进突进 800 码，可穿越墙体",
            .kind = .special,
            .style = .dash_strike,
            .color = style.vfx_pal.shadow,
            .cd = 18.0,
            .cd_per = 1.5,
            .mana = 0,
            .range = 800,
            .radius = 120,
            .speed = 1100,
            .windup = 0.08,
            .recover = 0.12,
        },
        .{
            .name = "虚空冲刺",
            .desc = "冲向带有「猎物标记」的目标，落地造成 150/250/350 (+100% 额外AD) (+15/20/25% 目标最大生命值) 物理伤害",
            .kind = .special,
            .style = .ult_burst,
            .color = style.vfx_pal.ice,
            .cd = 120.0,
            .cd_per = 20.0,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 100,
            .ad = 1.0,
            .dtype = .physical,
            .range = r_range,
            .radius = 250,
            .windup = 0.15,
            .recover = 0.10,
        },
    },
    .alt_form = .{ .stats = .{} },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .boots,
        .stridebreaker,
        .steelcaps,
        .black_cleaver,
        .sundered_sky,
        .steraks_gage,
        .deaths_dance,
    },
};

fn bonusAd(h: *const c.comp.Hero, total_ad: f32) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, total_ad - base_ad);
}

fn gainFury(h: *c.comp.Hero, amount: f32) void {
    h.mp = @min(fury_cap, h.mp + amount);
    h.kit.dyn.f[F_FURY_IDLE] = 0;
}

fn refreshPreyBuff(g: *Game, src: Entity, target: Entity) void {
    const bf = g.w.get(target, .buffs) orelse return;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - prey_mark_val) < 0.02) {
            bx.time = mark_dur;
            bx.dur = mark_dur;
            return;
        }
    }
    bf.add(.{ .kind = .stats, .value = prey_mark_val, .time = mark_dur, .dur = mark_dur, .src = src });
}

fn clearPreyBuff(g: *Game, src: Entity, target: Entity) void {
    if (target.isNone()) return;
    const bf = g.w.get(target, .buffs) orelse return;
    var removed = false;
    for (&bf.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - prey_mark_val) < 0.02) {
            bx.* = .{};
            removed = true;
        }
    }
    if (removed) bf.settle();
}

fn markPrey(g: *Game, src: Entity, h: *c.comp.Hero, target: Entity) void {
    if (target.isNone()) return;
    const d = c.dyn(h);
    var empty_slot: ?usize = null;
    var oldest_slot: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);
    for (0..max_marks) |i| {
        if (d.ent[i].eql(target)) {
            d.f[F_MARK_BASE + i] = mark_dur;
            refreshPreyBuff(g, src, target);
            return;
        }
        if (d.ent[i].isNone() or d.f[F_MARK_BASE + i] <= 0) {
            if (empty_slot == null) empty_slot = i;
        } else if (d.f[F_MARK_BASE + i] < oldest_t) {
            oldest_t = d.f[F_MARK_BASE + i];
            oldest_slot = i;
        }
    }
    const slot = empty_slot orelse oldest_slot;
    if (empty_slot == null and !d.ent[slot].isNone()) {
        clearPreyBuff(g, src, d.ent[slot]);
    }
    d.ent[slot] = target;
    d.f[F_MARK_BASE + slot] = mark_dur;
    refreshPreyBuff(g, src, target);
}

fn clearPreyMark(g: *Game, src: Entity, h: *c.comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    for (0..max_marks) |i| {
        if (d.ent[i].eql(target)) {
            d.ent[i] = .none;
            d.f[F_MARK_BASE + i] = 0;
        }
    }
    clearPreyBuff(g, src, target);
}

pub fn hasPreyMark(h: *const c.comp.Hero, target: Entity) bool {
    if (target.isNone()) return false;
    const d = c.dynConst(h);
    for (0..max_marks) |i| {
        if (d.ent[i].eql(target) and d.f[F_MARK_BASE + i] > 0) return true;
    }
    return false;
}

fn findMarkedTarget(g: *Game, e: Entity, h: *const c.comp.Hero, cursor: ?Vec2) Entity {
    const u = g.w.get(e, .unit) orelse return .none;
    const pos = g.w.get(e, .pos) orelse return .none;
    const d = c.dynConst(h);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    for (0..max_marks) |i| {
        const tgt = d.ent[i];
        if (tgt.isNone() or d.f[F_MARK_BASE + i] <= 0) continue;
        if (!g.targetable(tgt, u.team) or c.kits.realmIsolated(g, e, tgt)) continue;
        const tp = g.w.get(tgt, .pos) orelse continue;
        if (tp.p.dist(pos.p) > r_range) continue;
        const score = if (cursor) |cur| tp.p.dist(cur) else tp.p.dist(pos.p);
        if (score < best_score) {
            best_score = score;
            best = tgt;
        }
    }
    return best;
}

fn syncUltCooldown(h: *c.comp.Hero) void {
    const cd = @max(h.cd[3], h.spell.alt_cd[3]);
    const cd_max = @max(h.cd_max[3], h.spell.alt_cd_max[3]);
    h.cd[3] = cd;
    h.spell.alt_cd[3] = cd;
    h.cd_max[3] = cd_max;
    h.spell.alt_cd_max[3] = cd_max;
}

fn toggleBurrowForm(g: *Game, e: Entity, h: *c.comp.Hero) void {
    _ = g;
    _ = e;
    // Swap form and cooldowns directly without emitting `.form_swap`, avoiding legacy moon-dial overlay in recipes.zig.
    h.spell.form = if (h.spell.form == 0) 1 else 0;
    const tmp_cd = h.cd;
    h.cd = h.spell.alt_cd;
    h.spell.alt_cd = tmp_cd;
    const tmp_max = h.cd_max;
    h.cd_max = h.spell.alt_cd_max;
    h.spell.alt_cd_max = tmp_max;
    syncUltCooldown(h);
    const d = c.dyn(h);
    d.u[U_BURROW_VIS] = if (h.spell.form == 1 and d.u[U_R_ACTIVE] == 0) 1 else 0;
}

fn unburrow(g: *Game, e: Entity, h: *c.comp.Hero) void {
    if (h.spell.form != 1) return;
    const pos = g.w.get(e, .pos) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const rank: u8 = @max(1, h.rank[1]);
    toggleBurrowForm(g, e, h);
    const cd = 4.0 * 100.0 / (100.0 + st.haste);
    h.cd[1] = cd;
    h.cd_max[1] = cd;

    const a = &def.alt_abilities.?[1];
    const dmg = a.damage(rank, st.*);
    g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = unburrow_radius, .a = a, .src = e, .variant = 1 } });
    const hits = c.circleHit(g, e, pos.p, unburrow_radius, a, dmg, .{ .kind = .knockup, .dur = 1.0, .amt = 1.0 }, .{});
    if (hits > 0) gainFury(h, fury_gain_hit);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (h.spell.form == 0 and d.u[U_Q_CHARGES] > 0 and d.f[F_Q_TIMER] > 0) {
        s.as_pct += 0.35;
    }
    if (h.spell.form == 1 and h.rank[1] > 0) {
        s.ms += 5.0 * @as(f32, @floatFromInt(h.rank[1]));
    }
}

pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    if (slot < 3 and h.spell.form == 1) return 1;
    if (slot == 2 and h.spell.form == 0 and h.mp >= fury_cap) return 2;
    return 0;
}

pub fn untargetable(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    return h.kit.dyn.u[U_R_ACTIVE] != 0;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    const d = c.dynConst(h);
    return h.spell.form == 0 and d.u[U_Q_CHARGES] > 0 and d.f[F_Q_TIMER] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (h.spell.form != 0) return .{};
    const d = c.dynConst(h);
    if (d.u[U_Q_CHARGES] == 0 or d.f[F_Q_TIMER] <= 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const q_rank = @max(1, d.u[U_Q_RANK]);
    const ratio = 0.30 + 0.05 * @as(f32, @floatFromInt(q_rank -| 1));
    return .{
        .extra_phys = st.ad * ratio,
        .hit_style = .arc_slash,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    markPrey(g, e, h, target);

    if (h.spell.form == 1) {
        unburrow(g, e, h);
        return;
    }

    gainFury(h, fury_gain_hit);
    const d = c.dyn(h);
    if (d.u[U_Q_CHARGES] > 0 and d.f[F_Q_TIMER] > 0) {
        d.u[U_Q_CHARGES] -= 1;
        if (d.u[U_Q_CHARGES] == 0) d.f[F_Q_TIMER] = 0;
        if (g.w.get(e, .stats)) |st| {
            const pos = g.w.get(e, .pos) orelse return;
            const tp = c.posOf(g, target);
            const q_rank = @max(1, d.u[U_Q_RANK]);
            const ratio = 0.30 + 0.05 * @as(f32, @floatFromInt(q_rank -| 1));
            const splash_dmg = st.ad * ratio;
            const a = &def.abilities[0];
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = q_splash_radius, .a = a, .src = e, .variant = 2 + d.u[U_Q_SWING] } });
            d.u[U_Q_SWING] ^= 1;
            _ = c.circleHit(g, e, tp, q_splash_radius, a, splash_dmg, .{}, .{ .exclude = target });
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (dealt <= 0) return;
    const d = c.dyn(h);
    // Void Rush consumes Prey Mark on impact and queues damage for next tick's damageSystem; do not re-apply the mark.
    if (d.u[U_R_NO_MARK] != 0 and flags.ability and !flags.basic and !flags.proc and d.ent[ENT_R_TARGET].eql(dst)) {
        d.u[U_R_NO_MARK] = 0;
        d.ent[ENT_R_TARGET] = .none;
        return;
    }
    if (!tu.kind.structure()) markPrey(g, src, h, dst);
    if (flags.ability and !flags.proc and !tu.kind.structure()) {
        gainFury(h, fury_gain_hit * 0.5);
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 3) {
        return !findMarkedTarget(g, e, h, cursor).isNone();
    }
    if (slot == 2 and h.spell.form == 0) {
        const pos = g.w.get(e, .pos) orelse return false;
        const u = g.w.get(e, .unit) orelse return false;
        const tgt = c.nearestEnemy(g, e, pos.p, bite_range + u.radius);
        return !tgt.isNone();
    }
    return true;
}

fn spawnTunnel(g: *Game, e: Entity, start_p: Vec2, end_p: Vec2) void {
    const team = c.teamOf(g, e);
    var count: usize = 0;
    var oldest_idx: ?usize = null;
    var oldest_left: f32 = std.math.floatMax(f32);
    for (g.fields.list, 0..) |f, i| {
        if (f.kind == .ground_zone and f.slot == 2 and f.tag == tag_tunnel and f.owner.eql(e) and f.left > 0) {
            count += 1;
            if (f.left < oldest_left) {
                oldest_left = f.left;
                oldest_idx = i;
            }
        }
    }
    if (count >= max_tunnels) {
        if (oldest_idx) |oi| g.fields.list[oi] = .{};
    }
    if (g.fields.spawnGroundZone(e, team, start_p, tunnel_radius, tunnel_dur, 0, 0, .physical)) |idx| {
        g.fields.list[idx].shape = .segment;
        g.fields.list[idx].slot = 2;
        g.fields.list[idx].tag = tag_tunnel;
        g.fields.list[idx].half_width = tunnel_radius;
        g.fields.list[idx].p2 = end_p;
        g.fields.list[idx].dir = end_p.sub(start_p).angle();
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);

    switch (ctx.slot) {
        0 => {
            if (h.spell.form == 0) {
                d.u[U_Q_CHARGES] = 3;
                d.u[U_Q_RANK] = @max(1, ctx.spell.rank);
                d.f[F_Q_TIMER] = 3.0;
                if (g.w.get(e, .attack)) |at| at.cd = 0;
            } else {
                const pos = g.w.get(e, .pos) orelse return;
                const u = g.w.get(e, .unit) orelse return;
                const dir = ctx.cursor.sub(pos.p).norm();
                const start = pos.p.add(dir.mul(u.radius));
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start,
                    .dir = dir,
                    .speed = ctx.spell.def.speed,
                    .range = ctx.spell.def.range,
                    .width = ctx.spell.def.radius,
                    .dmg = ctx.dmg,
                    .dtype = ctx.spell.def.dtype,
                    .flags = .{ .ability = true },
                    .explode = ctx.spell.def.explode,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 40,
                    .vfx_variant = 1,
                    .vfx_slot = 0,
                });
            }
        },
        1 => {
            if (h.spell.form == 0) {
                toggleBurrowForm(g, e, h);
                h.cd[1] = 0.75;
                h.cd_max[1] = 0.75;
            } else {
                unburrow(g, e, h);
            }
        },
        2 => {
            if (h.spell.form == 0) {
                const pos = g.w.get(e, .pos) orelse return;
                const u = g.w.get(e, .unit) orelse return;
                const tgt = findBiteTarget(g, e, pos.p, u.radius, ctx.cursor);
                if (tgt.isNone()) return;

                const rank = @max(1, ctx.spell.rank);
                const bad = bonusAd(h, ctx.stats.ad);
                var dmg = 80.0 + 28.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.64 * bad;
                var dtype: c.data.DamageType = .physical;
                const was_empowered = h.mp >= fury_cap;
                if (was_empowered) {
                    h.mp = 0;
                    dmg *= 1.25;
                    dtype = .true_damage;
                } else {
                    gainFury(h, fury_gain_hit);
                }
                markPrey(g, e, h, tgt);
                const tpos = c.posOf(g, tgt);
                const bite_v: u8 = if (was_empowered) 2 else 0;
                g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(pos.p).angle(), .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = bite_v } });
                g.hit(.{
                    .src = e,
                    .dst = tgt,
                    .amount = dmg,
                    .dtype = dtype,
                    .flags = .{ .ability = true, .proc = true },
                    .style = ctx.spell.def.style,
                    .variant = bite_v,
                });
            } else {
                const start_p = c.posOf(g, e);
                if (c.effect.dashUnit(g, e, .{
                    .cursor = ctx.cursor,
                    .range = tunnel_range,
                    .speed = tunnel_speed,
                    .wall_mode = .cross_if_landable,
                    .slot = 2,
                })) {
                    const mv = g.w.get(e, .mover) orelse return;
                    const end_p = start_p.add(mv.dash_vel.mul(mv.dash_t));
                    spawnTunnel(g, e, start_p, end_p);
                    g.emit(.{ .area = .{ .p = start_p, .dir = end_p.sub(start_p).angle(), .radius = tunnel_radius, .a = ctx.spell.def, .src = e, .variant = 1 } });
                }
            }
        },
        3 => {
            const tgt = findMarkedTarget(g, e, h, ctx.cursor);
            if (tgt.isNone()) return;
            const rank = @max(1, ctx.spell.rank);
            const bad = bonusAd(h, ctx.stats.ad);
            d.u[U_R_ACTIVE] = 1;
            d.u[U_BURROW_VIS] = 0;
            d.u[U_R_RANK] = rank;
            d.ent[ENT_R_TARGET] = tgt;
            d.f[F_R_TIMER] = r_dive_dur;
            d.f[F_R_DMG_BASE] = 150.0 + 100.0 * @as(f32, @floatFromInt(rank -| 1)) + bad;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            h.cast_lock = r_dive_dur + r_leap_dur;
            if (g.w.get(e, .pos)) |pos| {
                const u = g.w.get(e, .unit) orelse return;
                if (g.fields.spawnTether(e, tgt, u.team, pos.p, r_range + 500.0, 0.24, 0, .physical)) |ti| {
                    g.fields.list[ti].slot = 3;
                    g.fields.list[ti].resolve_pull = false;
                }
                const tpos = c.posOf(g, tgt);
                g.emit(.{ .area = .{ .p = tpos, .dir = pos.face, .radius = 120.0, .a = ctx.spell.def, .src = e, .variant = 4 } });
                g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = 160.0, .a = ctx.spell.def, .src = e, .variant = 3 } });
            }
        },
        else => {},
    }
}

fn findBiteTarget(g: *Game, e: Entity, pos: Vec2, my_rad: f32, cursor: Vec2) Entity {
    const reach = bite_range + my_rad;
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - tu.radius > reach) continue;
        const score = tp.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[U_INIT] == 0) {
        d.u[U_INIT] = 1;
        h.mp = 0;
    }

    if (d.f[F_Q_TIMER] > 0) {
        d.f[F_Q_TIMER] -= c.dt;
        if (d.f[F_Q_TIMER] <= 0) {
            d.f[F_Q_TIMER] = 0;
            d.u[U_Q_CHARGES] = 0;
        }
    }

    for (0..max_marks) |i| {
        if (d.f[F_MARK_BASE + i] > 0) {
            d.f[F_MARK_BASE + i] -= c.dt;
            if (d.f[F_MARK_BASE + i] <= 0 or g.aliveUnit(d.ent[i]) == null) {
                d.f[F_MARK_BASE + i] = 0;
                d.ent[i] = .none;
            }
        }
    }

    if (d.u[U_R_ACTIVE] != 0) {
        tickUltFlight(g, e, h, d);
    } else if (d.u[U_R_NO_MARK] != 0) {
        d.u[U_R_NO_MARK] = 0;
        d.ent[ENT_R_TARGET] = .none;
    }

    d.u[U_BURROW_VIS] = if (h.spell.form == 1 and d.u[U_R_ACTIVE] == 0) 1 else 0;

    if (h.spell.form == 1) {
        tickBurrowEffects(g, e, h, d);
    } else {
        d.f[F_TREMOR_COUNT] = 0;
        d.f[F_TREMOR_PING] = 0;
        d.f[F_FURY_IDLE] += c.dt;
        if (d.f[F_FURY_IDLE] >= fury_idle_delay and h.mp > 0) {
            h.mp = @max(0.0, h.mp - fury_decay_rate * c.dt);
        }
    }
}

fn tickBurrowEffects(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const pos = g.w.get(e, .pos) orelse return;
    const team = c.teamOf(g, e);

    // Passive: consume Fury while burrowed to restore 9%-21% max HP
    if (h.mp > 0) {
        if (g.w.get(e, .health)) |hp| {
            if (hp.hp < hp.max) {
                const spend = @min(h.mp, fury_burrow_drain_rate * c.dt);
                h.mp -= spend;
                const heal_pct = c.effect.levelLerp(h.level, 0.09, 0.21);
                _ = c.effect.healUnit(g, e, e, hp.max * heal_pct * (spend / fury_cap));
            }
        }
    }

    // W Tremor Sense: sense, reveal, and pulse sonar rings under nearby moving enemies within 1500 range
    if (d.f[F_TREMOR_PING] > 0) d.f[F_TREMOR_PING] = @max(0.0, d.f[F_TREMOR_PING] - c.dt);
    const emit_ping = d.f[F_TREMOR_PING] <= 0;
    var sensed: f32 = 0;
    var q = g.w.query(&.{ .unit, .pos, .mover });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team == team or tu.kind.structure()) continue;
        const tp = r.get(.pos);
        if (tp.p.dist(pos.p) > tremor_range) continue;
        const moving = r.get(.mover).moving or tp.p.dist(tp.prev) > 0.5;
        if (moving) {
            tu.reveal = @max(tu.reveal, 0.25);
            if (emit_ping) {
                g.emit(.{ .area = .{ .p = tp.p, .dir = 0, .radius = 130.0, .a = &def.abilities[1], .src = e, .variant = 2 } });
            }
            sensed += 1;
        }
    }
    if (sensed > 0 and emit_ping) d.f[F_TREMOR_PING] = tremor_ping_interval;
    d.f[F_TREMOR_COUNT] = sensed;
}

fn tickUltFlight(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const tgt = d.ent[ENT_R_TARGET];
    if (g.aliveUnit(tgt) == null) {
        if (g.w.get(e, .mover)) |m| m.dash_t = 0;
        d.u[U_R_ACTIVE] = 0;
        d.ent[ENT_R_TARGET] = .none;
        h.cast_lock = 0;
        return;
    }
    const pos = g.w.get(e, .pos) orelse return;
    const tpos = g.w.get(tgt, .pos) orelse return;
    const delta = tpos.p.sub(pos.p);
    const dir = delta.norm();
    pos.face = dir.angle();

    d.f[F_R_TIMER] -= c.dt;
    if (d.u[U_R_ACTIVE] == 1) {
        if (d.f[F_R_TIMER] > 0) return;

        // Emerge behind the target from a Void portal and initiate a parabolic claw leap
        const emerge_raw = tpos.p.sub(dir.mul(240.0));
        const emerge_p = c.kits.clampPos(g, e, g.nav.snap(emerge_raw));
        pos.p = emerge_p;
        pos.prev = emerge_p;
        if (h.spell.form == 1) toggleBurrowForm(g, e, h);

        const leap_dir = tpos.p.sub(emerge_p).norm();
        pos.face = leap_dir.angle();
        const a = &def.abilities[3];
        g.emit(.{ .area = .{ .p = emerge_p, .dir = pos.face, .radius = 140.0, .a = a, .src = e, .variant = 2 } });

        const land_pos = c.kits.clampPos(g, e, g.nav.snap(tpos.p.sub(leap_dir.mul(95.0))));
        const leap_dist = emerge_p.dist(land_pos);
        _ = c.effect.dashUnit(g, e, .{
            .cursor = land_pos,
            .range = @max(leap_dist + 20.0, 100.0),
            .speed = @max(800.0, leap_dist / r_leap_dur),
            .wall_mode = .free,
            .arc_h = 1.65,
        });
        d.u[U_R_ACTIVE] = 2;
        d.f[F_R_TIMER] = r_leap_dur;
        return;
    }

    if (d.f[F_R_TIMER] > 0) return;

    // Impact adjacent to the marked target
    if (g.w.get(e, .mover)) |m| m.dash_t = 0;
    const land_pos = g.nav.snap(tpos.p.sub(dir.mul(95.0)));
    pos.p = c.kits.clampPos(g, e, land_pos);
    pos.prev = pos.p;

    if (h.spell.form == 1) {
        toggleBurrowForm(g, e, h);
    }

    const thp = g.w.get(tgt, .health) orelse {
        d.u[U_R_ACTIVE] = 0;
        d.ent[ENT_R_TARGET] = .none;
        h.cast_lock = 0;
        return;
    };
    const r_rank = @max(1, d.u[U_R_RANK]);
    const pct_hp = 0.15 + 0.05 * @as(f32, @floatFromInt(r_rank -| 1));
    const total_dmg = d.f[F_R_DMG_BASE] + thp.max * pct_hp;
    const a = &def.abilities[3];
    g.emit(.{ .area = .{ .p = tpos.p, .dir = pos.face, .radius = a.radius, .a = a, .src = e, .variant = 1 } });
    g.hit(.{
        .src = e,
        .dst = tgt,
        .amount = total_dmg,
        .dtype = .physical,
        .flags = .{ .ability = true },
        .style = .ult_burst,
    });

    clearPreyMark(g, e, h, tgt);
    d.u[U_R_ACTIVE] = 0;
    d.u[U_R_NO_MARK] = 1;
    h.cast_lock = 0;
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const slot = ctx.slot;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    const d = c.dynConst(h);

    if (slot == 3) {
        if (dist <= r_range and canCast(g, e, h, 3, tp) and (ehp.hp < ehp.max * 0.65 or dist > ctx.st.range + 200.0)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        return false;
    }

    if (h.spell.form == 0) {
        switch (slot) {
            0 => if (dist <= q_splash_radius) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                return true;
            },
            2 => if (dist <= bite_range + 65.0 and (h.mp >= fury_cap or ehp.hp < ehp.max * 0.40 or d.u[U_Q_CHARGES] == 0)) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            },
            1 => if ((dist > 450.0 and dist < 1300.0) or (my_hp.hp < my_hp.max * 0.55 and h.mp >= 50.0)) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
                return true;
            },
            else => {},
        }
    } else {
        switch (slot) {
            0 => if (dist <= 1400.0) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.2)) } });
                return true;
            },
            2 => if (dist > 280.0 and dist <= 850.0) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            },
            1 => if (dist <= unburrow_radius + 40.0) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            },
            else => {},
        }
    }
    return false;
}

// ---------------------------------------------------------------------- tests

test "Rek'Sai P: fury builds on attack and heals while burrowed" {
    const g = try c.testDuel(.reksai);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const hp = g.w.get(p, .health).?;
    try std.testing.expectEqual(@as(f32, 0), h.mp);

    // Attack to generate Fury
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(p, .stop);
    try std.testing.expect(h.mp >= 25.0);

    // Take damage, fill Fury to 100, then Burrow to heal
    h.mp = 100.0;
    hp.hp = hp.max * 0.5;
    const hp_before = hp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 3.2);

    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expect(h.mp < 5.0);
    try std.testing.expect(hp.hp > hp_before + hp.max * 0.15);
}

test "Rek'Sai Q: resets attack, grants 35% AS and 3 empowered splash attacks" {
    const g = try c.testDuel(.reksai);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    const splash_dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000 },
        .buffs = c.comp.Buffs{},
    });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const at = g.w.get(p, .attack).?;
    const st = g.w.get(p, .stats).?;
    const base_as = st.as_pct;

    at.cd = 0.8;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.05);

    try std.testing.expect(at.cd <= 0);
    try std.testing.expect(st.as_pct >= base_as + 0.34);
    try std.testing.expectEqual(@as(u8, 3), h.kit.dyn.u[U_Q_CHARGES]);

    const splash_hp0 = g.w.get(splash_dummy, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    g.command(p, .stop);

    try std.testing.expect(h.kit.dyn.u[U_Q_CHARGES] < 3);
    try std.testing.expect(g.w.get(splash_dummy, .health).?.hp < splash_hp0);
}

test "Rek'Sai W: burrow grants MS and tremor sense; unburrow knocks up" {
    const g = try c.testDuel(.reksai);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const st = g.w.get(p, .stats).?;
    const ms_before = st.ms;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expect(st.ms >= ms_before + 24.0);

    // Moving enemy inside 1500 range triggers Tremor Sense
    g.command(foe, .{ .move = .{ .x = 6700, .y = 7000 } });
    c.runSim(g, 0.25);
    try std.testing.expect(h.kit.dyn.f[F_TREMOR_COUNT] >= 1.0);
    g.command(foe, .stop);

    // Move foe into unburrow range and wait past W's 0.75s anti-double-tap lockout
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    c.runSim(g, 0.8);
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.15);

    try std.testing.expectEqual(@as(u8, 0), h.spell.form);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(hasPreyMark(h, foe));
}

test "Rek'Sai E: Furious Bite converts to 125% true damage at 100 Fury" {
    const g = try c.testDuel(.reksai);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const fhp = g.w.get(foe, .health).?;

    // Unempowered E (0 Fury): physical damage mitigated by lvl-18 armor
    h.mp = 0;
    const hp0 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.35);
    const phys_dmg = hp0 - fhp.hp;
    try std.testing.expect(phys_dmg > 50.0);

    // Wait E cooldown, refill Fury to 100, cast empowered E -> 125% true damage (bypasses armor)
    c.runSim(g, 6.2);
    h.mp = 100.0;
    h.kit.dyn.f[F_FURY_IDLE] = 0;
    const hp1 = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.35);
    const true_dmg = hp1 - fhp.hp;

    try std.testing.expectEqual(@as(f32, 0), h.mp);
    try std.testing.expectApproxEqAbs(@as(f32, 240.0), true_dmg, 5.0);
    try std.testing.expect(true_dmg > phys_dmg * 1.5);
}

test "Rek'Sai R: Void Rush requires Prey Mark, leaps untargetably, and deals max-HP damage" {
    const g = try c.testDuel(.reksai);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7100, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const fhp = g.w.get(foe, .health).?;

    // Cannot cast R without Prey Mark
    try std.testing.expect(!canCast(g, p, h, 3, .{ .x = 7100, .y = 7000 }));
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[U_R_ACTIVE]);

    // Apply Prey Mark via Burrowed Q (Prey Seeker)
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(hasPreyMark(h, foe));

    // Cast Void Rush onto marked foe
    const hp_before_r = fhp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7100, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(c.kits.untargetable(g, p));

    c.runSim(g, 0.9);
    try std.testing.expect(!c.kits.untargetable(g, p));
    try std.testing.expectEqual(@as(u8, 0), h.spell.form);
    try std.testing.expect(fhp.hp < hp_before_r - 300.0);
    try std.testing.expect(c.posOf(g, p).dist(c.posOf(g, foe)) < 250.0);
    try std.testing.expect(!hasPreyMark(h, foe));
}

test "Rek'Sai E2: Burrowed Tunnel dashes and spawns a persistent segment tunnel field" {
    const g = try c.testDuel(.reksai);
    defer g.destroy();

    const p = g.player;
    const h = g.w.get(p, .hero).?;

    // Burrow first (W)
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[U_BURROW_VIS]);

    const start_p = c.posOf(g, p);
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = start_p.x + 600.0, .y = start_p.y } } });
    c.runSim(g, 0.85);

    try std.testing.expect(c.posOf(g, p).x > start_p.x + 400.0);
    var found_tunnel = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.shape == .segment and f.slot == 2 and f.tag == tag_tunnel and f.owner.eql(p)) {
            found_tunnel = true;
            try std.testing.expect(f.p.dist(start_p) < 5.0);
            try std.testing.expect(f.p2.x > start_p.x + 400.0);
            break;
        }
    }
    try std.testing.expect(found_tunnel);
}
