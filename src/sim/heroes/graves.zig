//! Graves — The Outlaw (Clean-room hero kit).
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const q_speed: f32 = 2000.0;
const q_range: f32 = 800.0;
const q_width: f32 = 55.0;
const q_det_radius: f32 = 180.0;
const q_wall_delay: f32 = 0.25;
const q_range_delay: f32 = 1.00;

const w_range: f32 = 950.0;
const w_radius: f32 = 250.0;
const w_dur: f32 = 4.0;
const w_slow: f32 = 0.50;

const e_range: f32 = 375.0;
const e_speed: f32 = 1350.0;
const e_cd_on_hit: f32 = 0.5;
const grit_cap: u8 = 8;
const grit_dur: f32 = 4.0;

const r_speed: f32 = 2100.0;
const r_range: f32 = 1100.0;
const r_width: f32 = 65.0;
const r_cone_range: f32 = 800.0;
const r_cone_half: f32 = 0.45;
const r_recoil_range: f32 = 300.0;
const r_recoil_speed: f32 = 1200.0;

pub const def: data.HeroDef = .{
    .name = "Graves",
    .title = "The Outlaw",
    .role = "Marksman",
    .lore = "A wanted mercenary wielding a double-barreled shotgun loaded with explosive shells.",
    .passive = .{
        "New Destiny",
        "Basic attacks consume shells (max 2, 2s reload) and blast a cone of pellets that knock back non-heroes.",
    },
    .base = .{
        .hp = 625,
        .mp = 325,
        .hp_regen = 8.0,
        .mp_regen = 8.0,
        .ad = 68,
        .armor = 33,
        .mr = 32,
        .attack_speed = 0.475,
        .ms = 340,
        .range = 425,
    },
    .per = .{
        .hp = 106,
        .mp = 40,
        .hp_regen = 0.7,
        .mp_regen = 0.7,
        .ad = 3.0,
        .armor = 4.6,
        .mr = 2.05,
        .as_pct = 0.026,
    },
    .projectile_speed = 3000,
    .visual_base = .grit,
    .resource = .ammo,
    .ammo_max = 2,
    .reload_time = 2.0,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .berserkers,
        .eclipse,
        .infinity_edge,
        .bloodthirster,
        .deaths_dance,
    },
    .abilities = .{
        .{
            .name = "End of the Line",
            .desc = "Fires an explosive round that detonates and returns along its powder trail after hitting terrain or max range.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 13.0,
            .cd_per = 1.75,
            .mana = 80,
            .dmg = 50,
            .dmg_per = 25,
            .ad = 0.65,
            .dtype = .physical,
            .range = 800,
            .radius = 55,
            .speed = 2000,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Smoke Screen",
            .desc = "Launches a smoke canister dealing magic damage and creating a cloud that slows and blinds enemies inside for 4s.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 26.0,
            .cd_per = 2.0,
            .mana = 70,
            .dmg = 60,
            .dmg_per = 50,
            .ap = 0.60,
            .dtype = .magic,
            .range = 950,
            .radius = 250,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Quickdraw",
            .desc = "Dashes forward, reloads 1 shell, resets attack timer, and grants a stacking True Grit armor and MR buff.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 16.0,
            .cd_per = 1.0,
            .mana = 40,
            .range = 375,
            .speed = 1350,
            .windup = 0.0,
            .recover = 0.05,
        },
        .{
            .name = "Collateral Damage",
            .desc = "Fires an explosive shell and recoils backward. Explodes into a cone of shrapnel upon hitting a hero or max range.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 100.0,
            .cd_per = 20.0,
            .mana = 100,
            .dmg = 275,
            .dmg_per = 150,
            .ad = 1.50,
            .dtype = .physical,
            .range = 1100,
            .radius = 65,
            .speed = 2100,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const n = h.kit.dyn.stacks.count;
    if (n > 0) {
        const stacks_f: f32 = @floatFromInt(n);
        const r: f32 = @floatFromInt(@max(@as(u8, 1), h.rank[2]));
        s.armor += (4.0 + 3.0 * r) * stacks_f;
        s.mr += (2.0 + 1.5 * r) * stacks_f;
    }
}

pub fn canCast(g: *Game, e: Entity, _: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 2) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return false;
    }
    return true;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const st = g.w.get(e, .stats).?.*;
    const u = g.w.get(e, .unit).?;
    const pos = c.posOf(g, e);
    const tpos = c.posOf(g, target);
    const base_angle = c.dirTo(pos, tpos).angle();

    const primary_ratio = c.effect.levelLerp(h.level, 0.70, 1.05);
    const pellet_ratio = c.effect.levelLerp(h.level, 0.23, 0.34);
    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    const crit_scale: f32 = if (is_crit) (1.75 + st.crit_dmg) else 1.0;
    const pellet_dmg = st.ad * pellet_ratio * crit_scale;

    const spread_normal = [_]f32{ -0.22, -0.08, 0.16 };
    const spread_crit = [_]f32{ -0.28, -0.16, -0.06, 0.12, 0.24 };
    const offsets: []const f32 = if (is_crit) &spread_crit else &spread_normal;
    const col = data.hero(h.kind).color;

    for (offsets) |ang_off| {
        const p_dir = Vec2.fromAngle(base_angle + ang_off);
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = u.team,
            .start = pos.add(p_dir.mul(u.radius)),
            .dir = p_dir,
            .speed = 3000.0,
            .range = st.range + 60.0,
            .width = 24.0,
            .dmg = pellet_dmg,
            .dtype = .physical,
            .flags = .{ .basic = true, .proc = true },
            .pierce = false,
            .stop_on_wall = true,
            .color = col,
            .size = 18,
        });
    }

    return .{
        .bonus = (primary_ratio - 1.0) * st.ad,
        .force_crit = is_crit,
        .hit_style = .bolt_phys,
    };
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (flags.basic and !flags.ability) {
        h.cd[2] = @max(0.0, h.cd[2] - e_cd_on_hit);
        if (h.kit.dyn.stacks.count > 0) h.kit.dyn.stacks.timer = grit_dur;
        if (!flags.proc and tu.kind != .hero and !tu.kind.structure()) {
            c.effect.displaceUnit(g, dst, c.posOf(g, src), 45.0);
        }
    }
    if (!flags.proc and (tu.kind == .hero or tu.kind.wild()) and h.kit.dyn.stacks.count > 0) {
        h.kit.dyn.stacks.timer = grit_dur;
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const dir = c.dirTo(pos, ctx.cursor);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const r_f: f32 = @floatFromInt(rank - 1);

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: End of the Line — linear shot that returns & detonates after terrain hit or max range.
            h.kit.dyn.u[0] = 1;
            h.kit.dyn.u[1] = rank;
            h.kit.dyn.pt[0] = pos.add(dir.mul(u.radius));
            h.kit.dyn.pt[1] = dir;
            h.kit.dyn.f[0] = 0.0;
            h.kit.dyn.f[1] = q_range;
            h.kit.dyn.f[2] = 0.0;
        },
        1 => {
            // W: Smoke Screen — impact magic damage + ground zone applying slow and blind.
            const to = ctx.cursor.sub(pos);
            const dist = @min(to.len(), w_range);
            const center = pos.add(dir.mul(dist));
            const w_dmg = 60.0 + 50.0 * r_f + ctx.stats.ap * 0.60;
            const targets = c.effect.queryCircle(g, e, u.team, center, w_radius, .{});
            for (targets.slice()) |dst| {
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = w_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = .zone_magic,
                });
                _ = c.effect.applyCc(g, e, dst, .slow, 0.35, w_slow);
                _ = c.effect.applyCc(g, e, dst, .blind, 0.35, 1.0);
            }
            _ = g.fields.spawnGroundZone(e, u.team, center, w_radius, w_dur, 0.25, 0.0, .magic);
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = e } });
        },
        2 => {
            // E: Quickdraw — short dash, +1 shell in dyn.u[7], attack reset, True Grit stack.
            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = e_range,
                .speed = e_speed,
                .slot = 255,
                .wall_mode = .cross_if_landable,
            });
            const max_ammo = data.hero(h.kind).ammo_max;
            if (h.kit.dyn.u[7] < max_ammo) h.kit.dyn.u[7] += 1;
            h.kit.dyn.f[11] = 0.0;
            if (g.w.get(e, .attack)) |at| at.cd = 0.0;
            _ = h.kit.dyn.stacks.add(grit_cap, grit_dur);
        },
        3 => {
            // R: Collateral Damage — backward recoil dash + heavy piercing shell exploding into cone shrapnel.
            _ = c.effect.dashUnit(g, e, .{
                .cursor = pos.sub(dir.mul(r_recoil_range)),
                .range = r_recoil_range,
                .speed = r_recoil_speed,
                .slot = 255,
                .wall_mode = .cross_if_landable,
            });
            h.kit.dyn.u[2] = 1;
            h.kit.dyn.u[3] = rank;
            h.kit.dyn.pt[2] = pos.add(dir.mul(u.radius));
            h.kit.dyn.pt[3] = dir;
            h.kit.dyn.f[4] = 0.0;
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = &h.kit.dyn;
    d.stacks.tick(c.dt);
    tickSmokeZones(g, e);
    if (d.u[0] != 0) tickQ(g, e, h);
    if (d.u[2] != 0) tickR(g, e, h);
}

fn tickSmokeZones(g: *Game, e: Entity) void {
    const u = g.w.get(e, .unit) orelse return;
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        const targets = c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{});
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.35, w_slow);
            _ = c.effect.applyCc(g, e, dst, .blind, 0.35, 1.0);
        }
    }
}

fn tickQ(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = &h.kit.dyn;
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const rank = @max(@as(u8, 1), d.u[1]);
    const r_f: f32 = @floatFromInt(rank - 1);
    const bad = bonusAd(h, st);

    if (d.u[0] == 1) {
        const origin = d.pt[0];
        const dir = d.pt[1];
        const prev_d = d.f[0];
        const next_d = @min(d.f[1], prev_d + q_speed * c.dt);
        const from = origin.add(dir.mul(prev_d));
        const to = origin.add(dir.mul(next_d));

        if (g.fields.checkProjectile(u.team, from, to, q_width)) |hit| {
            if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
                d.u[0] = 0;
                return;
            }
        }

        const q_dmg = 50.0 + 25.0 * r_f + bad * 0.65;
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
            const up = r.get(.pos).p;
            if (Vec2.segDist(up, from, to) > q_width + tu.radius) continue;
            const along = up.sub(origin).dot(dir);
            const min_along: f32 = if (prev_d <= 0.001) -tu.radius else prev_d;
            if (along >= min_along and along < next_d) {
                g.hit(.{
                    .src = e,
                    .dst = r.e,
                    .amount = q_dmg,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .style = .bolt_phys,
                });
            }
        }

        const hit_wall = !g.nav.walkable(to);
        d.f[0] = next_d;
        if (hit_wall or next_d >= d.f[1]) {
            d.u[0] = 2;
            d.f[1] = next_d;
            d.f[2] = if (hit_wall) q_wall_delay else q_range_delay;
        }
    } else if (d.u[0] == 2) {
        d.f[2] -= c.dt;
        if (d.f[2] > 0) return;
        d.u[0] = 0;

        const origin = d.pt[0];
        const dir = d.pt[1];
        const end_p = origin.add(dir.mul(d.f[1]));
        const perp = Vec2.init(-dir.y, dir.x);
        const det_dmg = 80.0 + 45.0 * r_f + bad * (0.55 + 0.15 * r_f);

        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const tu = r.get(.unit);
            if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
            const up = r.get(.pos).p;
            const rel = up.sub(origin);
            const along = rel.dot(dir);
            const in_trail = along >= -tu.radius and along <= d.f[1] + tu.radius and @abs(rel.dot(perp)) <= q_width * 1.4 + tu.radius;
            const in_end = up.dist(end_p) <= q_det_radius + tu.radius;
            if (in_trail or in_end) {
                g.hit(.{
                    .src = e,
                    .dst = r.e,
                    .amount = det_dmg,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .style = .zone_phys,
                });
            }
        }
        g.fx(end_p, .{ .kind = .burst, .dur = 0.35, .radius = q_det_radius, .color = data.hero(h.kind).color });
    }
}

fn tickR(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = &h.kit.dyn;
    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const rank = @max(@as(u8, 1), d.u[3]);
    const r_f: f32 = @floatFromInt(rank - 1);
    const bad = bonusAd(h, st);

    const origin = d.pt[2];
    const dir = d.pt[3];
    const prev_d = d.f[4];
    const next_d = @min(r_range, prev_d + r_speed * c.dt);
    const from = origin.add(dir.mul(prev_d));
    const to = origin.add(dir.mul(next_d));

    if (g.fields.checkProjectile(u.team, from, to, r_width)) |hit| {
        if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
            d.u[2] = 0;
            return;
        }
    }

    const shell_dmg = 275.0 + 150.0 * r_f + bad * 1.50;
    const cone_dmg = 200.0 + 120.0 * r_f + bad * 1.20;

    var hit_hero: Entity = .none;
    var hit_hero_along: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const up = r.get(.pos).p;
        if (Vec2.segDist(up, from, to) > r_width + tu.radius) continue;
        const along = up.sub(origin).dot(dir);
        const min_along: f32 = if (prev_d <= 0.001) -tu.radius else prev_d;
        if (along < min_along or along >= next_d) continue;

        if (tu.kind == .hero) {
            if (along < hit_hero_along) {
                hit_hero_along = along;
                hit_hero = r.e;
            }
        } else {
            g.hit(.{
                .src = e,
                .dst = r.e,
                .amount = shell_dmg,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .style = .ult_burst,
            });
        }
    }

    if (!hit_hero.isNone()) {
        d.u[2] = 0;
        g.hit(.{
            .src = e,
            .dst = hit_hero,
            .amount = shell_dmg,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .style = .ult_burst,
        });
        const det_pos = c.posOf(g, hit_hero);
        detonateRCone(g, e, u.team, h, det_pos, dir.angle(), cone_dmg, hit_hero);
        return;
    }

    d.f[4] = next_d;
    if (next_d >= r_range) {
        d.u[2] = 0;
        detonateRCone(g, e, u.team, h, to, dir.angle(), cone_dmg, .none);
    }
}

fn detonateRCone(g: *Game, src: Entity, team: u8, h: *const comp.Hero, center: Vec2, angle: f32, dmg: f32, exclude: Entity) void {
    const targets = c.effect.queryCone(g, src, team, center, angle, r_cone_range, r_cone_half, .{ .exclude = exclude });
    for (targets.slice()) |dst| {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = dmg,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .style = .ult_burst,
        });
    }
    g.emit(.{ .area = .{ .p = center, .dir = angle, .radius = r_cone_range, .a = &data.hero(h.kind).abilities[3], .src = src } });
}

const std = c.std;

test "graves ammo reload, E True Grit+reload, Q double explosion, W smoke zone, R recoil+cone" {
    if (comptime @hasField(data.HeroKind, "graves")) {
        const g = try c.testDuel(.graves);
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.tick();

        const spot = c.posOf(g, p);
        const foe_pos = spot.add(.{ .x = 300, .y = 0 });
        g.teleport(foe, foe_pos);
        g.tick();

        const h = g.w.get(p, .hero).?;
        try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[7]);

        // Fire 2 basic attacks to empty shells and trigger reload.
        g.command(p, .{ .attack = foe });
        c.runSim(g, 1.5);
        if (h.kit.dyn.u[7] > 0) c.runSim(g, 1.5);

        const armor0 = g.w.get(p, .stats).?.armor;
        g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
        c.runSim(g, 0.45);
        try std.testing.expect(h.kit.dyn.u[7] >= 1);
        try std.testing.expect(h.kit.dyn.stacks.count >= 1);
        try std.testing.expect(g.w.get(p, .stats).?.armor > armor0);

        // W smoke screen slows and blinds foe.
        g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
        c.runSim(g, 0.6);
        const fb = g.w.get(foe, .buffs).?;
        try std.testing.expect(fb.has(.slow) and fb.has(.blind));

        // Q double hit + R recoil.
        const hp_before_q = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
        c.runSim(g, 1.6);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_q);

        const pos_before_r = c.posOf(g, p);
        const hp_before_r = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
        c.runSim(g, 0.8);
        try std.testing.expect(c.posOf(g, p).dist(pos_before_r) > 50.0);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
    }
}
