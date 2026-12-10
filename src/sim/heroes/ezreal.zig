//! Ezreal — The Prodigal Explorer (Clean-room hero kit).
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_cap: u8 = 5;
const passive_dur: f32 = 6.0;
const passive_as_per_stack: f32 = 0.10;

const q_cd_refund: f32 = 1.5;

const w_speed: f32 = 1700.0;
const w_width: f32 = 60.0;
const w_range: f32 = 1200.0;
const w_mark_dur: f32 = 4.0;
const w_mana_refund: f32 = 60.0;

const e_bolt_range: f32 = 750.0;
const e_bolt_speed: f32 = 2000.0;
const e_blink_speed: f32 = 25000.0;

const r_range: f32 = 22000.0;
const r_speed: f32 = 2000.0;
const r_width: f32 = 160.0;

pub const def: data.HeroDef = .{
    .name = "Ezreal",
    .title = "The Prodigal Explorer",
    .role = "Marksman",
    .lore = "A dashing adventurer gifted in the arcane arts, weaving mystic bolts across any battlefield.",
    .passive = .{
        "Rising Spell Force",
        "Landing abilities grants stacking +10% attack speed for 6s (up to 5 stacks).",
    },
    .base = .{
        .hp = 600,
        .mp = 375,
        .hp_regen = 4.0,
        .mp_regen = 8.5,
        .ad = 62,
        .armor = 24,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 325,
        .range = 550,
    },
    .per = .{
        .hp = 102,
        .mp = 70,
        .hp_regen = 0.65,
        .mp_regen = 0.65,
        .ad = 2.75,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.025,
    },
    .projectile_speed = 2000,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .ionian_boots,
        .trinity_force,
        .spear_shojin,
        .eclipse,
        .bloodthirster,
    },
    .abilities = .{
        .{
            .name = "Mystic Shot",
            .desc = "Fires a bolt dealing physical damage, applying on-hit effects and reducing all ability cooldowns by 1.5s.",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 5.5,
            .cd_per = 0.25,
            .mana = 28,
            .dmg = 20,
            .dmg_per = 25,
            .ad = 1.30,
            .ap = 0.15,
            .dtype = .physical,
            .range = 1200,
            .radius = 60,
            .speed = 2000,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Essence Flux",
            .desc = "Fires an orb that sticks to the first enemy hero, monster, or structure for 4s. Next hit detonates it for magic damage and mana refund.",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 8.0,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 55,
            .ad = 1.00,
            .ap = 0.70,
            .dtype = .magic,
            .range = 1200,
            .radius = 60,
            .speed = 1700,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Arcane Shift",
            .desc = "Blinks to target location and fires a homing magic bolt at the nearest enemy, prioritizing Essence Flux marks.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 26.0,
            .cd_per = 3.0,
            .mana = 70,
            .dmg = 80,
            .dmg_per = 50,
            .ad = 0.60,
            .ap = 0.75,
            .dtype = .magic,
            .range = 475,
            .radius = 750,
            .speed = 2000,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Trueshot Barrage",
            .desc = "Fires a global piercing energy wave dealing heavy magic damage along its path.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120.0,
            .cd_per = 15.0,
            .mana = 100,
            .dmg = 350,
            .dmg_per = 200,
            .ad = 1.00,
            .ap = 0.90,
            .dtype = .magic,
            .range = 22000,
            .radius = 160,
            .speed = 2000,
            .pierce = true,
            .windup = 1.0,
            .recover = 0.10,
        },
    },
};

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn wDetonationDamage(h: *const comp.Hero, st: data.Stats, rank: u8) f32 {
    const r: f32 = @floatFromInt(@max(@as(u8, 1), rank) - 1);
    const ap_ratio: f32 = 0.70 + 0.05 * r;
    return 80.0 + 55.0 * r + bonusAd(h, st) * 1.00 + st.ap * ap_ratio;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const n = h.kit.dyn.stacks.count;
    if (n > 0) s.as_pct += passive_as_per_stack * @as(f32, @floatFromInt(n));
}

pub fn canCast(g: *Game, e: Entity, _: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 2) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return false;
    }
    return true;
}

pub fn onAbilityCast(_: *Game, _: Entity, h: *comp.Hero, slot: u8) void {
    h.kit.dyn.u[1] = slot;
}

fn clearProj(g: *Game, ent: *Entity) void {
    if (!ent.isNone()) {
        if (g.w.get(ent.*, .proj) != null) g.w.kill(ent.*);
        ent.* = .none;
    }
}

fn clearVisualQ(g: *Game, h: *comp.Hero, dst_pos: Vec2) void {
    const d = &h.kit.dyn;
    var best_idx: ?usize = null;
    var best_d: f32 = c.std.math.floatMax(f32);
    for (2..4) |idx| {
        if (d.ent[idx].isNone()) continue;
        if (g.w.get(d.ent[idx], .proj) == null) {
            d.ent[idx] = .none;
            continue;
        }
        const dist = c.posOf(g, d.ent[idx]).dist(dst_pos);
        if (dist < best_d) {
            best_d = dist;
            best_idx = idx;
        }
    }
    if (best_idx) |idx| {
        g.w.kill(d.ent[idx]);
        d.ent[idx] = .none;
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
    const bad = bonusAd(h, ctx.stats);

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Mystic Shot — linear physical bolt applying on-hit effects (.basic + .ability).
            const start = pos.add(dir.mul(u.radius));
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = ctx.spell.def.speed,
                .range = ctx.spell.def.range,
                .width = ctx.spell.def.radius,
                .dmg = ctx.dmg,
                .dtype = .physical,
                .flags = .{ .basic = true, .ability = true },
                .pierce = false,
                .ability = null,
                .color = ctx.spell.def.color,
                .size = 34,
            });
            // Paired visual-only projectile so .zon Q .proj renders while keeping flags.basic on hit.
            const vis_q = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = ctx.spell.def.speed,
                .range = ctx.spell.def.range,
                .width = ctx.spell.def.radius,
                .dmg = 0,
                .dtype = .physical,
                .flags = .{},
                .pierce = true,
                .no_collide = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 34,
            });
            if (h.kit.dyn.ent[2].isNone() or g.w.get(h.kit.dyn.ent[2], .proj) == null) {
                h.kit.dyn.ent[2] = vis_q;
            } else {
                clearProj(g, &h.kit.dyn.ent[3]);
                h.kit.dyn.ent[3] = vis_q;
            }
        },
        1 => {
            // W: Essence Flux — orb passing through minions to mark heroes, monsters, or structures.
            clearProj(g, &h.kit.dyn.ent[1]);
            const start = pos.add(dir.mul(u.radius));
            h.kit.dyn.pt[0] = start;
            h.kit.dyn.pt[1] = dir;
            h.kit.dyn.f[1] = w_range;
            h.kit.dyn.u[0] = rank;
            h.kit.dyn.ent[1] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = w_speed,
                .range = w_range,
                .width = w_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{},
                .pierce = true,
                .no_collide = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 38,
            });
        },
        2 => {
            // E: Arcane Shift — blink across terrain + homing magic bolt onto W mark or nearest enemy.
            const raw_len = ctx.cursor.sub(pos).len();
            const blink_dist = @min(ctx.spell.def.range, raw_len);
            const dest = g.nav.snap(pos.add(dir.mul(blink_dist)));
            _ = c.effect.dashUnit(g, e, .{
                .cursor = dest,
                .range = ctx.spell.def.range,
                .speed = e_blink_speed,
                .slot = 255,
                .wall_mode = .free,
            });
            const origin = if (dest.dist(pos) >= 1.0) dest else pos;
            const arrive_dir = if (dest.dist(pos) >= 1.0) dest.sub(pos).angle() else dir.angle();
            g.emit(.{ .area = .{ .p = origin, .dir = arrive_dir, .radius = 120, .a = ctx.spell.def, .src = e } });
            const tgt = findShiftTarget(g, e, u.team, h, origin);
            if (!tgt.isNone()) {
                const e_dmg = 80.0 + 50.0 * r_f + bad * 0.60 + ctx.stats.ap * 0.75;
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = origin,
                    .target = tgt,
                    .speed = e_bolt_speed,
                    .dmg = e_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 24,
                });
            }
        },
        3 => {
            // R: Trueshot Barrage — global piercing magic wave.
            const r_dmg = 350.0 + 200.0 * r_f + bad * 1.00 + ctx.stats.ap * 0.90;
            const start = pos.add(dir.mul(u.radius));
            g.emit(.{ .area = .{ .p = start, .dir = dir.angle(), .radius = r_width, .a = ctx.spell.def, .src = e } });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = r_speed,
                .range = r_range,
                .width = r_width,
                .dmg = r_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .size = 70,
            });
        },
        else => {},
    }
}

fn findShiftTarget(g: *Game, src: Entity, team: u8, h: *const comp.Hero, origin: Vec2) Entity {
    const marked = h.kit.dyn.ent[0];
    if (!marked.isNone() and h.kit.dyn.f[0] > 0) {
        if (g.targetable(marked, team) and !c.kits.realmIsolated(g, src, marked)) {
            if (g.w.get(marked, .unit)) |mu| {
                if (!mu.kind.structure()) {
                    const md = c.posOf(g, marked).dist(origin) - mu.radius;
                    if (md <= e_bolt_range) return marked;
                }
            }
        }
    }
    return c.nearestEnemy(g, src, origin, e_bolt_range);
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = &h.kit.dyn;
    d.stacks.tick(c.dt);

    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            d.f[0] = 0;
            d.ent[0] = .none;
        }
    }

    if (d.f[1] > 0) stepWOrb(g, e, h);
}

fn stepWOrb(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = &h.kit.dyn;
    const u = g.w.get(e, .unit) orelse return;
    const from = d.pt[0];
    const step = @min(w_speed * c.dt, d.f[1]);
    const to = from.add(d.pt[1].mul(step));

    if (g.fields.checkProjectile(u.team, from, to, w_width)) |hit| {
        if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) {
            clearProj(g, &d.ent[1]);
            d.f[1] = 0;
            return;
        }
    }

    var best: Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        // Essence Flux passes through minions/summons and sticks to heroes, monsters, and structures.
        if (!(tu.kind == .hero or tu.kind.wild() or tu.kind.structure())) continue;
        const up = r.get(.pos).p;
        if (Vec2.segDist(up, from, to) > w_width + tu.radius) continue;
        const proj_d = up.sub(from).dot(d.pt[1]);
        if (proj_d < best_d) {
            best_d = proj_d;
            best = r.e;
        }
    }

    if (!best.isNone()) {
        clearProj(g, &d.ent[1]);
        d.ent[0] = best;
        d.f[0] = w_mark_dur;
        d.f[1] = 0;
        _ = d.stacks.add(passive_cap, passive_dur);
        g.emit(.{ .area = .{ .p = c.posOf(g, best), .dir = d.pt[1].angle(), .radius = 95, .a = &def.abilities[1], .src = e, .variant = 1 } });
        return;
    }

    d.pt[0] = to;
    d.f[1] -= step;
    if (d.f[1] <= 0) {
        d.f[1] = 0;
        clearProj(g, &d.ent[1]);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, _: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (flags.proc) return;
    const d = &h.kit.dyn;

    if (flags.basic and flags.ability) {
        // Mystic Shot hit: reduce all ability cooldowns by 1.5s and add Rising Spell Force stack.
        for (&h.cd) |*cd| cd.* = @max(0.0, cd.* - q_cd_refund);
        _ = d.stacks.add(passive_cap, passive_dur);
        const dst_pos = c.posOf(g, dst);
        clearVisualQ(g, h, dst_pos);
        g.emit(.{ .area = .{ .p = dst_pos, .dir = c.dirTo(c.posOf(g, src), dst_pos).angle(), .radius = 85, .a = &def.abilities[0], .src = src } });
    } else if (flags.ability) {
        // E or R hit: add Rising Spell Force stack.
        _ = d.stacks.add(passive_cap, passive_dur);
    }

    // Pop Essence Flux mark on next basic attack or ability hit.
    if (!d.ent[0].isNone() and d.f[0] > 0 and dst.eql(d.ent[0])) {
        d.ent[0] = .none;
        d.f[0] = 0;
        const st = g.w.get(src, .stats).?.*;
        const w_dmg = wDetonationDamage(h, st, d.u[0]);
        g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = 0, .radius = 135, .a = &def.abilities[1], .src = src, .variant = 2 } });
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = w_dmg,
            .dtype = .magic,
            .flags = .{ .proc = true },
            .style = .bolt_magic,
        });
        _ = d.stacks.add(passive_cap, passive_dur);
        if (flags.ability) {
            const trig_slot: u8 = if (flags.basic) 0 else d.u[1];
            const trig_mana: f32 = if (trig_slot < 4) data.hero(h.kind).abilities[trig_slot].mana else 0.0;
            h.mp = @min(st.mp, h.mp + w_mana_refund + trig_mana);
        }
    }
}

test "ezreal Q cooldown reduction, W mark pop, E blink+bolt, R wave, passive AS" {
    if (comptime @hasField(data.HeroKind, "ezreal")) {
        const std = c.std;
        const g = try c.testDuel(.ezreal);
        defer g.destroy();

        const p = g.player;
        const foe = g.heroes[1][0];
        while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
        g.tick();

        const spot = c.posOf(g, p);
        const foe_pos = spot.add(.{ .x = 400, .y = 0 });
        g.teleport(foe, foe_pos);
        g.tick();

        // Put E on cooldown to observe Q's 1.5s CDR.
        const h = g.w.get(p, .hero).?;
        h.cd[2] = 10.0;
        const hp0 = g.w.get(foe, .health).?.hp;
        const stacks0 = h.kit.dyn.stacks.count;

        // Cast W then Q toward foe; verify W stick area (variant 1) + Q impact + W pop (variant 2).
        g.events.clearRetainingCapacity();
        g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
        c.runSim(g, 0.5);
        try std.testing.expect(h.kit.dyn.ent[0].eql(foe));
        try std.testing.expect(h.kit.dyn.ent[1].isNone());
        var saw_w_stick = false;
        for (g.events.items) |ev| {
            if (ev == .area and ev.area.variant == 1 and std.mem.eql(u8, ev.area.a.name, "Essence Flux")) {
                saw_w_stick = true;
            }
        }
        try std.testing.expect(saw_w_stick);

        g.events.clearRetainingCapacity();
        const mp_before_q = h.mp;
        g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
        c.runSim(g, 0.6);

        try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
        try std.testing.expect(h.cd[2] < 8.5);
        try std.testing.expect(h.kit.dyn.ent[0].isNone());
        try std.testing.expect(h.kit.dyn.ent[2].isNone());
        try std.testing.expect(h.mp > mp_before_q);
        try std.testing.expect(h.kit.dyn.stacks.count > stacks0);
        var saw_q_hit = false;
        var saw_w_pop = false;
        for (g.events.items) |ev| {
            if (ev == .area) {
                if (std.mem.eql(u8, ev.area.a.name, "Mystic Shot")) saw_q_hit = true;
                if (ev.area.variant == 2 and std.mem.eql(u8, ev.area.a.name, "Essence Flux")) saw_w_pop = true;
            }
        }
        try std.testing.expect(saw_q_hit and saw_w_pop);

        // Cast E blink + homing bolt and verify destination area + bolt hit.
        h.cd[2] = 0;
        h.cast_lock = 0;
        g.events.clearRetainingCapacity();
        const hp_before_e = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 2, .at = spot.add(.{ .x = 200, .y = 0 }) } });
        c.runSim(g, 0.6);
        try std.testing.expect(c.posOf(g, p).x > spot.x + 100.0);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_e);
        var saw_e_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and std.mem.eql(u8, ev.area.a.name, "Arcane Shift")) saw_e_area = true;
        }
        try std.testing.expect(saw_e_area);

        // Cast R wave and verify 1.0s windup -> launch area + piercing damage.
        h.cd[3] = 0;
        h.cast_lock = 0;
        g.events.clearRetainingCapacity();
        const hp_before_r = g.w.get(foe, .health).?.hp;
        g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
        c.runSim(g, 0.5);
        try std.testing.expect(g.w.get(foe, .health).?.hp >= hp_before_r);
        for (g.events.items) |ev| {
            if (ev == .area) try std.testing.expect(!std.mem.eql(u8, ev.area.a.name, "Trueshot Barrage"));
        }
        c.runSim(g, 1.0);
        try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
        var saw_r_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and std.mem.eql(u8, ev.area.a.name, "Trueshot Barrage")) saw_r_area = true;
        }
        try std.testing.expect(saw_r_area);
    }
}
