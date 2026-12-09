//! 克烈 (Kled) — 暴脾气骑士，骑乘/下马双形态、捕熊陷阱、暴力倾向、二段跃击与全军冲锋。
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const data = c.data;
const comp = c.comp;

const skaarl_base_hp: f32 = 400;
const skaarl_hp_per_lv: f32 = 60;
const skaarl_base_armor: f32 = 8;
const skaarl_armor_per_lv: f32 = 1.0;
const skaarl_base_mr: f32 = 6;
const skaarl_mr_per_lv: f32 = 0.6;
const skaarl_ms_bonus: f32 = 60;

const courage_max: f32 = 100;
const courage_passive_rate: f32 = 2.0;
const courage_aa_hero: f32 = 15.0;
const courage_aa_unit: f32 = 5.0;
const courage_q_hero: f32 = 5.0;
const courage_q_unit: f32 = 2.0;
const courage_takedown: f32 = 30.0;
const courage_kill_unit: f32 = 4.0;

const q_tether_dur: f32 = 1.5;
const q_tether_break_dist: f32 = 950;
const q_pull_dist: f32 = 250;
const q_proj_speed: f32 = 1600;
const q_proj_width: f32 = 45;

const e_dash_speed: f32 = 1400;
const e_recast_window: f32 = 3.0;
const e_recast_max_range: f32 = 1200;

const r_charge_speed: f32 = 950;
const r_trail_dur: f32 = 4.0;
const r_trail_radius: f32 = 220;
const r_impact_range: f32 = 160;

pub const def: data.HeroDef = .{
    .name = "克烈",
    .title = "暴脾气骑士",
    .role = "战士",
    .lore = "骑着胆小却忠诚的蜥蜴斯卡尔冲锋陷阵，下马后积攒勇气召回坐骑。",
    .passive = .{ "回到身边", "骑乘斯卡尔获额外生命与双抗；斯卡尔耗尽后下马，攻击与技能积攒勇气满百自动重骑" },
    .base = .{
        .hp = 340,
        .mp = 0,
        .hp_regen = 1.4,
        .mp_regen = 0,
        .ad = 65,
        .armor = 26,
        .mr = 26,
        .attack_speed = 0.625,
        .ms = 285,
        .range = 150,
    },
    .per = .{
        .hp = 50,
        .hp_regen = 0.14,
        .ad = 3.5,
        .armor = 3.7,
        .mr = 1.45,
        .as_pct = 0.035,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .none,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{
        .dorans_blade,
        .ravenous_hydra,
        .black_cleaver,
        .sundered_sky,
        .steraks_gage,
        .deaths_dance,
        .steelcaps,
    },
    .abilities = .{
        .{
            .name = "机关陷阱",
            .desc = "扔出捕熊陷阱钩住首个敌人并减速，1.5秒内未挣脱则造成额外物理伤害并将其拽向克烈（可被小兵阻挡）",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 14,
            .cd_per = 2,
            .mana = 0,
            .dmg = 40,
            .dmg_per = 30,
            .ad = 0.6,
            .dtype = .physical,
            .range = 800,
            .radius = 45,
            .speed = 1600,
            .windup = 0.2,
            .recover = 0.15,
        },
        .{
            .name = "暴力倾向",
            .desc = "克烈接下来4次普攻获得40-80%攻速，第4击造成目标当前生命3-5%额外物理伤害",
            .kind = .special,
            .style = .whet,
            .cd = 14,
            .cd_per = 2,
            .mana = 0,
            .dmg = 0,
            .dtype = .physical,
            .range = 0,
        },
        .{
            .name = "跃击",
            .desc = "向目标方向突进穿过地形，造成70-230(+0.8AD)物理伤害并获50%移速；命中后可再次跃向初始目标",
            .kind = .special,
            .style = .dash_strike,
            .cd = 16,
            .cd_per = 2,
            .mana = 0,
            .dmg = 70,
            .dmg_per = 40,
            .ad = 0.8,
            .dtype = .physical,
            .range = 550,
            .radius = 85,
            .speed = 1400,
        },
        .{
            .name = "冲啊啊啊啊啊！！！",
            .desc = "向目标地点冲锋，获20-40%最大生命护盾并留下50%移速路径，撞击首个敌方英雄造成200-600(+1.5AD)物理伤害",
            .kind = .special,
            .style = .charge,
            .cd = 160,
            .cd_per = 20,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 200,
            .ad = 1.5,
            .dtype = .physical,
            .range = 3500,
            .radius = 160,
            .speed = 950,
        },
    },
    .alt_abilities = .{
        .{
            .name = "随身手枪",
            .desc = "向目标方向发射散弹造成物理伤害，击退自身并命中回复勇气值",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 12,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 35,
            .dmg_per = 15,
            .ad = 0.8,
            .dtype = .physical,
            .range = 700,
            .radius = 30,
            .speed = 2000,
            .windup = 0.15,
            .recover = 0.1,
        },
        .{
            .name = "暴力倾向",
            .desc = "克烈接下来4次普攻获得40-80%攻速，第4击造成目标当前生命3-5%额外物理伤害",
            .kind = .special,
            .style = .whet,
            .cd = 14,
            .cd_per = 2,
            .mana = 0,
            .dmg = 0,
            .dtype = .physical,
            .range = 0,
        },
        .{
            .name = "跃击（不可用）",
            .desc = "非骑乘状态无法使用",
            .kind = .special,
            .style = .dash_strike,
            .cd = 16,
            .cd_per = 2,
            .mana = 0,
            .range = 0,
        },
        .{
            .name = "冲锋（不可用）",
            .desc = "非骑乘状态无法使用",
            .kind = .special,
            .style = .charge,
            .cd = 160,
            .cd_per = 20,
            .mana = 0,
            .range = 0,
        },
    },
};

fn skaarlMaxHp(level: u8) f32 {
    return skaarl_base_hp + skaarl_hp_per_lv * @as(f32, @floatFromInt(level -| 1));
}

fn mounted(h: *const comp.Hero) bool {
    return h.spell.form == 0;
}

fn wRank(h: *const comp.Hero) u8 {
    return @max(1, h.kit.dyn.u[3]);
}

fn addCourage(g: *Game, e: Entity, h: *comp.Hero, amount: f32) void {
    if (mounted(h) or amount <= 0) return;
    const d = c.dyn(h);
    d.f[0] = @min(courage_max, d.f[0] + amount);
    if (d.f[0] >= courage_max) remount(g, e, h);
}

fn clearStatsMark(g: *Game, src: Entity, target: Entity, mark_val: f32) void {
    if (target.isNone()) return;
    if (g.w.get(target, .buffs)) |bf| {
        for (&bf.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - mark_val) < 0.02) {
                bx.* = .{};
            }
        }
        bf.settle();
    }
}

fn dismount(g: *Game, e: Entity, h: *comp.Hero) void {
    if (!mounted(h)) return;
    const d = c.dyn(h);
    h.spell.form = 1;
    d.f[0] = 0;

    // Save mounted Q cooldown, arm Pocket Pistol charges.
    h.spell.alt_cd[0] = h.cd[0];
    h.spell.alt_cd_max[0] = h.cd_max[0];
    h.cd[0] = 0;
    h.cd_max[0] = 1;
    c.spellbook.initCharges(h, 0, 2, 12.0, 2);

    // Cancel E2 recast / R charge cleanly when dismounting.
    if (d.recast.active()) {
        clearStatsMark(g, e, d.ent[2], 1.0);
        h.cd[2] = d.recast.full_cd;
        h.cd_max[2] = d.recast.full_cd;
        d.recast.reset();
        d.ent[2] = .none;
    }
    if (d.u[5] == 1) {
        clearStatsMark(g, e, d.ent[3], 2.0);
        d.ent[3] = .none;
    }
    d.u[5] = 0;
    d.f[8] = 0;
    d.f[9] = 0;
    if (g.w.get(e, .buffs)) |b| b.remove(.unstoppable);

    if (g.w.get(e, .buffs)) |b| {
        const s = c.combat.heroStats(h, b);
        if (g.w.get(e, .stats)) |st| st.* = s;
        if (g.w.get(e, .health)) |hp| {
            hp.max = s.hp;
            hp.hp = @min(hp.hp, hp.max);
        }
    }
    g.emit(.{ .form_swap = .{ .src = e, .form = 1 } });
}

fn remount(g: *Game, e: Entity, h: *comp.Hero) void {
    if (mounted(h)) return;
    const d = c.dyn(h);
    h.spell.form = 0;
    d.f[0] = 0;

    h.spell.charges[0] = .{};
    h.cd[0] = h.spell.alt_cd[0];
    h.cd_max[0] = h.spell.alt_cd_max[0];
    h.spell.alt_cd[0] = 0;

    if (g.w.get(e, .buffs)) |b| {
        const s = c.combat.heroStats(h, b);
        if (g.w.get(e, .stats)) |st| st.* = s;
        if (g.w.get(e, .health)) |hp| {
            const gain = @max(0.0, s.hp - hp.max);
            hp.max = s.hp;
            hp.hp = @min(s.hp, hp.hp + gain * 0.80);
        }
    }
    g.emit(.{ .form_swap = .{ .src = e, .form = 0 } });
}

fn activateW(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const rank = @max(1, h.rank[1]);
    d.u[2] = 4;
    d.u[3] = rank;
    d.f[3] = 4.0;
    d.f[4] = 0;
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const cd = def.abilities[1].cooldown(rank, st);
    h.cd[1] = cd;
    h.cd_max[1] = cd;
}

fn dashAndCollect(g: *Game, e: Entity, cursor: Vec2, range: f32, speed: f32, radius: f32) c.effect.TargetList {
    const start = c.posOf(g, e);
    if (!c.effect.dashUnit(g, e, .{ .cursor = cursor, .range = range, .speed = speed, .wall_mode = .cross_if_landable })) return .{};
    const m = g.w.get(e, .mover) orelse return .{};
    const end = start.add(m.dash_vel.mul(m.dash_t));
    const delta = end.sub(start);
    return c.effect.queryRect(g, e, c.teamOf(g, e), start, delta.angle(), delta.len(), radius, .{});
}

fn pickE2Target(g: *Game, targets: c.effect.TargetList) Entity {
    var fallback: Entity = .none;
    for (targets.slice()) |dst| {
        if (g.aliveUnit(dst)) |tu| {
            if (tu.kind == .hero) return dst;
            if (fallback.isNone()) fallback = dst;
        }
    }
    return fallback;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (mounted(h)) {
        const lv_off = @as(f32, @floatFromInt(h.level -| 1));
        s.hp += skaarl_base_hp + skaarl_hp_per_lv * lv_off;
        s.armor += skaarl_base_armor + skaarl_armor_per_lv * lv_off;
        s.mr += skaarl_base_mr + skaarl_mr_per_lv * lv_off;
        s.ms += skaarl_ms_bonus;
    }
    if (d.u[2] > 0 or d.f[4] > 0) {
        s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(wRank(h) - 1));
    }
    if (d.u[5] == 1) {
        s.ms += 500;
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).u[5] == 1;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    return if (!mounted(h) and slot == 0) 1 else 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return mounted(h) and slot == 0;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    const d = c.dynConst(h);
    if (!mounted(h)) {
        if (slot == 2 or slot == 3) return false;
    }
    if (slot == 1) {
        return d.u[2] == 0;
    }
    if (slot == 2 and d.recast.active()) {
        const tgt = d.ent[2];
        if (g.aliveUnit(tgt) == null) return false;
        return c.posOf(g, e).dist(c.posOf(g, tgt)) <= e_recast_max_range;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    const d = c.dyn(h);
    const b = g.w.get(e, .buffs) orelse return false;

    // E cancels Q recover lock cleanly.
    if (slot == 2 and mounted(h) and h.cast.slot == 255 and h.cast_lock > 0 and !d.recast.active() and h.cd[2] <= 0 and h.rank[2] > 0) {
        h.cast_lock = 0;
        return false;
    }

    // E2 recast toward marked E1 target.
    if (slot == 2 and mounted(h) and d.recast.active()) {
        if (h.cast_lock > 0 or h.cd[2] > 0 or c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;
        const mark = d.ent[2];
        if (g.aliveUnit(mark) == null or c.posOf(g, e).dist(c.posOf(g, mark)) > e_recast_max_range) {
            clearStatsMark(g, e, mark, 1.0);
            const full_cd = d.recast.full_cd;
            d.recast.reset();
            d.ent[2] = .none;
            h.cd[2] = full_cd;
            h.cd_max[2] = full_cd;
            return true;
        }
        clearStatsMark(g, e, mark, 1.0);
        const pos = c.posOf(g, e);
        const mp = c.posOf(g, mark);
        const dir = c.dirTo(pos, mp);
        const dash_target = mp.add(dir.mul(120));
        const rank = @max(1, d.u[4]);
        const st = g.w.get(e, .stats).?.*;
        const a = &def.abilities[2];
        const dmg = a.damage(rank, st);
        const hits = dashAndCollect(g, e, dash_target, @min(e_recast_max_range, pos.dist(mp) + 140), e_dash_speed, a.radius);
        _ = c.strikeList(g, e, hits, a, dmg, .none, 0, 0);
        b.add(.{ .kind = .ms, .value = 0.50, .time = 0.5 });
        d.f[9] = if (g.w.get(e, .mover)) |mv| mv.dash_t else 0.30;

        const full_cd = d.recast.full_cd;
        d.recast.reset();
        d.ent[2] = .none;
        h.cd[2] = full_cd;
        h.cd_max[2] = full_cd;
        const area_p = if (hits.len > 0) c.posOf(g, hits.slice()[0]) else mp;
        g.emit(.{ .area = .{ .p = area_p, .dir = dir.angle(), .radius = a.radius, .a = a, .src = e, .variant = 1 } });
        return true;
    }

    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);
    const team = c.teamOf(g, e);
    const u_rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 65;

    switch (ctx.spell.origin_slot) {
        0 => if (mounted(h)) {
            // Bear Trap on a Rope
            const rank = ctx.spell.rank;
            const proj_e = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = pos.add(dir.mul(u_rad)),
                .dir = dir,
                .speed = q_proj_speed,
                .range = ctx.spell.def.range,
                .width = q_proj_width,
                .dmg = ctx.dmg,
                .dtype = .physical,
                .pierce = false,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .vfx_slot = 0,
                .vfx_variant = 0,
            });
            d.ent[0] = proj_e;
            d.u[0] = 1;
            d.u[1] = rank;
            d.pt[0] = pos.add(dir.mul(u_rad));
            d.f[1] = 30.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.45 * ctx.stats.ad;
        } else {
            // Pocket Pistol (dismounted Q)
            const pellet_dmg = ctx.dmg / 3.0;
            const base_ang = dir.angle();
            const offsets = [_]f32{ -0.16, -0.08, 0.0, 0.08, 0.16 };
            for (offsets) |off| {
                const pdir = Vec2.fromAngle(base_ang + off);
                _ = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = pos.add(pdir.mul(u_rad)),
                    .dir = pdir,
                    .speed = ctx.spell.def.speed,
                    .range = ctx.spell.def.range,
                    .width = ctx.spell.def.radius,
                    .dmg = pellet_dmg,
                    .dtype = .physical,
                    .pierce = false,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .vfx_slot = 0,
                    .vfx_variant = 1,
                });
            }
            const back_pos = pos.sub(dir.mul(250));
            _ = c.effect.dashUnit(g, e, .{ .cursor = back_pos, .range = 250, .speed = 1100, .wall_mode = .stop_at_wall });
            if (g.w.get(e, .pos)) |p_comp| p_comp.face = base_ang;
        },
        1 => {
            activateW(g, e, h);
        },
        2 => {
            if (!mounted(h)) return;
            const dash_dir = dir.angle();
            const hits = dashAndCollect(g, e, ctx.cursor, ctx.spell.def.range, e_dash_speed, ctx.spell.def.radius);
            _ = c.strikeList(g, e, hits, ctx.spell.def, ctx.dmg, .none, 0, 0);
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.50, .time = 0.5 });
            d.f[9] = if (g.w.get(e, .mover)) |mv| mv.dash_t else 0.35;
            const mark = pickE2Target(g, hits);
            const area_p = if (!mark.isNone()) c.posOf(g, mark) else pos.add(dir.mul(220));
            g.emit(.{ .area = .{ .p = area_p, .dir = dash_dir, .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
            if (!mark.isNone()) {
                d.ent[2] = mark;
                d.u[4] = ctx.spell.rank;
                d.recast.arm(h.cd[2], e_recast_window, 2);
                h.cd[2] = 0.25;
                if (g.w.get(mark, .buffs)) |mb| {
                    mb.add(.{ .kind = .stats, .value = 1.0, .time = e_recast_window, .dur = e_recast_window, .src = e });
                }
            }
        },
        3 => {
            if (!mounted(h)) return;
            const rank = ctx.spell.rank;
            const max_r: f32 = 3500.0 + 500.0 * @as(f32, @floatFromInt(rank -| 1));
            const dist = @min(pos.dist(ctx.cursor), max_r);
            const dest = g.nav.snap(pos.add(dir.mul(@max(100.0, dist))));
            const hp_max = if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp;
            const shield_amt = hp_max * (0.20 + 0.10 * @as(f32, @floatFromInt(rank -| 1)));
            c.effect.shieldUnit(g, e, shield_amt, r_trail_dur);

            const dur = @max(0.4, pos.dist(dest) / r_charge_speed + 0.25);
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .time = dur });
                b.add(.{ .kind = .ms, .value = 0.50, .time = r_trail_dur });
            }
            d.u[5] = 1;
            d.u[6] = rank;
            d.f[5] = dur;
            d.f[6] = r_trail_dur;
            d.f[7] = 0.24;
            d.f[8] = 1.0;
            clearStatsMark(g, e, d.ent[3], 2.0);
            d.ent[3] = .none;
            d.pt[1] = pos;
            d.pt[2] = dest;
            d.pt[3] = pos;
            if (g.fields.spawnGroundZone(e, team, pos, 105, r_trail_dur, 0, 0, .physical)) |fi| {
                g.fields.list[fi].slot = 3;
                g.fields.list[fi].dir = dir.angle();
            }
            if (g.w.get(e, .order)) |o| o.* = .{ .kind = .move, .point = dest };
        },
        else => {},
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    _ = g;
    _ = e;
    return c.dynConst(h).u[2] == 1;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    if (h.rank[1] > 0 and d.u[2] == 0 and h.cd[1] <= 0) {
        activateW(g, e, h);
    }
    if (d.u[2] > 0) {
        if (d.u[2] == 1) {
            if (g.w.get(target, .unit)) |tu| {
                if (!tu.kind.structure()) {
                    if (g.w.get(target, .health)) |thp| {
                        const pct = 0.03 + 0.005 * @as(f32, @floatFromInt(wRank(h) - 1));
                        return .{ .extra_phys = thp.hp * pct, .hit_style = .whet, .instant = true, .vfx_slot = 1, .vfx_variant = 1 };
                    }
                }
            }
            return .{ .instant = true, .vfx_slot = 1, .vfx_variant = 1 };
        }
        return .{ .instant = true, .vfx_slot = 1, .vfx_variant = 0 };
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.u[2] > 0) {
        d.u[2] -= 1;
        if (d.u[2] == 0) {
            d.f[3] = 0;
            d.f[4] = 0.25;
        }
    }
    if (!mounted(h)) {
        if (g.w.get(target, .unit)) |tu| {
            if (!tu.kind.structure()) {
                addCourage(g, e, h, if (tu.kind == .hero) courage_aa_hero else courage_aa_unit);
            }
        }
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = dealt;
    _ = dtype;
    if (!mounted(h)) return;
    const hp = g.w.get(e, .health) orelse return;
    const kled_max = @max(1.0, max_hp - skaarlMaxHp(h.level));
    if (hp.hp <= kled_max) {
        hp.hp = kled_max;
        dismount(g, e, h);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc) return;
    const d = c.dyn(h);

    // Mounted Q Bear Trap projectile hit detection.
    if (mounted(h) and d.u[0] == 1 and !d.ent[0].isNone()) {
        if (tu.kind == .hero and g.aliveUnit(dst) != null) {
            const dp = c.posOf(g, dst);
            const pp = if (g.w.get(d.ent[0], .pos)) |pcomp| pcomp.p else d.pt[0];
            if (dp.dist(pp) <= q_proj_width + tu.radius + q_proj_speed * c.dt + 60) {
                d.u[0] = 2;
                d.ent[1] = dst;
                d.f[2] = q_tether_dur;
                d.ent[0] = .none;
                _ = c.effect.applyCc(g, src, dst, .slow, q_tether_dur, 0.40);
                g.fields.clearSlot(g, src, 0);
                if (g.fields.spawnTether(src, dst, c.teamOf(g, src), c.posOf(g, src), q_tether_break_dist, q_tether_dur + 0.1, 0, .physical)) |fi| {
                    g.fields.list[fi].slot = 0;
                    g.fields.list[fi].follow_owner = true;
                    g.fields.list[fi].resolve_pull = false;
                }
                g.emit(.{ .area = .{ .p = dp, .dir = c.dirTo(dp, c.posOf(g, src)).angle(), .radius = 85, .a = &def.abilities[0], .src = src, .variant = 2 } });
                return;
            }
        }
    }

    // Dismounted Q Pocket Pistol hit restores Courage.
    if (!mounted(h)) {
        addCourage(g, src, h, if (tu.kind == .hero) courage_q_hero else courage_q_unit);
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim;
    if (!mounted(kh) and victim_kind != .hero and !victim_kind.structure()) {
        addCourage(g, killer, kh, courage_kill_unit);
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (!mounted(h)) addCourage(g, killer, h, courage_takedown);
    if (d.f[6] > 0) {
        if (g.w.get(killer, .buffs)) |b| b.add(.{ .kind = .ms, .value = 0.50, .time = r_trail_dur });
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    g.fields.clearSlot(g, e, 0);
    clearStatsMark(g, e, d.ent[2], 1.0);
    clearStatsMark(g, e, d.ent[3], 2.0);
    d.u[0] = 0;
    d.u[5] = 0;
    d.f[8] = 0;
    d.f[9] = 0;
    d.ent[0] = .none;
    d.ent[1] = .none;
    d.ent[2] = .none;
    d.ent[3] = .none;
    h.spell.form = 0;
    h.spell.charges[0] = .{};
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // Emit Q windup telegraph once on the first active cast tick.
    if (h.cast.slot == 0) {
        if (d.u[7] == 0) {
            d.u[7] = 1;
            const aim_dir = c.dirTo(pos, h.cast.at).angle();
            if (mounted(h)) {
                g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t + c.dt,
                    .radius = def.abilities[0].range,
                    .width = q_proj_width,
                    .dir = aim_dir,
                    .team = team,
                    .color = def.abilities[0].color,
                });
            } else {
                g.fx(pos, .{
                    .kind = .telegraph_cone,
                    .dur = h.cast.t + c.dt,
                    .radius = def.alt_abilities.?[0].range,
                    .width = 0.22,
                    .dir = aim_dir,
                    .team = team,
                    .color = def.alt_abilities.?[0].color,
                });
            }
        }
    } else {
        d.u[7] = 0;
    }

    // Passive courage growth when dismounted.
    if (!mounted(h)) {
        addCourage(g, e, h, courage_passive_rate * c.dt);
    }

    // Q Bear Trap projectile & tether tracking.
    if (d.u[0] == 1) {
        if (g.w.get(d.ent[0], .pos)) |pp| {
            d.pt[0] = pp.p;
        } else {
            // Projectile expired or hit a non-hero unit.
            d.u[0] = 0;
            d.ent[0] = .none;
        }
    } else if (d.u[0] == 2) {
        const tgt = d.ent[1];
        if (g.aliveUnit(tgt) == null) {
            g.fields.clearSlot(g, e, 0);
            d.u[0] = 0;
            d.ent[1] = .none;
            d.f[2] = 0;
        } else {
            const tp = c.posOf(g, tgt);
            if (tp.dist(pos) > q_tether_break_dist) {
                g.fields.clearSlot(g, e, 0);
                d.u[0] = 0;
                d.ent[1] = .none;
                d.f[2] = 0;
            } else {
                d.f[2] -= c.dt;
                if (d.f[2] <= 0) {
                    const dmg2 = d.f[1];
                    g.fields.clearSlot(g, e, 0);
                    d.u[0] = 0;
                    d.ent[1] = .none;
                    d.f[2] = 0;
                    g.hit(.{ .src = e, .dst = tgt, .amount = dmg2, .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash });
                    c.effect.displaceUnit(g, tgt, pos, -q_pull_dist);
                    _ = c.effect.applyCc(g, e, tgt, .stun, 0.25, 0);
                    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(tp, pos).angle(), .radius = 120, .a = &def.abilities[0], .src = e, .variant = 0 } });
                }
            }
        }
    }

    // W window expiration.
    if (d.u[2] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[2] = 0;
            d.f[3] = 0;
        }
    }
    if (d.f[4] > 0) {
        d.f[4] = @max(0.0, d.f[4] - c.dt);
    }

    // E2 recast window expiration.
    if (d.recast.tick(c.dt)) |cd_rem| {
        clearStatsMark(g, e, d.ent[2], 1.0);
        h.cd[2] = cd_rem;
        h.cd_max[2] = cd_rem;
        d.ent[2] = .none;
    }

    // E dash wake timer.
    if (d.f[9] > 0) {
        const dashing = if (g.w.get(e, .mover)) |mv| mv.dash_t > 0 else false;
        if (!mounted(h) or !dashing) {
            d.f[9] = 0;
        } else {
            d.f[9] = @max(0.0, d.f[9] - c.dt);
        }
    }

    // R charge & ally trail.
    if (d.u[5] == 1) {
        if (!mounted(h)) {
            clearStatsMark(g, e, d.ent[3], 2.0);
            d.ent[3] = .none;
            d.u[5] = 0;
            d.f[8] = 0;
        } else {
            d.f[5] -= c.dt;
            const lock_foe = c.nearestHero(g, e, pos, 550);
            if (!lock_foe.eql(d.ent[3])) {
                clearStatsMark(g, e, d.ent[3], 2.0);
                d.ent[3] = lock_foe;
                if (!lock_foe.isNone()) {
                    if (g.w.get(lock_foe, .buffs)) |lb| {
                        lb.add(.{ .kind = .stats, .value = 2.0, .time = 3.0, .dur = 3.0, .src = e });
                    }
                }
            }
            if (!lock_foe.isNone()) {
                const lp = c.posOf(g, lock_foe);
                d.pt[2] = lp;
                if (g.w.get(e, .order)) |o| o.* = .{ .kind = .move, .point = lp };
            } else if (g.w.get(e, .order)) |o| {
                if (o.kind != .move) o.* = .{ .kind = .move, .point = d.pt[2] };
            }
            d.f[7] -= c.dt;
            if (pos.dist(d.pt[3]) >= 225.0 or d.f[7] <= 0) {
                const move_dir = if (pos.dist(d.pt[3]) > 5.0) pos.sub(d.pt[3]).angle() else c.dirTo(pos, d.pt[2]).angle();
                d.f[7] = 0.24;
                d.pt[3] = pos;
                if (g.fields.spawnGroundZone(e, team, pos, 105, r_trail_dur, 0, 0, .physical)) |fi| {
                    g.fields.list[fi].slot = 3;
                    g.fields.list[fi].dir = move_dir;
                }
            }
            const foe = c.nearestHero(g, e, pos, r_impact_range);
            if (!foe.isNone()) {
                clearStatsMark(g, e, d.ent[3], 2.0);
                d.ent[3] = .none;
                d.u[5] = 0;
                const rank = @max(1, d.u[6]);
                const st = g.w.get(e, .stats).?.*;
                const r_dmg = def.abilities[3].damage(rank, st);
                const foe_pos = c.posOf(g, foe);
                g.hit(.{ .src = e, .dst = foe, .amount = r_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .charge });
                _ = c.effect.applyCc(g, e, foe, .knockup, 0.75, 0);
                c.effect.displaceUnit(g, foe, pos, 120);
                g.emit(.{ .area = .{ .p = foe_pos, .dir = c.dirTo(pos, foe_pos).angle(), .radius = r_impact_range, .a = &def.abilities[3], .src = e } });
                if (g.w.get(e, .buffs)) |b| {
                    b.remove(.unstoppable);
                    b.add(.{ .kind = .ms, .value = 0.50, .time = r_trail_dur });
                }
                if (g.w.get(e, .order)) |o| o.* = .{ .kind = .attack, .target = foe };
            } else if (d.f[5] <= 0 or pos.dist(d.pt[2]) < 50) {
                clearStatsMark(g, e, d.ent[3], 2.0);
                d.ent[3] = .none;
                d.u[5] = 0;
                if (g.w.get(e, .buffs)) |b| b.remove(.unstoppable);
            }
        }
    }

    if (d.f[6] > 0) {
        d.f[6] = @max(0.0, d.f[6] - c.dt);
        if (team < 2) {
            for (g.heroes[team]) |ally| {
                if (g.aliveUnit(ally) == null) continue;
                const ap = c.posOf(g, ally);
                if (Vec2.segDist(ap, d.pt[1], d.pt[2]) <= r_trail_radius) {
                    if (g.w.get(ally, .buffs)) |ab| ab.add(.{ .kind = .ms, .value = 0.50, .time = 0.5 });
                }
            }
        }
    }
    if (d.f[8] > 0) {
        const has_shield = if (g.w.get(e, .health)) |hp| hp.shield > 0.5 else false;
        if (!mounted(h) or (d.f[6] <= 0 and d.u[5] == 0) or !has_shield) {
            d.f[8] = 0;
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const slot = ctx.slot;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const d = c.dynConst(ctx.h);
    if (!mounted(ctx.h)) {
        if (slot == 0 and dist < 660) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.15)) } });
            return true;
        }
        if (slot == 1 and dist < 260) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        }
        return false;
    }
    switch (slot) {
        3 => if (dist > 500 and dist < 2600 and ctx.ehp.hp > ctx.ehp.max * 0.25) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (d.recast.active()) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        } else if (dist < ctx.a.range) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(c.dirTo(p, tp).mul(100)) } });
            return true;
        },
        0 => if (dist < 760) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist < 260) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

// ---------------------------------------------------------------------- tests

fn setupFoe(g: *Game, at: Vec2) Entity {
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, at);
    g.tick();
    return foe;
}

test "kled P: skaarl absorbs dismount damage and courage remounts" {
    const g = try c.testDuel(.kled);
    defer g.destroy();

    const p = g.player;
    const foe = setupFoe(g, .{ .x = 6650, .y = 7000 });
    const h = g.w.get(p, .hero).?;
    const hp = g.w.get(p, .health).?;
    const mounted_max = hp.max;
    const kled_only_max = mounted_max - skaarlMaxHp(h.level);

    // Lethal Skaarl damage dismounts without killing Kled.
    const big_hit = hp.hp - kled_only_max + 300;
    g.hit(.{ .src = foe, .dst = p, .amount = big_hit, .dtype = .true_damage });
    g.tick();
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expect(g.w.get(p, .unit).?.alive);
    try std.testing.expect(hp.max < mounted_max);
    try std.testing.expect(hp.hp >= kled_only_max - 5);

    // Basic attacks while dismounted build courage and remount at 100.
    g.command(p, .{ .attack = foe });
    c.runSim(g, 6.0);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u8, 0), h.spell.form);
    try std.testing.expect(hp.max > kled_only_max);
}

test "kled Q: mounted bear trap tethers and yanks, blocked by minions" {
    const g = try c.testDuel(.kled);
    defer g.destroy();

    const p = g.player;
    const foe = setupFoe(g, .{ .x = 6900, .y = 7000 });
    const foe_hp = g.w.get(foe, .health).?;
    const hp_before = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.05);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.65);
    const hp_after_hit = foe_hp.hp;
    try std.testing.expect(hp_after_hit < hp_before);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(g.w.get(p, .hero).?).u[0]);
    var saw_tether_field = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.slot == 0 and f.owner.eql(p) and f.target.eql(foe)) {
        saw_tether_field = true;
    };
    try std.testing.expect(saw_tether_field);

    // Wait past 1.5s tether for yank & pull damage + area yank burst.
    g.events.clearRetainingCapacity();
    c.runSim(g, 1.4);
    try std.testing.expect(foe_hp.hp < hp_after_hit);
    try std.testing.expect(c.posOf(g, foe).dist(c.posOf(g, p)) < 480);
    var saw_yank_area = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.src.eql(p) and ev.area.variant == 0) {
        saw_yank_area = true;
    };
    try std.testing.expect(saw_yank_area);
    var tether_cleared = true;
    for (g.fields.list) |f| if (f.kind == .tether and f.slot == 0 and f.owner.eql(p)) {
        tether_cleared = false;
    };
    try std.testing.expect(tether_cleared);

    // Minion blocks Q before reaching hero behind it.
    g.w.get(p, .hero).?.cd[0] = 0;
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    const minion = g.spawnMinion(.melee, 1, 1, .{ .x = 6650, .y = 7000 }, false);
    g.tick();
    const foe_hp2 = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.6);
    _ = minion;
    try std.testing.expect(foe_hp.hp >= foe_hp2 - 1);
}

test "kled Q dismounted: pocket pistol knocks back and builds courage" {
    const g = try c.testDuel(.kled);
    defer g.destroy();

    const p = g.player;
    const foe = setupFoe(g, .{ .x = 6700, .y = 7000 });
    const h = g.w.get(p, .hero).?;
    dismount(g, p, h);
    g.tick();

    const start_x = c.posOf(g, p).x;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.05);
    var saw_q2_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_cone) {
        saw_q2_telegraph = true;
    };
    try std.testing.expect(saw_q2_telegraph);

    c.runSim(g, 0.10);
    var saw_pellet_variant = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_slot == 0 and pr.get(.proj).vfx_variant == 1) {
        saw_pellet_variant = true;
    };
    try std.testing.expect(saw_pellet_variant);

    c.runSim(g, 0.49);
    try std.testing.expect(c.posOf(g, p).x < start_x - 100);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(c.dynConst(h).f[0] > 0);
}

test "kled W: 4 attacks with AS boost and 4th-hit percent current HP bonus" {
    const g = try c.testDuel(.kled);
    defer g.destroy();

    const p = g.player;
    const foe = setupFoe(g, .{ .x = 6550, .y = 7000 });
    const h = g.w.get(p, .hero).?;
    const base_as = g.w.get(p, .stats).?.as_pct;

    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct > base_as + 0.5);
    try std.testing.expectEqual(@as(u8, 4), c.dynConst(h).u[2]);
    const mod1 = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(mod1.instant and mod1.vfx_slot == 1 and mod1.vfx_variant == 0);

    g.events.clearRetainingCapacity();
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    g.command(p, .stop);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[2]);
    try std.testing.expect(h.cd[1] > 0);
    var saw_w4_area = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.src.eql(p) and ev.area.variant == 1) {
        saw_w4_area = true;
    };
    try std.testing.expect(saw_w4_area);
}

test "kled E: jousting dashes, damages, grants MS and recasts to marked target" {
    const g = try c.testDuel(.kled);
    defer g.destroy();

    const p = g.player;
    const foe = setupFoe(g, .{ .x = 6750, .y = 7000 });
    const h = g.w.get(p, .hero).?;
    const foe_hp = g.w.get(foe, .health).?;
    const hp0 = foe_hp.hp;

    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.45);
    const hp1 = foe_hp.hp;
    try std.testing.expect(hp1 < hp0);
    try std.testing.expect(c.dynConst(h).recast.active());
    var saw_e1_mark = false;
    for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p) and @abs(bx.value - 1.0) < 0.02) saw_e1_mark = true;
    }
    try std.testing.expect(saw_e1_mark);

    // Move target slightly away, then recast E2 back onto marked target.
    g.teleport(foe, .{ .x = 7100, .y = 7000 });
    g.tick();
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.5);

    try std.testing.expect(foe_hp.hp < hp1);
    try std.testing.expect(!c.dynConst(h).recast.active());
    try std.testing.expect(c.posOf(g, p).x > 6900);
    var saw_e2_area = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.src.eql(p) and ev.area.variant == 1) {
        saw_e2_area = true;
    };
    try std.testing.expect(saw_e2_area);
    var mark_cleared = true;
    for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p) and @abs(bx.value - 1.0) < 0.02) mark_cleared = false;
    }
    try std.testing.expect(mark_cleared);
}

test "kled R: charge grants shield, impacts first hero, and speeds allies on trail" {
    const g = try c.testDuel(.kled);
    defer g.destroy();

    const p = g.player;
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6500, .y = 7050 });
    const foe = setupFoe(g, .{ .x = 7400, .y = 7000 });
    const hp = g.w.get(p, .health).?;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const ally_ms0 = g.w.get(ally, .stats).?.ms;

    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 8500, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(hp.shield > 300);
    try std.testing.expect(g.w.get(ally, .stats).?.ms > ally_ms0 * 1.2);
    var saw_trail_zone = false;
    var saw_wind_wall = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 3 and f.owner.eql(p)) saw_trail_zone = true;
        if (f.kind == .block_proj and f.owner.eql(p)) saw_wind_wall = true;
    }
    try std.testing.expect(saw_trail_zone);
    try std.testing.expect(!saw_wind_wall);

    c.runSim(g, 1.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expect(c.posOf(g, p).x > 7100);
    var saw_r_area = false;
    for (g.events.items) |ev| if (ev == .area and ev.area.src.eql(p)) {
        saw_r_area = true;
    };
    try std.testing.expect(saw_r_area);
}
