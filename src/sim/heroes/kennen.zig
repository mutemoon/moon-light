const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const storm_mark_dur: f32 = 6.0;
const storm_stun_dur: f32 = 1.25;
const storm_energy_restore: f32 = 25.0;
const w_range: f32 = 775.0;
const e_dur: f32 = 2.0;
const e_as_dur: f32 = 4.0;
const e_hit_radius: f32 = 150.0;
const r_dur: f32 = 3.0;
const r_interval: f32 = 0.5;
const r_radius: f32 = 550.0;

pub const def: data.HeroDef = .{
    .name = "Kennen",
    .title = "The Heart of the Tempest",
    .role = "Mage",
    .lore = "An ancient yordle guardian of balance who channels lightning through shurikens and tempests.",
    .passive = .{ "Mark of the Storm", "Abilities apply Storm marks for 6s. At 3 stacks, targets are stunned for 1.25s and Kennen restores 25 energy." },
    .base = .{
        .hp = 611,
        .mp = 200,
        .hp_regen = 5.6,
        .ad = 48,
        .armor = 29,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 550,
    },
    .per = .{
        .hp = 98,
        .hp_regen = 0.65,
        .ad = 3.75,
        .armor = 4.95,
        .mr = 1.3,
        .as_pct = 0.034,
    },
    .projectile_speed = 1700,
    .visual_base = .storm,
    .resource = .energy,
    .abilities = .{
        .{
            .name = "Thundering Shuriken",
            .desc = "Hurls a fast shuriken in a line, dealing magic damage to the first enemy hit.",
            .kind = .bolt,
            .style = .bolt_magic,
            .cd = 7,
            .cd_per = 0.75,
            .mana = 60,
            .dmg = 75,
            .dmg_per = 50,
            .ap = 0.75,
            .dtype = .magic,
            .range = 1050,
            .radius = 50,
            .speed = 1700,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Electrical Surge",
            .desc = "Passive: every 5th basic attack deals bonus magic damage and applies a Storm mark. Active: shocks all marked enemies in range.",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .cd_per = 1.75,
            .mana = 40,
            .dmg = 70,
            .dmg_per = 25,
            .ap = 0.80,
            .dtype = .magic,
            .range = w_range,
            .radius = w_range,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "Lightning Rush",
            .desc = "Becomes ghosted with massive decaying movement speed for 2s, damaging enemies passed through and gaining attack speed on exit.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 10,
            .cd_per = 1,
            .mana = 80,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.80,
            .dtype = .magic,
            .range = 200,
            .radius = 200,
        },
        .{
            .name = "Slicing Maelstrom",
            .desc = "Summons a 3s storm granting Armor/MR and striking nearby enemies every 0.5s with ramping lightning damage.",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .mana = 0,
            .dmg = 40,
            .dmg_per = 35,
            .ap = 0.225,
            .dtype = .magic,
            .range = r_radius,
            .radius = r_radius,
            .windup = 0.25,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .zhonyas, .rabadons, .void_staff, .liandrys },
};

fn findStormEntry(b: *comp.Buffs, src: Entity) ?*comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.dur <= -1.0) return x;
    }
    return null;
}

fn findStormEntryConst(b: *const comp.Buffs, src: Entity) ?*const comp.Buff {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.dur <= -1.0) return x;
    }
    return null;
}

fn unpackMeta(dur: f32) struct { e_id: u8, r_id: u8, r_hits: u8 } {
    const code: u32 = @intFromFloat(@round(-dur - 1.0));
    return .{
        .e_id = @intCast((code >> 12) & 0xFF),
        .r_id = @intCast((code >> 4) & 0xFF),
        .r_hits = @intCast(code & 0xF),
    };
}

fn packMeta(e_id: u8, r_id: u8, r_hits: u8) f32 {
    const code: u32 = (@as(u32, e_id) << 12) | (@as(u32, r_id) << 4) | @as(u32, r_hits & 0xF);
    return -@as(f32, @floatFromInt(code)) - 1.0;
}

fn hasStormMark(g: *const Game, src: Entity, dst: Entity) bool {
    const b = g.w.get(dst, .buffs) orelse return false;
    const x = findStormEntryConst(b, src) orelse return false;
    return x.time > 0 and x.value >= 1.0;
}

fn stormStacks(g: *const Game, src: Entity, dst: Entity) u8 {
    const b = g.w.get(dst, .buffs) orelse return 0;
    const x = findStormEntryConst(b, src) orelse return 0;
    if (x.time <= 0 or x.value < 1.0) return 0;
    return @intFromFloat(x.value);
}

fn applyStormMark(g: *Game, src: Entity, dst: Entity) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure() or c.kits.realmIsolated(g, src, dst)) return;
    const b = g.w.get(dst, .buffs) orelse return;
    if (findStormEntry(b, src)) |x| {
        x.value += 1.0;
        x.time = storm_mark_dur;
        if (x.value >= 3.0) {
            const meta = unpackMeta(x.dur);
            if (meta.e_id == 0 and meta.r_id == 0) {
                x.* = .{};
                b.settle();
            } else {
                x.value = 0;
                x.time = @min(x.time, 3.5);
            }
            _ = c.effect.applyCc(g, src, dst, .stun, storm_stun_dur, 0);
            if (g.w.get(src, .hero)) |sh| {
                if (data.hero(sh.kind).resource == .energy) {
                    const max_e = if (g.w.get(src, .stats)) |st| st.mp else data.hero(sh.kind).base.mp;
                    sh.mp = @min(max_e, sh.mp + storm_energy_restore);
                }
            }
        }
    } else {
        b.add(.{ .kind = .stats, .value = 1.0, .time = storm_mark_dur, .dur = -1.0, .src = src });
    }
}

fn nextCastId(cur: u8) u8 {
    return if (cur == 0 or cur >= 200) 1 else cur + 1;
}

fn sweepE(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    const e_id = h.kit.dyn.u[2];
    const dmg = h.kit.dyn.f[2];
    const targets = c.effect.queryCircle(g, e, u.team, pos, e_hit_radius, .{});
    for (targets.slice()) |dst| {
        const b = g.w.get(dst, .buffs) orelse continue;
        if (findStormEntry(b, e)) |x| {
            var meta = unpackMeta(x.dur);
            if (meta.e_id == e_id) continue;
            meta.e_id = e_id;
            x.dur = packMeta(meta.e_id, meta.r_id, meta.r_hits);
            x.time = @max(x.time, 2.5);
        } else {
            b.add(.{ .kind = .stats, .value = 0, .time = 2.5, .dur = packMeta(e_id, 0, 0), .src = e });
        }
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_haste });
    }
}

fn pulseR(g: *Game, e: Entity, h: *comp.Hero) void {
    const u = g.aliveUnit(e) orelse return;
    const pos = c.posOf(g, e);
    const r_id = h.kit.dyn.u[5];
    const base_dmg = h.kit.dyn.f[5];
    const targets = c.effect.queryCircle(g, e, u.team, pos, r_radius, .{});
    for (targets.slice()) |dst| {
        const b = g.w.get(dst, .buffs) orelse continue;
        var hits: u8 = 0;
        if (findStormEntry(b, e)) |x| {
            var meta = unpackMeta(x.dur);
            if (meta.r_id == r_id) hits = meta.r_hits;
            meta.r_id = r_id;
            meta.r_hits = @min(15, hits + 1);
            x.dur = packMeta(meta.e_id, meta.r_id, meta.r_hits);
            x.time = @max(x.time, 3.2);
        } else {
            b.add(.{ .kind = .stats, .value = 0, .time = 3.2, .dur = packMeta(0, r_id, 1), .src = e });
        }
        const mult = 1.0 + 0.10 * @as(f32, @floatFromInt(@min(hits, 5)));
        g.hit(.{ .src = e, .dst = dst, .amount = base_dmg * mult, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
    }
    const a = &data.hero(h.kind).abilities[3];
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = a, .src = e } });
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 60.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5))),
        1 => 40.0,
        2 => 80.0,
        3 => 0.0,
        else => 0.0,
    };
}

pub fn ghost(h: *const comp.Hero) bool {
    return h.kit.dyn.f[0] > 0;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kit.dyn.f[1] > 0) {
        const e_rank = if (h.kit.dyn.u[1] > 0) h.kit.dyn.u[1] else h.rank[2];
        const e_idx = c.rankIdx(e_rank, 5);
        s.as_pct += 0.40 + 0.10 * @as(f32, @floatFromInt(e_idx));
    }
    if (h.kit.dyn.f[3] > 0) {
        const r_rank = if (h.kit.dyn.u[3] > 0) h.kit.dyn.u[3] else h.rank[3];
        const r_idx = c.rankIdx(r_rank, 3);
        const res: f32 = 20.0 + 20.0 * @as(f32, @floatFromInt(r_idx));
        s.armor += res;
        s.mr += res;
    }
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return h.rank[1] > 0 and h.kit.dyn.u[0] >= 4;
}

pub fn modifyBasicAttack(_: *Game, _: Entity, h: *comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    if (empoweredAttack(h)) return .{ .hit_style = .bolt_magic };
    return .{};
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 1 and !h.spell.overrides[1].active) {
        const u = g.aliveUnit(e) orelse return false;
        const pos = c.posOf(g, e);
        const targets = c.effect.queryCircle(g, e, u.team, pos, w_range, .{});
        for (targets.slice()) |dst| {
            if (hasStormMark(g, e, dst)) return true;
        }
        return false;
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    switch (ctx.slot) {
        1 => {
            const u = g.aliveUnit(e) orelse return;
            const targets = c.effect.queryCircle(g, e, u.team, pos, w_range, .{});
            for (targets.slice()) |dst| {
                if (!hasStormMark(g, e, dst)) continue;
                g.hit(.{ .src = e, .dst = dst, .amount = ctx.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_range, .a = ctx.spell.def, .src = e } });
            g.fx(pos, .{ .kind = .ring, .dur = 0.25, .radius = w_range, .color = ctx.spell.def.color });
        },
        2 => {
            h.kit.dyn.u[2] = nextCastId(h.kit.dyn.u[2]);
            h.kit.dyn.u[1] = ctx.spell.rank;
            h.kit.dyn.f[0] = e_dur;
            h.kit.dyn.f[2] = ctx.dmg;
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = 1.0, .time = e_dur, .dur = e_dur });
            }
            sweepE(g, e, h);
            g.fx(pos, .{ .kind = .burst, .dur = 0.35, .radius = 180, .color = ctx.spell.def.color });
        },
        3 => {
            h.kit.dyn.u[5] = nextCastId(h.kit.dyn.u[5]);
            h.kit.dyn.u[3] = ctx.spell.rank;
            h.kit.dyn.u[4] = 5;
            h.kit.dyn.f[3] = r_dur;
            h.kit.dyn.f[4] = r_interval;
            h.kit.dyn.f[5] = ctx.dmg;
            pulseR(g, e, h);
            g.fx(pos, .{ .kind = .ring, .dur = 0.5, .radius = r_radius, .color = ctx.spell.def.color });
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.f[0] > 0) {
        sweepE(g, e, h);
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.f[0] = 0;
            h.kit.dyn.f[1] = e_as_dur;
        }
    }
    if (h.kit.dyn.f[1] > 0) {
        h.kit.dyn.f[1] = @max(0.0, h.kit.dyn.f[1] - c.dt);
    }
    if (h.kit.dyn.f[3] > 0) {
        h.kit.dyn.f[3] -= c.dt;
        if (h.kit.dyn.u[4] > 0) {
            h.kit.dyn.f[4] -= c.dt;
            if (h.kit.dyn.f[4] <= 0) {
                h.kit.dyn.f[4] += r_interval;
                h.kit.dyn.u[4] -= 1;
                pulseR(g, e, h);
            }
        }
        if (h.kit.dyn.f[3] <= 0) {
            h.kit.dyn.f[3] = 0;
            h.kit.dyn.u[4] = 0;
        }
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    if (tu.kind.structure()) return;
    if (flags.basic and !flags.proc) {
        if (h.rank[1] > 0) {
            if (h.kit.dyn.u[0] >= 4) {
                h.kit.dyn.u[0] = 0;
                const st = g.w.get(src, .stats).?.*;
                const hd = data.hero(h.kind);
                const base_ad = hd.base.ad + hd.per.ad * @as(f32, @floatFromInt(h.level -| 1));
                const bonus_ad = @max(0.0, st.ad - base_ad);
                const w_idx = c.rankIdx(h.rank[1], 5);
                const base_dmg: f32 = 35.0 + 10.0 * @as(f32, @floatFromInt(w_idx));
                const ad_ratio: f32 = 0.80 + 0.10 * @as(f32, @floatFromInt(w_idx));
                const bonus = base_dmg + bonus_ad * ad_ratio + 0.35 * st.ap;
                g.hit(.{ .src = src, .dst = dst, .amount = bonus, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
                applyStormMark(g, src, dst);
            } else {
                h.kit.dyn.u[0] += 1;
            }
        }
    } else if (flags.ability and !flags.proc) {
        applyStormMark(g, src, dst);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (slot == 2 and dist <= 450.0) {
        g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
        return true;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "kennen mark of the storm stuns at 3 stacks and restores 25 energy" {
    const g = try c.testDuel(.kennen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = 200;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    // Q -> 1st mark, W active -> 2nd mark, E -> 3rd mark (stun + 25 energy)
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 1), stormStacks(g, p, foe));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);

    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 2), stormStacks(g, p, foe));

    const mp_before_e = h.mp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    g.teleport(p, c.posOf(g, foe));
    c.runSim(g, 0.15);

    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expectEqual(@as(u8, 0), stormStacks(g, p, foe));
    try std.testing.expect(h.mp >= mp_before_e - 80.0 + 25.0);
}

test "kennen W 5th basic attack, E ghost/AS exit, and R storm aura" {
    const g = try c.testDuel(.kennen);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.kit.dyn.u[0] = 4;
    try std.testing.expect(empoweredAttack(h));

    // E grants ghost and exit AS buff after 2s
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    g.tick();
    try std.testing.expect(ghost(h));
    c.runSim(g, 2.05);
    try std.testing.expect(!ghost(h));
    try std.testing.expect(h.kit.dyn.f[1] > 3.5);

    // R grants Armor/MR and strikes repeatedly with Storm marks
    const base_armor = g.w.get(p, .stats).?.armor;
    const foe_hp_before_r = g.w.get(foe, .health).?.hp;
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.4);
    try std.testing.expect(g.w.get(p, .stats).?.armor >= base_armor + 59.0);
    c.runSim(g, 1.2);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before_r);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
}
