const std = @import("std");
const game = @import("sim/game.zig");
const codec = @import("net/codec.zig");
const replay = @import("net/replay.zig");
const state_hash = @import("sim/hash.zig");

const soak = @import("net/soak.zig");
const update = @import("update.zig");
const join = @import("net/join.zig");
const load = @import("net/load.zig");
const wire = @import("net/wire.zig");
const rep = @import("net/rep.zig");
const rl_weights = @import("rl/weights.zig");

const usage = "net: fingerprint | record FILE [seed] [minutes] [humans] | verify FILE | bench | update ROOT URL KEY BUILD PLAT | ai-update CACHE URL KEY [OBS_N] | soak [key=value ...] | load [key=value ...] | join INVITE [seconds]\n";

pub fn main(init: std.process.Init) !void {
    var it = try init.minimal.args.iterateAllocator(init.arena.allocator());
    _ = it.next();
    const cmd = it.next() orelse "";
    const eq = std.mem.eql;
    if (eq(u8, cmd, "fingerprint")) return report(init.io, .{ .ok = true, .replay = std.fmt.hex(replay.fingerprint), .proto = std.fmt.hex(wire.proto) });
    if (eq(u8, cmd, "record")) {
        const path = it.next() orelse return error.MissingArgument;
        const seed = if (it.next()) |s| try std.fmt.parseInt(u64, s, 10) else 1;
        const minutes = if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 5;
        const humans = if (it.next()) |s| try std.fmt.parseInt(u8, s, 10) else 2;
        return record(init, path, seed, minutes, humans);
    }
    if (eq(u8, cmd, "verify")) {
        const path = it.next() orelse return error.MissingArgument;
        const bytes = try std.Io.Dir.cwd().readFileAlloc(init.io, path, init.gpa, .unlimited);
        defer init.gpa.free(bytes);
        const r = replay.verify(init.gpa, bytes) catch |e| return fail(init.io, @errorName(e));
        try report(init.io, .{ .ok = r.diverged_at == null, .ticks = r.ticks, .commands = r.commands, .checkpoints = r.checkpoints, .hash = std.fmt.hex(r.hash), .winner = r.winner, .diverged_at = r.diverged_at });
        if (r.diverged_at != null) std.process.exit(1);
        return;
    }
    if (eq(u8, cmd, "bench")) return bench(init);
    if (eq(u8, cmd, "update")) {
        var key: [32]u8 = undefined;
        const root = it.next() orelse return error.MissingArgument;
        const url = it.next() orelse return error.MissingArgument;
        _ = try std.fmt.hexToBytes(&key, it.next() orelse return error.MissingArgument);
        const build = try std.fmt.parseInt(u32, it.next() orelse return error.MissingArgument, 10);
        const platform = it.next() orelse return error.MissingArgument;
        var u: update.Updater = .{ .gpa = init.gpa, .io = init.io, .o = .{ .url = url, .key = key, .build = build, .root = root, .platform = platform } };
        u.once();
        const state = u.state.load(.acquire);
        try report(init.io, .{ .ok = state != .failed, .state = state, .problem = u.problem.load(.acquire), .fetched = u.done.load(.acquire) });
        return;
    }
    if (eq(u8, cmd, "ai-update")) {
        var key: [32]u8 = undefined;
        const cache_dir = it.next() orelse return error.MissingArgument;
        const url = it.next() orelse return error.MissingArgument;
        _ = try std.fmt.hexToBytes(&key, it.next() orelse return error.MissingArgument);
        const obs_n = if (it.next()) |s| try std.fmt.parseInt(u32, s, 10) else 1808;
        const st = try rl_weights.Store.init(init.gpa, init.io, .{ .cache_dir = cache_dir, .url = url, .key = key, .expected_obs_n = obs_n });
        defer st.finish();
        st.loadLocal();
        st.once();
        const sn = st.snapshot();
        try report(init.io, .{
            .ok = sn.state != .failed,
            .state = sn.state,
            .active_version = sn.active_version,
            .latest_version = sn.latest_version,
            .source = sn.source,
            .tag = sn.tagSlice(),
            .fetched = st.last_fetched.load(.acquire),
        });
        return;
    }
    if (eq(u8, cmd, "join")) {
        const invite = it.next() orelse return error.MissingArgument;
        const r = try join.run(init.gpa, init.io, invite, if (it.next()) |s| try std.fmt.parseFloat(f32, s) else 10);
        try report(init.io, r);
        if (!r.ok) std.process.exit(1);
        return;
    }
    if (eq(u8, cmd, "load")) {
        const r = try load.run(init.gpa, init.io, try options(load.Options, &it));
        try report(init.io, r);
        if (!r.ok) std.process.exit(1);
        return;
    }
    if (eq(u8, cmd, "soak")) {
        const p = try options(soak.Profile, &it);
        const r = try soak.run(init.gpa, p);
        try report(init.io, r);
        if (!r.ok) std.process.exit(1);
        return;
    }
    std.debug.print(usage, .{});
    return fail(init.io, "usage");
}

fn options(comptime T: type, it: anytype) !T {
    var p: T = .{};
    outer: while (it.next()) |a| {
        const i = std.mem.indexOfScalar(u8, a, '=') orelse return error.ExpectedKeyValue;
        inline for (comptime std.meta.fieldNames(T)) |n| if (std.mem.eql(u8, n, a[0..i])) {
            const F = @FieldType(T, n);
            @field(p, n) = if (F == bool) std.mem.eql(u8, a[i + 1 ..], "true") else if (F == f32) try std.fmt.parseFloat(f32, a[i + 1 ..]) else try std.fmt.parseInt(F, a[i + 1 ..], 10);
            continue :outer;
        };
        return error.UnknownOption;
    }
    return p;
}

fn report(io: std.Io, v: anytype) !void {
    var buf: [1024]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(io, &buf);
    try std.json.Stringify.value(v, .{}, &w.interface);
    try w.interface.writeAll("\n");
    try w.interface.flush();
}
fn fail(io: std.Io, reason: []const u8) !void {
    try report(io, .{ .ok = false, .@"error" = reason });
    std.process.exit(1);
}

fn roster(humans: u8) game.Roster {
    var r: game.Roster = undefined;
    for (&r, 0..) |*team, t| for (team, 0..) |*s, i| {
        s.* = .{ .control = if (i * 2 + t < humans) .human else .bot, .hero = .warden };
    };
    return r;
}

fn record(init: std.process.Init, path: []const u8, seed: u64, minutes: f32, humans: u8) !void {
    const ro = roster(humans);
    const g = try game.Game.create(init.gpa, .{ .seed = seed, .roster = ro });
    defer g.destroy();
    var rec = try replay.Recorder.init(init.gpa, g, seed, ro);
    defer rec.deinit();
    var prng: std.Random.DefaultPrng = .init(seed ^ 0x5eed);
    var n: u32 = 0;
    while (g.time < minutes * 60 and g.winner == null) {
        for (0..2 * game.team_size) |seat| {
            if (ro[seat / game.team_size][seat % game.team_size].control == .bot) continue;
            if (prng.random().float(f32) > 4 * game.dt) continue;
            try rec.command(@intCast(seat), replay.monkey(prng.random()));
            n += 1;
        }
        try rec.step();
        g.events.clearRetainingCapacity();
    }
    const bytes = try rec.finish();
    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = path, .data = bytes });
    try report(init.io, .{ .ok = true, .ticks = rec.tick, .commands = n, .bytes = bytes.len, .hash = std.fmt.hex(state_hash.of(g)) });
}

fn bench(init: std.process.Init) !void {
    const clock = std.Io.Clock.awake;
    const g = try game.Game.create(init.gpa, .{ .seed = 1, .roster = roster(0) });
    defer g.destroy();
    const ticks = 30 * 60 * 10;
    const samples = try init.gpa.alloc(u64, ticks);
    defer init.gpa.free(samples);
    for (samples) |*s| {
        const t = clock.now(init.io);
        g.tick();
        s.* = @intCast(t.durationTo(clock.now(init.io)).nanoseconds);
        g.events.clearRetainingCapacity();
    }
    std.mem.sort(u64, samples, {}, std.sort.asc(u64));
    var prng: std.Random.DefaultPrng = .init(1);
    var buf: [64]u8 = undefined;
    var bytes: u64 = 0;
    const n = 1_000_000;
    const t = clock.now(init.io);
    for (0..n) |_| {
        const b = try codec.pack(&buf, replay.monkey(prng.random()));
        bytes += b.len;
        std.mem.doNotOptimizeAway(try codec.unpack(game.Command, b));
    }
    const codec_ns: u64 = @intCast(@divTrunc(t.durationTo(clock.now(init.io)).nanoseconds, n));
    var world: usize = @sizeOf(game.comp.World);
    inline for (comptime @typeInfo(game.comp.Spec).@"struct".field_types) |C| world += @sizeOf(game.comp.World.Store(C));
    try report(init.io, .{
        .ok = true,
        .tick_us_p50 = samples[ticks / 2] / 1000,
        .tick_us_p99 = samples[ticks * 99 / 100] / 1000,
        .tick_us_max = samples[ticks - 1] / 1000,
        .command_roundtrip_ns = codec_ns,
        .command_bytes_avg = @as(f32, @floatFromInt(bytes)) / n,
        .world_kb = world / 1024,
        .nav_kb = @sizeOf(game.map.Nav) / 1024,
        .frames_kb = rep.ring * @sizeOf(rep.Frame) / 1024,
    });
}
