//! Shyvana (希瓦娜) — Half-Dragon fighter/jungler kit: Scalemail passive, Emberstrike, Inferno Aegis, Molten Burst, Dragon's Descent.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const U_INIT = 0;
const U_Q_CHARGES = 1;
const U_Q_RANK = 2;
const U_W_ACTIVE = 3;
const U_W_DRAGON = 4;
const U_E_RANK = 5;
const U_E_DRAGON = 6;
const U_R_DASHING = 7;

const F_Q_TIMER = 0;
const F_W_TIMER = 1;
const F_W_DMG = 2;
const F_E_ZONE_TICK_DMG = 3;
const F_R_DMG = 4;

const ENT_E_PROJ = 0;

const PT_E_LAST = 0;
const PT_R_START = 1;

const fury_cap: f32 = 100.0;
const fury_per_attack: f32 = 2.0;
const fury_dragon_drain: f32 = 5.0;
const q_dur: f32 = 5.0;
const q_radius: f32 = 275.0;
const w_dur: f32 = 4.0;
const w_radius_human: f32 = 350.0;
const w_radius_dragon: f32 = 425.0;
const e_range: f32 = 925.0;
const e_speed: f32 = 1600.0;
const e_radius_human: f32 = 150.0;
const e_radius_dragon: f32 = 300.0;
const e_zone_dur: f32 = 4.0;
const r_dash_range: f32 = 1050.0;
const r_dash_speed: f32 = 1800.0;
const r_impact_radius: f32 = 400.0;
const r_fear_dur: f32 = 0.75;

pub const def: c.data.HeroDef = .{
    .name = "希瓦娜",
    .title = "龙血武姬",
    .role = "战士 · 打野",
    .lore = "半龙之躯流淌着炽热龙血，积蓄狂怒化作巨龙焚尽战场。",
    .passive = .{ "龙鳞", "击杀大型野怪 +1 层、英雄参与击杀 +3 层，每层永久提供 +0.3 护甲和魔抗" },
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
    .visual_base = .pyre,
    .resource = .fury,
    .abilities = .{
        .{
            .name = "灰烬燃烧",
            .desc = "重置普攻并强化接下来 2 次普攻（龙形态 3 次），造成 10-30 (+110% AD) (+25% AP) 伤害",
            .kind = .special,
            .style = .arc_slash,
            .cd = 10.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 10,
            .dmg_per = 5,
            .ad = 1.10,
            .ap = 0.25,
            .dtype = .physical,
            .range = q_radius,
            .radius = q_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "烈火护盾",
            .desc = "获得 60/80/100/120/140 (+5% 最大生命值) 护盾，护盾结束时爆炸造成 80-160 (+40% 额外AD) (+20% AP) 魔法伤害",
            .kind = .special,
            .style = .buff_shield,
            .cd = 14.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 20,
            .ad = 0.40,
            .ap = 0.20,
            .dtype = .magic,
            .range = w_radius_human,
            .radius = w_radius_human,
            .shield = 60,
            .shield_per = 20,
            .buff_dur = w_dur,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "熔岩爆发",
            .desc = "发射火球爆炸造成 80/110/140/170/200 (+35% 额外AD) (+70% AP) 魔法伤害并减速 20/25/30/35/40%",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 30,
            .ad = 0.35,
            .ap = 0.70,
            .dtype = .magic,
            .range = e_range,
            .radius = e_radius_human,
            .speed = e_speed,
            .explode = e_radius_human,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 2.0,
            .windup = 0.20,
            .recover = 0.12,
        },
        .{
            .name = "龙之降临",
            .desc = "消耗 100 怒气飞扑并变身巨龙，获得 +150-350 生命值与 +25-75 射程，造成 150/250/350 (+100% AP) 魔法伤害并恐惧敌人 0.75 秒",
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
            .cc = .fear,
            .cc_amt = 1.0,
            .cc_dur = r_fear_dur,
            .windup = 0.20,
            .recover = 0.15,
        },
    },
    .alt_abilities = .{
        .{
            .name = "灰烬燃烧·龙",
            .desc = "龙形态强化接下来 3 次普攻并顺劈周围 275 码敌人",
            .kind = .special,
            .style = .arc_slash,
            .cd = 10.0,
            .cd_per = 1.0,
            .mana = 0,
            .dmg = 10,
            .dmg_per = 5,
            .ad = 1.10,
            .ap = 0.25,
            .dtype = .physical,
            .range = q_radius,
            .radius = q_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "烈火护盾·龙",
            .desc = "龙形态获得护盾，结束时在 425 码更大范围爆炸",
            .kind = .special,
            .style = .buff_shield,
            .cd = 14.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 20,
            .ad = 0.40,
            .ap = 0.20,
            .dtype = .magic,
            .range = w_radius_dragon,
            .radius = w_radius_dragon,
            .shield = 60,
            .shield_per = 20,
            .buff_dur = w_dur,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "熔岩爆发·龙",
            .desc = "火球在 300 码范围爆炸并留下持续 4 秒的焦灼火域",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12.0,
            .cd_per = 0.5,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 30,
            .ad = 0.35,
            .ap = 0.70,
            .dtype = .magic,
            .range = e_range,
            .radius = e_radius_dragon,
            .speed = e_speed,
            .explode = e_radius_dragon,
            .cc = .slow,
            .cc_amt = 0.20,
            .cc_dur = 2.0,
            .windup = 0.20,
            .recover = 0.12,
        },
        .{
            .name = "龙之降临",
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

fn toggleDragonForm(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const saved_cd = h.cd;
    const saved_max = h.cd_max;
    c.spellbook.toggleForm(g, e);
    h.cd = saved_cd;
    h.cd_max = saved_max;
}

fn appendUnique(list: *c.effect.TargetList, tgt: Entity) void {
    for (list.slice()) |x| if (x.eql(tgt)) return;
    if (list.len < list.items.len) {
        list.items[list.len] = tgt;
        list.len += 1;
    }
}

fn detonateW(g: *Game, e: Entity, h: *c.comp.Hero, d: *c.kits.DynState) void {
    const radius = if (d.u[U_W_DRAGON] == 1 or h.spell.form == 1) w_radius_dragon else w_radius_human;
    const dmg = d.f[F_W_DMG];
    d.u[U_W_ACTIVE] = 0;
    d.u[U_W_DRAGON] = 0;
    d.f[F_W_TIMER] = 0;
    d.f[F_W_DMG] = 0;
    if (dmg <= 0) return;

    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const a = &def.abilities[1];
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = radius, .a = a, .src = e } });
    _ = c.circleHit(g, e, pos, radius, a, dmg, .none, 0, 0, .{});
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

    g.emit(.{ .area = .{ .p = end_pos, .dir = delta.angle(), .radius = r_impact_radius, .a = a, .src = e } });
    _ = c.strikeList(g, e, list, a, dmg, .fear, r_fear_dur, 1.0);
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
    _ = target;
    const d = c.dynConst(h);
    if (d.u[U_Q_CHARGES] == 0 or d.f[F_Q_TIMER] <= 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const q_rank = @max(1, d.u[U_Q_RANK]);
    const base_bonus = 10.0 + 5.0 * @as(f32, @floatFromInt(q_rank -| 1));
    return .{
        .extra_phys = base_bonus + 0.10 * st.ad,
        .magic_bonus = 0.25 * st.ap,
        .hit_style = .arc_slash,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    h.mp = @min(fury_cap, h.mp + fury_per_attack);

    const d = c.dyn(h);
    if (d.u[U_Q_CHARGES] > 0 and d.f[F_Q_TIMER] > 0) {
        d.u[U_Q_CHARGES] -= 1;
        if (d.u[U_Q_CHARGES] == 0) d.f[F_Q_TIMER] = 0;

        if (h.spell.form == 1) {
            if (g.w.get(e, .stats)) |st| {
                const q_rank = @max(1, d.u[U_Q_RANK]);
                const base_bonus = 10.0 + 5.0 * @as(f32, @floatFromInt(q_rank -| 1));
                const cleave_phys = base_bonus + 1.10 * st.ad;
                const cleave_mag = 0.25 * st.ap;
                const tp = c.posOf(g, target);
                const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), tp, q_radius, .{ .exclude = target });
                for (targets.slice()) |dst| {
                    g.hit(.{ .src = e, .dst = dst, .amount = cleave_phys, .dtype = .physical, .flags = .{ .ability = true }, .style = .arc_slash });
                    if (cleave_mag > 0) {
                        g.hit(.{ .src = e, .dst = dst, .amount = cleave_mag, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
                    }
                }
            }
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = tu;
    if (dealt <= 0 or !flags.ability or flags.proc) return;
    const d = c.dynConst(h);
    if (d.u[U_E_RANK] == 0) return;
    const target_slow = 0.20 + 0.05 * @as(f32, @floatFromInt(d.u[U_E_RANK] -| 1));
    if (g.w.get(dst, .buffs)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .slow and x.src.eql(src) and x.value < target_slow) {
                x.value = target_slow;
            }
        }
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
            d.u[U_Q_CHARGES] = if (h.spell.form == 1) 3 else 2;
            d.u[U_Q_RANK] = @max(1, ctx.spell.rank);
            d.f[F_Q_TIMER] = q_dur;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        1 => {
            if (d.u[U_W_ACTIVE] == 1) detonateW(g, e, h, d);
            const rank = @max(1, ctx.spell.rank);
            const shield_amt = 60.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.05 * ctx.stats.hp;
            const bad = bonusAd(h, ctx.stats.ad);
            const expl_dmg = 80.0 + 20.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * bad + 0.20 * ctx.stats.ap;

            c.effect.shieldUnit(g, e, shield_amt, w_dur);
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = 0.20, .time = w_dur, .dur = w_dur });
            }
            d.u[U_W_ACTIVE] = 1;
            d.u[U_W_DRAGON] = if (h.spell.form == 1) 1 else 0;
            d.f[F_W_TIMER] = w_dur;
            d.f[F_W_DMG] = expl_dmg;
        },
        2 => {
            const rank = @max(1, ctx.spell.rank);
            const bad = bonusAd(h, ctx.stats.ad);
            const dmg = 80.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.35 * bad + 0.70 * ctx.stats.ap;
            const is_dragon = h.spell.form == 1;
            const explode_r: f32 = if (is_dragon) e_radius_dragon else e_radius_human;

            const p = c.posOf(g, e);
            const rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
            const dir = c.dirTo(p, ctx.cursor);
            const start = p.add(dir.mul(rad));

            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .start = start,
                .dir = dir,
                .speed = e_speed,
                .range = e_range,
                .width = 70.0,
                .dmg = dmg,
                .dtype = .magic,
                .explode = explode_r,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
            });
            d.ent[ENT_E_PROJ] = proj;
            d.pt[PT_E_LAST] = start;
            d.u[U_E_RANK] = rank;
            d.u[U_E_DRAGON] = if (is_dragon) 1 else 0;
            d.f[F_E_ZONE_TICK_DMG] = (30.0 + 10.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.10 * bad + 0.20 * ctx.stats.ap) * 0.5;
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
        h.mp = 0;
    }

    if (d.f[F_Q_TIMER] > 0) {
        d.f[F_Q_TIMER] -= c.dt;
        if (d.f[F_Q_TIMER] <= 0) {
            d.f[F_Q_TIMER] = 0;
            d.u[U_Q_CHARGES] = 0;
        }
    }

    if (d.u[U_W_ACTIVE] == 1) {
        d.f[F_W_TIMER] -= c.dt;
        const cur_shield = if (g.w.get(e, .health)) |hp| hp.shield else 0;
        if (d.f[F_W_TIMER] <= 0 or cur_shield <= 0) {
            detonateW(g, e, h, d);
        }
    }

    if (!d.ent[ENT_E_PROJ].isNone()) {
        if (g.w.get(d.ent[ENT_E_PROJ], .pos)) |pp| {
            d.pt[PT_E_LAST] = pp.p;
        } else {
            if (d.u[U_E_DRAGON] == 1) {
                _ = g.fields.spawnGroundZone(e, c.teamOf(g, e), d.pt[PT_E_LAST], e_radius_dragon, e_zone_dur, 0.5, d.f[F_E_ZONE_TICK_DMG], .magic);
            }
            d.ent[ENT_E_PROJ] = .none;
            d.u[U_E_DRAGON] = 0;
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

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = a;
    _ = ehp;
    switch (slot) {
        3 => if (h.spell.form == 0 and h.mp >= fury_cap and dist <= r_dash_range) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (dist <= e_range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist <= w_radius_dragon) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        0 => if (dist <= st.range + 120.0) {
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

test "Shyvana Q: Emberstrike resets attack and grants 2 human / 3 dragon empowered hits" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const at = g.w.get(p, .attack).?;
    const fhp = g.w.get(foe, .health).?;

    // Baseline single basic attack damage
    const hp0 = fhp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    const basic_dmg = hp0 - fhp.hp;
    try std.testing.expect(basic_dmg > 20.0);

    // Cast Q: resets attack CD and grants 2 empowered charges in human form
    at.cd = 0.9;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(at.cd <= 0);
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[U_Q_CHARGES]);

    const hp1 = fhp.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    const emp_dmg = hp1 - fhp.hp;
    try std.testing.expect(emp_dmg > basic_dmg);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[U_Q_CHARGES]);
}

test "Shyvana W: Inferno Aegis grants shield and explodes when shield expires" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    const hp = g.w.get(p, .health).?;
    const fhp = g.w.get(foe, .health).?;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(hp.shield > 150.0);

    // Wait past 4.0s duration -> shield ends and explodes around Shyvana
    const fhp_before = fhp.hp;
    c.runSim(g, 4.0);
    try std.testing.expectEqual(@as(f32, 0), hp.shield);
    try std.testing.expect(fhp.hp < fhp_before - 60.0);
}

test "Shyvana E: Molten Burst fireball damages and slows up to 40%" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();

    const fhp = g.w.get(foe, .health).?;
    const fms_before = g.w.get(foe, .stats).?.ms;
    const hp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.65);

    try std.testing.expect(fhp.hp < hp0 - 80.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .stats).?.ms < fms_before * 0.65);
}

test "Shyvana R: Dragon's Descent requires 100 Fury, transforms, fears, and grants 3 Q charges" {
    const g = try c.testDuel(.shyvana);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const hp = g.w.get(p, .health).?;
    const st = g.w.get(p, .stats).?;
    const fhp = g.w.get(foe, .health).?;

    // Cannot cast R below 100 Fury
    h.mp = 50.0;
    try std.testing.expect(!canCast(g, p, h, 3, .{ .x = 7000, .y = 7000 }));

    // Fill Fury to 100 and cast Dragon's Descent toward foe
    h.mp = 100.0;
    const max_hp_human = hp.max;
    const range_human = st.range;
    const fhp0 = fhp.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.7);

    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expectApproxEqAbs(max_hp_human + 350.0, hp.max, 1.0);
    try std.testing.expectApproxEqAbs(range_human + 75.0, st.range, 1.0);
    try std.testing.expect(fhp.hp < fhp0 - 150.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.fear));

    // Dragon Q grants 3 charges
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u8, 3), h.kit.dyn.u[U_Q_CHARGES]);
}
