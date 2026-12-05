//! Syndra (辛德拉) — The Dark Sovereign: Splinters of Wrath evolutions, tracked Dark Spheres, Force of Will throws, Scatter the Weak cone+sphere stuns, and Unleashed Power.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const sphere_tag: u8 = 88;
const sphere_dur: f32 = 6.0;
const sphere_max: u8 = 7;
const sphere_radius: f32 = 70;

const q_radius: f32 = 210;
const w_pickup_range: f32 = 925;
const w_throw_range: f32 = 950;
const w_radius: f32 = 225;
const w_slow: f32 = 0.25;
const w_slow_dur: f32 = 1.5;

const e_cone_range: f32 = 700;
const e_sphere_push_range: f32 = 1200;
const e_half_angle_base: f32 = 0.38;
const e_half_angle_evo: f32 = 0.55;
const e_stun_dur: f32 = 1.25;

const r_range: f32 = 675;
const r_max_bonus_spheres: usize = 4;

pub const def: data.HeroDef = .{
    .name = "辛德拉",
    .title = "暗黑元首",
    .role = "法师 / 爆发",
    .lore = "驾驭纯粹暗黑魔力的艾欧尼亚术士辛德拉，以愤怒碎片不断解放极限潜能，操控悬浮法球粉碎一切阻挡。",
    .passive = .{ "卓尔不凡", "通过连击命中英雄、击杀攻城车与升级收集至多 120 枚愤怒碎片：40 层 Q 双充能、60 层 W 附加真实伤害、80 层 E 广角减速、100 层 R 斩杀 15% 以下生命英雄、120 层 +15% 总法强" },
    .base = .{
        .hp = 563,
        .mp = 480,
        .hp_regen = 1.3,
        .mp_regen = 1.6,
        .ad = 54,
        .armor = 25,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 104,
        .mp = 40,
        .hp_regen = 0.12,
        .mp_regen = 0.16,
        .ad = 2.9,
        .armor = 4.6,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1800,
    .abilities = .{
        .{
            .name = "暗黑法球",
            .desc = "召唤存在 6 秒的黑暗法球（至多 7 枚），造成 80/115/150/185/220 (+65% AP) 魔法伤害；40 层碎片获得 2 层充能。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 7.0,
            .cd_per = 0.0,
            .mana = 40,
            .dmg = 80,
            .dmg_per = 35,
            .ap = 0.65,
            .dtype = .magic,
            .range = 800,
            .radius = q_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "意志之力",
            .desc = "抓取最近黑暗法球或小兵掷向目标区域，造成 70/100/130/160/190 (+65% AP) 魔法伤害并减速 25%；60 层碎片额外造成 12% 真实伤害。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12.0,
            .cd_per = 1.0,
            .mana = 60,
            .dmg = 70,
            .dmg_per = 30,
            .ap = 0.65,
            .dtype = .magic,
            .range = w_throw_range,
            .radius = w_radius,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "弱者退散",
            .desc = "扇形击退敌人造成 60/95/130/165/200 (+60% AP) 魔法伤害，并将锥内法球沿直线推出眩晕沿途敌人 1.25 秒；80 层碎片扩大角度并附加 45% 减速。",
            .kind = .special,
            .style = .ult_control,
            .cd = 15.0,
            .cd_per = 0.0,
            .mana = 50,
            .dmg = 60,
            .dmg_per = 35,
            .ap = 0.60,
            .dtype = .magic,
            .range = e_cone_range,
            .radius = e_half_angle_base,
            .windup = 0.20,
            .recover = 0.10,
        },
        .{
            .name = "能量倾泻",
            .desc = "向目标敌方英雄发射 3 枚基础法球与至多 4 枚场上法球，每枚造成 80/120/160 (+20% AP) 魔法伤害；100 层碎片斩杀 15% 生命以下英雄。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120.0,
            .cd_per = 20.0,
            .mana = 100,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.20,
            .dtype = .magic,
            .range = r_range,
            .radius = r_range,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
};

fn countSpheres(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == sphere_tag and f.left > 0 and f.owner.eql(owner)) {
            n +|= 1;
        }
    }
    return n;
}

fn spawnSphere(g: *Game, owner: Entity, team: u8, p: Vec2) void {
    while (countSpheres(g, owner) >= sphere_max) {
        var oldest_idx: ?usize = null;
        var oldest_left: f32 = std.math.floatMax(f32);
        for (g.fields.list, 0..) |f, i| {
            if (f.kind == .ground_zone and f.tag == sphere_tag and f.left > 0 and f.owner.eql(owner)) {
                if (f.left < oldest_left) {
                    oldest_left = f.left;
                    oldest_idx = i;
                }
            }
        }
        if (oldest_idx) |idx| {
            g.fields.list[idx] = .{};
        } else break;
    }
    if (g.fields.spawnGroundZone(owner, team, p, sphere_radius, sphere_dur, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = sphere_tag;
    }
}

fn nearestSphereIdx(g: *const Game, owner: Entity, origin: Vec2, max_range: f32) ?usize {
    var best: ?usize = null;
    var best_d: f32 = max_range;
    for (g.fields.list, 0..) |f, i| {
        if (f.kind != .ground_zone or f.tag != sphere_tag or f.left <= 0 or !f.owner.eql(owner)) continue;
        const d = f.p.dist(origin);
        if (d <= best_d) {
            best_d = d;
            best = i;
        }
    }
    return best;
}

fn nearestGrabMinion(g: *Game, owner: Entity, team: u8, origin: Vec2, max_range: f32) Entity {
    var best: Entity = .none;
    var best_d: f32 = max_range;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind == .hero or tu.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, owner, r.e)) continue;
        const d = r.get(.pos).p.dist(origin) - tu.radius;
        if (d <= best_d) {
            best_d = d;
            best = r.e;
        }
    }
    return best;
}

fn findRTarget(g: *Game, owner: Entity, origin: Vec2, cursor: Vec2) Entity {
    const team = c.teamOf(g, owner);
    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or !g.targetable(r.e, team) or c.kits.realmIsolated(g, owner, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(origin) > r_range + tu.radius) continue;
        const score = tp.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    if (slot >= 4) return 0;
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[slot]) - 1);
    return switch (slot) {
        0 => 40.0 + 5.0 * r,
        1 => 60.0 + 10.0 * r,
        2 => 50.0,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (c.dynConst(h).perm_u >= 120) {
        s.ap *= 1.15;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    _ = cursor;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    return switch (slot) {
        1 => nearestSphereIdx(g, e, pos, w_pickup_range) != null or !nearestGrabMinion(g, e, team, pos, w_pickup_range).isNone(),
        3 => !findRTarget(g, e, pos, pos).isNone(),
        else => true,
    };
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    if (slot == 0 and h.spell.charges[0].max >= 2) {
        h.cd[0] = if (h.spell.charges[0].charges > 0) @min(h.cd[0], 1.25) else h.spell.charges[0].timer;
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (!flags.ability or flags.proc or tu.kind != .hero) return;
    const d = c.dyn(h);

    // Passive: 2 ability hits on an enemy hero within 4s grants Splinters of Wrath.
    if (g.w.get(dst, .hero)) |dh| {
        if (dh.slot < 5) {
            const idx: usize = dh.slot;
            if (d.f[6 + idx] <= 0) {
                if (d.f[1 + idx] <= 0) d.u[1 + idx] = 0;
                d.f[1 + idx] = 4.0;
                d.u[1 + idx] +|= 1;
                if (d.u[1 + idx] >= 2) {
                    d.perm_u = @min(@as(u16, 120), d.perm_u + 2);
                    const st = g.w.get(src, .stats).?.*;
                    h.mp = @min(st.mp, h.mp + 20.0);
                    d.u[1 + idx] = 0;
                    d.f[1 + idx] = 0;
                    d.f[6 + idx] = 8.0;
                }
            }
        }
    }

    // Evolved R (>=100 Splinters): execute enemy hero below 15% max HP.
    if (d.perm_u >= 100 and d.f[11] > 0 and dst.eql(d.ent[3])) {
        if (g.w.get(dst, .health)) |dhp| {
            if (dhp.hp > 0 and dhp.hp < dhp.max * 0.15) {
                g.hit(.{ .src = src, .dst = dst, .amount = dhp.hp + dhp.shield + 999.0, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .ult_burst });
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = g;
    _ = killer;
    _ = victim;
    if (victim_kind == .siege) {
        const d = c.dyn(kh);
        d.perm_u = @min(@as(u16, 120), d.perm_u + 1);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), ctx.spell.def.range);
            const dst = g.nav.snap(pos.add(delta.norm().mul(dist)));
            spawnSphere(g, e, team, dst);
            g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = q_radius, .a = ctx.spell.def, .src = e } });
            _ = c.circleHit(g, e, dst, q_radius, ctx.spell.def, ctx.dmg, .none, 0, 0, .{});
        },
        1 => {
            const delta = ctx.cursor.sub(pos);
            const dist = @min(delta.len(), w_throw_range);
            const throw_p = g.nav.snap(pos.add(delta.norm().mul(dist)));
            if (nearestSphereIdx(g, e, pos, w_pickup_range)) |s_idx| {
                g.fields.list[s_idx].p = throw_p;
                g.fields.list[s_idx].left = sphere_dur;
                g.fields.list[s_idx].dur = sphere_dur;
            } else {
                const grab = nearestGrabMinion(g, e, team, pos, w_pickup_range);
                if (grab.isNone()) return;
                if (g.w.get(grab, .pos)) |gp| {
                    gp.p = throw_p;
                    gp.prev = throw_p;
                }
                if (g.w.get(grab, .mover)) |gm| c.movement.stop(gm);
            }
            g.emit(.{ .area = .{ .p = throw_p, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = e } });
            const hits = c.effect.queryCircle(g, e, team, throw_p, w_radius, .{});
            const bonus_true: f32 = if (d.perm_u >= 60) ctx.dmg * 0.12 else 0;
            for (hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                if (bonus_true > 0) {
                    g.hit(.{ .src = e, .dst = dst, .amount = bonus_true, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
                }
                _ = c.effect.applyCc(g, e, dst, .slow, w_slow_dur, w_slow);
            }
        },
        2 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const cone_angle = dir.angle();
            const evolved = d.perm_u >= 80;
            const half_ang: f32 = if (evolved) e_half_angle_evo else e_half_angle_base;

            var damaged: [32]Entity = @splat(.none);
            var damaged_n: usize = 0;

            g.emit(.{ .area = .{ .p = pos, .dir = cone_angle, .radius = e_cone_range, .a = ctx.spell.def, .src = e } });
            const cone_hits = c.effect.queryCone(g, e, team, pos, cone_angle, e_cone_range, half_ang, .{});
            for (cone_hits.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                const push_amt = @max(400.0, 800.0 - pos.dist(c.posOf(g, dst)) * 0.5);
                c.effect.displaceUnit(g, dst, pos, push_amt);
                if (evolved) _ = c.effect.applyCc(g, e, dst, .slow, e_stun_dur, 0.45);
                if (damaged_n < damaged.len) {
                    damaged[damaged_n] = dst;
                    damaged_n += 1;
                }
            }

            // Launch any active Dark Spheres inside the frontal cone along radial lines.
            for (&g.fields.list) |*f| {
                if (f.kind != .ground_zone or f.tag != sphere_tag or f.left <= 0 or !f.owner.eql(e)) continue;
                const rel = f.p.sub(pos);
                const dist = rel.len();
                if (dist > e_cone_range + sphere_radius) continue;
                if (dist > 80 and @abs(c.math.lerpAngle(0, rel.angle() - cone_angle, 1)) > half_ang + 0.15) continue;

                const sdir = if (dist < 5) dir else rel.norm();
                const old_p = f.p;
                const end_p = g.nav.snap(pos.add(sdir.mul(e_sphere_push_range)));
                f.p = end_p;
                const line_len = @max(200.0, old_p.dist(end_p));
                const line_hits = c.effect.queryRect(g, e, team, old_p, sdir.angle(), line_len, 85, .{});
                for (line_hits.slice()) |dst| {
                    if (c.kits.realmIsolated(g, e, dst)) continue;
                    _ = c.effect.applyCc(g, e, dst, .stun, e_stun_dur, 0);
                    const already = for (damaged[0..damaged_n]) |prev| {
                        if (prev.eql(dst)) break true;
                    } else false;
                    if (!already) {
                        g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                        if (damaged_n < damaged.len) {
                            damaged[damaged_n] = dst;
                            damaged_n += 1;
                        }
                    }
                }
            }
        },
        3 => {
            const tgt = findRTarget(g, e, pos, ctx.cursor);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            d.ent[3] = tgt;
            d.f[11] = 1.0;

            for (0..3) |bi| {
                const spd = 1600.0 + @as(f32, @floatFromInt(bi)) * 110.0;
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = pos,
                    .target = tgt,
                    .speed = spd,
                    .dmg = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 28,
                });
            }

            var used: usize = 0;
            for (&g.fields.list) |*f| {
                if (used >= r_max_bonus_spheres) break;
                if (f.kind != .ground_zone or f.tag != sphere_tag or f.left <= 0 or !f.owner.eql(e)) continue;
                const spd = 1750.0 + @as(f32, @floatFromInt(used)) * 110.0;
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = f.p,
                    .target = tgt,
                    .speed = spd,
                    .dmg = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 28,
                });
                const ang = @as(f32, @floatFromInt(used)) * (std.math.pi * 0.5);
                f.p = g.nav.snap(tp.add(Vec2.fromAngle(ang).mul(80)));
                f.left = sphere_dur;
                f.dur = sphere_dur;
                used += 1;
            }
            g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 160, .a = ctx.spell.def, .src = e } });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);

    if (d.u[0] == 0) d.u[0] = 1;
    if (h.level > d.u[0]) {
        const gained = @as(u16, h.level - d.u[0]) * 5;
        d.perm_u = @min(@as(u16, 120), d.perm_u + gained);
        d.u[0] = h.level;
    }

    for (d.f[1..6], d.u[1..6]) |*wt, *cnt| {
        if (wt.* > 0) {
            wt.* -= c.dt;
            if (wt.* <= 0) {
                wt.* = 0;
                cnt.* = 0;
            }
        }
    }
    for (d.f[6..11]) |*icd| {
        if (icd.* > 0) icd.* = @max(0, icd.* - c.dt);
    }

    if (d.f[11] > 0) {
        d.f[11] = @max(0, d.f[11] - c.dt);
        if (d.f[11] <= 0) d.ent[3] = .none;
    }

    if (d.perm_u >= 40 and h.rank[0] > 0) {
        const q_a = &data.hero(h.kind).abilities[0];
        const q_cd = q_a.cooldown(h.rank[0], g.w.get(e, .stats).?.*);
        if (h.spell.charges[0].max < 2) {
            c.spellbook.initCharges(h, 0, 2, q_cd, 2);
        } else {
            h.spell.charges[0].recharge = @max(0.1, q_cd);
        }
        if (h.spell.charges[0].charges > 0 and h.cd[0] > 1.25) {
            h.cd[0] = 0;
        }
    }
}

test "syndra Q spawns spheres, W throws with true dmg at 60 splinters, E stuns via spheres" {
    const g = try c.testDuel(.syndra);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(c.dyn(h).perm_u >= 80);

    // Q creates a Dark Sphere.
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 1), countSpheres(g, p));

    // W throws the sphere at foe and deals damage + slow.
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Place another sphere in cone and E launches it to stun foe at range.
    g.teleport(foe, .{ .x = 7200, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.35);
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "syndra R fires 3 base + up to 4 active spheres and executes at 100 splinters" {
    const g = try c.testDuel(.syndra);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    c.dyn(h).perm_u = 120;
    spawnSphere(g, p, 0, .{ .x = 6500, .y = 7050 });
    spawnSphere(g, p, 0, .{ .x = 6500, .y = 6950 });
    spawnSphere(g, p, 0, .{ .x = 6550, .y = 7050 });
    spawnSphere(g, p, 0, .{ .x = 6550, .y = 6950 });

    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.20;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(!g.w.get(foe, .unit).?.alive);
}
