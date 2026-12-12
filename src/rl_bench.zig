const std = @import("std");
const env = @import("rl/env.zig");
const policy = @import("rl/policy.zig");
const replay = @import("net/replay.zig");

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const first = it.next() orelse "64";
    if (std.mem.eql(u8, first, "policy-verify")) {
        const model_path = it.next() orelse return error.MissingArgument;
        const fix_path = it.next() orelse return error.MissingArgument;
        return policyVerify(init, model_path, fix_path);
    }
    if (std.mem.eql(u8, first, "policy-bench")) {
        const model_path = it.next() orelse return error.MissingArgument;
        const steps = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 2000;
        return policyBench(init, model_path, steps);
    }
    if (std.mem.eql(u8, first, "replay")) {
        var cfg: env.Config = .{};
        cfg.num_envs = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 4;
        cfg.max_minutes = if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 3;
        return recordCheck(init, cfg);
    }
    const envs = try std.fmt.parseInt(u32, first, 10);
    const threads = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 0;
    const steps = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 2000;
    var cfg: env.Config = .{};
    if (it.next()) |s| cfg.frameskip = try std.fmt.parseInt(u32, s, 10);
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

fn policyVerify(init: std.process.Init, model_path: []const u8, fix_path: []const u8) !void {
    const gpa = init.gpa;
    const io = init.io;
    const mbytes = try std.Io.Dir.cwd().readFileAlloc(io, model_path, gpa, .limited(64 * 1024 * 1024));
    defer gpa.free(mbytes);
    var pol = try policy.Policy.fromBytes(gpa, mbytes);
    defer pol.deinit(gpa);
    var st = try policy.State.init(gpa, &pol);
    defer st.deinit(gpa);

    const fbytes = try std.Io.Dir.cwd().readFileAlloc(io, fix_path, gpa, .limited(64 * 1024 * 1024));
    defer gpa.free(fbytes);
    if (fbytes.len < 12) return error.InvalidFixture;
    const steps = std.mem.readInt(u32, fbytes[0..4], .little);
    const obs_n = std.mem.readInt(u32, fbytes[4..8], .little);
    const h_dim = std.mem.readInt(u32, fbytes[8..12], .little);
    if (obs_n != pol.header.obs_n or h_dim != pol.header.h_dim) return error.FixtureMismatch;
    const step_bytes = 1 + @as(usize, obs_n) * 4 + policy.mask_n + 16 + @as(usize, h_dim) * 4;
    if (fbytes.len != 12 + @as(usize, steps) * step_bytes) return error.InvalidFixture;

    const obs_buf = try gpa.alloc(f32, obs_n);
    defer gpa.free(obs_buf);
    var kind_match: u32 = 0;
    var all_match: u32 = 0;
    var max_h_diff: f32 = 0;
    var off: usize = 12;

    for (0..steps) |_| {
        const done_before = fbytes[off];
        off += 1;
        if (done_before != 0) st.reset();
        for (obs_buf) |*o| {
            o.* = @bitCast(std.mem.readInt(u32, fbytes[off..][0..4], .little));
            off += 4;
        }
        const mask = fbytes[off..][0..policy.mask_n];
        off += policy.mask_n;
        var act_ref: [4]i32 = undefined;
        for (&act_ref) |*a| {
            a.* = std.mem.readInt(i32, fbytes[off..][0..4], .little);
            off += 4;
        }
        const act_zig = policy.act(&pol, &st, obs_buf, mask, true, null);
        if (act_zig[0] == act_ref[0]) kind_match += 1;
        if (std.mem.eql(i32, &act_zig, &act_ref)) all_match += 1;
        for (0..h_dim) |j| {
            const href: f32 = @bitCast(std.mem.readInt(u32, fbytes[off..][0..4], .little));
            off += 4;
            max_h_diff = @max(max_h_diff, @abs(st.h[j] - href));
        }
    }

    const kind_pct = @as(f64, @floatFromInt(kind_match)) * 100.0 / @as(f64, @floatFromInt(steps));
    const all_pct = @as(f64, @floatFromInt(all_match)) * 100.0 / @as(f64, @floatFromInt(steps));
    std.debug.print("policy-verify {s} (fp16={any}): steps={d}, kind={d}/{d} ({d:.2}%), all4={d}/{d} ({d:.2}%), max_h_diff={d:.6}\n", .{
        model_path, pol.header.matrixFp16(), steps, kind_match, steps, kind_pct, all_match, steps, all_pct, max_h_diff,
    });
    if (!pol.header.matrixFp16() and (max_h_diff > 1e-3 or all_match != steps)) return error.ParityMismatch;
    if (kind_match * 100 < steps * 99) return error.ParityMismatch;
}

fn policyBench(init: std.process.Init, model_path: []const u8, steps: u32) !void {
    const gpa = std.heap.smp_allocator;
    const io = init.io;
    const mbytes = try std.Io.Dir.cwd().readFileAlloc(io, model_path, gpa, .limited(64 * 1024 * 1024));
    defer gpa.free(mbytes);
    var pol = try policy.Policy.fromBytes(gpa, mbytes);
    defer pol.deinit(gpa);
    var st = try policy.State.init(gpa, &pol);
    defer st.deinit(gpa);

    const cfg: env.Config = .{
        .num_envs = 1,
        .threads = 1,
        .frameskip = pol.header.frameskip,
        .arena_radius = 1000,
        .start_level = 6,
        .spawn_mid = 420,
        .hero_pool_mask = 0x7FC,
    };
    const na = env.Batch.agentsPerEnv(cfg);
    const obs = try gpa.alloc(f32, na * env.obs_n);
    defer gpa.free(obs);
    const mask = try gpa.alloc(u8, na * env.mask_n);
    defer gpa.free(mask);
    const actions = try gpa.alloc(i32, na * 4);
    defer gpa.free(actions);
    const rewards = try gpa.alloc(f32, na);
    defer gpa.free(rewards);
    const term = try gpa.alloc(u8, na);
    defer gpa.free(term);
    const trunc = try gpa.alloc(u8, na);
    defer gpa.free(trunc);
    const stats = try gpa.alloc(f32, na * env.stat_n);
    defer gpa.free(stats);

    const b = try env.Batch.create(gpa, cfg, .{ .obs = obs.ptr, .mask = mask.ptr, .actions = actions.ptr, .rewards = rewards.ptr, .terminals = term.ptr, .truncations = trunc.ptr, .stats = stats.ptr });
    defer b.destroy();
    b.reset(7);

    var prng: std.Random.DefaultPrng = .init(9);
    const times = try gpa.alloc(u64, steps);
    defer gpa.free(times);

    for (0..50) |_| {
        if (term[0] == 1 or trunc[0] == 1) st.reset();
        const a0 = policy.act(&pol, &st, obs[0..env.obs_n], mask[0..env.mask_n], true, null);
        actions[0..4].* = a0;
        randomActions(prng.random(), na - 1, mask[env.mask_n..], actions[4..]);
        b.step();
    }

    var sum_ns: u64 = 0;
    for (0..steps) |si| {
        if (term[0] == 1 or trunc[0] == 1) st.reset();
        const t0 = std.Io.Clock.awake.now(io);
        const a0 = policy.act(&pol, &st, obs[0..env.obs_n], mask[0..env.mask_n], true, null);
        const dt_ns: u64 = @intCast(@max(0, t0.durationTo(std.Io.Clock.awake.now(io)).nanoseconds));
        times[si] = dt_ns;
        sum_ns += dt_ns;
        actions[0..4].* = a0;
        randomActions(prng.random(), na - 1, mask[env.mask_n..], actions[4..]);
        b.step();
    }

    std.mem.sort(u64, times, {}, std.sort.asc(u64));
    const avg_us = @as(f64, @floatFromInt(sum_ns)) / @as(f64, @floatFromInt(steps)) / 1000.0;
    const p50_us = @as(f64, @floatFromInt(times[times.len / 2])) / 1000.0;
    const p99_us = @as(f64, @floatFromInt(times[@min(times.len - 1, (times.len * 99) / 100)])) / 1000.0;
    const hz = 1_000_000.0 / @max(avg_us, 0.001);
    const budget_pct = avg_us * 100.0 / (1_000_000.0 * @as(f64, @floatFromInt(pol.header.frameskip)) / 30.0);
    std.debug.print("policy-bench {s} (h_dim={d}, fs={d}, steps={d}): avg={d:.1}us p50={d:.1}us p99={d:.1}us ({d:.0} steps/s, {d:.2}% budget)\n", .{
        model_path, pol.header.h_dim, pol.header.frameskip, steps, avg_us, p50_us, p99_us, hz, budget_pct,
    });
}
