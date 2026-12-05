//! Full 160-hero verification matrix: smoke casts, Sylas R steals, Viego morphs,
//! Yasuo/Mel projectile interactions, and 16 disjoint 5v5 deterministic save/load matches.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const data = game.data;
const hash = @import("sim/hash.zig");
const comp = @import("sim/components.zig");
const viego = @import("sim/heroes/viego.zig");

const Game = game.Game;
const Entity = game.Entity;
const Vec2 = math.Vec2;
const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;

fn runSim(g: *Game, sec: f32) void {
    const end = g.time + sec;
    while (g.time < end and g.winner == null) g.tick();
}

fn createDuelGame(player_kind: data.HeroKind) !*Game {
    const g = try Game.create(std.testing.allocator, .{ .seed = 101, .player = player_kind, .sandbox = true });
    for (0..2) |team| {
        for (g.heroes[team]) |e| {
            while (g.w.get(e, .hero).?.level < data.max_level) g.giveXp(e, 1000);
            if (!e.eql(g.player)) {
                if (g.w.get(e, .bot)) |b| b.think = 1e9;
            }
        }
    }
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    g.tick();
    return g;
}

fn resetHeroUnit(g: *Game, e: Entity, kind: data.HeroKind, pos: Vec2) void {
    g.switchHero(e, kind);
    const h = g.w.get(e, .hero).?;
    h.rank = .{ 5, 5, 5, 3 };
    h.cd = @splat(0);
    const s = g.w.get(e, .stats).?.*;
    if (g.w.get(e, .health)) |hp| hp.* = .{ .hp = s.hp, .max = s.hp };
    h.mp = s.mp;
    g.teleport(e, pos);
}

fn cleanupFieldAndSummons(g: *Game) void {
    g.fields = .{};
    var qs = g.w.query(&.{.summon});
    while (qs.next()) |r| g.w.kill(r.e);
    g.w.flush();
}

fn assertHeroFinite(g: *Game, e: Entity) !void {
    const pos = g.w.get(e, .pos) orelse return error.MissingPosition;
    const hp = g.w.get(e, .health) orelse return error.MissingHealth;
    const h = g.w.get(e, .hero) orelse return error.MissingHero;
    try expect(std.math.isFinite(pos.p.x) and std.math.isFinite(pos.p.y));
    try expect(std.math.isFinite(hp.hp) and std.math.isFinite(hp.max) and hp.max > 0);
    try expect(std.math.isFinite(hp.shield) and std.math.isFinite(h.mp));
}

fn assertWorldFinite(g: *Game) !void {
    for (0..2) |team| {
        for (g.heroes[team]) |e| try assertHeroFinite(g, e);
    }
}

test "matrix: all 160 heroes register cleanly and survive Q/W/E/R smoke casts" {
    try expectEqual(@as(usize, 160), data.hero_count);
    const g = try createDuelGame(.warden);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const p_pos: Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_pos: Vec2 = .{ .x = 6650, .y = 7000 };

    for (std.enums.values(data.HeroKind)) |kind| {
        cleanupFieldAndSummons(g);
        resetHeroUnit(g, foe, .warden, foe_pos);
        resetHeroUnit(g, p, kind, p_pos);
        g.tick();

        for (0..4) |slot_u| {
            const slot: u8 = @intCast(slot_u);
            const h = g.w.get(p, .hero).?;
            h.mp = g.w.get(p, .stats).?.mp;
            g.command(p, .{ .cast = .{ .slot = slot, .at = foe_pos } });
            runSim(g, 0.15);
            g.command(p, .stop);
        }
        runSim(g, 0.25);
        try assertHeroFinite(g, p);
        try assertHeroFinite(g, foe);
    }
}

test "matrix: Sylas R steals and safely executes against all 160 hero kinds" {
    const g = try createDuelGame(.sylas);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const p_pos: Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_pos: Vec2 = .{ .x = 6650, .y = 7000 };

    for (std.enums.values(data.HeroKind)) |kind| {
        cleanupFieldAndSummons(g);
        resetHeroUnit(g, p, .sylas, p_pos);
        resetHeroUnit(g, foe, kind, foe_pos);
        g.tick();

        // Steal target R via Sylas R1.
        g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
        runSim(g, 0.25);
        const sh = g.w.get(p, .hero).?;
        try expect(sh.spell.overrides[3].active);
        try expectEqual(@as(u8, 3), sh.spell.overrides[3].origin_slot);
        try expectEqual(kind, sh.spell.overrides[3].origin_hero);

        // Execute stolen R cleanly (some ultimates have situational targeting rules).
        sh.cd[3] = 0;
        sh.mp = g.w.get(p, .stats).?.mp;
        g.command(p, .{ .cast = .{ .slot = 3, .at = foe_pos } });
        runSim(g, 0.45);
        try assertHeroFinite(g, p);
        try assertHeroFinite(g, foe);
    }
}

test "matrix: Viego possesses corpse, casts abilities, and expires cleanly across all 160 heroes" {
    const g = try createDuelGame(.viego);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const p_pos: Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_pos: Vec2 = .{ .x = 6600, .y = 7000 };

    for (std.enums.values(data.HeroKind)) |kind| {
        cleanupFieldAndSummons(g);
        resetHeroUnit(g, p, .viego, p_pos);
        resetHeroUnit(g, foe, kind, foe_pos);
        g.tick();

        viego.onHeroTakedown(g, p, foe);
        g.teleport(p, foe_pos);
        g.command(p, .{ .move = foe_pos });

        const vh = g.w.get(p, .hero).?;
        try expect(vh.spell.morph.active);
        try expectEqual(kind, vh.kind);

        for (0..3) |slot_u| {
            vh.cd[slot_u] = 0;
            vh.mp = g.w.get(p, .stats).?.mp;
            g.command(p, .{ .cast = .{ .slot = @intCast(slot_u), .at = foe_pos.add(.{ .x = 200, .y = 0 }) } });
            runSim(g, 0.12);
            g.command(p, .stop);
        }

        // Morph timer expires cleanly back to Viego.
        runSim(g, 10.2);
        try expect(!vh.spell.morph.active);
        try expectEqual(data.HeroKind.viego, vh.kind);
        try assertHeroFinite(g, p);
        try assertHeroFinite(g, foe);
    }
}

test "matrix: Yasuo WindWall blocks and Mel Rebuttal reflects projectiles across the 160-hero sweep" {
    const g = try createDuelGame(.yasuo);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const defender_pos: Vec2 = .{ .x = 6400, .y = 7000 };
    const caster_pos: Vec2 = .{ .x = 6850, .y = 7000 };

    // 1) Yasuo WindWall sweep across all 160 hero kits
    var blocked_count: usize = 0;
    for (std.enums.values(data.HeroKind)) |kind| {
        cleanupFieldAndSummons(g);
        resetHeroUnit(g, p, .yasuo, defender_pos);
        resetHeroUnit(g, foe, kind, caster_pos);
        g.tick();

        g.command(p, .{ .cast = .{ .slot = 1, .at = caster_pos } });
        runSim(g, 0.15);

        g.events.clearRetainingCapacity();
        for (0..4) |slot_u| {
            const fh = g.w.get(foe, .hero).?;
            fh.cd[slot_u] = 0;
            fh.mp = g.w.get(foe, .stats).?.mp;
            g.command(foe, .{ .cast = .{ .slot = @intCast(slot_u), .at = defender_pos } });
            runSim(g, 0.08);
        }
        runSim(g, 0.55);
        for (g.events.items) |ev| {
            if (ev == .proj_interact and ev.proj_interact.kind == .block) blocked_count += 1;
        }
        try assertHeroFinite(g, p);
        try assertHeroFinite(g, foe);
    }
    try expect(blocked_count > 0);

    // 2) Mel Rebuttal sweep across all 160 hero kits
    var reflected_count: usize = 0;
    for (std.enums.values(data.HeroKind)) |kind| {
        cleanupFieldAndSummons(g);
        resetHeroUnit(g, p, .mel, defender_pos);
        resetHeroUnit(g, foe, kind, caster_pos);
        g.tick();

        g.command(p, .{ .cast = .{ .slot = 1, .at = caster_pos } });
        runSim(g, 0.10);

        g.events.clearRetainingCapacity();
        for (0..4) |slot_u| {
            const fh = g.w.get(foe, .hero).?;
            fh.cd[slot_u] = 0;
            fh.mp = g.w.get(foe, .stats).?.mp;
            g.command(foe, .{ .cast = .{ .slot = @intCast(slot_u), .at = defender_pos } });
            runSim(g, 0.08);
        }
        runSim(g, 0.55);
        for (g.events.items) |ev| {
            if (ev == .proj_interact and ev.proj_interact.kind == .reflect) reflected_count += 1;
        }
        try assertHeroFinite(g, p);
        try assertHeroFinite(g, foe);
    }
    try expect(reflected_count > 0);
}

test "matrix: 16 randomized 5v5 matches cover all 160 distinct heroes and preserve save/load determinism" {
    var all_kinds = std.enums.values(data.HeroKind).*;
    try expectEqual(@as(usize, 160), all_kinds.len);

    var rng = std.Random.DefaultPrng.init(0x2026_1205);
    rng.random().shuffle(data.HeroKind, &all_kinds);

    var seen: [160]bool = @splat(false);
    var seen_count: usize = 0;
    var snap_buf: std.ArrayList(u8) = .empty;
    defer snap_buf.deinit(std.testing.allocator);

    for (0..16) |match_i| {
        var roster: game.Roster = undefined;
        for (0..2) |team| {
            for (0..game.team_size) |slot| {
                const k = all_kinds[match_i * 10 + team * game.team_size + slot];
                try expect(!seen[@intFromEnum(k)]);
                seen[@intFromEnum(k)] = true;
                seen_count += 1;
                roster[team][slot] = .{ .control = .bot, .hero = k };
            }
        }

        const g = try Game.create(std.testing.allocator, .{
            .seed = @intCast(match_i + 1),
            .fog = true,
            .roster = roster,
        });
        defer g.destroy();

        for (0..400) |_| if (g.winner == null) g.tick();
        const h_mid = hash.of(g);

        snap_buf.clearRetainingCapacity();
        try g.save(std.testing.allocator, &snap_buf);

        for (0..200) |_| if (g.winner == null) g.tick();
        const h_after = hash.of(g);
        try assertWorldFinite(g);

        g.load(snap_buf.items);
        try expectEqual(h_mid, hash.of(g));

        for (0..200) |_| if (g.winner == null) g.tick();
        try expectEqual(h_after, hash.of(g));
    }
    try expectEqual(@as(usize, 160), seen_count);
}
