//! Simulation throughput: `zig build simbench -- [threads] [ticks_per_thread] [verify|-] [sight|path]`
//! Each thread plays back-to-back bot matches (new seed on each end) with no rendering and reports ticks per second.
//! `verify` instead plays fixed seeds and prints a digest of state hashes (it must not change when optimising), and
//! checks the painted sight cells and `inSight` against the plain per-cell loop. `sight` / `path` time one piece alone.
const std = @import("std");
const game = @import("sim/game.zig");
const hash = @import("sim/hash.zig");
const math = @import("math.zig");

const Job = struct {
    id: u64,
    ticks: u64,
    done: u64 = 0,
    games: u32 = 0,
};

fn play(job: *Job) void {
    const gpa = std.heap.smp_allocator;
    var seed: u64 = job.id * 1000 + 1;
    while (job.done < job.ticks) : (seed += 1) {
        const g = game.Game.create(gpa, .{ .seed = seed, .player = .warden, .autoplay = true }) catch @panic("oom");
        defer g.destroy();
        while (g.winner == null and g.time < 45 * 60 and job.done < job.ticks) : (job.done += 1) {
            g.tick();
            g.events.clearRetainingCapacity();
        }
        job.games += 1;
    }
}

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const threads = if (it.next()) |s| try std.fmt.parseInt(usize, s, 10) else 1;
    const ticks = if (it.next()) |s| try std.fmt.parseInt(u64, s, 10) else 60_000;
    const verify = if (it.next()) |s| std.mem.eql(u8, s, "verify") else false;
    game.map.ensure();

    const sys = it.next() orelse "";
    if (std.mem.eql(u8, sys, "path")) {
        const g = try game.Game.create(init.gpa, .{ .seed = 1, .autoplay = true });
        defer g.destroy();
        var prng: std.Random.DefaultPrng = .init(7);
        const rnd = prng.random();
        var pairs: [2000][2]math.Vec2 = undefined;
        for (&pairs) |*pr| for (pr) |*v| {
            v.* = g.nav.snap(.{ .x = rnd.float(f32) * game.map.width, .y = rnd.float(f32) * game.map.width });
        };
        var out: [game.map.max_path]math.Vec2 = undefined;
        var acc: f32 = 0;
        const t0 = std.Io.Clock.awake.now(init.io);
        for (0..5) |_| for (pairs) |pr| {
            g.nav.budget = 1 << 30;
            const k = g.nav.findPath(pr[0], pr[1], &out);
            acc += out[k - 1].x;
        };
        const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
        std.debug.print("path: {d:.2} us per search (check {d})\n", .{ s / 10000 * 1e6, acc });
        return;
    }
    if (std.mem.eql(u8, sys, "sight")) {
        const g = try game.Game.create(init.gpa, .{ .seed = 1, .autoplay = true });
        defer g.destroy();
        for (0..30 * 600) |_| {
            g.tick();
            g.events.clearRetainingCapacity();
        }
        var units: u32 = 0;
        for (g.w.items(.unit)) |u| units += @intFromBool(u.alive and u.team < 2);
        const t0 = std.Io.Clock.awake.now(init.io);
        for (0..20000) |_| {
            g.sightSystem();
            _ = g.sightGrid();
        }
        const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
        var lit: u32 = 0;
        for (g.sightGrid()) |sg| for (sg) |c| {
            lit += @intFromBool(c != 0);
        };
        std.debug.print("sight: {d:.2} us per call, {d} units, {d} cells lit\n", .{ s / 20000 * 1e6, units, lit });
        return;
    }
    if (verify) {
        // Three seeds, both hero mixes, hashed every 10 s of match time until the end.
        var digest: std.hash.Wyhash = .init(0);
        const t0 = std.Io.Clock.awake.now(init.io);
        var total: u64 = 0;
        for ([_]u64{ 1, 2, 3 }) |seed| for ([_]game.data.HeroKind{ .warden, .ash }) |hero| {
            const g = try game.Game.create(init.gpa, .{ .seed = seed, .player = hero, .autoplay = true });
            defer g.destroy();
            var n: u64 = 0;
            while (g.winner == null and g.time < 40 * 60) : (n += 1) {
                g.tick();
                for (g.events.items) |ev| digest.update(std.mem.asBytes(&@as(u8, @intFromEnum(ev))));
                g.events.clearRetainingCapacity();
                if (n % 300 == 0) {
                    digest.update(std.mem.asBytes(&hash.of(g)));
                    try checkSight(g);
                }
            }
            digest.update(std.mem.asBytes(&hash.of(g)));
            total += n;
            std.debug.print("seed {d} {s}: {d} ticks, winner {?d}, kills {d}-{d}\n", .{ seed, @tagName(hero), n, g.winner, g.team_kills[0], g.team_kills[1] });
        };
        const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
        std.debug.print("digest {x:0>16}  ({d} ticks, {d:.1} s)\n", .{ digest.final(), total, s });
        return;
    }

    const jobs = try init.gpa.alloc(Job, threads);
    defer init.gpa.free(jobs);
    const handles = try init.gpa.alloc(std.Thread, threads);
    defer init.gpa.free(handles);
    const t0 = std.Io.Clock.awake.now(init.io);
    for (jobs, handles, 0..) |*j, *h, i| {
        j.* = .{ .id = i, .ticks = ticks };
        h.* = try std.Thread.spawn(.{}, play, .{j});
    }
    for (handles) |h| h.join();
    const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
    var total: u64 = 0;
    var games: u32 = 0;
    for (jobs) |j| {
        total += j.done;
        games += j.games;
    }
    const tps = @as(f64, @floatFromInt(total)) / s;
    std.debug.print("{d} threads: {d} ticks in {d:.2} s = {d:.0} ticks/s ({d:.0} per thread, {d:.1} us/tick, {d:.0}x realtime), {d} matches\n", .{ threads, total, s, tps, tps / @as(f64, @floatFromInt(threads)), s * 1e6 / @as(f64, @floatFromInt(total)) * @as(f64, @floatFromInt(threads)), tps / 30, games });
}

/// The painted grid and `inSight` against the original per-cell sight loop.
fn checkSight(g: *game.Game) !void {
    const n = game.Game.sight_n;
    var ref: [2]game.Game.Sight = std.mem.zeroes([2]game.Game.Sight);
    const cell = struct {
        fn of(v: f32) usize {
            return @intFromFloat(std.math.clamp(@floor(v / game.map.unit_per_m), 0, @as(f32, n - 1)));
        }
    }.of;
    // From the eyes sightSystem recorded mid-tick (later systems move units again).
    for (&g.eyes, 0..) |*e, team| for (0..e.n) |i| {
        const range = e.range[i];
        const p = math.Vec2.init(e.x[i], e.y[i]);
        var y = cell(p.y - range);
        while (y <= cell(p.y + range)) : (y += 1) {
            var x = cell(p.x - range);
            while (x <= cell(p.x + range)) : (x += 1) {
                const c = math.Vec2.init((@as(f32, @floatFromInt(x)) + 0.5) * game.map.unit_per_m, (@as(f32, @floatFromInt(y)) + 0.5) * game.map.unit_per_m);
                if (c.dist(p) <= range) ref[team][y * n + x] = 255;
            }
        }
    };
    const got = g.sightGrid();
    for (0..2) |t| {
        if (!std.mem.eql(u8, &ref[t], &got[t])) return error.SightGridMismatch;
        for (0..n * n) |i| {
            const p = math.Vec2.init((@as(f32, @floatFromInt(i % n)) + 0.3) * game.map.unit_per_m, (@as(f32, @floatFromInt(i / n)) + 0.8) * game.map.unit_per_m);
            if (g.inSight(@intCast(t), p) != (ref[t][i] != 0)) return error.InSightMismatch;
        }
    }
}
