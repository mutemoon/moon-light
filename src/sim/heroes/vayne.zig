//! Vayne (暗夜猎手): Night Hunter passive MS, Tumble roll + R stealth, Silver Bolts true dmg, Condemn wall-pin stun, Final Hour buff.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_range: f32 = 2000;
const tumble_range: f32 = 300;
const tumble_speed: f32 = 1100;
const tumble_buff_dur: f32 = 7.0;
const silver_bolts_dur: f32 = 3.5;
const condemn_range: f32 = 550;
const condemn_speed: f32 = 2200;
const condemn_knockback: f32 = 475;
const condemn_stun_dur: f32 = 1.5;

pub const def: data.HeroDef = .{
    .name = "薇恩",
    .title = "暗夜猎手",
    .role = "射手 / 刺客",
    .lore = "猎魔孤影，翻滚穿行于月夜，银弩破甲，恶魔审判将猎物钉死在石壁之上。",
    .passive = .{ "暗夜猎手", "朝附近可见敌方英雄移动时获得30/45移速；终极时刻期间变为三倍。" },
    .base = .{
        .hp = 550,
        .mp = 232,
        .hp_regen = 3.5,
        .mp_regen = 7.0,
        .ad = 60,
        .armor = 23,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 103,
        .mp = 35,
        .hp_regen = 0.55,
        .mp_regen = 0.4,
        .ad = 3.2,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.035,
    },
    .projectile_speed = 2000,
    .abilities = .{
        .{
            .name = "翻滚",
            .desc = "向目标方向翻滚300码并重置普攻，强化下次普攻造成75/85/95/105/115%攻击力物理伤害。终极时刻期间额外获得1秒隐身并缩短冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 6,
            .cd_per = 1,
            .mana = 30,
            .range = tumble_range,
            .speed = tumble_speed,
        },
        .{
            .name = "银弹",
            .desc = "被动：连续3次普攻或恶魔审判命中同一目标时，造成目标最大生命值6/7/8/9/10%真实伤害（最低50/65/80/95/110）。",
            .kind = .self_buff,
            .style = .buff_haste,
            .cd = 0,
            .mana = 0,
            .dtype = .true_damage,
        },
        .{
            .name = "恶魔审判",
            .desc = "发射巨箭击退目标475码并造成50/85/120/155/190(+50%额外AD)物理伤害；撞击地形额外造成75/127.5/180/232.5/285(+75%额外AD)物理伤害并眩晕1.5秒。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 20,
            .cd_per = 2,
            .mana = 90,
            .dmg = 50,
            .dmg_per = 35,
            .range = condemn_range,
            .radius = 50,
            .speed = condemn_speed,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "终极时刻",
            .desc = "持续8/10/12秒获得35/50/65攻击力，暗夜猎手移速三倍，翻滚冷却缩短30/40/50%并附带1秒隐身；参与击杀延长4秒。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100,
            .cd_per = 15,
            .mana = 80,
            .buff_dur = 8,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .botrk, .trinity_force, .infinity_edge, .bloodthirster },
};

// DynState layout:
// f[0] = R Final Hour remaining duration
// f[1] = Q Tumble empowered attack timer
// f[2] = R+Q invisible stealth timer
// f[3] = W Silver Bolts stack decay timer
// u[0] = P Night Hunter active flag (1/0)
// u[1] = W Silver Bolts stack count (0..3)
// u[2] = active R rank (1..3)
// u[3] = active Q rank (1..5)
// u[4] = active E rank (1..5)
// u[5] = R visible aura active flag (1 when R active & not stealthed, 0 otherwise)
// ent[0] = W Silver Bolts target
// pt[0] = cast position for E Condemn knockback origin

fn bonusAd(st: data.Stats, level: u8) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn facingVisibleEnemyHero(g: *Game, e: Entity, pos: Vec2, dir: Vec2) bool {
    const u = g.w.get(e, .unit) orelse return false;
    if (!u.alive or u.team >= 2) return false;
    for (g.heroes[1 - u.team]) |fe| {
        if (g.aliveUnit(fe) == null) continue;
        if (!g.seen(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        const delta = fp.sub(pos);
        const dist = delta.len();
        if (dist <= 1.0 or dist > passive_range) continue;
        if (dir.dot(delta.mul(1.0 / dist)) >= 0.5) return true;
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const pos = g.w.get(e, .pos).?;

    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[1] > 0) d.f[1] = @max(0.0, d.f[1] - c.dt);
    if (d.f[3] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            clearSilverBoltsBuff(g, e, d.ent[0]);
            d.f[3] = 0;
            d.u[1] = 0;
            d.ent[0] = .none;
        }
    }

    if (d.f[2] > 0) {
        if (u.stealth != .invisible) {
            d.f[2] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.stealth);
        } else {
            d.f[2] -= c.dt;
            if (d.f[2] <= 0) {
                d.f[2] = 0;
                u.stealth = .none;
                if (g.w.get(e, .buffs)) |b| b.remove(.stealth);
            }
        }
    }

    const dir = Vec2.fromAngle(pos.face);
    d.u[0] = if (facingVisibleEnemyHero(g, e, pos.p, dir)) 1 else 0;
    d.u[5] = if (d.f[0] > 0 and d.f[2] <= 0) 1 else 0;
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    if (g.w.get(e, .hero)) |h| {
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, p);
        c.dyn(h).u[0] = if (facingVisibleEnemyHero(g, e, pos, dir)) 1 else 0;
    }
    return false;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[0] > 0) {
        const r_rank: u8 = @max(@as(u8, 1), d.u[2]);
        const bonus_ad: f32 = 35.0 + 15.0 * @as(f32, @floatFromInt(r_rank -| 1));
        s.ad += bonus_ad;
    }
    if (d.u[0] != 0) {
        const base_ms: f32 = if (h.level >= 11) 45.0 else 30.0;
        s.ms += if (d.f[0] > 0) base_ms * 3.0 else base_ms;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = h;
    _ = cursor;
    // W is purely passive and cannot be actively cast.
    return slot != 1;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    if (slot == 0 and c.dynConst(h).f[0] > 0) return 1;
    return 0;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    const d = c.dyn(h);
    if (slot == 0 and d.f[0] > 0) {
        const r_rank: u8 = @max(@as(u8, 1), d.u[2]);
        const cdr: f32 = 0.20 + 0.10 * @as(f32, @floatFromInt(r_rank));
        h.cd[0] *= (1.0 - cdr);
        h.cd_max[0] = h.cd[0];
    }
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).f[1] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const d = c.dyn(h);
    if (d.f[1] <= 0) return .{ .vfx_slot = 1, .vfx_variant = 0 };
    const q_rank: u8 = @max(@as(u8, 1), d.u[3]);
    const ad_ratio: f32 = 0.75 + 0.10 * @as(f32, @floatFromInt(q_rank -| 1));
    const st = g.w.get(e, .stats).?.*;
    const r_active = d.f[0] > 0;
    d.f[1] = 0;
    return .{
        .bonus = ad_ratio * st.ad + 0.50 * st.ap,
        .hit_style = .dash_strike,
        .vfx_slot = 0,
        .vfx_variant = if (r_active) 1 else 0,
    };
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = ctx.g.w.get(ctx.e, .unit).?;
    const pos = ctx.g.w.get(ctx.e, .pos).?;

    switch (ctx.slot) {
        0 => {
            _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = ctx.cursor,
                .range = tumble_range,
                .speed = tumble_speed,
                .wall_mode = .stop_at_wall,
            });
            if (ctx.g.w.get(ctx.e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
            d.f[1] = tumble_buff_dur;
            d.u[3] = ctx.spell.rank;
            if (d.f[0] > 0) {
                u.stealth = .invisible;
                u.reveal = 0;
                d.f[2] = 1.0;
                d.u[5] = 0;
                if (ctx.g.w.get(ctx.e, .buffs)) |b| b.add(.{ .kind = .stealth, .time = 1.0 });
            }
        },
        2 => {
            d.pt[0] = pos.p;
            d.u[4] = ctx.spell.rank;
            const dmg = ctx.dmg + 0.50 * bonusAd(ctx.stats, ctx.h.level);
            const near = c.effect.nearestTarget(ctx.g, ctx.e, u.team, ctx.cursor, 150.0, .{});
            const in_cast_range = if (!near.isNone()) blk: {
                const tu = ctx.g.w.get(near, .unit).?;
                const tp = c.posOf(ctx.g, near);
                break :blk tp.dist(pos.p) <= condemn_range + u.radius + tu.radius;
            } else false;
            if (in_cast_range) {
                const tp = c.posOf(ctx.g, near);
                const dir = c.dirTo(pos.p, tp);
                _ = c.projectile.spawnHoming(ctx.g, .{
                    .src = ctx.e,
                    .team = u.team,
                    .start = pos.p.add(dir.mul(u.radius)),
                    .target = near,
                    .speed = condemn_speed,
                    .dmg = dmg,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 32,
                    .vfx_slot = 2,
                    .hit_style = .bolt_phys,
                });
            } else {
                const dir = c.dirTo(pos.p, ctx.cursor);
                _ = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = u.team,
                    .start = pos.p.add(dir.mul(u.radius)),
                    .dir = dir,
                    .speed = condemn_speed,
                    .range = condemn_range + 80.0,
                    .width = 50.0,
                    .dmg = dmg,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 40,
                    .vfx_slot = 2,
                    .hit_style = .bolt_phys,
                });
            }
        },
        3 => {
            const r_rank: u8 = @max(@as(u8, 1), ctx.spell.rank);
            d.u[2] = r_rank;
            d.f[0] = 8.0 + 2.0 * @as(f32, @floatFromInt(r_rank -| 1));
            d.u[5] = 1;
        },
        else => {},
    }
}

fn syncSilverBoltsBuff(g: *Game, src: Entity, dst: Entity, stacks: u8) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const val: f32 = @floatFromInt(@min(stacks, 2));
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src)) {
            bx.value = val;
            bx.time = silver_bolts_dur;
            bx.dur = silver_bolts_dur;
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = val, .time = silver_bolts_dur, .dur = silver_bolts_dur, .src = src });
}

fn clearSilverBoltsBuff(g: *Game, src: Entity, dst: Entity) void {
    if (dst.isNone()) return;
    const b = g.w.get(dst, .buffs) orelse return;
    var removed = false;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(src)) {
            bx.* = .{};
            removed = true;
        }
    }
    if (removed) b.settle();
}

fn applySilverBolts(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit) void {
    if (h.rank[1] == 0 or tu.kind.structure()) return;
    const d = c.dyn(h);
    if (!d.ent[0].eql(dst)) {
        clearSilverBoltsBuff(g, src, d.ent[0]);
        d.ent[0] = dst;
        d.u[1] = 0;
    }
    d.u[1] += 1;
    d.f[3] = silver_bolts_dur;
    if (d.u[1] >= 3) {
        clearSilverBoltsBuff(g, src, dst);
        d.u[1] = 0;
        d.f[3] = 0;
        d.ent[0] = .none;
        const dst_hp = g.w.get(dst, .health) orelse return;
        const idx = c.rankIdx(h.rank[1], 5);
        const pct = [5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 };
        const min_dmg = [5]f32{ 50, 65, 80, 95, 110 };
        const dmg = @max(min_dmg[idx], dst_hp.max * pct[idx]);
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = dmg,
            .dtype = .true_damage,
            .flags = .{ .proc = true },
            .style = .buff_haste,
        });
        const tp = c.posOf(g, dst);
        g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(c.posOf(g, src), tp).angle(), .radius = 120, .a = &def.abilities[1], .src = src } });
    } else {
        syncSilverBoltsBuff(g, src, dst, d.u[1]);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc) return;

    if (flags.ability) {
        const d = c.dyn(h);
        const origin = if (d.pt[0].len() > 1.0) d.pt[0] else c.posOf(g, src);
        const tp = c.posOf(g, dst);
        const dir = c.dirTo(origin, tp);

        var wall_dist: ?f32 = null;
        var dist: f32 = 25.0;
        while (dist <= condemn_knockback) : (dist += 25.0) {
            if (!g.nav.walkable(tp.add(dir.mul(dist)))) {
                wall_dist = dist;
                break;
            }
        }

        if (g.w.get(dst, .health).?.hp > 0) {
            const push_dist: f32 = if (wall_dist) |wd| @max(35.0, wd - 25.0) else condemn_knockback;
            c.effect.displaceUnit(g, dst, origin, push_dist);
            if (wall_dist != null) {
                const e_rank: u8 = @max(@as(u8, 1), d.u[4]);
                const st = g.w.get(src, .stats).?.*;
                const extra = 75.0 + 52.5 * @as(f32, @floatFromInt(e_rank -| 1)) + 0.75 * bonusAd(st, h.level);
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = extra,
                    .dtype = .physical,
                    .flags = .{ .ability = true, .proc = true },
                    .style = .bolt_phys,
                });
                _ = c.effect.applyCc(g, src, dst, .stun, condemn_stun_dur, 0);
                g.emit(.{ .area = .{ .p = tp.add(dir.mul(push_dist)), .dir = dir.angle(), .radius = 120, .a = &def.abilities[2], .src = src } });
            }
        }
        applySilverBolts(g, src, dst, h, tu);
    } else if (flags.basic) {
        applySilverBolts(g, src, dst, h, tu);
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    const h = g.w.get(killer, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[0] <= 0) return;
    const r_rank: u8 = @max(@as(u8, 1), d.u[2]);
    const cap: f32 = 8.0 + 2.0 * @as(f32, @floatFromInt(r_rank -| 1));
    d.f[0] = @min(cap, d.f[0] + 4.0);
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= st.range + 220.0) {
            const away = p.add(c.dirTo(tp, p).mul(tumble_range));
            const tgt = if (dist < 260.0) away else tp;
            g.command(e, .{ .cast = .{ .slot = 0, .at = tgt } });
            return true;
        },
        2 => if (dist <= condemn_range) {
            const dir = c.dirTo(p, tp);
            var near_wall = false;
            var d_step: f32 = 50.0;
            while (d_step <= condemn_knockback) : (d_step += 50.0) {
                if (!g.nav.walkable(tp.add(dir.mul(d_step)))) {
                    near_wall = true;
                    break;
                }
            }
            if (near_wall or dist < 240.0 or ehp.hp < ehp.max * 0.25) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
        },
        3 => if (c.dynConst(h).f[0] <= 0 and dist <= st.range + 200.0 and (ehp.hp < ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "vayne passive night hunter grants ms toward enemy hero and triples in R" {
    const g = try c.testDuel(.vayne);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7000, .y = 7000 });

    g.command(p, .{ .move = .{ .x = 5800, .y = 7000 } });
    c.runSim(g, 0.2);
    const ms_away = g.w.get(p, .stats).?.ms;

    g.command(p, .{ .move = .{ .x = 7000, .y = 7000 } });
    c.runSim(g, 0.2);
    const ms_toward = g.w.get(p, .stats).?.ms;
    try c.std.testing.expect(ms_toward > ms_away + 35.0);

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.15);
    const ms_r = g.w.get(p, .stats).?.ms;
    try c.std.testing.expect(ms_r > ms_toward + 70.0);
}

test "vayne Q tumbles, empowers attack, and grants stealth during R" {
    const g = try c.testDuel(.vayne);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7100, .y = 7000 });
    g.tick();

    const p0 = c.posOf(g, p);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.35);
    const p1 = c.posOf(g, p);
    try c.std.testing.expect(p1.dist(p0) > 250.0);
    try c.std.testing.expect(c.kits.empoweredAttack(g, p));

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try c.std.testing.expect(!c.kits.empoweredAttack(g, p));

    g.command(p, .{ .stop = {} });
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 1.2);
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);
    try c.std.testing.expectEqual(comp.Stealth.invisible, g.w.get(p, .unit).?.stealth);
}

test "vayne W silver bolts triggers true damage on 3rd hit" {
    const g = try c.testDuel(.vayne);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    g.w.get(foe, .buffs).?.add(.{ .kind = .stats, .stats = .{ .armor = 500 }, .time = 10.0 });

    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.6);
    const foe_hp = g.w.get(foe, .health).?;
    // 3rd hit silver bolts deals at least 10% max HP true damage at rank 5.
    try c.std.testing.expect(foe_hp.hp < foe_hp.max * 0.90);
}

test "vayne E condemns target back and stuns on terrain collision" {
    const g = try c.testDuel(.vayne);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    // Open space knockback.
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    const foe_start = c.posOf(g, foe);
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_start } });
    c.runSim(g, 0.9);
    try c.std.testing.expect(c.posOf(g, foe).dist(foe_start) > 350.0);

    // Terrain wall pin test using a spawned terrain wall behind foe.
    g.w.get(p, .hero).?.cd[2] = 0;
    g.w.get(p, .hero).?.mp = 500;
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    _ = g.fields.spawnTerrainWall(g, p, 0, .{ .x = 6900, .y = 7000 }, 80, 10.0);
    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.5);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before - 200.0);
}

test "vayne R extends duration on champion takedown" {
    const g = try c.testDuel(.vayne);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 3.0);
    const rem_before = c.dynConst(g.w.get(p, .hero).?).f[0];

    g.w.get(foe, .health).?.hp = 5;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.6);
    const rem_after = c.dynConst(g.w.get(p, .hero).?).f[0];
    try c.std.testing.expect(rem_after > rem_before + 2.0);
}

test "vayne VFX state syncs W silver bolts mark buff and Q/R attack variants" {
    const g = try c.testDuel(.vayne);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const h = g.w.get(p, .hero).?;
    const tu = g.w.get(foe, .unit).?;
    try c.std.testing.expectEqual(@as(u8, 0), castVariant(h, 0));
    try c.std.testing.expectEqual(@as(u8, 1), modifyBasicAttack(g, p, h, foe).vfx_slot);

    // W 1 -> 2 -> 3 syncs and clears mark buff
    applySilverBolts(g, p, foe, h, tu);
    const b1 = for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p)) break bx.value;
    } else 0;
    try c.std.testing.expectApproxEqAbs(@as(f32, 1.0), b1, 0.01);

    applySilverBolts(g, p, foe, h, tu);
    const b2 = for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p)) break bx.value;
    } else 0;
    try c.std.testing.expectApproxEqAbs(@as(f32, 2.0), b2, 0.01);

    applySilverBolts(g, p, foe, h, tu);
    const cleared = for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p)) break false;
    } else true;
    try c.std.testing.expect(cleared);

    // R+Q castVariant & empowered basic attack variant
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.1);
    try c.std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[5]);
    try c.std.testing.expectEqual(@as(u8, 1), castVariant(h, 0));
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.1);
    try c.std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[5]);
    const mod_rq = modifyBasicAttack(g, p, h, foe);
    try c.std.testing.expectEqual(@as(u8, 0), mod_rq.vfx_slot);
    try c.std.testing.expectEqual(@as(u8, 1), mod_rq.vfx_variant);
}
