const c = @import("common.zig");
pub const def: c.data.HeroDef = .{
    .name = "格雷福斯",
    .title = "法外狂徒",
    .role = "射手",
    .lore = "一个被通缉的雇佣兵，挥舞着装填爆炸弹药的双管霰弹枪。",
    .passive = .{ "新命运", "普攻消耗弹药（最多2发，2秒填弹）并轰出呈锥形的散弹，能击退非英雄单位。" },
    .base = .{ .hp = 625, .mp = 325, .hp_regen = 8.0, .mp_regen = 8.0, .ad = 68, .armor = 33, .mr = 32, .attack_speed = 0.475, .ms = 340, .range = 425 },
    .per = .{ .hp = 106, .mp = 40, .hp_regen = 0.7, .mp_regen = 0.7, .ad = 3.0, .armor = 4.6, .mr = 2.05, .as_pct = 0.026 },
    .projectile_speed = 3000,
    .attack_windup_pct = 0,
    .visual_base = .darius,
    .resource = .ammo,
    .ammo_max = 2,
    .reload_time = 2.0,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .eclipse, .infinity_edge, .bloodthirster, .deaths_dance },
    .abilities = .{
        .{ .name = "Q", .desc = "发射一枚爆炸弹，在命中地形或达到最大射程后会引爆，并沿火药轨迹返回。", .kind = .special, .style = .bolt_phys, .cd = 13.0, .cd_per = 1.75, .mana = 80, .dmg = 50, .dmg_per = 25, .ad = 0.65, .dtype = .physical, .range = 800, .radius = 55, .speed = 2000, .windup = 0.25, .recover = 0.05 },
        .{ .name = "W", .desc = "投掷一颗烟雾弹造成魔法伤害，并生成一片烟云，使身处其中的敌人减速并失明4秒。", .kind = .special, .style = .zone_magic, .cd = 26.0, .cd_per = 2.0, .mana = 70, .dmg = 60, .dmg_per = 50, .ap = 0.60, .dtype = .magic, .range = 950, .radius = 250, .windup = 0.25, .recover = 0.05 },
        .{ .name = "E", .desc = "向前突进，填装1发子弹，重置普攻计时器，并获得可叠加的纯爷们护甲与魔抗加成。", .kind = .special, .style = .dash_strike, .cd = 16.0, .cd_per = 1.0, .mana = 40, .range = 375, .speed = 1350, .windup = 0.0, .recover = 0.05 },
        .{ .name = "R", .desc = "发射一颗强力榴弹并向后后坐。击中英雄或达到最大射程后呈锥形爆开造成物理伤害。", .kind = .special, .style = .ult_burst, .cd = 100.0, .cd_per = 20.0, .mana = 100, .dmg = 275, .dmg_per = 150, .ad = 1.50, .dtype = .physical, .range = 1100, .radius = 65, .speed = 2100, .windup = 0.25, .recover = 0.10 },
    },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const n = h.kit.dyn.stacks.count;
    if (n == 0) return;
    const stacks_f: f32 = @floatFromInt(n);
    const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[2]));
    s.armor += (4.0 + 3.0 * r) * stacks_f;
    s.mr += (2.0 + 1.5 * r) * stacks_f;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot == 2) if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
    return true;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const st = c.st(g, e).?.*;
    const u = c.unit(g, e).?;
    const pos = c.posOf(g, e);
    const base_angle = c.dirTo(pos, c.posOf(g, target)).angle();
    const primary_ratio = c.effect.levelLerp(h.level, 0.70, 1.05);
    const pellet_ratio = c.effect.levelLerp(h.level, 0.23, 0.34);
    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    const pellet_dmg = st.ad * pellet_ratio * (if (is_crit) (1.75 + st.crit_dmg) else 1.0);
    const offsets: []const f32 = if (is_crit) &.{ -0.28, -0.16, -0.06, 0.12, 0.24 } else &.{ -0.22, -0.08, 0.16 };
    const col = c.data.hero(h.kind).color;
    for (offsets) |ang_off| {
        const p_dir = c.Vec2.fromAngle(base_angle + ang_off);
        _ = c.spawnLinear(g, e, pos, null, pellet_dmg, .{ .start = pos.add(p_dir.mul(u.radius)), .dir = p_dir, .speed = 3000.0, .range = st.range + 60.0, .width = 24.0, .dtype = .physical, .flags = .{ .basic = true, .proc = true }, .pierce = false, .stop_on_wall = true, .color = col, .size = 18 });
    }
    return .{ .bonus = (primary_ratio - 1.0) * st.ad, .force_crit = is_crit, .hit_style = .bolt_phys };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.basic and !flags.ability) {
        h.cd[2] = @max(0.0, h.cd[2] - 0.5);
        if (h.kit.dyn.stacks.count > 0) h.kit.dyn.stacks.timer = 4.0;
        if (!flags.proc and tu.kind != .hero and !tu.kind.structure()) c.displaceUnit(g, dst, c.posOf(g, src), 45.0);
    }
    if (!flags.proc and (tu.kind == .hero or tu.kind.wild()) and h.kit.dyn.stacks.count > 0) h.kit.dyn.stacks.timer = 4.0;
}
fn killProj(g: *c.Game, ent: *c.Entity) void {
    if (ent.isNone()) return;
    if (g.w.get(ent.*, .proj) != null) g.w.kill(ent.*);
    ent.* = .none;
}
fn spawnVisualProj(g: *c.Game, src: c.Entity, start: c.Vec2, dir: c.Vec2, speed: f32, range: f32, width: f32, slot: u8, variant: u8, arc_h: f32, color: [3]f32) c.Entity {
    return c.spawnLinear(g, src, start, &c.data.hero(.graves).abilities[slot], 0, .{ .start = start, .dir = dir, .speed = speed, .range = range, .width = width, .dtype = .physical, .flags = .{}, .no_collide = true, .blockable = false, .reflectable = false, .arc_h = arc_h, .vfx_slot = slot, .vfx_variant = variant, .color = color, .size = 36 });
}
fn clampWCenter(pos: c.Vec2, cursor: c.Vec2) struct { center: c.Vec2, dir: c.Vec2, dist: f32, flight: f32 } {
    const dist = @min(cursor.sub(pos).len(), 950.0);
    const dir = c.dirTo(pos, cursor);
    return .{ .center = pos.add(dir.mul(dist)), .dir = dir, .dist = dist, .flight = c.std.math.clamp(dist / 2200.0, 0.18, 0.43) };
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const u = c.unit(g, e) orelse return;
    const dir = c.dirTo(pos, ctx.cursor);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const col = c.data.hero(h.kind).color;
    switch (ctx.spell.origin_slot) {
        0 => {
            const start = pos.add(dir.mul(u.radius));
            const travel = @max(100.0, 800.0 - u.radius);
            d.u[0..2].* = .{ 1, rank };
            d.pt[0..2].* = .{ start, dir };
            d.f[0..3].* = .{ 0.0, travel, 0.0 };
            killProj(g, &d.ent[0]);
            d.ent[0] = spawnVisualProj(g, e, start, dir, 2000.0, travel, 55.0, 0, 0, 0.0, col);
        },
        1 => {
            const w = clampWCenter(pos, ctx.cursor);
            d.f[3] = w.flight;
            d.f[5..8].* = .{ w.center.x, w.center.y, 60.0 + 50.0 * @as(f32, @floatFromInt(rank - 1)) + ctx.stats.ap * 0.60 };
            const travel = @max(1.0, w.dist - u.radius);
            _ = spawnVisualProj(g, e, pos.add(w.dir.mul(u.radius)), w.dir, travel / w.flight, travel, 30.0, 1, 0, 2.0, col);
            if ((d.u[4] & 0x02) == 0) g.fx(w.center, .{ .kind = .telegraph_ring, .dur = w.flight, .radius = 250.0, .team = u.team, .color = col });
        },
        2 => {
            _ = c.dashUnit(g, e, .{ .cursor = ctx.cursor, .range = 375.0, .speed = 1350.0, .slot = 255, .wall_mode = .cross_if_landable });
            d.u[5] = 1;
            if (d.u[7] < c.data.hero(h.kind).ammo_max) d.u[7] += 1;
            d.f[11] = 0.0;
            if (c.atk(g, e)) |at| at.cd = 0.0;
            _ = d.stacks.add(8, 4.0);
        },
        3 => {
            _ = c.dashUnit(g, e, .{ .cursor = pos.sub(dir.mul(300.0)), .range = 300.0, .speed = 1200.0, .slot = 255, .wall_mode = .cross_if_landable });
            const start = pos.add(dir.mul(u.radius));
            d.u[2..4].* = .{ 1, rank };
            d.pt[2..4].* = .{ start, dir };
            d.f[4] = 0.0;
            killProj(g, &d.ent[1]);
            d.ent[1] = spawnVisualProj(g, e, start, dir, 2100.0, 1100.0, 65.0, 3, 0, 0.0, col);
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    d.u[6] = d.stacks.count;
    if (g.aliveUnit(e) == null) {
        d.u[4..7].* = .{ 0, 0, 0 };
        killProj(g, &d.ent[0]);
        killProj(g, &d.ent[1]);
        tickSmokeZones(g, e);
        return;
    }
    if (d.u[5] != 0 and (c.mov(g, e) == null or c.mov(g, e).?.dash_t <= 0)) d.u[5] = 0;
    const team = c.teamOf(g, e);
    const col = c.data.hero(h.kind).color;
    const my_pos = c.posOf(g, e);
    for ([_]struct { slot: u8, bit: u8, rng: f32, wid: f32 }{ .{ .slot = 0, .bit = 0x01, .rng = 800.0, .wid = 55.0 }, .{ .slot = 1, .bit = 0x02, .rng = 0, .wid = 0 }, .{ .slot = 3, .bit = 0x04, .rng = 1100.0, .wid = 65.0 } }) |cfg| {
        if (h.cast.slot == cfg.slot) {
            if ((d.u[4] & cfg.bit) == 0) {
                d.u[4] |= cfg.bit;
                if (cfg.slot == 1) {
                    const w = clampWCenter(my_pos, h.cast.at);
                    g.fx(w.center, .{ .kind = .telegraph_ring, .dur = h.cast.t + w.flight + c.dt, .radius = 250.0, .team = team, .color = col });
                } else {
                    const dir = c.dirTo(my_pos, h.cast.at);
                    g.fx(my_pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = cfg.rng, .width = cfg.wid, .dir = dir.angle(), .to = my_pos.add(dir.mul(cfg.rng)), .team = team, .color = col });
                }
            }
        } else d.u[4] &= ~cfg.bit;
    }
    if (c.tickWindow(&d.f[3])) {
        const center = c.Vec2.init(d.f[5], d.f[6]);
        for (c.effect.queryCircle(g, e, team, center, 250.0, .{}).slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = d.f[7], .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
            _ = c.applyCc(g, e, dst, .slow, 0.35, 0.50);
            _ = c.applyCc(g, e, dst, .blind, 0.35, 1.0);
        }
        _ = c.spawnZone(g, e, center, 250.0, 4.0, .{ .tick_interval = 0.25, .slot = 1 });
        g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = 250.0, .a = &c.data.hero(h.kind).abilities[1], .src = e } });
    }
    tickSmokeZones(g, e);
    if (d.u[0] != 0) tickQ(g, e, h);
    if (d.u[2] != 0) tickR(g, e, h);
}
fn tickSmokeZones(g: *c.Game, e: c.Entity) void {
    const team = c.teamOf(g, e);
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.slot == 1) {
        for (c.effect.queryCircle(g, e, team, f.p, f.radius, .{}).slice()) |dst| {
            _ = c.applyCc(g, e, dst, .slow, 0.35, 0.50);
            _ = c.applyCc(g, e, dst, .blind, 0.35, 1.0);
        }
    };
}
fn sweepBolt(g: *c.Game, e: c.Entity, team: u8, origin: c.Vec2, dir: c.Vec2, prev_d: f32, next_d: f32, rad: f32, dmg: f32, style: c.data.Style, hero_out: ?*c.Entity) bool {
    const from = origin.add(dir.mul(prev_d));
    const to = origin.add(dir.mul(next_d));
    if (g.fields.checkProjectile(team, from, to, rad)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) return false;
    var best_along: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const up = r.get(.pos).p;
        if (c.Vec2.segDist(up, from, to) > rad + tu.radius) continue;
        const along = up.sub(origin).dot(dir);
        if (along < (if (prev_d <= 0.001) -tu.radius else prev_d) or along >= next_d) continue;
        if (hero_out != null and tu.kind == .hero) {
            if (along < best_along) {
                best_along = along;
                hero_out.?.* = r.e;
            }
        } else g.hit(.{ .src = e, .dst = r.e, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = style });
    }
    return true;
}
fn tickQ(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const r_f: f32 = @floatFromInt(@max(@as(u8, 1), d.u[1]) - 1);
    const bad = bonusAd(h, c.st(g, e).?.*);
    const q_ab = &c.data.hero(h.kind).abilities[0];
    const col = c.data.hero(h.kind).color;
    const origin = d.pt[0];
    const dir = d.pt[1];
    if (d.u[0] == 1) {
        const next_d = @min(d.f[1], d.f[0] + 2000.0 * c.dt);
        if (!sweepBolt(g, e, team, origin, dir, d.f[0], next_d, 55.0, 50.0 + 25.0 * r_f + bad * 0.65, .bolt_phys, null)) {
            killProj(g, &d.ent[0]);
            d.u[0] = 0;
            return;
        }
        const to = origin.add(dir.mul(next_d));
        const hit_wall = !g.nav.walkable(to);
        d.f[0] = next_d;
        if (hit_wall or next_d >= d.f[1]) {
            killProj(g, &d.ent[0]);
            d.u[0] = 2;
            d.f[1] = next_d;
            const delay: f32 = if (hit_wall) 0.25 else 1.00;
            d.f[2] = delay;
            const end_p = origin.add(dir.mul(next_d));
            const perp = c.Vec2.init(-dir.y, dir.x);
            if (next_d > 65.0) g.fx(origin, .{ .kind = .telegraph_rect, .dur = delay, .radius = next_d - 55.0, .width = 55.0, .dir = dir.angle(), .to = origin.add(dir.mul(next_d - 55.0)), .team = team, .color = col });
            g.fx(end_p.sub(perp.mul(250.0)), .{ .kind = .telegraph_rect, .dur = delay, .radius = 500.0, .width = 55.0, .dir = perp.angle(), .to = end_p.add(perp.mul(250.0)), .team = team, .color = col });
            g.emit(.{ .area = .{ .p = end_p, .dir = dir.angle(), .radius = 250.0, .a = q_ab, .src = e, .variant = if (hit_wall) 3 else 1 } });
            g.emit(.{ .area = .{ .p = origin.lerp(end_p, 0.5), .dir = dir.angle(), .radius = @max(50.0, next_d * 0.5), .a = q_ab, .src = e, .variant = if (hit_wall) 4 else 2 } });
        }
    } else if (d.u[0] == 2) {
        d.f[2] -= c.dt;
        if (d.f[2] > 0) return;
        d.u[0] = 0;
        const end_p = origin.add(dir.mul(d.f[1]));
        const perp = c.Vec2.init(-dir.y, dir.x);
        const det_dmg = 80.0 + 45.0 * r_f + bad * (0.55 + 0.15 * r_f);
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
            const rel = r.get(.pos).p.sub(origin);
            const along = rel.dot(dir);
            if ((along >= -tu.radius and along <= d.f[1] + tu.radius and @abs(rel.dot(perp)) <= 55.0 * 1.4 + tu.radius) or (@abs(along - d.f[1]) <= 55.0 + tu.radius and @abs(rel.dot(perp)) <= 250.0 + tu.radius)) g.hit(.{ .src = e, .dst = r.e, .amount = det_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .zone_phys });
        }
        g.emit(.{ .area = .{ .p = end_p, .dir = dir.angle(), .radius = 250.0, .a = q_ab, .src = e, .variant = 0 } });
        if (d.f[1] > 40.0) {
            _ = spawnVisualProj(g, e, end_p, dir.mul(-1.0), 3200.0, d.f[1], 55.0, 0, 1, 0.0, col);
            if (d.f[1] > 150.0) {
                g.emit(.{ .area = .{ .p = end_p.lerp(origin, 0.35), .dir = dir.angle(), .radius = d.f[1] * 0.25, .a = q_ab, .src = e, .variant = 5 } });
                g.emit(.{ .area = .{ .p = end_p.lerp(origin, 0.72), .dir = dir.angle(), .radius = d.f[1] * 0.25, .a = q_ab, .src = e, .variant = 6 } });
            }
        }
    }
}
fn tickR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);
    const r_f: f32 = @floatFromInt(@max(@as(u8, 1), d.u[3]) - 1);
    const bad = bonusAd(h, c.st(g, e).?.*);
    const origin = d.pt[2];
    const dir = d.pt[3];
    const next_d = @min(1100.0, d.f[4] + 2100.0 * c.dt);
    const shell_dmg = 275.0 + 150.0 * r_f + bad * 1.50;
    const cone_dmg = 200.0 + 120.0 * r_f + bad * 1.20;
    var hit_hero: c.Entity = .none;
    const blocked = !sweepBolt(g, e, team, origin, dir, d.f[4], next_d, 65.0, shell_dmg, .ult_burst, &hit_hero);
    if (!blocked and hit_hero.isNone()) {
        d.f[4] = next_d;
        if (next_d < 1100.0) return;
    }
    killProj(g, &d.ent[1]);
    d.u[2] = 0;
    if (blocked) return;
    if (!hit_hero.isNone()) g.hit(.{ .src = e, .dst = hit_hero, .amount = shell_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
    const cone_p = if (!hit_hero.isNone()) c.posOf(g, hit_hero) else origin.add(dir.mul(next_d));
    for (c.effect.queryCone(g, e, team, cone_p, dir.angle(), 800.0, 0.45, .{ .exclude = hit_hero }).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = cone_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
    g.emit(.{ .area = .{ .p = cone_p, .dir = dir.angle(), .radius = 800.0, .a = &c.data.hero(h.kind).abilities[3], .src = e } });
}
fn hasFxMatch(r: *const c.Rig, ring: bool, val: f32) bool {
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| if (if (ring) fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == val else fr.get(.fx).kind == .telegraph_rect and fr.get(.fx).width == val) return true;
    return false;
}
fn go(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "graves ammo reload, E True Grit+reload, Q T-powder telegraph+explosion, W lob+smoke zone, R recoil+cone" {
    if (comptime !@hasField(c.data.HeroKind, "graves")) return;
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.graves);
    defer r.deinit();
    r.maxFoe();
    const foe_pos = r.myPos().add(.{ .x = 300, .y = 0 });
    r.foeAt(foe_pos.x, foe_pos.y);
    const h = c.hero(r.g, r.me).?;
    try expect(h.kit.dyn.u[7] == 2);
    r.attack(r.foe);
    r.tick();
    try expect(c.atk(r.g, r.me).?.windup == 0 and h.kit.dyn.u[7] == 1);
    r.run(1.5);
    if (h.kit.dyn.u[7] > 0) r.run(1.5);
    r.stop();
    const armor0 = c.st(r.g, r.me).?.armor;
    go(&r, 2, foe_pos, 0.45);
    try expect(h.kit.dyn.u[7] >= 1 and h.kit.dyn.stacks.count >= 1 and h.kit.dyn.u[6] >= 1 and c.st(r.g, r.me).?.armor > armor0);
    go(&r, 1, foe_pos, 0.15);
    try expect(hasFxMatch(&r, true, 250.0));
    r.run(0.55);
    try expect(r.hasBuff(r.foe, .slow) and r.hasBuff(r.foe, .blind) and for (r.g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.left > 0 and fld.owner.eql(r.me) and fld.slot == 1) break true;
    } else false);
    const hp_q = r.foeHp(r.foe);
    go(&r, 0, foe_pos, 0.15);
    try expect(r.hasFx(.telegraph_rect));
    r.run(1.6);
    try expect(r.foeHp(r.foe) < hp_q);
    const pos_r = r.myPos();
    const hp_r = r.foeHp(r.foe);
    go(&r, 3, foe_pos, 0.15);
    try expect(hasFxMatch(&r, false, 65.0));
    r.run(0.75);
    try expect(r.myPos().dist(pos_r) > 50.0 and r.foeHp(r.foe) < hp_r);
}
