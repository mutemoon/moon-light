//! Dedicated game server. Each worker thread owns one UDP port and a set of rooms, and shares nothing.
//! `moba-gamed --port 27600 --workers 1 --wait 2 --code CODE [--code CODE ...]`; rooms are dealt to workers in turn.
//! Prints one JSON line per worker every ten seconds.
const std = @import("std");
const wire = @import("net/wire.zig");
const host_mod = @import("net/host.zig");
const game = @import("sim/game.zig");
const Host = host_mod.Host;
const Addr = std.Io.net.IpAddress;

const Config = struct {
    port: u16 = 27600,
    workers: u8 = 1,
    wait: u4 = 2,
    rematch: f32 = 25,
    seconds: f64 = 0, // stop after this long; 0 = run forever
    codes: std.ArrayList([]const u8) = .empty,
};

pub fn main(init: std.process.Init) !void {
    var cfg: Config = .{};
    var it = init.minimal.args.iterate();
    _ = it.next();
    const eq = std.mem.eql;
    while (it.next()) |a| {
        const v = it.next() orelse return error.MissingArgument;
        if (eq(u8, a, "--port")) cfg.port = try std.fmt.parseInt(u16, v, 10) else if (eq(u8, a, "--workers")) cfg.workers = try std.fmt.parseInt(u8, v, 10) else if (eq(u8, a, "--wait")) cfg.wait = try std.fmt.parseInt(u4, v, 10) else if (eq(u8, a, "--rematch")) cfg.rematch = try std.fmt.parseFloat(f32, v) else if (eq(u8, a, "--seconds")) cfg.seconds = try std.fmt.parseFloat(f64, v) else if (eq(u8, a, "--code")) try cfg.codes.append(init.gpa, v) else return error.UnknownArgument;
    }
    if (cfg.codes.items.len == 0 or cfg.workers == 0 or cfg.wait == 0 or cfg.wait > 10) {
        std.debug.print("usage: moba-gamed --code CODE [--port 27600] [--workers 1] [--wait 2] [--rematch 25] [--seconds 0]\n", .{});
        return error.Usage;
    }
    // Built once, before any thread reads it.
    game.map.terrain.ensure();
    const threads = try init.gpa.alloc(std.Thread, cfg.workers);
    defer init.gpa.free(threads);
    for (threads, 0..) |*t, i| t.* = try std.Thread.spawn(.{}, run, .{ init.gpa, init.io, &cfg, i });
    for (threads) |t| t.join();
}

fn run(gpa: std.mem.Allocator, io: std.Io, cfg: *const Config, index: usize) void {
    work(gpa, io, cfg, index) catch |e| {
        // A dead worker means dead matches: leave loudly so the supervisor restarts us.
        std.debug.print("worker {d}: {s}\n", .{ index, @errorName(e) });
        std.process.exit(1);
    };
}

const Socket = struct {
    s: std.Io.net.Socket,
    io: std.Io,
    failed: u64 = 0,
    fn send(ctx: *anyopaque, to: Addr, bytes: []const u8) void {
        const k: *Socket = @ptrCast(@alignCast(ctx));
        k.s.send(k.io, &to, bytes) catch {
            k.failed += 1;
        };
    }
};

fn work(gpa: std.mem.Allocator, io: std.Io, cfg: *const Config, index: usize) !void {
    const addr: Addr = .{ .ip4 = .unspecified(cfg.port + @as(u16, @intCast(index))) };
    var sock: Socket = .{ .s = try addr.bind(io, .{ .mode = .dgram }), .io = io };
    defer sock.s.close(io);
    const out: host_mod.Out = .{ .ctx = &sock, .send = Socket.send };
    var secret: [std.Random.DefaultCsprng.secret_seed_length]u8 = undefined;
    try io.randomSecure(&secret);
    var csprng: std.Random.DefaultCsprng = .init(secret);
    const rng = csprng.random();
    var rooms: std.ArrayList(*Host) = .empty;
    defer rooms.deinit(gpa);
    for (cfg.codes.items, 0..) |code, i| if (i % cfg.workers == index) {
        try rooms.append(gpa, try Host.init(gpa, .{ .key = wire.roomKey(code), .wait_for = cfg.wait, .rematch = cfg.rematch }, rng.int(u64) >> 1, rng));
    };
    defer for (rooms.items) |h| h.deinit();
    if (rooms.items.len == 0) return;

    const clock = std.Io.Clock.awake;
    const t0 = clock.now(io);
    const period: i96 = std.time.ns_per_s / 30;
    var due: i96 = period;
    var busy: i96 = 0;
    var worst: i96 = 0;
    var late: u64 = 0;
    var steps: u64 = 0;
    var next_report: i96 = 10 * std.time.ns_per_s;
    var messages: [64]std.Io.net.IncomingMessage = undefined;
    var data: [64 * 1500]u8 = undefined;
    while (true) {
        var now = t0.durationTo(clock.now(io)).nanoseconds;
        // Idle time belongs to the socket: sleep in the kernel until a packet or the next step.
        while (now < due) {
            for (&messages) |*m| m.* = .init;
            const err, const n = sock.s.receiveManyTimeout(io, &messages, &data, .{}, .{ .duration = .{ .raw = .fromNanoseconds(due - now), .clock = clock } });
            const secs = @as(f64, @floatFromInt(now)) / 1e9;
            const ms: u64 = @intCast(@divTrunc(std.Io.Clock.real.now(io).nanoseconds, std.time.ns_per_ms));
            for (messages[0..n]) |m| route(rooms.items, m.from, m.data, secs, ms, out);
            if (err) |e| switch (e) {
                error.Timeout => {},
                // Answers to our packets from vanished peers surface here on some systems.
                error.PortUnreachable, error.ConnectionResetByPeer => {},
                else => return e,
            };
            now = t0.durationTo(clock.now(io)).nanoseconds;
        }
        const start = now;
        for (rooms.items) |h| try h.step(@as(f64, @floatFromInt(now)) / 1e9, out);
        now = t0.durationTo(clock.now(io)).nanoseconds;
        busy += now - start;
        worst = @max(worst, now - start);
        steps += 1;
        due += period;
        if (now > due + 5 * period) {
            late += 1;
            due = now; // a long stall: drop the backlog instead of racing through it
        }
        if (now >= next_report) {
            next_report += 10 * std.time.ns_per_s;
            var humans: u32 = 0;
            var st: host_mod.Stats = .{};
            for (rooms.items) |h| {
                humans += h.humans();
                inline for (comptime std.meta.fieldNames(host_mod.Stats)) |n| @field(st, n) += @field(h.stats, n);
            }
            var buf: [1024]u8 = undefined;
            var w = std.Io.File.stdout().writerStreaming(io, &buf);
            try std.json.Stringify.value(.{ .ok = true, .worker = index, .t = @divTrunc(now, std.time.ns_per_s), .rooms = rooms.items.len, .humans = humans, .step_us_avg = @divTrunc(busy, @as(i96, steps) * 1000), .step_us_max = @divTrunc(worst, 1000), .stalls = late, .send_failed = sock.failed, .stats = st }, .{}, &w.interface);
            try w.interface.writeAll("\n");
            try w.interface.flush();
            worst = 0;
            busy = 0;
            steps = 0;
        }
        if (cfg.seconds > 0 and @as(f64, @floatFromInt(now)) / 1e9 > cfg.seconds) return;
    }
}

fn route(rooms: []const *Host, from: Addr, pkt: []const u8, now: f64, ms: u64, out: host_mod.Out) void {
    if (pkt.len == 0) return;
    if (pkt[0] == @intFromEnum(wire.Kind.connect)) {
        for (rooms) |h| {
            _ = wire.openConnect(pkt, h.cfg.key) catch |e| if (e == error.Forged) continue;
            return h.receive(from, pkt, now, ms, out);
        }
    } else if (wire.upConn(pkt)) |id| {
        for (rooms) |h| if (h.owns(id)) return h.receive(from, pkt, now, ms, out);
    }
}
