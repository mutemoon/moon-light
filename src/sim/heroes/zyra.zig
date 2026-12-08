const c = @import("common.zig");
const std = c.std;
const style = @import("../../style.zig");
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const comp = c.comp;
const data = c.data;

const tag_plant: u8 = 1;
const tag_lasher: u8 = 2;
const tag_seed: u8 = 10;

const passive_interval: f32 = 10.0;
const plant_ttl: f32 = 6.0;
const seed_ttl: f32 = 30.0;
const max_plants: u8 = 8;

const q_range: f32 = 800;
const q_half_span: f32 = 375;
const q_half_w: f32 = 110;
const q_delay: f32 = 0.625;

const w_range: f32 = 850;
const w_land_speed: f32 = 3400;

const e_range: f32 = 1100;
const e_half_w: f32 = 70;
const e_speed: f32 = 1150;

const r_range: f32 = 700;
const r_radius: f32 = 500;
const r_delay: f32 = 2.0;
const r_knockup_dur: f32 = 1.0;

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
            .desc = "在目标位置布下荆棘花阵，0.625 秒后沿横向矩形引爆并创造攻击敌人的植物，同时催生范围内的种子。",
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
            .radius = q_half_span,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "生长之种",
            .desc = "瞬发在目标位置种下一颗持续 30 秒的种子（上限 3-7 颗，充能基于 Q 等级），可被 Q/E 激活为植物。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 0.5,
            .mana = 20,
            .dtype = .magic,
            .range = w_range,
            .radius = 75,
            .windup = 0.0,
            .recover = 0.0,
        },
        .{
            .name = "缠绕之根",
            .desc = "召唤向前蔓延的蔓藤弹道，造成伤害、禁锢敌人 1-2 秒并击退敌人与植物，同时催生沿途种子。",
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
            .speed = e_speed,
            .cc = .root,
            .cc_dur = 1.0,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "荆棘呼啸",
            .desc = "在目标区域召唤巨大荆棘丛林造成魔法伤害与种子催生，2 秒后蔓藤收束击飞敌人 1 秒并激怒范围内植物。",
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
            .cc_dur = r_knockup_dur,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff, .zhonyas },
};

const e_rank_defs = blk: {
    var arr: [5]data.Ability = undefined;
    for (&arr, 0..) |*a, i| {
        var base = def.abilities[2];
        base.cc = .root;
        base.cc_dur = 1.0 + 0.25 * @as(f32, @floatFromInt(i));
        a.* = base;
    }
    break :blk arr;
};

fn isPlantTag(tag: u8) bool {
    return tag == tag_plant or tag == tag_lasher;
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
        g.fields.list[idx].slot = 1;
    }
}

fn trimPlants(g: *Game, owner: Entity, max_keep: u8) void {
    while (true) {
        var count: u8 = 0;
        var oldest: Entity = .none;
        var min_ttl: f32 = std.math.floatMax(f32);
        var q = g.w.query(&.{ .summon, .unit });
        while (q.next()) |r| {
            const s = r.get(.summon);
            if (!r.get(.unit).alive or !s.owner.eql(owner) or !isPlantTag(s.tag)) continue;
            count +|= 1;
            if (s.ttl < min_ttl) {
                min_ttl = s.ttl;
                oldest = r.e;
            }
        }
        if (count <= max_keep or oldest.isNone()) break;
        if (g.w.get(oldest, .summon)) |s| s.explode_dmg = 0;
        if (g.w.get(oldest, .unit)) |u| u.alive = false;
        g.w.kill(oldest);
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
        .tag = if (melee) tag_lasher else tag_plant,
    });
    trimPlants(g, owner, max_plants);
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

fn bloomSeedsInRect(g: *Game, owner: Entity, h: *const comp.Hero, origin: Vec2, dir: Vec2, length: f32, half_width: f32, melee: bool) u8 {
    var count: u8 = 0;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and f.tag == tag_seed) {
            if (pointInRect(f.p, origin, dir, length, half_width)) {
                const sp = f.p;
                f.* = .{};
                spawnPlant(g, owner, h, sp, melee);
                count +|= 1;
            }
        }
    }
    return count;
}

fn enragePlantsInCircle(g: *Game, owner: Entity, center: Vec2, radius: f32) void {
    var q = g.w.query(&.{ .summon, .unit, .pos });
    while (q.next()) |r| {
        const s = r.get(.summon);
        const u = r.get(.unit);
        if (!u.alive or !s.owner.eql(owner) or !isPlantTag(s.tag)) continue;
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

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    g.fields.clearSlot(g, e, 3);
    h.kit.dyn.f[1] = 0;
    h.kit.dyn.f[3] = 0;
    h.kit.dyn.f[5] = 0;
    h.kit.dyn.ent[0] = .none;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const dir = c.dirTo(p, ctx.cursor);
    const team = c.teamOf(g, e);
    const a = ctx.spell.def;

    switch (ctx.spell.origin_slot) {
        0 => {
            const dist = @min(q_range, p.dist(ctx.cursor));
            const at = c.kits.clampPos(g, e, p.add(dir.mul(dist)));
            const perp = Vec2.init(-dir.y, dir.x);
            const p_left = at.sub(perp.mul(q_half_span));
            const p_right = at.add(perp.mul(q_half_span));

            h.kit.dyn.pt[0] = at;
            h.kit.dyn.pt[1] = dir;
            h.kit.dyn.f[1] = q_delay;
            h.kit.dyn.f[2] = ctx.dmg;

            g.fx(p_left, .{
                .kind = .telegraph_rect,
                .dur = q_delay,
                .radius = q_half_span * 2.0,
                .width = q_half_w,
                .dir = perp.angle(),
                .to = p_right,
                .team = team,
                .color = style.vfx_pal.ember,
            });
            for ([_]f32{ -240, -80, 80, 240 }) |off| {
                const bud_p = at.add(perp.mul(off));
                g.emit(.{ .area = .{ .p = bud_p, .dir = dir.angle(), .radius = 90, .a = a, .src = e, .variant = 1 } });
            }
        },
        1 => {
            ensureWCharges(g, e, h);
            if (h.kit.dyn.f[3] > 0) {
                spawnSeed(g, e, h, h.kit.dyn.pt[2]);
            }
            const dist = @min(w_range, p.dist(ctx.cursor));
            const at = c.kits.clampPos(g, e, g.nav.snap(p.add(dir.mul(dist))));
            const fly_d = @max(1.0, p.dist(at));
            const land_dur = std.math.clamp(fly_d / w_land_speed, 0.08, 0.18);
            const spd = fly_d / land_dur;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = p,
                .dir = c.dirTo(p, at),
                .speed = spd,
                .range = fly_d,
                .width = 24,
                .dmg = 0,
                .ability = a,
                .color = style.vfx_pal.rose,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .arc_h = 0.55,
            });
            h.kit.dyn.pt[2] = at;
            h.kit.dyn.f[3] = land_dur;
        },
        2 => {
            const rank = c.rankIdx(ctx.spell.rank, e_rank_defs.len);
            const ea = &e_rank_defs[rank];
            const start = p.add(dir.mul(40));
            const pe = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start,
                .dir = dir,
                .speed = e_speed,
                .range = e_range,
                .width = e_half_w,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = true,
                .ability = ea,
                .color = style.vfx_pal.venom,
                .size = e_half_w,
            });
            h.kit.dyn.ent[0] = pe;
            h.kit.dyn.u[0] = 0;
        },
        3 => {
            const dist = @min(r_range, p.dist(ctx.cursor));
            const at = c.kits.clampPos(g, e, p.add(dir.mul(dist)));
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, team, at, r_radius, r_delay, 0, 0, .magic)) |idx| {
                g.fields.list[idx].slot = 3;
            }
            _ = c.circleHit(g, e, at, r_radius, a, ctx.dmg, .none, 0, 0, .{});
            _ = bloomSeedsInCircle(g, e, h, at, r_radius, false);

            h.kit.dyn.pt[3] = at;
            h.kit.dyn.f[5] = r_delay;

            g.fx(at, .{
                .kind = .telegraph_ring,
                .dur = r_delay,
                .radius = r_radius,
                .team = team,
                .color = style.vfx_pal.blood,
            });
            g.emit(.{ .area = .{ .p = at, .dir = dir.angle(), .radius = r_radius, .a = a, .src = e, .variant = 1 } });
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

    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    // E windup telegraph_rect
    if (h.cast.slot == 2) {
        if ((h.kit.dyn.u[1] & 0x01) == 0) {
            h.kit.dyn.u[1] |= 0x01;
            const e_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = e_range,
                .width = e_half_w,
                .dir = e_dir.angle(),
                .to = my_pos.add(e_dir.mul(e_range)),
                .team = my_team,
                .color = style.vfx_pal.rose,
            });
        }
    } else {
        h.kit.dyn.u[1] &= ~@as(u8, 0x01);
    }

    // Q delayed perpendicular rectangle detonation
    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] -= c.dt;
        if (h.kit.dyn.f[1] <= 0) {
            h.kit.dyn.f[1] = 0;
            const at = h.kit.dyn.pt[0];
            const dir = h.kit.dyn.pt[1];
            const perp = Vec2.init(-dir.y, dir.x);
            const p_left = at.sub(perp.mul(q_half_span));
            const qa = &def.abilities[0];
            const targets = c.effect.queryRect(g, e, my_team, p_left, perp.angle(), q_half_span * 2.0, q_half_w, .{});
            _ = c.strikeList(g, e, targets, qa, h.kit.dyn.f[2], .none, 0, 0);
            const bloomed = bloomSeedsInRect(g, e, h, p_left, perp, q_half_span * 2.0, q_half_w + 15, false);
            if (bloomed == 0) spawnPlant(g, e, h, at, false);
            g.emit(.{ .area = .{ .p = at, .dir = perp.angle(), .radius = q_half_span, .a = qa, .src = e, .variant = 0 } });
        }
    }

    // W seed landing
    if (h.kit.dyn.f[3] > 0) {
        h.kit.dyn.f[3] -= c.dt;
        if (h.kit.dyn.f[3] <= 0) {
            h.kit.dyn.f[3] = 0;
            const at = h.kit.dyn.pt[2];
            spawnSeed(g, e, h, at);
            g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = 75, .a = &def.abilities[1], .src = e } });
        }
    }

    // E creeping projectile: displace newly hit targets, push friendly plants, and bloom seeds along path
    const pe = h.kit.dyn.ent[0];
    if (!pe.isNone()) {
        if (g.w.get(pe, .proj)) |pr| {
            const ppos = g.w.get(pe, .pos).?;
            const seg = ppos.p.sub(ppos.prev);
            const seg_len = @max(seg.len(), 1.0);
            const seg_dir = pr.dir;

            while (h.kit.dyn.u[0] < pr.nhits) : (h.kit.dyn.u[0] += 1) {
                const dst = pr.hits[h.kit.dyn.u[0]];
                if (!dst.isNone()) c.kits.displace(g, dst, pr.start_p, 60);
            }

            var pq = g.w.query(&.{ .summon, .unit, .pos });
            while (pq.next()) |r| {
                const s = r.get(.summon);
                if (!r.get(.unit).alive or !s.owner.eql(e) or !isPlantTag(s.tag)) continue;
                const pos = r.get(.pos);
                if (pointInRect(pos.p, ppos.prev, seg_dir, seg_len, e_half_w)) {
                    const pushed = c.kits.clampPos(g, r.e, g.nav.snap(pos.p.add(seg_dir.mul(65))));
                    pos.p = pushed;
                    pos.prev = pushed;
                }
            }
            _ = bloomSeedsInRect(g, e, h, ppos.prev, seg_dir, seg_len, e_half_w, true);
        } else {
            h.kit.dyn.ent[0] = .none;
        }
    }

    // R delayed 2.0s knockup snap & plant enrage
    if (h.kit.dyn.f[5] > 0) {
        h.kit.dyn.f[5] -= c.dt;
        if (h.kit.dyn.f[5] <= 0) {
            h.kit.dyn.f[5] = 0;
            g.fields.clearSlot(g, e, 3);
            const at = h.kit.dyn.pt[3];
            const ra = &def.abilities[3];
            const targets = c.effect.queryCircle(g, e, my_team, at, r_radius, .{});
            for (targets.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .knockup, r_knockup_dur, 0);
            }
            _ = bloomSeedsInCircle(g, e, h, at, r_radius, false);
            enragePlantsInCircle(g, e, at, r_radius);
            g.emit(.{ .area = .{ .p = at, .dir = 0, .radius = r_radius, .a = ra, .src = e, .variant = 0 } });
        }
    }

    // Passive: periodic seed/plant growth
    var t = h.kit.dyn.f[0] + c.dt;
    if (t >= passive_interval) {
        t -= passive_interval;
        const foe = c.nearestEnemy(g, e, my_pos, 750);
        if (!foe.isNone()) {
            const fdir = c.dirTo(my_pos, c.posOf(g, foe));
            spawnPlant(g, e, h, my_pos.add(fdir.mul(160)), false);
        } else {
            const fdir = Vec2.fromAngle(if (g.w.get(e, .pos)) |pos| pos.face else 0);
            spawnSeed(g, e, h, my_pos.add(fdir.mul(160)));
        }
    }
    h.kit.dyn.f[0] = t;
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "zyra q emits telegraph_rect, delays 0.625s, damages enemy and creates attacking plant" {
    const g = try c.testDuel(.zyra);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.mp = g.w.get(g.player, .stats).?.mp;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.45); // past 0.25s windup, during 0.625s delay
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);
    try std.testing.expectEqual(hp_before, g.w.get(foe, .health).?.hp);

    c.runSim(g, 0.50); // past 0.625s detonation
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(c.summon.countOwned(g, g.player, tag_plant) >= 1);

    // Plant continues attacking the enemy.
    const hp_mid = g.w.get(foe, .health).?.hp;
    c.runSim(g, 2.0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_mid);
}

test "zyra w plants seeds with slot 1 that q blooms into plants" {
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
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_seed) {
            try std.testing.expectEqual(@as(u8, 1), f.slot);
        }
    }

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6765, .y = 7020 } } });
    c.runSim(g, 1.0);
    try std.testing.expectEqual(@as(u8, 0), countSeeds(g, g.player));
    try std.testing.expectEqual(@as(u8, 2), c.summon.countOwned(g, g.player, tag_plant));
}

test "zyra e fires piercing projectile that roots and knocks back, and r delays 2s knockup" {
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
    c.runSim(g, 0.12); // during windup
    var saw_e_telegraph = false;
    var efq = g.w.query(&.{.fx});
    while (efq.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_e_telegraph = true;
    };
    try std.testing.expect(saw_e_telegraph);

    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
    try std.testing.expect(c.posOf(g, foe).x > start_x);

    c.runSim(g, 0.3);
    const hp_pre_r = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5); // spread damage + telegraph_ring + field slot 3
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_pre_r);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));

    var saw_r_telegraph = false;
    var rfq = g.w.query(&.{.fx});
    while (rfq.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == r_radius) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);

    c.runSim(g, 1.9); // past 2.0s knockup snap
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
    c.runSim(g, 0.7);
    try std.testing.expect(c.summon.countOwned(g, g.player, tag_plant) >= 1);
}
