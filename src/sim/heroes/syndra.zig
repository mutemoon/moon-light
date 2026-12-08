//! Syndra (辛德拉) — The Dark Sovereign: Splinters of Wrath evolutions, tracked Dark Spheres, Force of Will throws, Scatter the Weak cone+sphere stuns, and Unleashed Power.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const std = c.std;

const q_pending_tag: u8 = 87;
const sphere_tag: u8 = 88;
const sphere_grabbed_tag: u8 = 89;
const e_flying_sphere_tag: u8 = 90;
const w_tether_tag: u8 = 91;
const r_queued_sphere_tag: u8 = 92;
const r_drop_tracker_tag: u8 = 93;

const sphere_dur: f32 = 6.0;
const sphere_max: u8 = 7;
const sphere_radius: f32 = 70;

const q_radius: f32 = 210;
const q_delay: f32 = 0.60;

const w_pickup_range: f32 = 925;
const w_throw_range: f32 = 950;
const w_radius: f32 = 225;
const w_slow: f32 = 0.25;
const w_slow_dur: f32 = 1.5;
const w_hold_dur: f32 = 5.0;
const w_throw_speed: f32 = 2100;

const e_cone_range: f32 = 700;
const e_sphere_push_range: f32 = 1200;
const e_sphere_speed: f32 = 2200;
const e_half_angle_base: f32 = 0.38;
const e_half_angle_evo: f32 = 0.55;
const e_stun_dur: f32 = 1.25;

const r_range: f32 = 675;
const r_max_bonus_spheres: usize = 4;
const r_stagger_dt: f32 = 0.07;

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
            .windup = 0.0,
            .recover = 0.0,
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
            .windup = 0.0,
            .recover = 0.0,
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
            .windup = 0.25,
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

fn isSphereField(f: c.field.Field, owner: Entity) bool {
    return f.kind == .ground_zone and f.left > 0 and f.owner.eql(owner) and
        (f.tag == sphere_tag or f.tag == sphere_grabbed_tag or f.tag == r_queued_sphere_tag);
}

fn countSpheres(g: *const Game, owner: Entity) u8 {
    var n: u8 = 0;
    for (g.fields.list) |f| {
        if (isSphereField(f, owner)) n +|= 1;
    }
    return n;
}

fn spawnSphere(g: *Game, owner: Entity, team: u8, p: Vec2) void {
    while (countSpheres(g, owner) >= sphere_max) {
        var oldest_idx: ?usize = null;
        var oldest_left: f32 = std.math.floatMax(f32);
        for (g.fields.list, 0..) |f, i| {
            if (f.kind == .ground_zone and (f.tag == sphere_tag or f.tag == r_queued_sphere_tag) and f.left > 0 and f.owner.eql(owner)) {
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
        g.fields.list[idx].slot = 0;
    }
}

fn findGrabbedSphere(g: *Game, owner: Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.tag == sphere_grabbed_tag and f.left > 0 and f.owner.eql(owner)) return f;
    }
    return null;
}

fn findWTether(g: *Game, owner: Entity) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == .tether and f.tag == w_tether_tag and f.left > 0 and f.owner.eql(owner)) return f;
    }
    return null;
}

fn wHoverPos(g: *const Game, e: Entity) Vec2 {
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    return g.nav.snap(pos.add(Vec2.fromAngle(face - 2.35).mul(110.0)));
}

fn landW(g: *Game, e: Entity, h: *comp.Hero, team: u8, land_p: Vec2) void {
    const d = c.dyn(h);
    const was_sphere = (d.u[6] == 3);
    const grabbed = d.ent[1];
    d.u[6] = 0;
    d.ent[1] = .none;
    d.ent[2] = .none;
    d.pt[3].x = 0;

    if (was_sphere) {
        spawnSphere(g, e, team, land_p);
    } else if (!grabbed.isNone() and g.aliveUnit(grabbed) != null) {
        if (g.w.get(grabbed, .pos)) |gp| {
            gp.p = land_p;
            gp.prev = land_p;
        }
        if (g.w.get(grabbed, .mover)) |gm| c.movement.stop(gm);
    }

    const w_a = &def.abilities[1];
    const dmg = if (d.f[0] > 0) d.f[0] else c.spellbook.resolveSlot(h, 1).def.damage(h.rank[1], g.w.get(e, .stats).?.*);
    d.f[0] = 0;

    g.emit(.{ .area = .{ .p = land_p, .dir = 0, .radius = w_radius, .a = w_a, .src = e } });
    const hits = c.effect.queryCircle(g, e, team, land_p, w_radius, .{});
    const bonus_true: f32 = if (d.perm_u >= 60) dmg * 0.12 else 0;
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        if (bonus_true > 0) {
            g.hit(.{ .src = e, .dst = dst, .amount = bonus_true, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = .zone_magic });
        }
        _ = c.effect.applyCc(g, e, dst, .slow, w_slow_dur, w_slow);
    }
}

fn spawnRSphereBolt(g: *Game, e: Entity, h: *comp.Hero, team: u8, start: Vec2, tgt: Entity, dmg: f32, speed: f32, bolt_idx: u8) void {
    const tp = c.posOf(g, tgt);
    const curve_sign: f32 = if ((bolt_idx & 1) == 0) -1.0 else 1.0;
    const curve_mag: f32 = 165.0 + @as(f32, @floatFromInt(bolt_idx % 3)) * 50.0;
    const arc_h: f32 = 0.25 + @as(f32, @floatFromInt(bolt_idx % 2)) * 0.25;
    const pe = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = team,
        .start = start,
        .target = tgt,
        .speed = speed,
        .dmg = dmg,
        .dtype = .magic,
        .flags = .{ .ability = true },
        .ability = &def.abilities[3],
        .color = def.abilities[3].color,
        .size = 28,
        .arc_h = arc_h,
        .curve = curve_sign * curve_mag,
    });
    _ = h;
    if (g.fields.spawnGroundZone(e, team, tp, 24, 3.0, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = r_drop_tracker_tag;
        g.fields.list[idx].slot = 3;
        g.fields.list[idx].no_vfx = true;
        g.fields.list[idx].target = pe;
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
    if (slot == 1 and c.dynConst(h).recast.active()) return 0;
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
    _ = cursor;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    return switch (slot) {
        1 => c.dynConst(h).recast.active() or nearestSphereIdx(g, e, pos, w_pickup_range) != null or !nearestGrabMinion(g, e, team, pos, w_pickup_range).isNone(),
        3 => !findRTarget(g, e, pos, pos).isNone(),
        else => true,
    };
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot != 1 or !d.recast.active()) return false;
    if (h.cast_lock > 0 or h.cd[1] > 0) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;

    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const delta = cursor.sub(pos);
    const throw_dist = @min(delta.len(), w_throw_range);
    const throw_p = g.nav.snap(pos.add(delta.norm().mul(throw_dist)));

    if (g.w.get(e, .pos)) |ep| ep.face = c.dirTo(pos, throw_p).angle();
    g.fields.clearSlot(g, e, 1);

    const rem_cd = @max(1.0, d.recast.full_cd - d.recast.elapsed);
    const full_cd = d.recast.full_cd;
    d.recast.reset();
    h.cd[1] = rem_cd;
    h.cd_max[1] = full_cd;

    if (d.u[6] == 1) {
        if (findGrabbedSphere(g, e)) |sf| sf.* = .{};
        d.u[6] = 3;
    } else if (d.u[6] == 2) {
        d.u[6] = 4;
    } else {
        return false;
    }

    const start_p = d.pt[0];
    const flight_dist = @max(40.0, start_p.dist(throw_p));
    const flight_dur = std.math.clamp(flight_dist / w_throw_speed, 0.25, 0.45);
    const speed = flight_dist / flight_dur;
    const w_a = &def.abilities[1];

    g.emit(.{ .cast = .{ .src = e, .slot = 1, .p = pos, .dir = c.dirTo(pos, throw_p).angle(), .a = w_a } });
    g.fx(throw_p, .{ .kind = .telegraph_ring, .dur = flight_dur, .radius = w_radius, .team = team, .color = w_a.color });

    d.pt[1] = throw_p;
    d.pt[3].x = flight_dur + 0.10;
    d.ent[2] = c.projectile.spawnLinear(g, .{
        .src = e,
        .team = team,
        .start = start_p,
        .dir = c.dirTo(start_p, throw_p),
        .speed = speed,
        .range = flight_dist,
        .width = 40,
        .dmg = 0,
        .ability = w_a,
        .color = w_a.color,
        .size = 34,
        .blockable = false,
        .reflectable = false,
        .arc_h = 1.35,
        .no_collide = true,
    });
    return true;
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
                g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 180, .a = &def.abilities[3], .src = src, .variant = 2 } });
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
            g.fx(dst, .{ .kind = .telegraph_ring, .dur = q_delay, .radius = q_radius, .team = team, .color = ctx.spell.def.color });
            g.emit(.{ .area = .{ .p = dst, .dir = 0, .radius = q_radius, .a = ctx.spell.def, .src = e, .variant = 1 } });
            if (g.fields.spawnGroundZone(e, team, dst, q_radius, q_delay + 0.20, 0, ctx.dmg, .magic)) |idx| {
                g.fields.list[idx].tag = q_pending_tag;
                g.fields.list[idx].slot = 0;
                g.fields.list[idx].no_vfx = true;
            }
        },
        1 => {
            if (nearestSphereIdx(g, e, pos, w_pickup_range)) |s_idx| {
                const sf = &g.fields.list[s_idx];
                sf.tag = sphere_grabbed_tag;
                sf.slot = 1;
                sf.left = sphere_dur;
                sf.dur = sphere_dur;
                d.u[6] = 1;
                d.ent[1] = .none;
                d.pt[0] = sf.p;
            } else {
                const grab = nearestGrabMinion(g, e, team, pos, w_pickup_range);
                if (grab.isNone()) return;
                d.u[6] = 2;
                d.ent[1] = grab;
                d.pt[0] = c.posOf(g, grab);
                if (g.w.get(grab, .mover)) |gm| c.movement.stop(gm);
            }
            const full_cd = h.cd[1];
            d.f[0] = ctx.dmg;
            h.cd[1] = 0.25;
            d.recast.arm(full_cd, w_hold_dur, 2);
            if (g.fields.spawnTether(e, if (d.u[6] == 2) d.ent[1] else .none, team, pos, 1400, w_hold_dur + 0.5, 0, .magic)) |tidx| {
                g.fields.list[tidx].tag = w_tether_tag;
                g.fields.list[tidx].slot = 1;
                g.fields.list[tidx].resolve_pull = false;
                g.fields.list[tidx].static_target = true;
                g.fields.list[tidx].p2 = d.pt[0];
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

            // Launch any active Dark Spheres inside the frontal cone as linear projectiles.
            for (&g.fields.list) |*f| {
                if (f.kind != .ground_zone or f.tag != sphere_tag or f.left <= 0 or !f.owner.eql(e)) continue;
                const rel = f.p.sub(pos);
                const dist = rel.len();
                if (dist > e_cone_range + sphere_radius) continue;
                if (dist > 80 and @abs(c.math.lerpAngle(0, rel.angle() - cone_angle, 1)) > half_ang + 0.15) continue;

                const sdir = if (dist < 5) dir else rel.norm();
                const old_p = f.p;
                const end_p = g.nav.snap(pos.add(sdir.mul(e_sphere_push_range)));
                const travel = @max(80.0, old_p.dist(end_p));
                const travel_dur = travel / e_sphere_speed;
                f.* = .{};

                const pe = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = old_p,
                    .dir = sdir,
                    .speed = e_sphere_speed,
                    .range = travel,
                    .width = 85,
                    .dmg = 0,
                    .dtype = .magic,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 36,
                    .blockable = true,
                    .reflectable = false,
                    .no_collide = true,
                });
                if (g.w.get(pe, .proj)) |pr| {
                    const copy_n = @min(damaged_n, pr.hits.len);
                    for (0..copy_n) |ci| pr.hits[ci] = damaged[ci];
                    pr.nhits = @intCast(copy_n);
                }
                if (g.fields.spawnGroundZone(e, team, old_p, 85, travel_dur + 0.4, 0, ctx.dmg, .magic)) |tidx| {
                    g.fields.list[tidx].tag = e_flying_sphere_tag;
                    g.fields.list[tidx].slot = 2;
                    g.fields.list[tidx].no_vfx = true;
                    g.fields.list[tidx].target = pe;
                    g.fields.list[tidx].p2 = end_p;
                }
            }
        },
        3 => {
            const tgt = findRTarget(g, e, pos, ctx.cursor);
            if (tgt.isNone()) return;
            d.ent[3] = tgt;
            d.f[11] = 1.5;

            var queued: usize = 0;
            for (&g.fields.list) |*f| {
                if (queued >= r_max_bonus_spheres) break;
                if (f.kind != .ground_zone or f.tag != sphere_tag or f.left <= 0 or !f.owner.eql(e)) continue;
                f.tag = r_queued_sphere_tag;
                f.left = sphere_dur;
                f.dur = sphere_dur;
                queued += 1;
            }

            const base_ang = c.dirTo(pos, c.posOf(g, tgt)).angle() - 0.55;
            const start0 = pos.add(Vec2.fromAngle(base_ang).mul(55.0));
            spawnRSphereBolt(g, e, h, team, start0, tgt, ctx.dmg, 1650.0, 0);
            d.u[7] = 2 | (1 << 4);
            d.pt[2].x = r_stagger_dt;
            d.pt[2].y = ctx.dmg;
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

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

    // E windup cone telegraph
    if (h.cast_lock > 0 and h.cast.slot == 2) {
        if (d.pt[3].y == 0) {
            d.pt[3].y = 1;
            const half_ang: f32 = if (d.perm_u >= 80) e_half_angle_evo else e_half_angle_base;
            g.fx(pos, .{
                .kind = .telegraph_cone,
                .dur = h.cast_lock + 0.02,
                .dir = c.dirTo(pos, h.cast.at).angle(),
                .radius = e_cone_range,
                .width = half_ang,
                .team = team,
                .color = def.abilities[2].color,
            });
        }
    } else {
        d.pt[3].y = 0;
    }

    // Q delayed detonation (0.60s)
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        if (f.tag == q_pending_tag and (f.dur - f.left) >= q_delay) {
            const det_p = f.p;
            const det_dmg = f.dmg;
            f.* = .{};
            spawnSphere(g, e, team, det_p);
            g.emit(.{ .area = .{ .p = det_p, .dir = 0, .radius = q_radius, .a = &def.abilities[0], .src = e, .variant = 2 } });
            _ = c.circleHit(g, e, det_p, q_radius, &def.abilities[0], det_dmg, .none, 0, 0, .{});
        } else if (f.tag == e_flying_sphere_tag) {
            if (!f.target.isNone()) if (g.w.get(f.target, .proj)) |pr| {
                const cur_p = c.posOf(g, f.target);
                const step_d = f.p.dist(cur_p);
                if (step_d > 1.0) {
                    const seg_hits = c.effect.queryRect(g, e, team, f.p, cur_p.sub(f.p).angle(), step_d, 85, .{});
                    for (seg_hits.slice()) |dst| {
                        if (c.kits.realmIsolated(g, e, dst)) continue;
                        _ = c.effect.applyCc(g, e, dst, .stun, e_stun_dur, 0);
                        const already = for (pr.hits[0..pr.nhits]) |prev| {
                            if (prev.eql(dst)) break true;
                        } else false;
                        if (!already) {
                            g.hit(.{ .src = e, .dst = dst, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                            if (pr.nhits < pr.hits.len) {
                                pr.hits[pr.nhits] = dst;
                                pr.nhits += 1;
                            }
                        }
                    }
                    f.p = cur_p;
                }
                continue;
            };
            if (f.p.dist(f.p2) <= 150.0) {
                const final_d = f.p.dist(f.p2);
                if (final_d > 1.0) {
                    const seg_hits = c.effect.queryRect(g, e, team, f.p, f.p2.sub(f.p).angle(), final_d, 85, .{});
                    for (seg_hits.slice()) |dst| {
                        if (c.kits.realmIsolated(g, e, dst)) continue;
                        _ = c.effect.applyCc(g, e, dst, .stun, e_stun_dur, 0);
                    }
                }
                spawnSphere(g, e, team, f.p2);
            }
            f.* = .{};
        } else if (f.tag == r_drop_tracker_tag) {
            if (f.target.isNone() or g.w.get(f.target, .proj) == null) {
                const drop_center = if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) c.posOf(g, d.ent[3]) else f.p;
                const ang = @as(f32, @floatFromInt(countSpheres(g, e))) * 1.85 + 0.4;
                spawnSphere(g, e, team, g.nav.snap(drop_center.add(Vec2.fromAngle(ang).mul(145.0))));
                f.* = .{};
            } else if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
                f.p = c.posOf(g, d.ent[3]);
            }
        }
    }

    // W1 carry / W2 throw flight
    if (d.recast.active()) {
        const hover = wHoverPos(g, e);
        d.pt[0] = d.pt[0].lerp(hover, @min(1.0, c.dt * 14.0));
        var valid = true;
        if (d.u[6] == 1) {
            if (findGrabbedSphere(g, e)) |sf| {
                sf.p = d.pt[0];
                sf.left = sphere_dur;
            } else valid = false;
        } else if (d.u[6] == 2) {
            if (!d.ent[1].isNone() and g.aliveUnit(d.ent[1]) != null) {
                if (g.w.get(d.ent[1], .pos)) |gp| {
                    gp.p = d.pt[0];
                    gp.prev = d.pt[0];
                }
                if (g.w.get(d.ent[1], .mover)) |gm| c.movement.stop(gm);
            } else valid = false;
        } else valid = false;

        if (findWTether(g, e)) |tf| {
            tf.p = pos;
            tf.p2 = d.pt[0];
            tf.left = @max(tf.left, 0.5);
        }

        if (!valid) {
            const rem_cd = @max(1.0, d.recast.full_cd - d.recast.elapsed);
            d.recast.reset();
            g.fields.clearSlot(g, e, 1);
            d.u[6] = 0;
            d.ent[1] = .none;
            h.cd[1] = rem_cd;
        } else if (d.recast.tick(c.dt)) |full_cd| {
            if (d.u[6] == 1) {
                if (findGrabbedSphere(g, e)) |sf| {
                    sf.tag = sphere_tag;
                    sf.slot = 0;
                }
            }
            g.fields.clearSlot(g, e, 1);
            d.u[6] = 0;
            d.ent[1] = .none;
            h.cd[1] = @max(1.0, full_cd - w_hold_dur);
        }
    } else if (d.u[6] == 3 or d.u[6] == 4) {
        d.pt[3].x -= c.dt;
        if (d.u[6] == 4 and !d.ent[1].isNone() and g.aliveUnit(d.ent[1]) != null and !d.ent[2].isNone() and g.w.get(d.ent[2], .pos) != null) {
            const pp = c.posOf(g, d.ent[2]);
            if (g.w.get(d.ent[1], .pos)) |gp| {
                gp.p = pp;
                gp.prev = pp;
            }
        }
        const landed = d.ent[2].isNone() or g.w.get(d.ent[2], .proj) == null or d.pt[3].x <= 0;
        if (landed) {
            landW(g, e, h, team, d.pt[1]);
        }
    }

    // R staggered sphere launches (low nibble = remaining base bolts, high nibble = bolt_idx)
    if ((d.u[7] & 0xF) > 0 or blk: {
        for (g.fields.list) |f| {
            if (f.kind == .ground_zone and f.tag == r_queued_sphere_tag and f.left > 0 and f.owner.eql(e)) break :blk true;
        }
        break :blk false;
    }) {
        if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
            d.pt[2].x -= c.dt;
            while (d.pt[2].x <= 0) {
                d.pt[2].x += r_stagger_dt;
                var rem_base: u8 = d.u[7] & 0xF;
                var bolt_idx: u8 = d.u[7] >> 4;
                if (rem_base > 0) {
                    const ang = c.dirTo(pos, c.posOf(g, d.ent[3])).angle() + (@as(f32, @floatFromInt(rem_base)) - 1.5) * 0.55;
                    const start = pos.add(Vec2.fromAngle(ang).mul(55.0));
                    spawnRSphereBolt(g, e, h, team, start, d.ent[3], d.pt[2].y, 1700.0, bolt_idx);
                    rem_base -= 1;
                    bolt_idx = (bolt_idx + 1) & 0xF;
                    d.u[7] = rem_base | (bolt_idx << 4);
                } else {
                    var found_q: ?*c.field.Field = null;
                    for (&g.fields.list) |*f| {
                        if (f.kind == .ground_zone and f.tag == r_queued_sphere_tag and f.left > 0 and f.owner.eql(e)) {
                            found_q = f;
                            break;
                        }
                    }
                    if (found_q) |qf| {
                        const start = qf.p;
                        qf.* = .{};
                        spawnRSphereBolt(g, e, h, team, start, d.ent[3], d.pt[2].y, 1800.0, bolt_idx);
                        bolt_idx = (bolt_idx + 1) & 0xF;
                        d.u[7] = rem_base | (bolt_idx << 4);
                    } else break;
                }
            }
        } else {
            d.u[7] = 0;
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.tag == r_queued_sphere_tag and f.owner.eql(e)) f.tag = sphere_tag;
            }
        }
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

test "syndra Q delays 0.6s with telegraph and spawns sphere, W grabs with tether and throws in arc, E launches sphere to stun" {
    const g = try c.testDuel(.syndra);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    try std.testing.expect(c.dyn(h).perm_u >= 80);

    // Q emits telegraph_ring and spawns Dark Sphere after 0.60s formation delay.
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_q_telegraph = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);
    try std.testing.expectEqual(@as(u8, 0), countSpheres(g, p));
    c.runSim(g, 0.55);
    try std.testing.expectEqual(@as(u8, 1), countSpheres(g, p));

    // W1 grabs the sphere with a slot-1 tether and opens recast window.
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.30);
    try std.testing.expect(c.dyn(h).recast.active());
    var saw_w_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.slot == 1 and f.owner.eql(p)) {
        saw_w_tether = true;
    };
    try std.testing.expect(saw_w_tether);

    // W2 throws the sphere in an arc with landing telegraph, dealing damage + slow on impact.
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_w_telegraph = false;
    var fq_w = g.w.query(&.{.fx});
    while (fq_w.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_w_telegraph = true;
    };
    try std.testing.expect(saw_w_telegraph);
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    // Place another sphere in cone and E launches it as a projectile to stun foe at range.
    g.teleport(foe, .{ .x = 7200, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.70);
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 7200, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_e_telegraph = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |r| if (r.get(.fx).kind == .telegraph_cone) {
        saw_e_telegraph = true;
    };
    try std.testing.expect(saw_e_telegraph);
    c.runSim(g, 0.55);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "syndra R fires 3 base + up to 4 active spheres staggered, drops spheres, and executes at 100 splinters" {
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
    c.runSim(g, 1.2);
    try std.testing.expect(!g.w.get(foe, .unit).?.alive);
}
