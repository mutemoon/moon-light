//! Shyvana (希瓦娜) — Half-Dragon fighter/jungler kit: Furyborn passive, Twin Bite, Burnout, Flame Breath, Dragon's Descent.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const style = @import("../../style.zig");

const U_INIT = 0;
const U_Q_CHARGES = 1;
const U_Q_RANK = 2;
const U_W_DRAGON = 3;
const U_E_RANK = 4;
const U_R_DASHING = 5;
const U_CAST_TEL = 6;
const U_FORM_VIS = 7;

const F_Q_TIMER = 0;
const F_W_TIMER = 1;
const F_W_EXTRA = 2;
const F_W_TICK = 3;
const F_W_DMG = 4;
const F_R_DMG = 5;

const PT_W_TRAIL = 0;
const PT_R_START = 1;

const fury_cap: f32 = 100.0;
const fury_per_attack: f32 = 2.0;
const fury_dragon_drain: f32 = 5.0;
const q_dur: f32 = 6.0;
const q_radius: f32 = 300.0;
const q_cone_half: f32 = 0.95;
const w_dur: f32 = 3.0;
const w_extra_cap: f32 = 4.0;
const w_tick_interval: f32 = 0.5;
const w_radius_human: f32 = 325.0;
const w_radius_dragon: f32 = 425.0;
const w_trail_step: f32 = 85.0;
const w_trail_radius: f32 = 140.0;
const w_trail_dur: f32 = 2.0;
const e_range: f32 = 925.0;
const e_speed: f32 = 1600.0;
const e_width: f32 = 65.0;
const e_mark_dur: f32 = 5.0;
const e_mark_val: f32 = 51.0;
const e_windup: f32 = 0.25;
const e_cone_half: f32 = 0.42;
const r_windup: f32 = 0.15;
const r_dash_range: f32 = 850.0;
const r_dash_speed: f32 = 1650.0;
const r_dash_arc_h: f32 = 1.65;
const r_impact_radius: f32 = 350.0;
const r_push_dist: f32 = 160.0;

pub const def: c.data.HeroDef = .{
    .name = "希瓦娜",
    .title = "龙血武姬",
    .role = "战士 · 打野",
    .lore = "半龙之躯流淌着炽热龙血，积蓄狂怒化作巨龙焚尽战场。",
    .passive = .{ "龙族血统", "击杀大型野怪 +1 层、英雄参与击杀 +3 层，每层永久提供 +0.3 护甲和魔抗" },
    .base = .{
        .hp = 665,
        .mp = 100,
        .hp_regen = 1.7,
        .mp_regen = 0,
        .ad = 66,
        .armor = 38,
        .mr = 32,
        .attack_speed = 0.66,
        .ms = 350,
        .range = 150,
    },
    .per = .{
        .hp = 109,
        .mp = 0,
        .hp_regen = 0.16,
        .mp_regen = 0,
        .ad = 3.4,
        .armor = 4.5,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .aatrox,
    .resource = .fury,
    .abilities = .{
        .{
            .name = "龙牙突击",
            .desc = "重置普攻并使下次普攻连击两次，额外造成 20/35/50/65/80% AD (+25% AP) 伤害",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 0,
            .dmg_per = 0,
            .ad = 0.20,
            .ap = 0.25,
            .dtype = .physical,
            .range = q_radius,
            .radius = q_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "烈火燎原",
            .desc = "周身环绕烈焰旋涡持续 3 秒，提供移动速度并每 0.5 秒造成 10-30 (+10% 额外AD) 魔法伤害，普攻可延长时间",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12.0,
            .cd_per = 0,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 12,
            .ad = 0.20,
            .dtype = .magic,
            .range = w_radius_human,
            .radius = w_radius_human,
            .buff_dur = w_dur,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "烈焰吐息",
            .desc = "喷吐穿透火球造成 60/100/140/180/220 (+40% AD) (+90% AP) 魔法伤害并标记敌人 5 秒，普攻额外造成 3% 最大生命值魔法伤害",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 40,
            .ad = 0.40,
            .ap = 0.90,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = e_windup,
            .recover = 0.12,
        },
        .{
            .name = "魔龙降世",
            .desc = "消耗 100 怒气飞扑并变身巨龙，获得 +150-350 生命值与 +25-75 射程，造成 150/250/350 (+100% AP) 魔法伤害并击退沿途敌人",
            .kind = .special,
            .style = .ult_burst,
            .cd = 0,
            .cd_per = 0,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 1.0,
            .dtype = .magic,
            .range = r_dash_range,
            .radius = r_impact_radius,
            .speed = r_dash_speed,
            .windup = r_windup,
            .recover = 0.15,
        },
    },
    .alt_abilities = .{
        .{
            .name = "龙牙突击·龙",
            .desc = "龙形态下顺劈前方锥形范围内的所有敌人",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 0,
            .dmg_per = 0,
            .ad = 0.20,
            .ap = 0.25,
            .dtype = .physical,
            .range = q_radius,
            .radius = q_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "烈火燎原·龙",
            .desc = "龙形态下烈焰旋涡范围扩大至 425 码，并在经过地面留下焦灼火径",
            .kind = .special,
            .style = .buff_shield,
            .cd = 12.0,
            .cd_per = 0,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 12,
            .ad = 0.20,
            .dtype = .magic,
            .range = w_radius_dragon,
            .radius = w_radius_dragon,
            .buff_dur = w_dur,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "烈焰吐息·龙",
            .desc = "龙形态下向扇形喷吐 5 枚穿透火球并标记命中的所有敌人",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 40,
            .ad = 0.40,
            .ap = 0.90,
            .dtype = .magic,
            .range = e_range,
            .radius = e_width,
            .speed = e_speed,
            .windup = e_windup,
            .recover = 0.12,
        },
        .{
            .name = "魔龙降世",
            .desc = "已处于龙形态，持续消耗怒气维持变身",
            .kind = .special,
            .style = .ult_burst,
            .cd = 0,
            .cd_per = 0,
            .mana = 0,
            .range = r_dash_range,
            .radius = r_impact_radius,
            .windup = 0,
            .recover = 0,
        },
    },
    .alt_form = .{ .stats = .{} },
    .skill_order = .{ 1, 2, 0 },
    .build = &.{
        .dorans_blade,
        .boots,
        .trinity_force,
        .steelcaps,
        .spear_shojin,
        .sundered_sky,
        .steraks_gage,
        .deaths_dance,
    },
};

fn bonusAd(h: *const c.comp.Hero, total_ad: f32) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, total_ad - base_ad);
}

fn isLargeMonster(k: c.data.UnitKind) bool {
    return switch (k) {
        .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => true,
        else => false,
    };
}

fn hasFlameMark(g: *const Game, src: Entity, dst: Entity) bool {
    const bf = g.w.get(dst, .buffs) orelse return false;
    for (bf.list) |bx| {
        if (bx.kind == .stats and bx.time > 0 and bx.src.eql(src) and @abs(bx.value - e_mark_val) < 0.02) {
            return true;
        }
    }
    return false;
}

fn toggleDragonForm(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const saved_cd = h.cd;
    const saved_max = h.cd_max;
    c.spellbook.toggleForm(g, e);
    h.cd = saved_cd;
    h.cd_max = saved_max;
    c.dyn(h).u[U_FORM_VIS] = h.spell.form;
}

fn appendUnique(list: *c.effect.TargetList, tgt: Entity) void {
    for (list.slice()) |x| if (x.eql(tgt)) return;
    if (list.len < list.items.len) {
        list.items[list.len] = tgt;
        list.len += 1;
    }
}

fn pulseBurnout(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const dmg = d.f[F_W_DMG];
    if (dmg <= 0) return;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const radius = if (h.spell.form == 1 or d.u[U_W_DRAGON] == 1) w_radius_dragon else w_radius_human;

    var list: c.effect.TargetList = .{};
    const q_ring = c.effect.queryCircle(g, e, team, pos, radius, .{});
    for (q_ring.slice()) |tgt| appendUnique(&list, tgt);

    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.slot != 1 or f.left <= 0 or !f.owner.eql(e)) continue;
        const q_tr = c.effect.queryCircle(g, e, team, f.p, f.radius, .{});
        for (q_tr.slice()) |tgt| appendUnique(&list, tgt);
    }

    for (list.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .buff_shield });
    }
}

fn landDragonDescent(g: *Game, e: Entity, d: *c.kits.DynState) void {
    const end_pos = c.posOf(g, e);
    const start_pos = d.pt[PT_R_START];
    const team = c.teamOf(g, e);
    const dmg = d.f[F_R_DMG];
    const a = &def.abilities[3];

    var list: c.effect.TargetList = .{};
    const delta = end_pos.sub(start_pos);
    if (delta.len() > 10.0) {
        const q_rect = c.effect.queryRect(g, e, team, start_pos, delta.angle(), delta.len(), r_impact_radius * 0.5, .{});
        for (q_rect.slice()) |tgt| appendUnique(&list, tgt);
    }
    const q_circ = c.effect.queryCircle(g, e, team, end_pos, r_impact_radius, .{});
    for (q_circ.slice()) |tgt| appendUnique(&list, tgt);

    const push_origin = if (delta.len() > 10.0) start_pos else end_pos;
    const impact_dir = if (delta.len() > 1.0) delta.angle() else if (g.w.get(e, .pos)) |p| p.face else 0;
    g.emit(.{ .area = .{ .p = end_pos, .dir = impact_dir, .radius = r_impact_radius, .a = a, .src = e } });
    for (list.slice()) |tgt| {
        g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
        c.effect.displaceUnit(g, tgt, push_origin, r_push_dist);
    }
}

pub fn castVariant(h: *const c.comp.Hero, slot: u8) u8 {
    _ = slot;
    return h.spell.form;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.perm_u > 0) {
        const res = @as(f32, @floatFromInt(d.perm_u)) * 0.3;
        s.armor += res;
        s.mr += res;
    }
    if (h.spell.form == 1 and h.rank[3] > 0) {
        const r_idx = @as(f32, @floatFromInt(h.rank[3] - 1));
        s.hp += 150.0 + 100.0 * r_idx;
        s.range += 25.0 + 25.0 * r_idx;
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive) return false;
    const d = c.dynConst(h);
    return d.u[U_Q_CHARGES] > 0 and d.f[F_Q_TIMER] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = g.w.get(e, .stats) orelse return .{};
    var mark_magic: f32 = 0;
    if (hasFlameMark(g, e, target)) {
        if (g.w.get(target, .health)) |thp| {
            const tu = g.w.get(target, .unit);
            const raw_pct = thp.max * 0.03;
            mark_magic = if (tu != null and tu.?.kind != .hero) @min(150.0, raw_pct) else raw_pct;
        }
    }
    if (d.u[U_Q_CHARGES] == 0 or d.f[F_Q_TIMER] <= 0) {
        return if (mark_magic > 0) .{ .magic_bonus = mark_magic } else .{};
    }
    const q_rank = @max(1, d.u[U_Q_RANK]);
    const ad_ratio = 0.20 + 0.15 * @as(f32, @floatFromInt(q_rank -| 1));
    return .{
        .extra_phys = ad_ratio * st.ad,
        .magic_bonus = 0.25 * st.ap + mark_magic,
        .hit_style = .arc_slash,
        .instant = true,
        .vfx_slot = 0,
        .vfx_variant = h.spell.form,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    h.mp = @min(fury_cap, h.mp + fury_per_attack);

    const d = c.dyn(h);
    if (d.f[F_W_TIMER] > 0 and d.f[F_W_EXTRA] < w_extra_cap) {
        const add_t = @min(1.0, w_extra_cap - d.f[F_W_EXTRA]);
        d.f[F_W_TIMER] += add_t;
        d.f[F_W_EXTRA] += add_t;
    }

    if (d.u[U_Q_CHARGES] > 0 and d.f[F_Q_TIMER] > 0) {
        d.u[U_Q_CHARGES] -= 1;
        if (d.u[U_Q_CHARGES] == 0) d.f[F_Q_TIMER] = 0;

        if (h.spell.form == 1) {
            if (g.w.get(e, .stats)) |st| {
                const q_rank = @max(1, d.u[U_Q_RANK]);
                const ad_ratio = 1.20 + 0.15 * @as(f32, @floatFromInt(q_rank -| 1));
                const cleave_phys = ad_ratio * st.ad;
                const cleave_mag = 0.25 * st.ap;
                const pos = c.posOf(g, e);
                const face = if (g.w.get(e, .pos)) |ps| ps.face else c.dirTo(pos, c.posOf(g, target)).angle();
                const targets = c.effect.queryCone(g, e, c.teamOf(g, e), pos, face, q_radius, q_cone_half, .{ .exclude = target });
                for (targets.slice()) |dst| {
                    g.hit(.{ .src = e, .dst = dst, .amount = cleave_phys, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = .arc_slash, .variant = 1 });
                    if (cleave_mag > 0) {
                        g.hit(.{ .src = e, .dst = dst, .amount = cleave_mag, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash, .variant = 1 });
                    }
                }
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = h;
    if (dealt <= 0 or !flags.ability or flags.proc or flags.basic or tu.kind.structure()) return;
    if (g.w.get(dst, .buffs)) |b| {
        b.add(.{ .kind = .stats, .value = e_mark_val, .time = e_mark_dur, .dur = e_mark_dur, .src = src });
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    if (isLargeMonster(victim_kind)) {
        kh.kit.dyn.perm_u +|= 1;
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const kh = g.w.get(killer, .hero) orelse return;
    kh.kit.dyn.perm_u +|= 3;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (slot == 3) {
        return h.spell.form == 0 and h.mp >= fury_cap;
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);

    switch (ctx.slot) {
        0 => {
            d.u[U_Q_CHARGES] = 1;
            d.u[U_Q_RANK] = @max(1, ctx.spell.rank);
            d.f[F_Q_TIMER] = q_dur;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        1 => {
            const rank = @max(1, ctx.spell.rank);
            const bad = bonusAd(h, ctx.stats.ad);
            const pulse_dmg = (20.0 + 12.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.20 * bad) * w_tick_interval;
            const ms_pct = 0.30 + 0.05 * @as(f32, @floatFromInt(rank -| 1));

            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = ms_pct, .time = w_dur, .dur = w_dur });
            }
            d.u[U_W_DRAGON] = if (h.spell.form == 1) 1 else 0;
            d.f[F_W_TIMER] = w_dur;
            d.f[F_W_EXTRA] = 0;
            d.f[F_W_TICK] = w_tick_interval - 0.05;
            d.f[F_W_DMG] = pulse_dmg;
            d.pt[PT_W_TRAIL] = c.posOf(g, e);
            if (h.spell.form == 1) {
                if (g.fields.spawnGroundZone(e, c.teamOf(g, e), d.pt[PT_W_TRAIL], w_trail_radius, w_trail_dur, 0, 0, .magic)) |zi| {
                    g.fields.list[zi].slot = 1;
                }
            }
        },
        2 => {
            const rank = @max(1, ctx.spell.rank);
            const dmg = 60.0 + 40.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * ctx.stats.ad + 0.90 * ctx.stats.ap;
            const is_dragon = h.spell.form == 1;

            const p = c.posOf(g, e);
            const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const dir = c.dirTo(p, ctx.cursor);
            const start = p.add(dir.mul(rad));
            const team = c.teamOf(g, e);

            d.u[U_E_RANK] = rank;
            if (is_dragon) {
                const fan = [_]f32{ -0.40, -0.20, 0.0, 0.20, 0.40 };
                for (fan) |ang_off| {
                    const fdir = Vec2.fromAngle(dir.angle() + ang_off);
                    _ = c.projectile.spawnLinear(g, .{
                        .src = e,
                        .team = team,
                        .start = p.add(fdir.mul(rad)),
                        .dir = fdir,
                        .speed = e_speed,
                        .range = e_range,
                        .width = e_width,
                        .dmg = dmg,
                        .dtype = .magic,
                        .pierce = true,
                        .ability = ctx.spell.def,
                        .color = ctx.spell.def.color,
                        .vfx_slot = 2,
                        .vfx_variant = 1,
                    });
                }
            } else {
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = start,
                    .dir = dir,
                    .speed = e_speed,
                    .range = e_range,
                    .width = e_width,
                    .dmg = dmg,
                    .dtype = .magic,
                    .pierce = true,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .vfx_slot = 2,
                    .vfx_variant = 0,
                });
            }
        },
        3 => {
            if (h.spell.form != 0 or h.mp < fury_cap) return;
            const rank = @max(1, ctx.spell.rank);
            const r_dmg = 150.0 + 100.0 * @as(f32, @floatFromInt(rank -| 1)) + ctx.stats.ap;

            toggleDragonForm(g, e, h);
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .time = 0.65 });
            }
            d.pt[PT_R_START] = c.posOf(g, e);
            d.f[F_R_DMG] = r_dmg;
            if (c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = r_dash_range,
                .speed = r_dash_speed,
                .wall_mode = .cross_if_landable,
                .arc_h = r_dash_arc_h,
            })) {
                d.u[U_R_DASHING] = 1;
            } else {
                d.u[U_R_DASHING] = 0;
                landDragonDescent(g, e, d);
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[U_INIT] == 0) {
        d.u[U_INIT] = 1;
        if (!g.sandbox) h.mp = 0;
    }
    d.u[U_FORM_VIS] = h.spell.form;

    if (h.cast.slot == 2 or h.cast.slot == 3) {
        if (d.u[U_CAST_TEL] == 0) {
            d.u[U_CAST_TEL] = 1;
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            const team = c.teamOf(g, e);
            const dur = h.cast.t + c.dt;
            if (h.cast.slot == 2) {
                if (h.spell.form == 1) {
                    g.fx(pos, .{
                        .kind = .telegraph_cone,
                        .dur = dur,
                        .radius = e_range,
                        .width = e_cone_half,
                        .dir = dir.angle(),
                        .team = team,
                        .color = style.vfx_pal.flame,
                    });
                } else {
                    g.fx(pos, .{
                        .kind = .telegraph_rect,
                        .dur = dur,
                        .radius = e_range,
                        .width = e_width,
                        .dir = dir.angle(),
                        .to = pos.add(dir.mul(e_range)),
                        .team = team,
                        .color = style.vfx_pal.flame,
                    });
                }
            } else {
                const dist = @min(pos.dist(h.cast.at), r_dash_range);
                g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = dur,
                    .radius = dist,
                    .width = r_impact_radius * 0.5,
                    .dir = dir.angle(),
                    .to = pos.add(dir.mul(dist)),
                    .team = team,
                    .color = style.vfx_pal.flame,
                });
            }
        }
    } else {
        d.u[U_CAST_TEL] = 0;
    }

    if (d.f[F_Q_TIMER] > 0) {
        d.f[F_Q_TIMER] -= c.dt;
        if (d.f[F_Q_TIMER] <= 0) {
            d.f[F_Q_TIMER] = 0;
            d.u[U_Q_CHARGES] = 0;
        }
    }

    if (d.f[F_W_TIMER] > 0) {
        d.f[F_W_TIMER] -= c.dt;
        if (h.spell.form == 1) {
            d.u[U_W_DRAGON] = 1;
            const pos = c.posOf(g, e);
            if (pos.dist(d.pt[PT_W_TRAIL]) >= w_trail_step) {
                d.pt[PT_W_TRAIL] = pos;
                if (g.fields.spawnGroundZone(e, c.teamOf(g, e), pos, w_trail_radius, w_trail_dur, 0, 0, .magic)) |zi| {
                    g.fields.list[zi].slot = 1;
                }
            }
        }
        d.f[F_W_TICK] += c.dt;
        if (d.f[F_W_TICK] >= w_tick_interval) {
            d.f[F_W_TICK] -= w_tick_interval;
            pulseBurnout(g, e, h, d);
        }
        if (d.f[F_W_TIMER] <= 0) {
            d.f[F_W_TIMER] = 0;
            d.f[F_W_EXTRA] = 0;
            d.f[F_W_TICK] = 0;
            d.f[F_W_DMG] = 0;
            d.u[U_W_DRAGON] = 0;
        }
    }

    if (d.u[U_R_DASHING] == 1) {
        const m = g.w.get(e, .mover);
        if (m == null or m.?.dash_t <= 0) {
            d.u[U_R_DASHING] = 0;
            landDragonDescent(g, e, d);
        }
    }

    if (h.spell.form == 1) {
        h.mp = @max(0.0, h.mp - fury_dragon_drain * c.dt);
        if (h.mp <= 0) {
            toggleDragonForm(g, e, h);
        }
    } else if (h.rank[3] > 0) {
        const regen = 1.0 + 0.5 * @as(f32, @floatFromInt(h.rank[3] - 1));
        h.mp = @min(fury_cap, h.mp + regen * c.dt);
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    switch (ctx.slot) {
        3 => if (ctx.h.spell.form == 0 and ctx.h.mp >= fury_cap and dist <= r_dash_range) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (dist <= e_range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(ctx.vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist <= w_radius_dragon) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = ctx.p } });
            return true;
        },
        0 => if (dist <= ctx.st.range + 120.0) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

// ---------------------------------------------------------------------- tests

test "Shyvana P: Scalemail stacks armor and MR on large monsters and hero takedowns" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const st = g.w.get(p, .stats).?;
    const armor0 = st.armor;
    const mr0 = st.mr;

    // Kill a spawned large monster (+1 stack = +0.3 armor/mr)
    const camp_mob = g.spawnMonster(.turtle, .{ .x = 6520, .y = 7100 }, 0, 0);
    g.w.get(camp_mob, .health).?.hp = 1.0;
    g.hit(.{ .src = p, .dst = camp_mob, .amount = 50.0, .dtype = .true_damage, .flags = .{ .basic = true } });
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u16, 1), h.kit.dyn.perm_u);
    try std.testing.expectApproxEqAbs(armor0 + 0.3, st.armor, 0.05);
    try std.testing.expectApproxEqAbs(mr0 + 0.3, st.mr, 0.05);

    // Kill an enemy hero (+3 stacks = +0.9 more armor/mr)
    g.w.get(foe, .health).?.hp = 1.0;
    g.hit(.{ .src = p, .dst = foe, .amount = 50.0, .dtype = .true_damage, .flags = .{ .basic = true } });
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u16, 4), h.kit.dyn.perm_u);
    try std.testing.expectApproxEqAbs(armor0 + 1.2, st.armor, 0.05);
    try std.testing.expectApproxEqAbs(mr0 + 1.2, st.mr, 0.05);
}

test "Shyvana Q: Twin Bite resets attack, deals twin hit damage, and cleaves frontal cone in Dragon form" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.teleport(foe2, .{ .x = 6640, .y = 7060 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const at = g.w.get(p, .attack).?;
    const fhp = g.w.get(foe, .health).?;
    const fhp2 = g.w.get(foe2, .health).?;

    // Baseline single basic attack damage
    const hp0 = fhp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    const basic_dmg = hp0 - fhp.hp;
    try std.testing.expect(basic_dmg > 20.0);

    // Cast Q: resets attack CD and primes Twin Bite
    at.cd = 0.9;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(at.cd <= 0);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[U_Q_CHARGES]);

    const mod_human = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod_human.instant);
    try std.testing.expectEqual(@as(u8, 0), mod_human.vfx_slot);
    try std.testing.expectEqual(@as(u8, 0), mod_human.vfx_variant);

    const hp1 = fhp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    const emp_dmg = hp1 - fhp.hp;
    try std.testing.expect(emp_dmg > basic_dmg * 1.4);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[U_Q_CHARGES]);

    // Dragon Q cleaves frontal cone hitting secondary enemy
    h.mp = 100.0;
    toggleDragonForm(g, p, h);
    g.tick();
    h.cd[0] = 0;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.05);
    const mod_dragon = modifyBasicAttack(g, p, h, foe);
    try std.testing.expectEqual(@as(u8, 1), mod_dragon.vfx_variant);

    const f2_before = fhp2.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    try std.testing.expect(fhp2.hp < f2_before - 50.0);
}

test "Shyvana W: Burnout grants MS, pulses AoE fire damage, and leaves trail in Dragon form" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6580, .y = 7000 });
    g.tick();

    const st = g.w.get(p, .stats).?;
    const ms0 = st.ms;
    const fhp = g.w.get(foe, .health).?;
    const fhp_before = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);
    try std.testing.expect(st.ms > ms0 * 1.25);

    c.runSim(g, 1.5);
    try std.testing.expect(fhp.hp < fhp_before - 40.0);

    // Dragon form W spawns burning trail ground_zone with slot = 1
    const h = g.w.get(p, .hero).?;
    h.mp = 100.0;
    toggleDragonForm(g, p, h);
    h.cd[1] = 0;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    var saw_trail = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(p)) saw_trail = true;
    }
    try std.testing.expect(saw_trail);
}

test "Shyvana E: Flame Breath telegraphs, pierces and marks targets, and fires 5-fireball fan in Dragon form" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.teleport(foe2, .{ .x = 6950, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const fhp2 = g.w.get(foe2, .health).?;
    const hp0 = fhp.hp;
    const hp20 = fhp2.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_rect = false;
    var fq = g.w.query(&.{ .fx });
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_rect = true;
    };
    try std.testing.expect(saw_rect);

    c.runSim(g, 0.65);
    try std.testing.expect(fhp.hp < hp0 - 100.0);
    try std.testing.expect(fhp2.hp < hp20 - 100.0);
    try std.testing.expect(hasFlameMark(g, p, foe));
    try std.testing.expect(hasFlameMark(g, p, foe2));

    // Dragon E telegraphs cone and spawns 5 fireballs in a fan
    const h = g.w.get(p, .hero).?;
    h.mp = 100.0;
    toggleDragonForm(g, p, h);
    h.cd[2] = 0;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_cone = false;
    var fq2 = g.w.query(&.{ .fx });
    while (fq2.next()) |fr| if (fr.get(.fx).kind == .telegraph_cone) {
        saw_cone = true;
    };
    try std.testing.expect(saw_cone);

    c.runSim(g, 0.20);
    var n_proj: usize = 0;
    var pq = g.w.query(&.{ .proj });
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_variant == 1) {
        n_proj += 1;
    };
    try std.testing.expectEqual(@as(usize, 5), n_proj);
}

test "Shyvana R: Dragon's Descent requires 100 Fury, telegraphs, transforms, dashes, and pushes enemies" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6950, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const hp = g.w.get(p, .health).?;
    const st = g.w.get(p, .stats).?;
    const fhp = g.w.get(foe, .health).?;

    // Cannot cast R below 100 Fury
    h.mp = 50.0;
    try std.testing.expect(!canCast(g, p, h, 3, .{ .x = 6950, .y = 7000 }));

    // Fill Fury to 100 and cast Dragon's Descent toward foe
    h.mp = 100.0;
    const max_hp_human = hp.max;
    const range_human = st.range;
    const fhp0 = fhp.hp;
    const foe_x0 = g.w.get(foe, .pos).?.p.x;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6950, .y = 7000 } } });
    c.runSim(g, 0.08);
    var saw_r_tel = false;
    var fq = g.w.query(&.{ .fx });
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_r_tel = true;
    };
    try std.testing.expect(saw_r_tel);

    c.runSim(g, 0.7);
    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expectApproxEqAbs(max_hp_human + 350.0, hp.max, 1.0);
    try std.testing.expectApproxEqAbs(range_human + 75.0, st.range, 1.0);
    try std.testing.expect(fhp.hp < fhp0 - 150.0);
    try std.testing.expect(g.w.get(foe, .pos).?.p.x > foe_x0 + 40.0);
}
