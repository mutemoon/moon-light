//! Simulation throughput: `zig build simbench -- [threads] [ticks_per_thread] [verify|-] [sight|path]`
//! Each thread plays back-to-back bot matches (new seed on each end) with no rendering and reports ticks per second.
//! `verify` instead plays fixed seeds and prints a digest of state hashes (it must not change when optimising), and
//! checks the painted sight cells and `inSight` against the plain per-cell loop. `sight` / `path` time one piece alone;
//! `fixed` times the verify matches without the checks (identical work every run: compare builds with it).
//! `simbench -- [threads] 0 - roster` plays every hero kit (two passes: each kit on both sides, two seats) and prints
//! one digest per match plus a roster digest; diff two outputs to see which kits changed behaviour.
const std = @import("std");
const game = @import("sim/game.zig");
const hash = @import("sim/hash.zig");
const math = @import("math");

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
    if (std.mem.eql(u8, sys, "stats")) return stats(init, threads, ticks, it.next());
    if (std.mem.eql(u8, sys, "roster")) return roster(init, threads);
    if (std.mem.eql(u8, sys, "fixed")) {
        // The verify matches without hashing: identical work run to run, for timing small changes.
        var total: u64 = 0;
        const t0 = std.Io.Clock.awake.now(init.io);
        for ([_]u64{ 1, 2, 3 }) |seed| for ([_]game.data.HeroKind{ .warden, .ash }) |hero| {
            const g = try game.Game.create(init.gpa, .{ .seed = seed, .player = hero, .autoplay = true });
            defer g.destroy();
            while (g.winner == null and g.time < 40 * 60) : (total += 1) {
                g.tick();
                g.events.clearRetainingCapacity();
            }
        };
        const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
        std.debug.print("fixed: {d} ticks in {d:.3} s = {d:.0} ticks/s\n", .{ total, s, @as(f64, @floatFromInt(total)) / s });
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

const Result = struct { winner: ?u8 = null, minutes: f32 = 0, kills: [2]u16 = .{ 0, 0 } };
const StatsJob = struct { first: u64, step: u64, count: u64, hero: game.data.HeroKind, out: []Result };

fn statsRun(j: *StatsJob) void {
    var s = j.first;
    while (s < j.count) : (s += j.step) {
        const g = game.Game.create(std.heap.smp_allocator, .{ .seed = s + 1, .player = j.hero, .autoplay = true }) catch @panic("oom");
        defer g.destroy();
        while (g.winner == null and g.time < 60 * 60) {
            g.tick();
            g.events.clearRetainingCapacity();
        }
        j.out[s] = .{ .winner = g.winner, .minutes = g.time / 60, .kills = g.team_kills };
    }
}

/// `simbench -- threads seeds - stats [hero]`: whole matches over many seeds; win split and match length.
fn stats(init: std.process.Init, threads: usize, seeds: u64, hero_arg: ?[]const u8) !void {
    const hero = if (hero_arg) |h| std.meta.stringToEnum(game.data.HeroKind, h) orelse return error.UnknownHero else .warden;
    const out = try init.gpa.alloc(Result, seeds);
    defer init.gpa.free(out);
    const jobs = try init.gpa.alloc(StatsJob, threads);
    defer init.gpa.free(jobs);
    const hs = try init.gpa.alloc(std.Thread, threads);
    defer init.gpa.free(hs);
    for (jobs, hs, 0..) |*j, *h, i| {
        j.* = .{ .first = i, .step = threads, .count = seeds, .hero = hero, .out = out };
        h.* = try std.Thread.spawn(.{}, statsRun, .{j});
    }
    for (hs) |h| h.join();
    var wins: [3]u32 = .{ 0, 0, 0 };
    var mins = try init.gpa.alloc(f32, seeds);
    defer init.gpa.free(mins);
    var kills: f64 = 0;
    for (out, 0..) |r, i| {
        wins[r.winner orelse 2] += 1;
        mins[i] = r.minutes;
        kills += @floatFromInt(r.kills[0] + r.kills[1]);
    }
    std.mem.sort(f32, mins, {}, std.sort.asc(f32));
    const at = struct {
        fn q(v: []const f32, f: f32) f32 {
            return v[@min(v.len - 1, @as(usize, @intFromFloat(f * @as(f32, @floatFromInt(v.len)))))];
        }
    }.q;
    std.debug.print("{d} matches ({s} mid): blue {d} red {d} unfinished {d}; minutes median {d:.1} p10 {d:.1} p90 {d:.1} max {d:.1}; kills/match {d:.1}\n", .{ seeds, @tagName(hero), wins[0], wins[1], wins[2], at(mins, 0.5), at(mins, 0.1), at(mins, 0.9), mins[mins.len - 1], kills / @as(f64, @floatFromInt(seeds)) });
}

const roster_minutes = 10;
const heroes = std.enums.values(game.data.HeroKind);
const roster_matches = (heroes.len + 2 * game.team_size - 1) / (2 * game.team_size);
const RosterJob = struct { roster: game.types.Roster, digest: u64 = 0, ticks: u64 = 0, winner: ?u8 = null, kills: [2]u16 = .{ 0, 0 } };

/// Match `m` of pass 0 seats ten consecutive kits; pass 1 swaps the two halves' sides and shifts each one seat.
fn rosterFor(pass: usize, m: usize) game.types.Roster {
    var r: game.types.Roster = undefined;
    for (0..2) |t| for (0..game.team_size) |i| {
        const side = if (pass == 0) t else 1 - t;
        const seat = if (pass == 0) i else (i + 1) % game.team_size;
        const k = (m * 2 * game.team_size + side * game.team_size + seat) % heroes.len;
        r[t][i] = .{ .control = .bot, .hero = heroes[k] };
    };
    return r;
}

fn rosterMatch(j: *RosterJob) void {
    const g = game.Game.create(std.heap.smp_allocator, .{ .roster = j.roster }) catch @panic("oom");
    defer g.destroy();
    var d: std.hash.Wyhash = .init(0);
    while (g.winner == null and g.time < roster_minutes * 60) : (j.ticks += 1) {
        g.tick();
        for (g.events.items) |ev| d.update(std.mem.asBytes(&@as(u8, @intFromEnum(ev))));
        g.events.clearRetainingCapacity();
        if (j.ticks % 300 == 0) d.update(std.mem.asBytes(&hash.of(g)));
    }
    d.update(std.mem.asBytes(&hash.of(g)));
    j.* = .{ .roster = j.roster, .digest = d.final(), .ticks = j.ticks, .winner = g.winner, .kills = g.team_kills };
}

fn rosterWorker(jobs: []RosterJob, next: *std.atomic.Value(usize)) void {
    while (true) {
        const i = next.fetchAdd(1, .monotonic);
        if (i >= jobs.len) return;
        rosterMatch(&jobs[i]);
    }
}

/// Every kit for `roster_minutes` of bot play; matches run in parallel but fold into the digest in a fixed order.
fn roster(init: std.process.Init, threads: usize) !void {
    var jobs: [2 * roster_matches]RosterJob = undefined;
    for (&jobs, 0..) |*j, n| j.* = .{ .roster = rosterFor(n / roster_matches, n % roster_matches) };
    var next: std.atomic.Value(usize) = .init(0);
    const hs = try init.gpa.alloc(std.Thread, @max(threads, 1));
    defer init.gpa.free(hs);
    const t0 = std.Io.Clock.awake.now(init.io);
    for (hs) |*h| h.* = try std.Thread.spawn(.{}, rosterWorker, .{ &jobs, &next });
    for (hs) |h| h.join();
    const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
    var digest: std.hash.Wyhash = .init(0);
    var total: u64 = 0;
    for (jobs, 0..) |j, n| {
        digest.update(std.mem.asBytes(&j.digest));
        total += j.ticks;
        std.debug.print("match {d:0>2} {x:0>16} {d} ticks, winner {?d}, kills {d}-{d}:", .{ n, j.digest, j.ticks, j.winner, j.kills[0], j.kills[1] });
        for (j.roster, 0..) |team, t| {
            std.debug.print(" {s}", .{if (t == 0) "blue" else "| red"});
            for (team) |seat| std.debug.print(" {s}", .{@tagName(seat.hero)});
        }
        std.debug.print("\n", .{});
    }
    std.debug.print("roster digest {x:0>16}  ({d} matches, {d} kits, {d} ticks, {d:.1} s)\n", .{ digest.final(), jobs.len, heroes.len, total, s });
}
