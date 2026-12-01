//! `zig build rl-bench -- [envs] [threads] [steps] [frameskip] [5v5|1v1]`: the RL batch driven from Zig with random
//! legal actions (no Python), agent steps and sim ticks per second.
//! `zig build rl-bench -- baseline [matches] [5v5|1v1]`: the same matches with a bot 隙 in the agent's seat: the win
//! rate a trained agent has to beat.
//! `zig build rl-bench -- replay [envs] [minutes] [5v5|1v1]`: records one match per row with random actions into
//! zig-out/replays-check and replays each file; every one must reach its final digest.
const std = @import("std");
const env = @import("rl/env.zig");
const game = @import("sim/game.zig");
const replay = @import("net/replay.zig");

pub fn preset(name: []const u8) env.Config {
    var c: env.Config = .{};
    if (std.mem.eql(u8, name, "1v1")) {
        for (c.seats[1..], 1..) |*s, i| s.control = if (i == 5) .bot else .none;
        c.waves = 0b010;
    }
    return c;
}

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const first = it.next() orelse "64";
    if (std.mem.eql(u8, first, "baseline")) {
        const n = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 64;
        return baseline(init, n, preset(it.next() orelse "5v5"));
    }
    if (std.mem.eql(u8, first, "replay")) {
        var cfg = preset("5v5");
        cfg.num_envs = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 4;
        cfg.max_minutes = if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 3;
        if (it.next()) |s| {
            cfg.seats = preset(s).seats;
            cfg.waves = preset(s).waves;
        }
        return recordCheck(init, cfg);
    }
    const envs = try std.fmt.parseInt(u32, first, 10);
    const threads = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 0;
    const steps = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 2000;
    var cfg = preset("5v5");
    if (it.next()) |s| cfg.frameskip = try std.fmt.parseInt(u32, s, 10);
    if (it.next()) |s| {
        cfg.seats = preset(s).seats;
        cfg.waves = preset(s).waves;
    }
    cfg.num_envs = envs;
    cfg.threads = threads;

    const gpa = std.heap.smp_allocator;
    const na = env.Batch.agentsPerEnv(cfg) * envs;
    const obs = try gpa.alloc(f32, na * env.obs_n);
    const mask = try gpa.alloc(u8, na * env.mask_n);
    const actions = try gpa.alloc(i32, na * 4);
    const rewards = try gpa.alloc(f32, na);
    const term = try gpa.alloc(u8, na);
    const trunc = try gpa.alloc(u8, na);
    const stats = try gpa.alloc(f32, na * env.stat_n);
    const b = try env.Batch.create(gpa, cfg, .{ .obs = obs.ptr, .mask = mask.ptr, .actions = actions.ptr, .rewards = rewards.ptr, .terminals = term.ptr, .truncations = trunc.ptr, .stats = stats.ptr });
    defer b.destroy();
    b.reset(7);
    var prng: std.Random.DefaultPrng = .init(1);
    const rnd = prng.random();
    var done: u32 = 0;
    var wins: f32 = 0;
    const t0 = std.Io.Clock.awake.now(init.io);
    for (0..steps) |_| {
        randomActions(rnd, na, mask, actions);
        b.step();
        for (0..na) |a| if (term[a] == 1 or trunc[a] == 1) {
            done += 1;
            wins += stats[a * env.stat_n + 2];
        };
    }
    const s = @as(f64, @floatFromInt(t0.durationTo(std.Io.Clock.awake.now(init.io)).nanoseconds)) / 1e9;
    const agent_steps: f64 = @floatFromInt(@as(u64, steps) * na);
    std.debug.print("{d} envs, {d} threads, frameskip {d}: {d:.0} agent steps/s, {d:.0} ticks/s ({d:.1} us/step/env), {d} episodes done, random win {d:.2}\n", .{ envs, b.threads.len, cfg.frameskip, agent_steps / s, @as(f64, @floatFromInt(@as(u64, steps) * envs * cfg.frameskip)) / s, s * 1e6 / @as(f64, @floatFromInt(steps)) * @as(f64, @floatFromInt(b.threads.len)) / @as(f64, @floatFromInt(envs)), done, if (done > 0) wins / @as(f32, @floatFromInt(done)) else 0 });
}

fn randomActions(rnd: std.Random, na: usize, mask: []const u8, actions: []i32) void {
    for (0..na) |a| {
        const m = mask[a * env.mask_n ..][0..env.mask_n];
        var kind: i32 = 0;
        for (0..4) |_| {
            const k = rnd.uintLessThan(u8, env.act_types);
            if (m[k] == 1) kind = k;
        }
        var tg: i32 = 0;
        for (0..4) |_| {
            const k = rnd.uintLessThan(u8, 1 + env.ent_k);
            if (m[env.act_types + k] == 1) tg = k;
        }
        actions[a * 4 ..][0..4].* = .{ kind, @intCast(rnd.uintLessThan(u32, env.dirs)), @intCast(rnd.uintLessThan(u32, env.dists.len)), tg };
    }
}

fn recordCheck(init: std.process.Init, cfg_in: env.Config) !void {
    var cfg = cfg_in;
    cfg.record = 1;
    cfg.record_dir = "zig-out/replays-check";
    const gpa = std.heap.smp_allocator;
    const io = init.io;
    std.Io.Dir.cwd().deleteTree(io, cfg.record_dir) catch {};
    const na = env.Batch.agentsPerEnv(cfg) * cfg.num_envs;
    const obs = try gpa.alloc(f32, na * env.obs_n);
    const mask = try gpa.alloc(u8, na * env.mask_n);
    const actions = try gpa.alloc(i32, na * 4);
    const rewards = try gpa.alloc(f32, na);
    const term = try gpa.alloc(u8, na);
    const trunc = try gpa.alloc(u8, na);
    const stats = try gpa.alloc(f32, na * env.stat_n);
    {
        const b = try env.Batch.create(gpa, cfg, .{ .obs = obs.ptr, .mask = mask.ptr, .actions = actions.ptr, .rewards = rewards.ptr, .terminals = term.ptr, .truncations = trunc.ptr, .stats = stats.ptr });
        defer b.destroy();
        b.reset(3);
        var prng: std.Random.DefaultPrng = .init(2);
        const done = try gpa.alloc(bool, na);
        @memset(done, false);
        var left = na;
        while (left > 0) {
            randomActions(prng.random(), na, mask, actions);
            b.step();
            for (0..na) |a| if ((term[a] == 1 or trunc[a] == 1) and !done[a]) {
                done[a] = true;
                left -= 1;
            };
        }
    }
    var dir = try std.Io.Dir.cwd().openDir(io, cfg.record_dir, .{ .iterate = true });
    defer dir.close(io);
    var walk = dir.iterate();
    var bad: u32 = 0;
    var n: u32 = 0;
    while (try walk.next(io)) |e| {
        const bytes = try dir.readFileAlloc(io, e.name, gpa, .unlimited);
        defer gpa.free(bytes);
        const r = try replay.verify(gpa, bytes);
        n += 1;
        if (r.diverged_at != null) bad += 1;
        std.debug.print("{s}: {d} ticks, {d} orders, {d} KB, {s}\n", .{ e.name, r.ticks, r.commands, bytes.len / 1024, if (r.diverged_at) |t| (std.fmt.allocPrint(gpa, "DIVERGED at tick {d}", .{t}) catch "DIVERGED") else "same" });
    }
    std.debug.print("{d} replays, {d} diverged\n", .{ n, bad });
    if (bad > 0 or n == 0) return error.ReplayDiverged;
}

const Job = struct { cfg: env.Config, first: u32, step: u32, n: u32, wins: f32 = 0, minutes: f32 = 0, kills: f32 = 0, deaths: f32 = 0, cs: f32 = 0 };

fn play(j: *Job) void {
    var i = j.first;
    while (i < j.n) : (i += j.step) {
        var roster: game.Roster = undefined;
        const swapped = i % 2 == 1;
        for (j.cfg.seats, 0..) |s, k| {
            const t: usize = if (swapped) 1 - k / 5 else k / 5;
            roster[t][k % 5] = .{ .hero = s.hero, .control = switch (s.control) {
                .agent, .bot => .bot,
                .none => .none,
            } };
        }
        const g = game.Game.create(std.heap.smp_allocator, .{ .seed = i + 1, .roster = roster, .lanes = j.cfg.waves }) catch @panic("oom");
        defer g.destroy();
        while (g.winner == null and g.time < j.cfg.max_minutes * 60) {
            g.tick();
            g.events.clearRetainingCapacity();
        }
        const mine: u8 = if (swapped) 1 else 0;
        j.wins += if (g.winner) |w| @floatFromInt(@intFromBool(w == mine)) else 0.5;
        j.minutes += g.time / 60;
        const h = g.w.get(g.heroes[mine][0], .hero).?;
        j.kills += @floatFromInt(h.kills);
        j.deaths += @floatFromInt(h.deaths);
        j.cs += @floatFromInt(h.cs);
    }
}

fn baseline(init: std.process.Init, n: u32, cfg: env.Config) !void {
    game.map.ensure(); // not thread-safe: once, before the workers
    const nt: u32 = @intCast(@min(n, std.Thread.getCpuCount() catch 4));
    var jobs: [64]Job = undefined;
    var hs: [64]std.Thread = undefined;
    for (0..nt) |i| {
        jobs[i] = .{ .cfg = cfg, .first = @intCast(i), .step = nt, .n = n };
        hs[i] = try std.Thread.spawn(.{}, play, .{&jobs[i]});
    }
    var wins: f32 = 0;
    var minutes: f32 = 0;
    var kda: @Vector(3, f32) = @splat(0);
    for (0..nt) |i| {
        hs[i].join();
        wins += jobs[i].wins;
        minutes += jobs[i].minutes;
        kda += .{ jobs[i].kills, jobs[i].deaths, jobs[i].cs };
    }
    _ = init;
    std.debug.print("bot 隙 in the agent seat: {d} matches, win rate {d:.3} (draw = 0.5 at {d} min), mean {d:.1} min; its kills {d:.2} deaths {d:.2} cs {d:.1}\n", .{ n, wins / @as(f32, @floatFromInt(n)), cfg.max_minutes, minutes / @as(f32, @floatFromInt(n)), kda[0] / @as(f32, @floatFromInt(n)), kda[1] / @as(f32, @floatFromInt(n)), kda[2] / @as(f32, @floatFromInt(n)) });
}
