const c = @import("common.zig");
const std = c.std;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const comp = c.comp;
const data = c.data;

const tag_plant: u8 = 1;
const tag_seed: u8 = 10;

const passive_interval: f32 = 10.0;
const plant_ttl: f32 = 6.0;
const seed_ttl: f32 = 30.0;
const max_plants: u8 = 8;

const q_range: f32 = 800;
const q_radius: f32 = 260;
const w_range: f32 = 850;
const e_range: f32 = 1100;
const e_half_w: f32 = 75;
const r_range: f32 = 700;
const r_radius: f32 = 250;

pub const def: data.HeroDef = .{
    .name = "婕拉",
    .title = "荆棘之兴",
    .role = "法师 / 辅助",
    .lore = "复苏的荆棘女王，将种子撒遍战场并以荆棘法术催生噬人花丛与缠绕蔓藤。",
    .passive = .{ "荆棘花园", "周期性在周围生长植物或种子，并在击杀敌人后于死亡位置生成持续 6 秒的植物。" },
    .base = .{
        .hp = 574,
        .mp = 418,
        .hp_regen = 1.1,
        .mp_regen = 2.6,
        .ad = 53,
        .armor = 29,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 340,
        .range = 575,
    },
    .per = .{
        .hp = 93,
        .mp = 25,
        .hp_regen = 0.10,
        .mp_regen = 0.08,
        .ad = 3.2,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.021,
    },
    .projectile_speed = 1700,
    .visual_base = .plume,
    .abilities = .{
        .{
            .name = "致命绽放",
            .desc = "在目标位置引爆荆棘并创造攻击敌人的植物，同时催生范围内的种子。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 7.0,
            .cd_per = 0.5,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 35,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_range,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "生长之种",
            .desc = "在目标位置种下一颗持续 30 秒的种子（上限 3-7 颗，充能基于 Q 等级），可被 Q/E 激活为植物。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 0.5,
            .mana = 20,
            .dtype = .magic,
            .range = w_range,
            .radius = 75,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "缠绕之根",
            .desc = "召唤向前蔓延的蔓藤，造成伤害、禁锢敌人 1-2 秒并击退敌人与植物，同时催生沿途种子。",
            .kind = .special,
            .style = .ult_control,
            .cd = 14,
            .cd_per = 1,
            .mana = 70,
            .dmg = 60,
            .dmg_per = 45,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_range,
            .radius = e_half_w,
            .cc = .root,
            .cc_dur = 1.0,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "荆棘呼啸",
            .desc = "在目标区域召唤巨大荆棘浪潮，造成魔法伤害、击飞 0.5 秒并激怒范围内植物、催生种子。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 130,
            .cd_per = 15,
            .mana = 100,
            .dmg = 180,
            .dmg_per = 85,
            .ap = 0.70,
            .dtype = .magic,
            .range = r_range,
            .radius = r_radius,
            .cc = .knockup,
            .cc_dur = 0.5,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff, .zhonyas },
};

fn readTimer(h: *const comp.Hero) f32 {
    return std.mem.bytesToValue(f32, c.dynConst(h).u[0..4]);
}

fn writeTimer(h: *comp.Hero, v: f32) void {
    @memcpy(c.dyn(h).u[0..4], std.mem.asBytes(&v));
}

fn wRecharge(h: *const comp.Hero, st: data.Stats) f32 {
    const q_lv = @max(@as(u8, 1), h.rank[0]);
    const base = 18.0 - 1.5 * @as(f32, @floatFromInt(q_lv - 1));
    return base * 100.0 / (100.0 + st.haste);
}

fn ensureWCharges(g: *const Game, e: Entity, h: *comp.Hero) void {
    if (h.rank[1] == 0) return;
    const st = if (g.w.get(e, .stats)) |s| s.* else data.Stats{};
    const rech = wRecharge(h, st);
    if (h.spell.charges[1].max <= 1) {
        c.spellbook.initCharges(h, 1, 2, rech, 2);
    } else {
        h.spell.charges[1].recharge = rech;
    }
}

fn maxSeeds(rank: u8) u8 {
    return std.math.clamp(2 +| rank, 3, 7);
}

fn countSeeds(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_seed) n +|= 1;
    }
    return n;
}

fn trimSeeds(g: *Game, owner: Entity, cap: u8) void {
    while (countSeeds(g, owner) >= cap) {
        var oldest: ?usize = null;
        var min_left: f32 = std.math.floatMax(f32);
        for (g.fields.list, 0..) |f, i| {
            if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_seed) {
                if (f.left < min_left) {
                    min_left = f.left;
                    oldest = i;
                }
            }
        }
        if (oldest) |idx| g.fields.list[idx] = .{} else break;
    }
}

fn spawnSeed(g: *Game, owner: Entity, h: *const comp.Hero, at: Vec2) void {
    const cap = maxSeeds(h.rank[1]);
    trimSeeds(g, owner, cap);
    const p = c.kits.clampPos(g, owner, g.nav.snap(at));
    if (g.fields.spawnGroundZone(owner, c.teamOf(g, owner), p, 75, seed_ttl, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = tag_seed;
    }
}

fn spawnPlant(g: *Game, owner: Entity, h: *const comp.Hero, at: Vec2, melee: bool) void {
    const st = if (g.w.get(owner, .stats)) |s| s.* else data.Stats{};
    const lv = @as(f32, @floatFromInt(h.level));
    const dmg = 20 + 4 * lv + 0.15 * st.ap;
    const hp = 200 + 20 * lv;
    const p = c.kits.clampPos(g, owner, g.nav.snap(at));
    _ = c.summon.spawn(g, .{
        .owner = owner,
        .team = c.teamOf(g, owner),
        .kind = .turret,
        .p = p,
        .hp = hp,
        .ad = dmg,
        .armor = 20,
        .mr = 20,
        .ms = 0,
        .range = if (melee) 425 else 575,
        .attack_speed = 0.85,
        .proj_speed = if (melee) 0 else 1300,
        .radius = 35,
        .ttl = plant_ttl,
        .tag = tag_plant,
    });
    c.summon.killOldest(g, owner, tag_plant, max_plants);
}

fn bloomSeedsInCircle(g: *Game, owner: Entity, h: *const comp.Hero, center: Vec2, radius: f32, melee: bool) u8 {
    var count: u8 = 0;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_seed) {
            if (f.p.dist(center) <= radius) {
                const sp = f.p;
                f.* = .{};
                spawnPlant(g, owner, h, sp, melee);
                count +|= 1;
            }
        }
    }
    return count;
}

fn pointInRect(pt: Vec2, origin: Vec2, dir: Vec2, length: f32, half_width: f32) bool {
    const perp = Vec2.init(-dir.y, dir.x);
    const rel = pt.sub(origin);
    const along = rel.dot(dir);
    return along >= -25 and along <= length + 25 and @abs(rel.dot(perp)) <= half_width + 25;
}

fn enragePlantsInCircle(g: *Game, owner: Entity, center: Vec2, radius: f32) void {
    var q = g.w.query(&.{ .summon, .unit, .pos });
    while (q.next()) |r| {
        const s = r.get(.summon);
        const u = r.get(.unit);
        if (!u.alive or !s.owner.eql(owner) or s.tag != tag_plant) continue;
        if (r.get(.pos).p.dist(center) <= radius) {
            s.ttl = @max(s.ttl, 4.0);
            if (g.w.get(r.e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .time = 4.0, .stats = .{ .as_pct = 0.50 } });
            }
        }
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.is_override) return c.spellbook.effectiveManaCost(sp);
    return switch (slot) {
        0 => 40 + 5 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        2 => 70 + 5 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        else => c.spellbook.effectiveManaCost(sp),
    };
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (slot == 1) {
        const ch = h.spell.charges[1];
        return ch.max <= 1 or ch.charges > 0;
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const dir = c.dirTo(p, ctx.cursor);

    switch (ctx.spell.origin_slot) {
        0 => {
            const dist = @min(q_range, p.dist(ctx.cursor));
            const at = c.kits.clampPos(g, e, p.add(dir.mul(dist)));
            _ = c.circleHit(g, e, at, q_radius, ctx.spell.def, ctx.dmg, .none, 0, 0, .{});
            g.fx(at, .{ .kind = .ring, .dur = 0.4, .radius = q_radius, .color = ctx.spell.def.color });
            const bloomed = bloomSeedsInCircle(g, e, h, at, q_radius + 20, false);
            if (bloomed == 0) spawnPlant(g, e, h, at, false);
        },
        1 => {
            ensureWCharges(g, e, h);
            const dist = @min(w_range, p.dist(ctx.cursor));
            const at = p.add(dir.mul(dist));
            spawnSeed(g, e, h, at);
            g.fx(at, .{ .kind = .burst, .dur = 0.3, .radius = 65, .color = ctx.spell.def.color });
        },
        2 => {
            const angle = dir.angle();
            const root_dur = 0.75 + 0.25 * @as(f32, @floatFromInt(@max(@as(u8, 1), ctx.spell.rank)));
            const targets = c.effect.queryRect(g, e, c.teamOf(g, e), p, angle, e_range, e_half_w, .{});
            _ = c.strikeList(g, e, targets, ctx.spell.def, ctx.dmg, .root, root_dur, 0);
            for (targets.slice()) |dst| {
                c.kits.displace(g, dst, p, 60);
            }
            // Knock back plants along E path and bloom seeds along the line.
            var pq = g.w.query(&.{ .summon, .unit, .pos });
            while (pq.next()) |r| {
                const s = r.get(.summon);
                if (!r.get(.unit).alive or !s.owner.eql(e) or s.tag != tag_plant) continue;
                const pos = r.get(.pos);
                if (pointInRect(pos.p, p, dir, e_range, e_half_w)) {
                    const pushed = c.kits.clampPos(g, r.e, g.nav.snap(pos.p.add(dir.mul(65))));
                    pos.p = pushed;
                    pos.prev = pushed;
                }
            }
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.tag == tag_seed) {
                    if (pointInRect(f.p, p, dir, e_range, e_half_w)) {
                        const sp = f.p;
                        f.* = .{};
                        spawnPlant(g, e, h, sp, true);
                    }
                }
            }
            g.fx(p, .{ .kind = .beam, .dur = 0.35, .radius = e_range, .width = e_half_w * 2, .dir = angle, .to = p.add(dir.mul(e_range)), .color = ctx.spell.def.color });
        },
        3 => {
            const dist = @min(r_range, p.dist(ctx.cursor));
            const at = c.kits.clampPos(g, e, p.add(dir.mul(dist)));
            _ = c.circleHit(g, e, at, r_radius, ctx.spell.def, ctx.dmg, .knockup, 0.5, 0, .{});
            _ = bloomSeedsInCircle(g, e, h, at, r_radius, false);
            enragePlantsInCircle(g, e, at, r_radius);
            g.fx(at, .{ .kind = .ring, .dur = 0.55, .radius = r_radius, .color = ctx.spell.def.color });
        },
        else => {},
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = victim_kind;
    spawnPlant(g, killer, kh, c.posOf(g, victim), false);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    if (g.aliveUnit(e) == null) return;
    ensureWCharges(g, e, h);

    var t = readTimer(h) + c.dt;
    if (t >= passive_interval) {
        t -= passive_interval;
        const p = c.posOf(g, e);
        const foe = c.nearestEnemy(g, e, p, 750);
        if (!foe.isNone()) {
            const dir = c.dirTo(p, c.posOf(g, foe));
            spawnPlant(g, e, h, p.add(dir.mul(160)), false);
        } else {
            const fdir = Vec2.fromAngle(if (g.w.get(e, .pos)) |pos| pos.face else 0);
            spawnSeed(g, e, h, p.add(fdir.mul(160)));
        }
    }
    writeTimer(h, t);
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "zyra q damages enemy and creates attacking plant" {
    const g = try c.testDuel(.zyra);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(c.summon.countOwned(g, g.player, tag_plant) >= 1);

    // Plant continues attacking the enemy.
    const hp_mid = g.w.get(foe, .health).?.hp;
    c.runSim(g, 2.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_mid);
}

test "zyra w plants seeds that q blooms into plants" {
    const g = try c.testDuel(.zyra);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    g.tick();

    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.6);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6780, .y = 7040 } } });
    c.runSim(g, 0.3);
    try std.testing.expectEqual(@as(u8, 2), countSeeds(g, g.player));

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6765, .y = 7020 } } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 0), countSeeds(g, g.player));
    try std.testing.expectEqual(@as(u8, 2), c.summon.countOwned(g, g.player, tag_plant));
}

test "zyra e roots and knocks back enemy and r knocks up" {
    const g = try c.testDuel(.zyra);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const start_x = c.posOf(g, foe).x;
    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(c.posOf(g, foe).x > start_x);

    c.runSim(g, 0.3);
    const hp_pre_r = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "zyra passive spawns plant on enemy kill" {
    const g = try c.testDuel(.zyra);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    g.w.get(foe, .health).?.hp = 50;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(c.summon.countOwned(g, g.player, tag_plant) >= 1);
}
