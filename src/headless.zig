//! Run bot matches without graphics: `zig build sim -- [seeds] [max_minutes] [blue_mid_hero]`
const std = @import("std");
const game = @import("sim/game.zig");
const data = game.data;

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const seeds = if (it.next()) |s| try std.fmt.parseInt(u64, s, 10) else 1;
    const minutes = if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 45;
    const mid = if (it.next()) |s| std.meta.stringToEnum(data.HeroKind, s) orelse return error.UnknownHero else data.HeroKind.warden;
    var wins: [2]u32 = .{ 0, 0 };
    for (1..seeds + 1) |seed| {
        const g = try game.Game.create(init.gpa, .{ .seed = seed, .player = mid, .autoplay = true });
        defer g.destroy();
        const t0 = std.Io.Clock.awake.now(init.io);
        var ticks: u64 = 0;
        var peak: u32 = 0;
        var wild: [2]u32 = .{ 0, 0 }; // monsters each team killed
        while (g.winner == null and g.time < minutes * 60) : (ticks += 1) {
            g.tick();
            peak = @max(peak, g.w.count);
            for (g.events.items) |ev| if (ev == .kill and ev.kill.victim_kind.wild()) if (g.w.get(ev.kill.killer, .unit)) |k| if (k.team < 2) {
                wild[k.team] += 1;
            };
            g.events.clearRetainingCapacity();
            if (seeds == 1 and ticks % (30 * 60 * 3) == 0) report(g);
        }
        const ns: f64 = @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds);
        if (g.winner) |w| wins[w] += 1;
        report(g);
        std.debug.print("seed {d}: winner {?d} at {d:.1} min, {d:.1} us/tick, peak entities {d}, monsters killed {d}-{d}\n\n", .{ seed, g.winner, g.time / 60, ns / 1000 / @as(f64, @floatFromInt(ticks)), peak, wild[0], wild[1] });
    }
    std.debug.print("wins: blue {d}, red {d}\n", .{ wins[0], wins[1] });
}

fn report(g: *game.Game) void {
    std.debug.print("[{d:5.1} min] kills {d}-{d} towers lost {d}-{d} entities {d}\n", .{ g.time / 60, g.team_kills[0], g.team_kills[1], g.towers_lost[0], g.towers_lost[1], g.w.count });
    for (0..2) |t| for (g.heroes[t]) |e| {
        const h = g.w.get(e, .hero).?;
        const p = g.w.get(e, .pos).?.p;
        var n: u8 = 0;
        for (h.items) |i| n += @intFromBool(i != .none);
        const role: []const u8 = if (g.w.get(e, .bot)) |b| (if (b.jungle) "J" else " ") else "P";
        std.debug.print("   team{d}{s} {s:<8} lv{d:<2} {d}/{d}/{d} cs {d:<3} gold {d:.0} items {d} at ({d:.0},{d:.0})\n", .{ t, role, @tagName(h.kind), h.level, h.kills, h.deaths, h.assists, h.cs, h.total_gold, n, p.x, p.y });
    };
}
