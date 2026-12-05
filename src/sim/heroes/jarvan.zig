//! Jarvan IV (嘉文四世) — Exemplar of Demacia: Martial Cadence, Q armor shred, EQ knockup, W shield/slow, E flag AS aura, R Cataclysm ring + recast.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const flag_tag: u8 = 1;
const q_range: f32 = 785.0;
const q_half_width: f32 = 90.0;
const eq_hit_radius: f32 = 180.0;
const w_radius: f32 = 600.0;
const e_range: f32 = 860.0;
const e_dmg_radius: f32 = 200.0;
const e_aura_radius: f32 = 1000.0;
const e_flag_dur: f32 = 8.0;
const r_range: f32 = 650.0;
const r_radius: f32 = 350.0;
const r_ring_radius: f32 = 330.0;
const r_wall_radius: f32 = 48.0;
const r_wall_dur: f32 = 3.5;
const r_leap_dur: f32 = 0.35;
const r_recast_lock: f32 = 0.75;

pub const def: c.data.HeroDef = .{
    .name = "嘉文四世",
    .title = "德玛西亚皇子",
    .role = "战士 · 坦克",
    .lore = "德玛西亚王室的枪盾统帅，插旗突进挑飞敌阵，并以天崩地裂将猎物困死于环形岩壁之中。",
    .passive = .{ "战争律动", "普攻对目标造成当前生命值 8% 的额外物理伤害（最低 20，对非英雄上限 400），同一目标每 6/5/4/3 秒只能触发一次。" },
    .base = .{
        .hp = 640,
        .mp = 300,
        .hp_regen = 8.0,
        .mp_regen = 6.5,
        .ad = 64,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.658,
        .ms = 340,
        .range = 175,
    },
    .per = .{
        .hp = 104,
        .mp = 55,
        .hp_regen = 0.7,
        .mp_regen = 0.45,
        .ad = 3.0,
        .armor = 4.8,
        .mr = 2.05,
        .as_pct = 0.025,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .abilities = .{
        .{
            .name = "龙之打击",
            .desc = "向前伸出长矛造成物理伤害并削减命中敌人 10–26% 护甲 3 秒；若命中德玛西亚旗帜则突进至旗帜并击飞沿途敌人 0.75 秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 10,
            .cd_per = 1,
            .mana = 45,
            .dmg = 90,
            .dmg_per = 40,
            .dtype = .physical,
            .range = 785,
            .radius = 90,
            .windup = 0,
            .recover = 0.12,
        },
        .{
            .name = "黄金圣盾",
            .desc = "减速周围 600 范围敌人 15–35% 持续 2 秒，自身获得 4 秒护盾并按命中敌方英雄数额外增加最大生命值护盾。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 9,
            .mana = 30,
            .dtype = .physical,
            .range = 600,
            .radius = 600,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "德玛西亚旗帜",
            .desc = "被动提供 20–30% 攻速；主动投掷旗帜造成魔法伤害，存在 8 秒为周围友方英雄提供攻速光环并可配合 Q 突进。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .cd_per = 0.5,
            .mana = 55,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .range = 860,
            .radius = 200,
            .windup = 0,
            .recover = 0.05,
        },
        .{
            .name = "毁灭之刃",
            .desc = "以位移免疫状态在 0.35 秒内跃向目标造成 200/325/450 (+180% 额外 AD) 物理伤害并筑起 3.5 秒环形障碍；0.75 秒后可再次施放摧毁障碍。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 15,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 125,
            .dtype = .physical,
            .range = 650,
            .radius = 350,
            .windup = 0,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .eclipse, .steelcaps, .black_cleaver, .sundered_sky, .steraks_gage, .deaths_dance },
};

fn baseAd(h: *const c.comp.Hero) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
}

fn martialCd(level: u8) f32 {
    if (level >= 16) return 3.0;
    if (level >= 11) return 4.0;
    if (level >= 6) return 5.0;
    return 6.0;
}

fn martialTargetReady(h: *const c.comp.Hero, target: Entity) bool {
    const d = c.dynConst(h);
    for (0..3) |i| {
        if (!d.ent[1 + i].isNone() and d.ent[1 + i].eql(target) and d.f[i] > 0) return false;
    }
    return true;
}

fn markMartialTarget(h: *c.comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    const cd = martialCd(h.level);
    var slot: usize = 0;
    var min_t: f32 = std.math.floatMax(f32);
    for (0..3) |i| {
        if (d.ent[1 + i].eql(target) or d.ent[1 + i].isNone() or d.f[i] <= 0) {
            slot = i;
            break;
        }
        if (d.f[i] < min_t) {
            min_t = d.f[i];
            slot = i;
        }
    }
    d.ent[1 + slot] = target;
    d.f[slot] = cd;
}

fn eAttackSpeed(rank: u8) f32 {
    if (rank == 0) return 0;
    return 0.20 + 0.025 * @as(f32, @floatFromInt(rank - 1));
}

fn applyArmorShred(g: *Game, src: Entity, dst: Entity, pct: f32) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const st = g.w.get(dst, .stats) orelse return;
    var prev_shred: f32 = 0;
    var existing: ?*c.comp.Buff = null;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
            prev_shred = -x.stats.armor;
            existing = x;
            break;
        }
    }
    const base_armor = @max(0.0, st.armor + prev_shred);
    const new_shred = base_armor * pct;
    if (existing) |x| {
        x.stats.armor = -new_shred;
        x.time = 3.0;
    } else {
        b.add(.{ .kind = .stats, .stats = .{ .armor = -new_shred }, .time = 3.0, .src = src });
    }
}

fn applyFlagAura(g: *Game, flag: Entity, flag_pos: Vec2, team: u8, as_bonus: f32) void {
    if (as_bonus <= 0) return;
    for (g.heroes[team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        if (c.posOf(g, ally).dist(flag_pos) > e_aura_radius) continue;
        const b = g.w.get(ally, .buffs) orelse continue;
        var found = false;
        for (&b.list) |*x| {
            if (x.kind == .stats and x.src.eql(flag)) {
                x.stats.as_pct = as_bonus;
                x.time = 0.25;
                found = true;
                break;
            }
        }
        if (!found) {
            b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 0.25, .src = flag });
        }
    }
}

fn clearCataclysmWalls(g: *Game, owner: Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind == .terrain_wall and f.owner.eql(owner)) {
            if (f.nav_added) g.nav.circle(f.p, f.radius, false);
            f.* = .{};
        }
    }
}

fn cataclysmImpact(g: *Game, e: Entity, h: *c.comp.Hero, st: c.data.Stats) void {
    const u = g.w.get(e, .unit) orelse return;
    const center = c.posOf(g, e);
    const rank = @max(@as(u8, 1), h.rank[3]);
    const bonus_ad = @max(0.0, st.ad - baseAd(h));
    const dmg = 200.0 + 125.0 * @as(f32, @floatFromInt(rank - 1)) + 1.80 * bonus_ad;
    const hits = c.effect.queryCircle(g, e, u.team, center, r_radius, .{});
    for (hits.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
        const dp = c.posOf(g, dst);
        if (dp.dist(center) > 220.0) {
            c.kits.displace(g, dst, center, 140.0);
        } else {
            c.kits.displace(g, dst, center, -80.0);
        }
    }

    clearCataclysmWalls(g, e);
    const segments: usize = 12;
    for (0..segments) |i| {
        const ang = @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, @floatFromInt(segments)));
        const wp = center.add(Vec2.fromAngle(ang).mul(r_ring_radius));
        _ = g.fields.spawnTerrainWall(g, e, u.team, wp, r_wall_radius, r_wall_dur);
    }

    const d = c.dyn(h);
    d.recast.arm(h.cd_max[3], r_wall_dur, 2);
    d.f[5] = r_recast_lock;
    g.fx(center, .{ .kind = .ring, .dur = r_wall_dur, .radius = r_ring_radius, .color = c.data.hero(h.kind).color });
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    const extra: f32 = if (sp.origin_slot == 0)
        5.0 * @as(f32, @floatFromInt(sp.rank -| 1))
    else
        0;
    return sp.def.mana + extra;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.as_pct += eAttackSpeed(h.rank[2]);
}

pub fn canCastDuringDash(h: *const c.comp.Hero, slot: u8) bool {
    _ = h;
    _ = slot;
    return true;
}

pub fn empoweredAttack(g: *const Game, e: Entity, h: *const c.comp.Hero) bool {
    const at = g.w.get(e, .attack) orelse return false;
    if (at.target.isNone()) return false;
    return martialTargetReady(h, at.target);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = e;
    if (!martialTargetReady(h, target)) return .{};
    const thp = g.w.get(target, .health) orelse return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    var extra = @max(20.0, thp.hp * 0.08);
    if (tu.kind != .hero) extra = @min(400.0, extra);
    return .{ .extra_phys = extra, .hit_style = .sunder };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (martialTargetReady(h, target)) {
        markMartialTarget(h, target);
    }
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot == 3 and c.dynConst(h).recast.active() and c.dynConst(h).f[5] <= 0) {
        clearCataclysmWalls(g, e);
        c.dyn(h).recast.reset();
        return true;
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.aliveUnit(e) orelse return;

    for (0..3) |i| {
        d.f[i] = @max(0.0, d.f[i] - c.dt);
        if (d.f[i] <= 0) d.ent[1 + i] = .none;
    }
    d.f[4] = @max(0.0, d.f[4] - c.dt);
    d.f[5] = @max(0.0, d.f[5] - c.dt);

    if (d.recast.active()) {
        d.recast.timer -= c.dt;
        if (d.recast.timer <= 0) d.recast.reset();
    }

    // R leap landing trigger.
    if (d.f[3] > 0) {
        d.f[3] -= c.dt;
        const m_done = if (g.w.get(e, .mover)) |m| m.dash_t <= 0 else true;
        if (d.f[3] <= 0 or m_done) {
            d.f[3] = 0;
            if (g.w.get(e, .stats)) |st| cataclysmImpact(g, e, h, st.*);
        }
    }

    // E Demacian Standard aura refresh.
    if (!d.ent[0].isNone()) {
        if (g.aliveUnit(d.ent[0]) != null) {
            d.f[6] -= c.dt;
            if (d.f[6] <= 0) {
                d.f[6] = 0.15;
                applyFlagAura(g, d.ent[0], c.posOf(g, d.ent[0]), u.team, eAttackSpeed(h.rank[2]));
            }
        } else {
            d.ent[0] = .none;
        }
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q: Dragon Strike (+ EQ dash knockup)
            const dir = c.dirTo(pos, ctx.cursor);
            const angle = dir.angle();
            const end_p = pos.add(dir.mul(q_range));
            const bonus_ad = @max(0.0, ctx.stats.ad - baseAd(h));
            const dmg = 90.0 + 40.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 1.45 * bonus_ad;
            const shred_pct = 0.10 + 0.04 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));

            const q_hits = c.effect.queryRect(g, e, u.team, pos, angle, q_range, q_half_width, .{});
            for (q_hits.slice()) |dst| {
                g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
                applyArmorShred(g, e, dst, shred_pct);
            }

            // Check EQ combo against active Demacian Standard.
            const flag = d.ent[0];
            if (!flag.isNone() and g.aliveUnit(flag) != null) {
                const fp = c.posOf(g, flag);
                if (Vec2.segDist(fp, pos, end_p) <= eq_hit_radius) {
                    const dash_dist = pos.dist(fp);
                    _ = c.effect.dashUnit(g, e, .{ .cursor = fp, .range = q_range + 200.0, .speed = 1800.0, .wall_mode = .cross_if_landable });
                    const path_hits = c.effect.queryRect(g, e, u.team, pos, c.dirTo(pos, fp).angle(), dash_dist + 120.0, eq_hit_radius, .{});
                    for (path_hits.slice()) |dst| {
                        _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
                    }
                    const end_hits = c.effect.queryCircle(g, e, u.team, fp, eq_hit_radius, .{});
                    for (end_hits.slice()) |dst| {
                        _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
                    }
                }
            }

            g.fx(pos, .{
                .kind = .arrow,
                .dur = 0.25,
                .radius = q_range,
                .color = ctx.spell.def.color,
                .dir = angle,
                .width = q_half_width,
                .to = end_p,
            });
        },
        1 => {
            // W: Golden Aegis
            const slow_amt = 0.15 + 0.05 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            _ = c.circleHit(g, e, pos, w_radius, ctx.spell.def, 0, .slow, 2.0, slow_amt, .{});
            const hero_hits = c.effect.queryCircle(g, e, u.team, pos, w_radius, .{ .heroes_only = true });
            const bonus_ad = @max(0.0, ctx.stats.ad - baseAd(h));
            const base_sh = 60.0 + 20.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.70 * bonus_ad;
            const bonus_hp_sh = @as(f32, @floatFromInt(hero_hits.len)) * 0.01 * ctx.stats.hp;
            c.effect.shieldUnit(g, e, base_sh + bonus_hp_sh, 4.0);
            g.fx(pos, .{ .kind = .ring, .dur = 0.35, .radius = w_radius, .color = ctx.spell.def.color });
        },
        2 => {
            // E: Demacian Standard
            const to = ctx.cursor.sub(pos);
            const drop_p = g.nav.snap(pos.add(to.norm().mul(@min(to.len(), e_range))));
            const dmg = 80.0 + 40.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.80 * ctx.stats.ap;
            _ = c.circleHit(g, e, drop_p, e_dmg_radius, ctx.spell.def, dmg, .none, 0, 0, .{});

            c.summon.killOldest(g, e, flag_tag, 0);
            const flag = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .soldier,
                .p = drop_p,
                .hp = 9999,
                .ms = 0,
                .range = 0,
                .radius = 28,
                .ttl = e_flag_dur,
                .leash = 0,
                .untargetable = true,
                .tag = flag_tag,
            });
            d.ent[0] = flag;
            d.f[6] = 0.15;
            applyFlagAura(g, flag, drop_p, u.team, eAttackSpeed(h.rank[2]));
            g.fx(drop_p, .{ .kind = .burst, .dur = 0.35, .radius = e_dmg_radius, .color = ctx.spell.def.color });
        },
        3 => {
            // R: Cataclysm
            const to = ctx.cursor.sub(pos);
            const clamped_cursor = pos.add(to.norm().mul(@min(to.len(), r_range)));
            const lock_hero = c.nearestHero(g, e, clamped_cursor, 220.0);
            const landing = if (!lock_hero.isNone() and c.posOf(g, lock_hero).dist(pos) <= r_range + 80.0)
                c.posOf(g, lock_hero)
            else
                clamped_cursor;

            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .unstoppable, .time = r_leap_dur + 0.05 });
            const dist = pos.dist(landing);
            const speed = @max(600.0, dist / r_leap_dur);
            if (c.effect.dashUnit(g, e, .{ .cursor = landing, .range = r_range + 100.0, .speed = speed, .wall_mode = .cross_if_landable })) {
                d.pt[0] = landing;
                d.f[3] = if (g.w.get(e, .mover)) |m| m.dash_t else r_leap_dur;
            } else {
                cataclysmImpact(g, e, h, ctx.stats);
            }
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = st;
    _ = a;
    switch (slot) {
        3 => if (!c.dynConst(h).recast.active() and dist <= r_range and ehp.hp < ehp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        2 => if (dist <= e_range - 40.0) {
            const flag_p = tp.add(c.dirTo(p, tp).mul(60.0));
            g.command(e, .{ .cast = .{ .slot = 2, .at = flag_p } });
            return true;
        },
        0 => if (dist <= q_range) {
            const flag = c.dynConst(h).ent[0];
            const aim_p = if (!flag.isNone() and g.aliveUnit(flag) != null and c.posOf(g, flag).dist(p) <= q_range)
                c.posOf(g, flag)
            else
                tp.add(vel.mul(0.1));
            g.command(e, .{ .cast = .{ .slot = 0, .at = aim_p } });
            return true;
        },
        1 => if (dist <= w_radius * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

fn levelDummy(g: *Game, foe: Entity) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(foe, .health).?.hp = g.w.get(foe, .stats).?.hp;
}

test "jarvan P Martial Cadence deals 8pct current HP bonus damage with per-target CD" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;

    try std.testing.expect(martialTargetReady(ph, foe));
    const mod1 = modifyBasicAttack(g, p, ph, foe);
    try std.testing.expect(mod1.extra_phys > 100.0);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    try std.testing.expect(!martialTargetReady(ph, foe));

    // Cooldown expires after 3s at level 18.
    c.runSim(g, 3.1);
    try std.testing.expect(martialTargetReady(ph, foe));
}

test "jarvan Q deals physical damage and shreds armor" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.25);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 80.0);
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0 * 0.80);
}

test "jarvan W slows enemies and grants scaling shield" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.15);

    try std.testing.expect(g.w.get(p, .health).?.shield > 140.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "jarvan E flag + Q combo dashes and knocks up enemies" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const base_as = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(c.summon.countOwned(g, p, flag_tag) == 1);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct > base_as + 0.15);

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(c.posOf(g, p).x > 6700.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
}

test "jarvan R leaps unstoppable, creates impassable arena walls, and recasts to destroy them" {
    const g = try c.testDuel(.jarvan);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    levelDummy(g, foe);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6800, .y = 7000 } } });
    try std.testing.expect(g.w.get(p, .buffs).?.has(.unstoppable));
    c.runSim(g, 0.50);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 200.0);
    try std.testing.expect(!g.nav.walkable(c.posOf(g, p).add(.{ .x = r_ring_radius, .y = 0 })));
    try std.testing.expect(c.dynConst(ph).recast.active());

    // Wait past 0.75s recast lock, then recast R to destroy the terrain ring.
    c.runSim(g, 0.85);
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.05);
    try std.testing.expect(!c.dynConst(ph).recast.active());
    try std.testing.expect(g.nav.walkable(c.posOf(g, p).add(.{ .x = r_ring_radius, .y = 0 })));
}
