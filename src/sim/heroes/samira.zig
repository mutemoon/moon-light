//! Samira — The Desert Rose: Style combo grade, melee/ranged Flair, Blade Whirl projectile ring, Wild Rush reset, and Inferno Trigger.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const style_max: u8 = 6;
const style_dur: f32 = 6.0;
const q_base = [_]f32{ 0, 5, 10, 15, 20 };
const w_base = [_]f32{ 20, 35, 50, 65, 80 };
const e_base = [_]f32{ 50, 60, 70, 80, 90 };
const e_as = [_]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 };
const r_base = [_]f32{ 20, 40, 60 };

pub const def: data.HeroDef = .{
    .name = "莎弥拉",
    .title = "沙漠玫瑰",
    .role = "突进射手",
    .lore = "穿梭战阵与弹雨之间的雇佣兵射手，以交替攻防积累评价直达S级，释放炼狱弹幕。",
    .passive = .{ "勇敢冲动", "交替使用不同普攻与技能提升评价等级（最高S级）并获移速，近身或攻击受控目标造成额外斩击与魔法伤害。" },
    .base = .{ .hp = 630, .mp = 349, .hp_regen = 0.7, .mp_regen = 1.6, .armor = 26, .mr = 30, .ad = 57, .attack_speed = 0.658, .ms = 335, .range = 500 },
    .per = .{ .hp = 108, .mp = 38, .hp_regen = 0.11, .mp_regen = 0.14, .armor = 4.7, .mr = 1.3, .ad = 3.3, .as_pct = 0.033 },
    .projectile_speed = 2400,
    .visual_base = .plume,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .deaths_dance, .black_cleaver },
    .abilities = .{
        .{
            .name = "交火",
            .desc = "远距发射枪弹或近身弧斩，可暴击并享受100%生命偷取。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 6,
            .cd_per = 1.0,
            .mana = 30,
            .dmg = 0,
            .dmg_per = 5,
            .ad = 1.10,
            .range = 950,
            .radius = 60,
            .speed = 2400,
            .dtype = .physical,
            .windup = 0.25,
        },
        .{
            .name = "锋旋",
            .desc = "旋舞双刀两段伤害周围敌人，并在持续期间摧毁范围内一切敌方飞行道具。",
            .kind = .special,
            .style = .wall_field,
            .cd = 30,
            .cd_per = 2.0,
            .mana = 60,
            .dmg = 20,
            .dmg_per = 15,
            .ad = 0.50,
            .range = 325,
            .radius = 325,
            .dtype = .physical,
            .windup = 0.0,
        },
        .{
            .name = "狂飙",
            .desc = "突进穿透目标区域斩击敌人并提高攻速，参与击杀英雄立即重置冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 20,
            .cd_per = 2.0,
            .mana = 40,
            .dmg = 50,
            .dmg_per = 10,
            .ad = 0.20,
            .range = 600,
            .radius = 110,
            .speed = 1600,
            .dtype = .magic,
            .windup = 0.0,
        },
        .{
            .name = "炼狱扳机",
            .desc = "需S级评价方可施放：高速旋转向周围倾泻10轮子弹，可暴击并附带吸血。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 5,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 20,
            .ad = 0.30,
            .range = 600,
            .radius = 600,
            .dtype = .physical,
            .windup = 0.0,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const hd = data.hero(h.kind);
    const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn meleeBonusMagic(h: *const comp.Hero, st: data.Stats) f32 {
    return c.effect.levelLerp(h.level, 2.0, 19.0) + bonusAd(h, st) * 0.10;
}

fn grantStyle(h: *comp.Hero, src_id: u8) void {
    const d = c.dyn(h);
    if (d.u[1] == src_id) {
        if (d.u[0] > 0) d.f[0] = style_dur;
        return;
    }
    d.u[1] = src_id;
    if (d.u[0] < style_max) d.u[0] += 1;
    d.f[0] = style_dur;
}

fn enemyHeroInCircle(g: *Game, src: Entity, center: Vec2, radius: f32) bool {
    return c.effect.queryCircle(g, src, c.teamOf(g, src), center, radius, .{ .heroes_only = true }).len > 0;
}

fn isTargetHardCc(b: *const comp.Buffs) bool {
    return b.has(.stun) or b.has(.knockup) or b.has(.root) or b.has(.suppress) or b.has(.fear) or b.has(.charm) or b.has(.taunt);
}

fn fireRVolley(g: *Game, e: Entity, h: *comp.Hero) void {
    const ra = &data.hero(h.kind).abilities[3];
    const st = g.w.get(e, .stats).?.*;
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const idx = c.rankIdx(h.rank[3], 3);
    const base = if (ra.dmg > 0 or ra.ad > 0) ra.damage(h.rank[3], st) else r_base[idx] + st.ad * 0.30;
    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    const dmg = if (is_crit) base * (1.75 + st.crit_dmg) else base;
    const radius = if (ra.range > 0) ra.range else if (ra.radius > 0) ra.radius else 600;
    const d = c.dyn(h);
    d.u[3] = 1;
    d.u[7] +%= 1;
    const volley_ang = @as(f32, @floatFromInt(d.u[7])) * 1.15;
    g.emit(.{ .area = .{ .p = my_pos, .dir = volley_ang, .radius = radius, .a = ra, .src = e, .variant = @intCast(d.u[7] & 1) } });

    const targets = c.effect.queryCircle(g, e, my_team, my_pos, radius, .{});
    var shot_n: usize = 0;
    for (targets.slice()) |dst| {
        if (shot_n >= 6) break;
        const tp = c.posOf(g, dst);
        const sdir = c.dirTo(my_pos, tp);
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = my_team,
            .start = my_pos.add(sdir.mul(40)),
            .target = dst,
            .speed = 3200,
            .dmg = 0,
            .dtype = ra.dtype,
            .flags = .{},
            .ability = ra,
            .color = ra.color,
            .size = 24,
            .blockable = false,
            .reflectable = false,
            .no_collide = true,
            .vfx_slot = 3,
        });
        shot_n += 1;
    }

    _ = c.circleHit(g, e, my_pos, radius, ra, dmg, .none, 0, 0, .{});
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);

    // Clear previous tick's hit-source disambiguation flags before queuing new hits.
    d.u[2] = 0;
    d.u[3] = 0;
    d.u[4] = 0;
    d.u[5] = 0;

    if (!d.ent[0].isNone() and g.w.get(d.ent[0], .proj) == null) {
        d.ent[0] = .none;
    }

    // Style decay timer.
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            d.u[0] = 0;
            d.u[1] = 0;
        }
    }

    // CC-dash passive internal cooldown and trigger when attacking a CC'd enemy.
    if (d.f[1] > 0) d.f[1] = @max(0.0, d.f[1] - c.dt);
    if (d.f[1] <= 0) {
        if (g.w.get(e, .order)) |ord| if (ord.kind == .attack and !ord.target.isNone()) {
            const my_team = c.teamOf(g, e);
            if (g.aimable(ord.target, my_team)) {
                if (g.w.get(ord.target, .buffs)) |tb| if (isTargetHardCc(tb)) {
                    const my_pos = c.posOf(g, e);
                    const tpos = c.posOf(g, ord.target);
                    const tu = g.w.get(ord.target, .unit).?;
                    const dist = my_pos.dist(tpos) - tu.radius;
                    const m = g.w.get(e, .mover).?;
                    const b = g.w.get(e, .buffs).?;
                    if (dist > 150 and dist <= 750 and m.dash_t <= 0 and !c.effect.blocksDash(b)) {
                        const dash_r = @min(300.0, dist - 100.0);
                        if (dash_r > 20 and c.effect.dashUnit(g, e, .{ .cursor = tpos, .range = dash_r, .speed = 1400, .wall_mode = .stop_at_wall })) {
                            d.f[1] = 2.5;
                            const st = g.w.get(e, .stats).?.*;
                            g.hit(.{ .src = e, .dst = ord.target, .amount = meleeBonusMagic(h, st), .dtype = .magic, .flags = .{ .proc = true } });
                        }
                    }
                };
            }
        };
    }

    // Emit Q telegraph once at windup start (cone if close/enemies in cone, rect if ranged).
    if (h.cast.slot == 0) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            const my_pos = c.posOf(g, e);
            const my_team = c.teamOf(g, e);
            const q_ab = &data.hero(h.kind).abilities[0];
            const q_dir = c.dirTo(my_pos, h.cast.at);
            const dur = h.cast.t + c.dt;
            const cone_targets = c.effect.queryCone(g, e, my_team, my_pos, q_dir.angle(), 340, 0.85, .{});
            if (cone_targets.len > 0 or h.cast.at.dist(my_pos) <= 325) {
                g.fx(my_pos, .{
                    .kind = .telegraph_cone,
                    .dur = dur,
                    .radius = 340,
                    .width = 0.85,
                    .dir = q_dir.angle(),
                    .team = my_team,
                    .color = q_ab.color,
                });
            } else {
                const q_range = if (q_ab.range > 0) q_ab.range else 950;
                const q_hw = if (q_ab.radius > 0) q_ab.radius else 60;
                g.fx(my_pos, .{
                    .kind = .telegraph_rect,
                    .dur = dur,
                    .radius = q_range,
                    .width = q_hw,
                    .dir = q_dir.angle(),
                    .to = my_pos.add(q_dir.mul(q_range)),
                    .team = my_team,
                    .color = q_ab.color,
                });
            }
        }
    } else {
        d.u[6] = 0;
    }

    // Blade Whirl second spin at 0.75s.
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] = 0;
            d.u[4] = 1;
            const pos = c.posOf(g, e);
            const face = if (g.w.get(e, .pos)) |p| p.face else 0;
            const wa = &data.hero(h.kind).abilities[1];
            const radius = if (wa.radius > 0) wa.radius else 325;
            g.emit(.{ .area = .{ .p = pos, .dir = face + c.std.math.pi, .radius = radius, .a = wa, .src = e, .variant = 1 } });
            _ = c.circleHit(g, e, pos, radius, wa, d.f[3], .none, 0, 0, .{});
            if (enemyHeroInCircle(g, e, pos, radius)) grantStyle(h, 3);
        }
    }

    // Inferno Trigger rapid volleys while moving during channel.
    if (d.channel.active and d.channel.slot == 3) {
        if (g.w.get(e, .attack)) |at| {
            at.windup = 0;
            at.cd = @max(at.cd, 0.1);
        }
        d.f[4] += c.dt;
        while (d.f[4] >= 0.20) {
            d.f[4] -= 0.20;
            fireRVolley(g, e, h);
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const stacks: f32 = @floatFromInt(@min(c.dynConst(h).u[0], style_max));
    if (stacks > 0) {
        const per_stack = c.effect.levelLerp(h.level, 0.0275, 0.035);
        s.ms *= 1.0 + stacks * per_stack;
    }
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot == 0;
}

pub fn canCast(_: *Game, _: Entity, h: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (h.kit.dyn.channel.active and slot != 2) return false;
    if (slot == 3) return c.dynConst(h).u[0] >= style_max;
    return true;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind == .hero) grantStyle(h, 1);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (flags.proc or tu.kind.structure()) return;
    const st = g.w.get(src, .stats).?.*;
    const d = c.dyn(h);

    if (flags.basic) {
        if (tu.kind == .hero) grantStyle(h, 1);
        const dist = c.posOf(g, src).dist(c.posOf(g, dst)) - tu.radius;
        const cc_bonus = if (g.w.get(dst, .buffs)) |tb| isTargetHardCc(tb) else false;
        if (dist <= 200 or cc_bonus) {
            g.hit(.{ .src = src, .dst = dst, .amount = meleeBonusMagic(h, st), .dtype = .magic, .flags = .{ .proc = true } });
        }
        return;
    }

    if (!flags.ability) return;

    if (d.u[3] == 1) {
        if (st.lifesteal > 0) _ = c.effect.healUnit(g, src, src, dealt * st.lifesteal * 0.667);
    } else if (d.u[2] == 1 or (!d.ent[0].isNone() and d.u[4] == 0 and d.u[5] == 0)) {
        if (tu.kind == .hero) grantStyle(h, 2);
        if (st.lifesteal > 0) _ = c.effect.healUnit(g, src, src, dealt * st.lifesteal);
        if (!d.ent[0].isNone() and d.u[2] == 0) d.ent[0] = .none;
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, _: Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    h.cd[2] = 0;
}

pub fn onChannelEnd(_: *Game, _: Entity, h: *comp.Hero, slot: u8, _: Vec2, _: Entity) void {
    if (slot == 3) {
        const d = c.dyn(h);
        d.f[4] = 0;
        d.u[7] = 0;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => { // Q: Flair (melee cleave if close, ranged bolt if far; crits for bonus dmg + full lifesteal)
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const base = if (ctx.dmg > 0) ctx.dmg else q_base[idx] + ctx.stats.ad * 1.10;
            const is_crit = ctx.stats.crit > 0 and ctx.g.prng.random().float(f32) < ctx.stats.crit;
            const q_dmg = if (is_crit) base * (1.50 + ctx.stats.crit_dmg) else base;
            const dir = c.dirTo(my_pos, ctx.cursor);
            const cone_targets = c.effect.queryCone(ctx.g, ctx.e, my_team, my_pos, dir.angle(), 340, 0.85, .{});
            if (cone_targets.len > 0 or ctx.cursor.dist(my_pos) <= 325) {
                d.u[2] = 1;
                ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = dir.angle(), .radius = 340, .a = a, .src = ctx.e, .variant = 1 } });
                _ = c.coneHit(ctx.g, ctx.e, my_pos, dir.angle(), 340, 0.85, a, q_dmg, .none, 0, 0);
            } else {
                const range = if (a.range > 0) a.range else 950;
                const speed = if (a.speed > 0) a.speed else 2400;
                const width = if (a.radius > 0) a.radius else 60;
                ctx.g.emit(.{ .area = .{ .p = my_pos.add(dir.mul(45)), .dir = dir.angle(), .radius = width, .a = a, .src = ctx.e, .variant = 0 } });
                d.ent[0] = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, q_dmg, speed, range, width, false);
            }
        },
        1 => { // W: Blade Whirl (2 spins over 0.75s + projectile-destroying ring centered on Samira)
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const w_dmg = if (ctx.spell.def.dmg > 0 or ctx.spell.def.ad > 0) ctx.dmg else w_base[idx] + bonusAd(ctx.h, ctx.stats) * 0.50;
            const radius = if (a.radius > 0) a.radius else 325;
            const face = if (ctx.g.w.get(ctx.e, .pos)) |p| p.face else 0;
            d.u[4] = 1;
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = face, .radius = radius, .a = a, .src = ctx.e, .variant = 0 } });
            _ = c.circleHit(ctx.g, ctx.e, my_pos, radius, a, w_dmg, .none, 0, 0, .{});
            if (enemyHeroInCircle(ctx.g, ctx.e, my_pos, radius)) grantStyle(ctx.h, 3);
            d.f[2] = 0.75;
            d.f[3] = w_dmg;

            if (ctx.g.fields.spawnWindWall(ctx.e, my_team, my_pos, 0, radius, 0.75)) |fidx| {
                ctx.g.fields.list[fidx].shape = .circle;
                ctx.g.fields.list[fidx].radius = radius;
                ctx.g.fields.list[fidx].follow_owner = true;
                ctx.g.fields.list[fidx].offset = .{};
                ctx.g.fields.list[fidx].slot = 1;
            }
        },
        2 => { // E: Wild Rush (dash through enemy + AS buff)
            const idx = c.rankIdx(ctx.spell.rank, 5);
            const e_dmg = if (ctx.spell.def.dmg > 0 or ctx.spell.def.ad > 0) ctx.dmg else e_base[idx] + bonusAd(ctx.h, ctx.stats) * 0.20;
            const range = if (a.range > 0) a.range else 600;
            const tgt = c.nearestEnemy(ctx.g, ctx.e, ctx.cursor, 250);
            const dash_pt = if (!tgt.isNone()) blk: {
                const tp = c.posOf(ctx.g, tgt);
                const dir = c.dirTo(my_pos, tp);
                break :blk my_pos.add(dir.mul(@min(range, my_pos.dist(tp) + 180)));
            } else ctx.cursor;
            const dash_dir = c.dirTo(my_pos, dash_pt);
            d.u[5] = 1;
            const hit_n = c.dashHit(ctx.g, ctx.e, dash_pt, range, if (a.speed > 0) a.speed else 1600, 120, a, e_dmg, .none, 0, 0, .cross_if_landable);
            const actual_len = if (ctx.g.w.get(ctx.e, .mover)) |m| @max(120.0, m.dash_vel.len() * m.dash_t) else @min(range, my_pos.dist(dash_pt));
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = dash_dir.angle(), .radius = actual_len, .a = a, .src = ctx.e } });
            if (hit_n > 0) {
                if (c.effect.queryRect(ctx.g, ctx.e, my_team, my_pos, dash_dir.angle(), range, 120, .{ .heroes_only = true }).len > 0) {
                    grantStyle(ctx.h, 4);
                }
            }
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .stats = .{ .as_pct = e_as[idx] }, .time = 3.0, .src = ctx.e });
            }
        },
        3 => { // R: Inferno Trigger (requires S grade; channels 2.0s while moving)
            if (d.u[0] < style_max) return;
            d.u[0] = 0;
            d.u[1] = 0;
            d.f[0] = 0;
            d.f[4] = 0;
            ctx.h.cast_lock = 0;
            c.startChannel(ctx.h, 3, 2.0, ctx.cursor, .none, true);
            fireRVolley(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}

test "samira kit" {
    if (@hasField(data.HeroKind, "samira")) {
        const g = try c.testDuel(@field(data.HeroKind, "samira"));
        defer g.destroy();

        const samira = g.player;
        const sh = g.w.get(samira, .hero).?;
        const enemy = g.heroes[1][0];
        while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
        g.tick();

        // R requires S grade (6 Style).
        try c.std.testing.expect(!canCast(g, samira, sh, 3, null));

        // Alternate abilities and basic attacks to build Style and gain MS.
        const base_ms = g.w.get(samira, .stats).?.ms;
        g.teleport(enemy, c.posOf(g, samira).add(.{ .x = 200, .y = 0 }));
        g.tick();
        g.command(samira, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.1);
        g.command(samira, .{ .attack = enemy });
        c.runSim(g, 0.8);
        g.command(samira, .{ .cast = .{ .slot = 1, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.1);
        g.command(samira, .{ .cast = .{ .slot = 2, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.45);
        try c.std.testing.expect(sh.kit.dyn.u[0] >= 4);
        try c.std.testing.expect(g.w.get(samira, .stats).?.ms > base_ms);
        g.command(samira, .stop);

        // W spawns projectile-blocking ring with slot 1.
        var has_block = false;
        for (g.fields.list) |f| if (f.kind == .block_proj and f.owner.eql(samira) and f.slot == 1) {
            has_block = true;
            break;
        };
        try c.std.testing.expect(has_block);

        // Q windup emits telegraph_cone when close and telegraph_rect when far.
        c.runSim(g, 0.8);
        g.command(samira, .{ .cast = .{ .slot = 0, .at = c.posOf(g, samira).add(.{ .x = 200, .y = 0 }) } });
        c.runSim(g, 0.05);
        var saw_q_cone = false;
        var fq_q1 = g.w.query(&.{.fx});
        while (fq_q1.next()) |r| if (r.get(.fx).kind == .telegraph_cone) {
            saw_q_cone = true;
        };
        try c.std.testing.expect(saw_q_cone);
        c.runSim(g, 2.2);
        g.command(samira, .{ .cast = .{ .slot = 0, .at = c.posOf(g, samira).add(.{ .x = 800, .y = 0 }) } });
        c.runSim(g, 0.05);
        var saw_q_rect = false;
        var fq_q2 = g.w.query(&.{.fx});
        while (fq_q2.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
            saw_q_rect = true;
        };
        try c.std.testing.expect(saw_q_rect);
        c.runSim(g, 0.4);

        // E takedown resets E cooldown.
        sh.cd[2] = 10.0;
        onHeroTakedown(g, samira, enemy);
        try c.std.testing.expectEqual(@as(f32, 0), sh.cd[2]);

        // R is castable at S grade, channels while moving, and fires visual tracer projectiles.
        g.teleport(enemy, c.posOf(g, samira).add(.{ .x = 250, .y = 0 }));
        g.tick();
        sh.kit.dyn.u[0] = 6;
        sh.kit.dyn.f[0] = style_dur;
        try c.std.testing.expect(canCast(g, samira, sh, 3, null));
        g.command(samira, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
        var saw_r_tracer = false;
        var pq_r = g.w.query(&.{.proj});
        while (pq_r.next()) |r| {
            const pr = r.get(.proj);
            if (pr.src.eql(samira) and pr.vfx_slot == 3 and pr.no_collide) saw_r_tracer = true;
        }
        try c.std.testing.expect(saw_r_tracer);
        c.runSim(g, 0.2);
        try c.std.testing.expect(sh.kit.dyn.channel.active);
        try c.std.testing.expect(sh.kit.dyn.channel.can_move);
    }
}
