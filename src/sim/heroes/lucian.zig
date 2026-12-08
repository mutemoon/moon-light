//! Lucian (卢锡安), The Purifier: mobile spell-weaving marksman with Lightslinger double-shots.
const c = @import("common.zig");
const std = c.std;
const math = c.math;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

pub const def: data.HeroDef = .{
    .name = "卢锡安",
    .title = "净化者",
    .role = "射手",
    .lore = "手持双枪的净化者，以炽烈圣光穿梭战场，在技能与射击的间隙倾泻双倍火力。",
    .passive = .{
        "圣光枪弹",
        "施放技能后3.5秒内的下一次普攻发射第二发子弹，造成50-65%攻击力物理伤害（可暴击）并缩减E冷却1秒（命中英雄缩减2秒）。受增益或附近友军/受控敌人触发警戒，强化下一次射击附带额外魔法伤害。",
    },
    .base = .{
        .hp = 641,
        .mp = 320,
        .hp_regen = 3.75,
        .mp_regen = 7.0,
        .ad = 60,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.638,
        .ms = 335,
        .range = 500,
    },
    .per = .{
        .hp = 100,
        .mp = 43,
        .hp_regen = 0.65,
        .mp_regen = 0.7,
        .ad = 2.9,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.033,
    },
    .projectile_speed = 2200,
    .visual_base = .pyre,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{
            .name = "透光圣光",
            .desc = "向目标方向发射穿透光束（1000码），对路径上敌人造成80/115/150/185/220（+100%额外AD）物理伤害。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 9,
            .cd_per = 1,
            .mana = 48,
            .dmg = 80,
            .dmg_per = 35,
            .dtype = .physical,
            .range = 1000,
            .radius = 65,
            .windup = 0.28,
            .recover = 0.05,
        },
        .{
            .name = "炽热魔弹",
            .desc = "发射交叉星爆弹体，命中或到达900码后引爆造成75/110/145/180/215（+90% AP）魔法伤害并标记敌人6秒；攻击被标记目标获得60-80移速加成。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 14,
            .cd_per = 1,
            .mana = 60,
            .dmg = 75,
            .dmg_per = 35,
            .ap = 0.90,
            .dtype = .magic,
            .range = 900,
            .radius = 240,
            .speed = 1600,
            .windup = 0.20,
            .recover = 0.05,
        },
        .{
            .name = "无情追击",
            .desc = "向目标方向突进425码并重置普攻冷却。圣光枪弹第二发命中减少1秒冷却（命中英雄减少2秒）。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 18,
            .cd_per = 1,
            .mana = 40,
            .range = 425,
            .speed = 1350,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "圣枪洗礼",
            .desc = "可移动引导3秒，沿初始方向快速射出22+发弹幕，每发造成15/30/45（+25% AD）（+15% AP）物理伤害，对小兵造成双倍伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 110,
            .cd_per = 10,
            .mana = 100,
            .dmg = 15,
            .dmg_per = 15,
            .ad = 0.25,
            .ap = 0.15,
            .dtype = .physical,
            .range = 1200,
            .radius = 45,
            .speed = 2400,
            .windup = 0.15,
            .recover = 0.05,
        },
    },
};

const lightslinger_window: f32 = 3.5;
const vigilance_dur: f32 = 8.0;
const vigilance_max: u8 = 4;
const q_range: f32 = 1000;
const q_half_width: f32 = 65;
const w_range: f32 = 900;
const w_speed: f32 = 1600;
const w_arm_len: f32 = 500;
const w_arm_half_w: f32 = 80;
const w_mark_dur: f32 = 6.0;
const e_range: f32 = 425;
const e_speed: f32 = 1350;
const r_dur: f32 = 3.0;
const r_range: f32 = 1200;
const r_speed: f32 = 2400;
const r_width: f32 = 45;

// DynState layout:
// f[0]: Lightslinger remaining window
// f[1]: Vigilance remaining window
// f[2]: Vigilance enemy-CC trigger internal CD
// f[3]: Vigilance ally/buff trigger internal CD
// f[4]: W mark remaining duration
// f[5]: W stored magic damage
// f[6]: R minion double-damage window
// f[7]: R volley accumulator
// f[8]: R stored bullet damage
// f[9]: R bullet interval
// f[10]: W shot angle (for 45-degree rotated cross star alignment)
// f[11]: W MS burst active timer (VFX aura gate)
// u[1]: Vigilance charges (0..4)
// u[2]: W rank (1..5)
// u[3]: R remaining shots
// u[4]: pending windup telegraph slot + 1
// ent[0]: W flying projectile
// ent[1..3]: up to 3 W-marked enemy entities
// pt[0]: W projectile last known pos
// pt[1]: R fixed cast direction

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 48.0 + 8.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        2 => @max(0.0, 40.0 - 10.0 * @as(f32, @floatFromInt(h.rank[2] -| 1))),
        else => def.abilities[@min(slot, 3)].mana,
    };
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    _ = h;
    return slot == 0 or slot == 1 or slot == 3;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const comp.Hero) bool {
    const u = g.w.get(e, .unit) orelse return false;
    return u.alive and h.kit.dyn.f[0] > 0;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot < 4) {
        h.kit.dyn.f[0] = lightslinger_window;
        h.kit.dyn.u[4] = slot + 1;
    }
}

fn clearWMarkBuff(g: *Game, src: Entity, dst: Entity) void {
    if (dst.isNone()) return;
    if (g.w.get(dst, .buffs)) |eb| {
        for (&eb.list) |*bx| {
            if (bx.kind == .stats and bx.src.eql(src) and @abs(bx.value - 1.0) < 0.02) {
                bx.* = .{};
            }
        }
        eb.settle();
    }
}

fn grantVigilance(h: *comp.Hero, amount: u8) void {
    h.kit.dyn.u[1] = @min(vigilance_max, h.kit.dyn.u[1] +| amount);
    h.kit.dyn.f[1] = vigilance_dur;
}

fn addBonusAdQ(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const a = ctx.spell.def;

    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const q_dmg = ctx.dmg + addBonusAdQ(h, ctx.stats);
            _ = c.rectHit(g, e, pos, dir.angle(), q_range, q_half_width, a, q_dmg, .none, 0, 0);
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = q_range, .a = a, .src = e } });
        },
        1 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            const proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = w_speed,
                .range = w_range,
                .width = 55,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{ .proc = true },
                .pierce = false,
                .ability = null,
                .vfx_slot = 1,
                .hit_style = a.style,
                .color = a.color,
            });
            h.kit.dyn.ent[0] = proj;
            h.kit.dyn.pt[0] = start;
            h.kit.dyn.f[5] = ctx.dmg;
            h.kit.dyn.f[10] = dir.angle();
            h.kit.dyn.u[2] = ctx.spell.rank;
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            if (c.effect.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = e_range, .speed = e_speed, .slot = 2, .wall_mode = .cross_if_landable })) {
                if (g.w.get(e, .attack)) |at| at.cd = 0;
                g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = e_range, .a = a, .src = e } });
            }
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const extra_shots: u8 = @intFromFloat(@round(ctx.stats.crit * 14.0));
            const total_shots: u8 = 22 + extra_shots;
            const interval = r_dur / @as(f32, @floatFromInt(total_shots));
            const bullet_dmg = 15.0 + 15.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.25 * ctx.stats.ad + 0.15 * ctx.stats.ap;
            h.kit.dyn.pt[1] = dir;
            h.kit.dyn.f[6] = r_dur + 0.8;
            h.kit.dyn.f[7] = interval * 0.99;
            h.kit.dyn.f[8] = bullet_dmg;
            h.kit.dyn.f[9] = interval;
            h.kit.dyn.u[3] = total_shots;
            c.startChannel(h, 3, r_dur, ctx.cursor, .none, true);
        },
        else => {},
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] = 0;
        const st = g.w.get(e, .stats).?.*;
        const u = g.w.get(e, .unit).?;
        const ratio = c.effect.levelLerp(h.level, 0.50, 0.65);
        var dmg = st.ad * ratio;
        const crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
        if (crit) dmg *= 1.75 + st.crit_dmg;
        const p = c.posOf(g, e);
        const tp = c.posOf(g, target);
        const dir = c.dirTo(p, tp);
        const start = p.add(dir.mul(u.radius * 0.6));
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = u.team,
            .start = start,
            .target = target,
            .speed = def.projectile_speed * 0.88,
            .dmg = dmg,
            .dtype = .physical,
            .flags = .{ .basic = true, .proc = true, .crit = crit },
            .color = def.color,
            .size = 18,
        });
    }
    return .{};
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    // Lightslinger second shot reduces E cooldown.
    if (flags.basic and flags.proc) {
        const red: f32 = if (tu.kind == .hero) 2.0 else 1.0;
        h.cd[2] = @max(0.0, h.cd[2] - red);
    }

    // Vigilance bonus magic damage on basic attacks / Lightslinger shots.
    if (flags.basic and h.kit.dyn.u[1] > 0 and !tu.kind.structure()) {
        h.kit.dyn.u[1] -= 1;
        if (h.kit.dyn.u[1] == 0) h.kit.dyn.f[1] = 0;
        const st = g.w.get(src, .stats).?.*;
        const vig_dmg = 15.0 + 0.15 * st.ad;
        g.hit(.{ .src = src, .dst = dst, .amount = vig_dmg, .dtype = .magic, .flags = .{ .proc = true } });
    }

    // W mark pop -> MS burst + Vigilance.
    if (h.kit.dyn.f[4] > 0 and !flags.proc and (h.kit.dyn.u[0] == 0 or flags.basic)) {
        for (h.kit.dyn.ent[1..4]) |*slot_e| {
            if (!slot_e.isNone() and slot_e.eql(dst)) {
                slot_e.* = .none;
                clearWMarkBuff(g, src, dst);
                const rank = @max(1, h.kit.dyn.u[2]);
                const ms_flat: f32 = 55.0 + 5.0 * @as(f32, @floatFromInt(rank));
                if (g.w.get(src, .buffs)) |b| {
                    b.add(.{ .kind = .stats, .stats = .{ .ms = ms_flat }, .time = 1.0 });
                }
                h.kit.dyn.f[11] = 1.0;
                grantVigilance(h, 1);
                break;
            }
        }
    }

    // R deals double damage to lane minions.
    if (h.kit.dyn.f[6] > 0 and flags.ability and !flags.basic and !flags.proc) {
        if (tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege) {
            if (dealt > 0) g.hit(.{ .src = src, .dst = dst, .amount = dealt, .dtype = .true_damage, .flags = .{ .proc = true } });
        }
    }
}

fn detonateArdentBlaze(g: *Game, e: Entity, h: *comp.Hero, center: Vec2) void {
    const u = g.w.get(e, .unit) orelse return;
    const team = u.team;
    const dmg = h.kit.dyn.f[5];

    const half = w_arm_len * 0.5;
    const base_ang = h.kit.dyn.f[10];
    const ang_a = base_ang + std.math.pi * 0.25;
    const ang_b = base_ang - std.math.pi * 0.25;
    const dir_a = Vec2.fromAngle(ang_a);
    const dir_b = Vec2.fromAngle(ang_b);
    const arm_a = c.effect.queryRect(g, e, team, center.sub(dir_a.mul(half)), ang_a, w_arm_len, w_arm_half_w, .{});
    const arm_b = c.effect.queryRect(g, e, team, center.sub(dir_b.mul(half)), ang_b, w_arm_len, w_arm_half_w, .{});

    var hits: [16]Entity = @splat(.none);
    var n: usize = 0;
    for ([_]c.effect.TargetList{ arm_a, arm_b }) |list| {
        for (list.slice()) |dst| {
            const seen = for (hits[0..n]) |prev| {
                if (prev.eql(dst)) break true;
            } else false;
            if (!seen and n < hits.len) {
                hits[n] = dst;
                n += 1;
            }
        }
    }

    for (h.kit.dyn.ent[1..4]) |prev_e| clearWMarkBuff(g, e, prev_e);
    h.kit.dyn.ent[1] = .none;
    h.kit.dyn.ent[2] = .none;
    h.kit.dyn.ent[3] = .none;
    var mark_n: usize = 0;
    for (hits[0..n]) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
        if (g.w.get(dst, .unit)) |tu| {
            if (tu.kind == .hero and mark_n < 3) {
                h.kit.dyn.ent[1 + mark_n] = dst;
                mark_n += 1;
            }
        }
    }
    for (hits[0..n]) |dst| {
        if (mark_n >= 3) break;
        const already = for (h.kit.dyn.ent[1..4]) |m| {
            if (m.eql(dst)) break true;
        } else false;
        if (!already) {
            h.kit.dyn.ent[1 + mark_n] = dst;
            mark_n += 1;
        }
    }
    if (mark_n > 0) {
        h.kit.dyn.f[4] = w_mark_dur;
        h.kit.dyn.u[0] = 1;
        for (h.kit.dyn.ent[1..4]) |me| {
            if (!me.isNone() and g.aliveUnit(me) != null) if (g.w.get(me, .buffs)) |eb| {
                eb.add(.{ .kind = .stats, .value = 1.0, .time = w_mark_dur, .src = e });
            };
        }
    }

    g.emit(.{ .area = .{ .p = center, .dir = base_ang, .radius = half, .a = &def.abilities[1], .src = e } });
}

fn fireCullingShot(g: *Game, e: Entity, h: *comp.Hero) void {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const dir = h.kit.dyn.pt[1];
    const perp = Vec2.init(-dir.y, dir.x);
    const even = (h.kit.dyn.u[3] % 2) == 0;
    const side: f32 = if (even) 28.0 else -28.0;
    const start = pos.add(dir.mul(u.radius)).add(perp.mul(side));
    _ = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = u.team,
        .start = start,
        .dir = dir,
        .speed = r_speed,
        .range = r_range,
        .width = r_width,
        .dmg = h.kit.dyn.f[8],
        .dtype = .physical,
        .flags = .{ .ability = true },
        .pierce = false,
        .ability = null,
        .vfx_slot = 3,
        .vfx_variant = if (even) 0 else 1,
        .hit_style = def.abilities[3].style,
        .color = def.abilities[3].color,
        .size = 24,
    });
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    h.kit.dyn.u[0] = 0;
    if (h.kit.dyn.f[0] > 0) h.kit.dyn.f[0] = @max(0.0, h.kit.dyn.f[0] - c.dt);
    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = @max(0.0, h.kit.dyn.f[1] - c.dt);
        if (h.kit.dyn.f[1] <= 0) h.kit.dyn.u[1] = 0;
    }
    if (h.kit.dyn.f[2] > 0) h.kit.dyn.f[2] = @max(0.0, h.kit.dyn.f[2] - c.dt);
    if (h.kit.dyn.f[3] > 0) h.kit.dyn.f[3] = @max(0.0, h.kit.dyn.f[3] - c.dt);
    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        if (h.kit.dyn.f[4] <= 0) {
            for (h.kit.dyn.ent[1..4]) |prev_e| clearWMarkBuff(g, e, prev_e);
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.ent[2] = .none;
            h.kit.dyn.ent[3] = .none;
        }
    }
    if (h.kit.dyn.f[6] > 0) h.kit.dyn.f[6] = @max(0.0, h.kit.dyn.f[6] - c.dt);
    if (h.kit.dyn.f[11] > 0) h.kit.dyn.f[11] = @max(0.0, h.kit.dyn.f[11] - c.dt);

    // Emit Q windup telegraph_rect once when cast begins.
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    if (h.kit.dyn.u[4] != 0) {
        const slot = h.kit.dyn.u[4] - 1;
        h.kit.dyn.u[4] = 0;
        if (slot == 0 and h.cast.slot == 0 and h.cast.t > 0) {
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_range,
                .width = q_half_width,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(q_range)),
                .team = u.team,
                .color = def.abilities[0].color,
            });
        }
    }

    // Track W projectile flight and detonate cross star when it hits or expires.
    if (!h.kit.dyn.ent[0].isNone()) {
        if (g.w.get(h.kit.dyn.ent[0], .pos)) |pp| {
            h.kit.dyn.pt[0] = pp.p;
        } else {
            h.kit.dyn.ent[0] = .none;
            detonateArdentBlaze(g, e, h, h.kit.dyn.pt[0]);
        }
    }

    // Vigilance triggers: ally heal/shield/buff or nearby CC'd enemy.
    if (h.kit.dyn.f[3] <= 0) {
        const has_buff = if (g.w.get(e, .buffs)) |b|
            (b.has(.shield) or b.has(.regen) or b.has(.lunar) or b.has(.ember))
        else
            false;
        const ally_near = !c.nearestAlly(g, e, u.team, pos, 850, false).isNone();
        if (has_buff and ally_near) {
            grantVigilance(h, 2);
            h.kit.dyn.f[3] = 4.0;
        }
    }
    if (h.kit.dyn.f[2] <= 0) {
        for (g.heroes[1 - u.team]) |fe| {
            if (g.aliveUnit(fe) == null) continue;
            if (c.posOf(g, fe).dist(pos) > 1000) continue;
            if (g.w.get(fe, .buffs)) |eb| {
                if (c.effect.blocksMove(eb) or eb.has(.slow)) {
                    grantVigilance(h, 2);
                    h.kit.dyn.f[2] = 2.5;
                    break;
                }
            }
        }
    }

    // R movable channel bullet volleys.
    const ch = &h.kit.dyn.channel;
    if (ch.active and ch.slot == 3) {
        if (g.w.get(e, .attack)) |at| at.windup = 0;
        if (g.w.get(e, .pos)) |p| p.face = h.kit.dyn.pt[1].angle();
        h.kit.dyn.f[7] += c.dt;
        while (h.kit.dyn.f[7] >= h.kit.dyn.f[9] and h.kit.dyn.u[3] > 0) {
            h.kit.dyn.f[7] -= h.kit.dyn.f[9];
            h.kit.dyn.u[3] -= 1;
            fireCullingShot(g, e, h);
        }
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 3 and h.kit.dyn.u[3] > 0) {
        while (h.kit.dyn.u[3] > 0) {
            h.kit.dyn.u[3] -= 1;
            fireCullingShot(g, e, h);
        }
    }
}

test "lucian Q piercing light and Lightslinger double shot reduce E cd" {
    if (!@hasField(data.HeroKind, "lucian")) return;
    const g = try c.testDuel(.lucian);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const base_pos = c.posOf(g, p);
    const foe_pos = base_pos.add(.{ .x = 350, .y = 0 });
    g.teleport(foe, foe_pos);
    g.tick();

    const hp0 = g.w.get(foe, .health).?.hp;
    // Put E on cooldown first.
    g.command(p, .{ .cast = .{ .slot = 2, .at = base_pos.add(.{ .x = -100, .y = 0 }) } });
    c.runSim(g, 0.25);
    const e_cd_before = g.w.get(p, .hero).?.cd[2];
    try std.testing.expect(e_cd_before > 5.0);

    // Cast Q: emits telegraph_rect during windup, hits foe cleanly, and triggers Lightslinger second shot.
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    g.tick();
    var saw_q_telegraph = false;
    var fq_q = g.w.query(&.{ .fx });
    while (fq_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == q_half_width) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);
    c.runSim(g, 0.35);
    var saw_old_beam = false;
    var fq_after = g.w.query(&.{ .fx });
    while (fq_after.next()) |fr| if (fr.get(.fx).kind == .beam) {
        saw_old_beam = true;
    };
    try std.testing.expect(!saw_old_beam);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.f[0] > 0);

    const hp_after_q = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_q);
    try std.testing.expect(g.w.get(p, .hero).?.cd[2] < e_cd_before - 1.5);
}

test "lucian W mark grants MS burst and R fires while moving" {
    if (!@hasField(data.HeroKind, "lucian")) return;
    const g = try c.testDuel(.lucian);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const p0 = c.posOf(g, p);
    const foe_pos = p0.add(.{ .x = 400, .y = 0 });
    g.teleport(foe, foe_pos);
    g.tick();

    const ms0 = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
    c.runSim(g, 0.6);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(p, .stats).?.ms > ms0);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.stats));

    // R movable channel spawns non-piercing vfx_slot=3 bolts
    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
    c.runSim(g, 0.22);
    var saw_r_proj = false;
    var pq_r = g.w.query(&.{ .proj });
    while (pq_r.next()) |pr| {
        const pj = pr.get(.proj);
        if (pj.src.eql(p) and pj.vfx_slot == 3 and !pj.pierce) saw_r_proj = true;
    }
    try std.testing.expect(saw_r_proj);
    g.command(p, .{ .move = p0.add(.{ .x = 0, .y = 300 }) });
    c.runSim(g, 1.0);
    try std.testing.expect(c.posOf(g, p).y > p0.y + 50.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
}
