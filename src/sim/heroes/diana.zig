const c = @import("common.zig");

const moonlight_tag: f32 = 9201.0;

pub const def: c.data.HeroDef = .{
    .name = "黛安娜",
    .title = "皎月女神",
    .role = "刺客 / 战士",
    .lore = "手持新月弯刀，黛安娜作为皎月教派的战士战斗——这一信仰在巨神峰周围的土地上几乎被消灭殆尽。",
    .passive = .{ "月银之刃", "获得攻击速度加成，施放技能后该加成提升三倍，持续3秒。每3次基础攻击会顺劈附近敌人造成额外魔法伤害。" },
    .base = .{ .hp = 640, .mp = 375, .hp_regen = 6.5, .mp_regen = 8.0, .ad = 57, .armor = 31, .mr = 32, .attack_speed = 0.625, .ms = 345, .range = 150 },
    .per = .{ .hp = 109, .mp = 25, .hp_regen = 0.85, .mp_regen = 0.8, .ad = 3.0, .armor = 4.3, .mr = 2.05, .as_pct = 0.0225 },
    .projectile_speed = 0,
    .visual_base = .fiora,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .riftmaker, .zhonyas, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "新月打击", .desc = "释放一道弧形月光能量造成魔法伤害并施加月光效果3秒，使命中的敌人显形。", .kind = .special, .style = .arc_slash, .cd = 8, .cd_per = 0.5, .mana = 50, .dmg = 70, .dmg_per = 35, .ap = 0.70, .dtype = .magic, .range = 900, .radius = 185, .speed = 1900, .windup = 0.25, .recover = 0.1 },
        .{ .name = "苍白之瀑", .desc = "获得护盾并召唤3个环绕法球在敌人身上爆炸造成魔法伤害。引爆全部3个法球会刷新护盾。", .kind = .special, .style = .buff_shield, .cd = 15, .cd_per = 1.5, .mana = 40, .dmg = 20, .dmg_per = 12, .ap = 0.18, .dtype = .magic, .shield = 45, .shield_per = 15, .buff_dur = 5.0, .radius = 200, .windup = 0, .recover = 0 },
        .{ .name = "月神冲刺", .desc = "突进至敌人身旁造成魔法伤害。消耗月光效果可立即重置月神冲刺的冷却时间。", .kind = .special, .style = .dash_strike, .cd = 22, .cd_per = 2, .mana = 40, .dmg = 50, .dmg_per = 20, .ap = 0.60, .dtype = .magic, .range = 825, .radius = 120, .speed = 2100, .windup = 0, .recover = 0.1 },
        .{ .name = "月冕降临", .desc = "将附近敌人拉拢并减速，随后在1秒后召唤月光辉耀造成巨额魔法伤害，伤害随拉拢的敌方英雄数量提升。", .kind = .special, .style = .ult_control, .cd = 100, .cd_per = 10, .mana = 100, .dmg = 200, .dmg_per = 100, .ap = 0.60, .dtype = .magic, .radius = 475, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.0, .windup = 0.25, .recover = 0.15 },
    },
};

fn killQProj(g: *c.Game, d: *c.kits.DynState) void {
    if (!d.ent[3].isNone()) {
        g.w.kill(d.ent[3]);
        d.ent[3] = .none;
    }
}
fn findMoonlight(b: *const c.comp.Buffs, src: c.Entity) ?usize {
    for (b.list, 0..) |x, i| if (x.kind == .stats and x.dur == moonlight_tag and x.src.eql(src) and x.time > 0) return i;
    return null;
}
fn applyMoonlight(b: *c.comp.Buffs, src: c.Entity, cast_id: u8) void {
    const val: f32 = @floatFromInt(cast_id);
    if (findMoonlight(b, src)) |idx| {
        b.list[idx].value = val;
        b.list[idx].time = 3.0;
        return;
    }
    b.add(.{ .kind = .stats, .value = val, .time = 3.0, .dur = moonlight_tag, .src = src });
}
fn consumeAllMoonlight(g: *c.Game, src: c.Entity) void {
    var q = g.w.query(&.{ .buffs, .unit });
    while (q.next()) |r| if (findMoonlight(r.get(.buffs), src)) |idx| {
        const b = r.get(.buffs);
        b.list[idx] = .{};
        b.settle();
    };
}
fn nearestTargetToCursor(g: *c.Game, e: c.Entity, pos: c.Vec2, cursor: c.Vec2, range: f32) c.Entity {
    const team = c.teamOf(g, e);
    var best: c.Entity = .none;
    var bd: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - tu.radius > range) continue;
        const dc = tp.dist(cursor);
        if (dc < bd) {
            bd = dc;
            best = r.e;
        }
    }
    return best;
}
fn killOrbs(g: *c.Game, h: *c.comp.Hero) void {
    for (h.kit.dyn.ent[0..3]) |*oe| if (!oe.isNone()) {
        g.w.kill(oe.*);
        oe.* = .none;
    };
}
fn spawnMarkerProj(g: *c.Game, src: c.Entity, team: u8, start: c.Vec2, face: f32, dir: c.Vec2, dmg: f32, width: f32, size: f32, pierce: bool, a: *const c.data.Ability) c.Entity {
    return g.w.spawnWith(.{ .pos = c.comp.Position{ .p = start, .prev = start, .face = face }, .proj = c.comp.Projectile{ .src = src, .team = team, .speed = 0, .dmg = dmg, .dtype = .magic, .flags = .{ .ability = true }, .mode = .linear, .dir = dir, .left = 9999, .max_range = 9999, .width = width, .pierce = pierce, .ability = a, .color = a.color, .size = size, .no_collide = true, .origin_src = src } });
}
fn qBezier(pos: c.Vec2, at: c.Vec2, face: f32) struct { dist: f32, mid: c.Vec2, end: c.Vec2 } {
    const delta = at.sub(pos);
    const dist = c.std.math.clamp(delta.len(), 150.0, 900.0);
    const dir = if (delta.len() > 0.01) delta.norm() else c.Vec2.fromAngle(face);
    const end = pos.add(dir.mul(dist));
    return .{ .dist = dist, .mid = pos.lerp(end, 0.5).add(c.Vec2.init(dir.y, -dir.x).mul(dist * 0.30)), .end = end };
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const base = c.data.hero(h.kind).abilities[slot].mana;
    return if (slot == 1 or slot == 2) base + 5.0 * @as(f32, @floatFromInt(h.rank[slot] -| 1)) else base;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    s.as_pct += c.effect.levelLerp(h.level, 0.15, 0.3735) * (if (h.kit.dyn.f[1] > 0) @as(f32, 3.0) else 1.0);
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: u8) void {
    h.kit.dyn.f[1] = 3.0;
}
pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    return c.unit(g, e).?.alive and h.kit.dyn.u[0] >= 2;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.u[0] < 2) {
        h.kit.dyn.u[0] += 1;
        h.kit.dyn.f[0] = 3.5;
        return;
    }
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.f[0] = 0;
    const u = g.aliveUnit(e) orelse return;
    const cleave_dmg = c.effect.levelLerp(h.level, 20.0, 270.0) + 0.50 * c.st(g, e).?.ap;
    const center = c.posOf(g, e);
    g.fx(center, .{ .kind = .cone, .dur = 0.25, .radius = 225, .color = c.data.hero(h.kind).color, .dir = c.pos(g, e).?.face });
    for (c.effect.queryCircle(g, e, u.team, center, 225.0, .{}).slice()) |dst| if (!c.kits.realmIsolated(g, e, dst)) g.hit(.{ .src = e, .dst = dst, .amount = cleave_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
    if (c.unit(g, target)) |tu| if (tu.kind.structure() and g.targetable(target, u.team)) g.hit(.{ .src = e, .dst = target, .amount = cleave_dmg * 0.5, .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    const pos = c.posOf(g, e);
    return slot != 2 or !nearestTargetToCursor(g, e, pos, cursor orelse pos, 825.0).isNone();
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            const bz = qBezier(pos, ctx.cursor, c.pos(g, e).?.face);
            d.pt[0] = pos;
            d.pt[1] = bz.mid;
            d.pt[2] = bz.end;
            d.pt[3] = pos;
            d.f[2] = 0.0;
            d.f[3] = ctx.dmg;
            d.u[1] = 1;
            d.u[2] = (d.u[2] % 250) + 1;
            d.u[6] &= ~@as(u8, 0x01);
            g.fx(pos, .{ .kind = .bezier_arc, .dur = 0.42, .radius = bz.dist, .width = 24, .up = 0.72, .mid = bz.mid, .to = bz.end, .color = a.color });
            killQProj(g, d);
            const q_dir = bz.mid.sub(pos).norm();
            d.ent[3] = spawnMarkerProj(g, e, u.team, pos, q_dir.angle(), q_dir, ctx.dmg, 85, 60, true, a);
        },
        1 => {
            killOrbs(g, h);
            const sh = 45.0 + 15.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.30 * ctx.stats.ap + 0.09 * @max(0.0, ctx.stats.hp - (def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level - 1))));
            c.shieldUnit(g, e, sh, 5.0);
            d.f[4] = sh;
            d.f[5] = 5.0;
            d.f[9] = 0.0;
            d.u[3] = 0;
            for (0..3) |i| {
                const ang = @as(f32, @floatFromInt(i)) * (2.0 * c.std.math.pi / 3.0);
                const orb_p = pos.add(c.Vec2.fromAngle(ang).mul(165.0));
                const face = ang + c.std.math.pi * 0.5;
                d.ent[i] = spawnMarkerProj(g, e, u.team, orb_p, face, c.Vec2.fromAngle(face), 0, 32, 24, false, a);
            }
        },
        2 => {
            const tgt = nearestTargetToCursor(g, e, pos, ctx.cursor, 825.0);
            if (tgt.isNone()) return;
            const tp = c.posOf(g, tgt);
            const delta = tp.sub(pos);
            const dist = @min(825.0, delta.len());
            const dir_ang = if (dist > 1.0) delta.angle() else c.pos(g, e).?.face;
            var reset = if (c.buf(g, tgt)) |tb| findMoonlight(tb, e) != null else false;
            for (c.effect.queryRect(g, e, u.team, pos, dir_ang, dist, 95.0, .{}).slice()) |se| if (c.buf(g, se)) |sb| {
                reset = reset or findMoonlight(sb, e) != null;
            };
            if (c.dashHit(g, e, tp, 825.0, 2100.0, 95.0, a, ctx.dmg, .{}, .cross_if_landable) == 0 and pos.dist(tp) <= 220.0) g.hit(.{ .src = e, .dst = tgt, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .dash_strike });
            g.emit(.{ .area = .{ .p = pos, .dir = dir_ang, .radius = @max(dist, 160.0), .a = a, .src = e, .variant = 1 } });
            const dash_t = if (c.mov(g, e)) |m| m.dash_t else 0.0;
            if (dash_t > 0.02) {
                d.f[7] = dash_t;
                d.f[8] = dir_ang;
                d.u[7] = 1;
            } else {
                d.u[7] = 0;
                g.emit(.{ .area = .{ .p = tp, .dir = dir_ang, .radius = 140.0, .a = a, .src = e, .variant = 2 } });
            }
            if (reset) {
                consumeAllMoonlight(g, e);
                h.cd[2] = 0;
            }
        },
        3 => {
            d.u[6] &= ~@as(u8, 0x02);
            const slow_amt = 0.40 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            var pulled: u8 = 0;
            for (c.effect.queryCircle(g, e, u.team, pos, 475.0, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                c.displaceUnit(g, dst, pos, -220.0);
                _ = c.applyCc(g, e, dst, .slow, 2.0, slow_amt);
                if (c.unit(g, dst)) |du| if (du.kind == .hero) {
                    pulled += 1;
                };
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 475.0, .a = a, .src = e, .variant = 1 } });
            if (pulled > 0) {
                g.fx(pos, .{ .kind = .telegraph_ring, .dur = 1.0, .radius = 475, .team = u.team, .color = a.color });
                d.f[6] = 1.0;
                d.u[4] = pulled;
                d.u[5] = 1;
            }
        },
        else => {},
    }
}

fn hitQTargets(g: *c.Game, e: c.Entity, d: *c.kits.DynState, targets: c.effect.TargetList, cast_id: u8) void {
    const cid_f: f32 = @floatFromInt(cast_id);
    for (targets.slice()) |dst| {
        const db = c.buf(g, dst) orelse continue;
        if (findMoonlight(db, e)) |idx| if (db.list[idx].value == cid_f) continue;
        applyMoonlight(db, e, cast_id);
        if (c.unit(g, dst)) |du| du.reveal = @max(du.reveal, 3.0);
        g.hit(.{ .src = e, .dst = dst, .amount = d.f[3], .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = c.unit(g, e) orelse return;
    if (!u.alive) return;
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const pos = c.posOf(g, e);
    const abs = &c.data.hero(h.kind).abilities;
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if ((d.u[6] & 0x01) == 0) {
            d.u[6] |= 0x01;
            const bz = qBezier(pos, h.cast.at, c.pos(g, e).?.face);
            g.fx(pos, .{ .kind = .telegraph_bezier, .dur = 0.25, .radius = bz.dist, .width = 85, .inner = 185, .mid = bz.mid, .to = bz.end, .team = u.team, .color = abs[0].color });
        }
    } else if (h.cast.slot == 3 and h.cast.t > 0) {
        if ((d.u[6] & 0x02) == 0) {
            d.u[6] |= 0x02;
            g.fx(pos, .{ .kind = .telegraph_ring, .dur = 0.25, .radius = 475, .team = u.team, .color = abs[3].color });
        }
    } else if (d.u[6] != 0) d.u[6] = 0;

    if (c.tickWindow(&d.f[0])) d.u[0] = 0;
    d.f[1] = @max(0, d.f[1] - c.dt);
    if (d.u[1] == 1) {
        const prev_p = d.pt[3];
        const next_t = @min(1.0, d.f[2] + c.dt / 0.35);
        const ub = 1.0 - next_t;
        const next_p = d.pt[0].mul(ub * ub).add(d.pt[1].mul(2.0 * ub * next_t)).add(d.pt[2].mul(next_t * next_t));
        if (g.fields.checkProjectile(u.team, prev_p, next_p, 85.0)) |fhit| if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
            d.u[1] = 0;
            killQProj(g, d);
        };
        if (d.u[1] == 1) {
            const seg = next_p.sub(prev_p);
            const seg_ang = if (seg.len() > 0.01) seg.angle() else 0.0;
            if (!d.ent[3].isNone()) if (c.pos(g, d.ent[3])) |qp| {
                qp.p = next_p;
                qp.face = seg_ang;
            };
            hitQTargets(g, e, d, c.effect.queryRect(g, e, u.team, prev_p, seg_ang, seg.len(), 85.0, .{}), d.u[2]);
            if (next_t >= 1.0) {
                hitQTargets(g, e, d, c.effect.queryCircle(g, e, u.team, d.pt[2], 185.0, .{}), d.u[2]);
                g.emit(.{ .area = .{ .p = d.pt[2], .dir = seg_ang, .radius = 185, .a = &abs[0], .src = e } });
                killQProj(g, d);
                d.u[1] = 0;
            } else {
                d.f[2] = next_t;
                d.pt[3] = next_p;
            }
        }
    }
    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        if (d.f[5] > 0.05) {
            const w_ab = &abs[1];
            const orb_dmg = 20.0 + 12.0 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.rank[1]) -| 1)) + 0.18 * st.ap;
            d.f[9] += 5.0 * c.dt;
            for (d.ent[0..3], 0..) |*oe, i| {
                if (oe.isNone()) continue;
                const ang = d.f[9] + @as(f32, @floatFromInt(i)) * (2.0 * c.std.math.pi / 3.0);
                const orb_p = pos.add(c.Vec2.fromAngle(ang).mul(165.0));
                const prev_orb_p = if (c.pos(g, oe.*)) |op| op.p else orb_p;
                const wall = g.fields.checkProjectile(u.team, prev_orb_p, orb_p, 32.0) != null;
                if (wall or c.effect.queryCircle(g, e, u.team, orb_p, 85.0, .{}).slice().len > 0) {
                    if (!wall) {
                        _ = c.circleHit(g, e, orb_p, 150.0, w_ab, orb_dmg, .{}, .{});
                        g.emit(.{ .area = .{ .p = orb_p, .dir = ang, .radius = 150.0, .a = w_ab, .src = e, .variant = 1 } });
                    }
                    g.w.kill(oe.*);
                    oe.* = .none;
                    d.u[3] += 1;
                } else if (c.pos(g, oe.*)) |op| {
                    op.p = orb_p;
                    op.face = ang + c.std.math.pi * 0.5;
                }
            }
            if (d.u[3] >= 3) {
                c.shieldUnit(g, e, d.f[4], 5.0);
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 180.0, .a = w_ab, .src = e, .variant = 2 } });
                d.f[5] = 0;
            }
        } else {
            d.f[5] = 0;
            killOrbs(g, h);
        }
    }
    if (d.u[7] == 1) {
        d.f[7] -= c.dt;
        if (d.f[7] <= 0 or !(if (c.mov(g, e)) |m| m.dash_t > 0.001 else false)) {
            d.u[7] = 0;
            d.f[7] = 0;
            g.emit(.{ .area = .{ .p = pos, .dir = d.f[8], .radius = 140.0, .a = &abs[2], .src = e, .variant = 2 } });
        }
    }
    if (c.tickWindow(&d.f[6])) {
        d.u[5] = 0;
        const rk: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[3]) -| 1);
        const total_dmg = (200.0 + 100.0 * rk + 0.60 * st.ap) + (35.0 + 25.0 * rk + 0.15 * st.ap) * @as(f32, @floatFromInt(d.u[4] -| 1));
        _ = c.burstHit(g, e, pos, 475.0, &abs[3], total_dmg, .{ .variant = 2 });
    }
}

fn dianaRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.diana);
    r.maxFoe();
    r.foeAt(fx, 7000);
    return r;
}

test "diana Q applies Moonlight and E consumes mark to reset cooldown" {
    var r = try dianaRig(6850);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.10);
    try expect(r.hasFx(.telegraph_bezier));
    r.run(0.25);
    try expect(!h.kit.dyn.ent[3].isNone());
    r.run(0.40);
    try expect(r.foeHp(r.foe) < hp0 and h.kit.dyn.ent[3].isNone());
    const hp1 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.4);
    try expect(r.foeHp(r.foe) < hp1 and h.cd[2] == 0);
}

test "diana W spawns 3 orbs, refreshes shield on all 3 popping, and R pulls then crashes" {
    var r = try dianaRig(6560);
    defer r.deinit();
    const expect = c.std.testing.expect;
    const h = c.hero(r.g, r.me).?;
    const hp0 = r.foeHp(r.foe);
    r.cast(1, r.foePos());
    r.run(0.9);
    try expect(c.hp(r.g, r.me).?.shield > 0 and r.foeHp(r.foe) < hp0 and h.kit.dyn.u[3] == 3);
    r.foeAt(6750, 7000);
    const hp1 = r.foeHp(r.foe);
    r.cast(3, r.foePos());
    r.run(0.10);
    try expect(r.hasFx(.telegraph_ring));
    r.run(0.30);
    try expect(h.kit.dyn.u[5] == 1 and r.hasFx(.telegraph_ring));
    r.run(1.15);
    try expect(h.kit.dyn.u[5] == 0 and r.foeHp(r.foe) < hp1);
}

test "diana passive grants burst AS after cast and cleaves every 3rd attack" {
    var r = try dianaRig(6500);
    defer r.deinit();
    const as0 = c.st(r.g, r.me).?.as_pct;
    r.cast(1, r.foePos());
    r.tick();
    try c.std.testing.expect(c.st(r.g, r.me).?.as_pct > as0);
    const hp0 = r.foeHp(r.foe);
    r.attack(r.foe);
    r.run(2.5);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0);
}
