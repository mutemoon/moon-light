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
const axe_pickup_dur: f32 = 1.8;
const axe_pickup_tag: u8 = 71;
const axe_catch_dist: f32 = axe_pickup_radius + 55.0;
const blood_rush_ms_dur: f32 = 1.5;
const blood_rush_as_dur: f32 = 3.0;
const stand_aside_range: f32 = 1100;
const stand_aside_half_w: f32 = 130;
const stand_aside_push: f32 = 180;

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
    return .{ .bonus = bonus_dmg, .hit_style = .arc_slash };
}

fn spawnAxePickup(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    const m = g.w.get(e, .mover);
    const raw_drop = if (m != null and m.?.moving) blk: {
        const dir = c.dirTo(pos, m.?.goal);
        break :blk pos.add(dir.mul(140.0));
    } else blk: {
        const angle = g.prng.random().float(f32) * std.math.pi * 2.0;
        break :blk pos.add(Vec2.fromAngle(angle).mul(35.0));
    };
    const drop_pos = g.nav.snap(raw_drop);

    const slot_idx = g.fields.spawnPickup(e, u.team, drop_pos, axe_pickup_radius, axe_pickup_dur, 0, 1, 1.0, axe_pickup_tag) orelse return;
    const track_i: usize = if (h.kit.dyn.u[4] == 0) 0 else if (h.kit.dyn.u[5] == 0) 1 else blk: {
        const next = h.kit.dyn.u[6] & 1;
        h.kit.dyn.u[6] ^= 1;
        break :blk next;
    };
    h.kit.dyn.u[4 + track_i] = @intCast(slot_idx + 1);
    h.kit.dyn.pt[track_i] = drop_pos;
    h.kit.dyn.f[2 + track_i] = axe_pickup_dur;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.basic and !flags.proc and h.kit.dyn.u[1] > 0) {
        h.kit.dyn.u[1] -= 1;
        spawnAxePickup(g, src, h);
        return;
    }

    if (flags.ability and !flags.proc and tu.kind == .hero and h.kit.dyn.f[4] > 0 and h.kit.dyn.perm_u > 0) {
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

pub fn onDeath(h: *comp.Hero) void {
    h.kit.dyn.perm_u /= 2;
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[1] = 0;
    h.kit.dyn.f[0] = 0;
    h.kit.dyn.f[1] = 0;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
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

    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        if (h.kit.dyn.ent[0].isNone() or g.w.get(h.kit.dyn.ent[0], .proj) == null) {
            h.kit.dyn.ent[0] = .none;
            h.kit.dyn.f[4] = 0;
        }
    }

    const pos = c.posOf(g, e);
    const alive = g.aliveUnit(e) != null;
    for (0..2) |i| {
        const slot_plus1 = h.kit.dyn.u[4 + i];
        if (slot_plus1 == 0) continue;
        const idx: usize = slot_plus1 - 1;
        const fld = &g.fields.list[idx];
        if (fld.kind == .pickup and fld.owner.eql(e) and fld.tag == axe_pickup_tag) {
            h.kit.dyn.f[2 + i] = fld.left;
        } else {
            if (alive and h.kit.dyn.f[2 + i] > c.dt * 1.5 and pos.dist(h.kit.dyn.pt[i]) <= axe_catch_dist) {
                h.kit.dyn.u[0] = @min(axe_max_held, h.kit.dyn.u[0] + 1);
                h.kit.dyn.f[0] = axe_hold_dur;
                h.kit.dyn.perm_u +|= 1;
                h.cd[1] = 0;
            }
            h.kit.dyn.u[4 + i] = 0;
            h.kit.dyn.f[2 + i] = 0;
            h.kit.dyn.pt[i] = .{};
        }
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = e;
    _ = cursor;
    if (slot != 3 or h.kit.dyn.ent[0].isNone()) return false;
    const p = g.w.get(h.kit.dyn.ent[0], .proj) orelse return false;
    if (p.mode != .boomerang_out) return false;
    p.mode = .boomerang_back;
    p.pierce = true;
    p.nhits = 0;
    p.hits = @splat(.none);
    p.dmg = if (p.return_dmg > 0) p.return_dmg else p.dmg;
    p.dtype = p.return_dtype;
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
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 90, .a = ctx.spell.def, .src = e } });
        },
        1 => {
            const b = g.w.get(e, .buffs) orelse return;
            const ms_bonus = 0.50 + 0.05 * rk;
            const as_bonus = 0.20 + 0.05 * rk;
            b.add(.{ .kind = .ms, .value = ms_bonus, .time = blood_rush_ms_dur, .dur = blood_rush_ms_dur });
            applyBloodRushStats(b, e, as_bonus);
            h.kit.dyn.f[1] = blood_rush_ms_dur;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 120, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const perp = Vec2.init(-dir.y, dir.x);
            const e_dmg = 75.0 + 35.0 * rk + 0.50 * b_ad;
            const slow_amt = 0.20 + 0.05 * rk;
            const targets = c.effect.queryRect(g, e, team, pos, dir.angle(), stand_aside_range, stand_aside_half_w, .{});
            g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = stand_aside_range, .a = ctx.spell.def, .src = e } });
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = e_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
                const dp = c.posOf(g, dst);
                const along = dp.sub(pos).dot(dir);
                const on_line = pos.add(dir.mul(along));
                const push_origin = if (dp.dist(on_line) < 5.0) on_line.sub(perp.mul(10.0)) else on_line;
                c.effect.displaceUnit(g, dst, push_origin, stand_aside_push);
                _ = c.effect.applyCc(g, e, dst, .slow, 2.0, slow_amt);
            }
        },
        3 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const ad_ratio = 1.10 + 0.20 * rk;
            const r_dmg = 200.0 + 100.0 * rk + ad_ratio * b_ad;
            const travel_range = std.math.clamp(ctx.cursor.dist(pos) + 800.0, 2200.0, 14000.0);
            const proj = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = team,
                .start = pos.add(dir.mul(rad)),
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
            });
            h.kit.dyn.ent[0] = proj;
            h.kit.dyn.f[4] = 15.0;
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

    // Q empowers attack, W put on CD, catching dropped axe resets W CD and grants Adoration
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    try std.testing.expect(empoweredAttack(ph));
    try std.testing.expect(ph.cd[1] > 0);

    g.command(g.player, .{ .attack = enemy });
    c.runSim(g, 0.8);
    try std.testing.expect(ph.kit.dyn.perm_u >= 1);
    try std.testing.expectEqual(@as(f32, 0), ph.cd[1]);

    // E knocks aside and slows
    const ep0 = c.posOf(g, enemy);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = ep0 } });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

    // R boomerang execute + Adoration gold cash-in
    ph.kit.dyn.perm_u = 100;
    const gold0 = ph.gold;
    g.w.get(enemy, .health).?.hp = 80;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
    c.runSim(g, 1.0);
    try std.testing.expect(!g.w.get(enemy, .unit).?.alive);
    try std.testing.expectEqual(@as(u16, 0), ph.kit.dyn.perm_u);
    try std.testing.expect(ph.gold > gold0 + 200);
}
