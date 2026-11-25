//! The socket loop around a set of rooms: one thread, one UDP port, nothing shared. Runs inside moba-gamed and, for a
//! LAN game, inside the host's own client.
const std = @import("std");
const wire = @import("wire.zig");
const lan = @import("lan.zig");
const fleet = @import("fleet.zig");
const rep = @import("rep.zig");
const game = @import("../sim/game.zig");
const host_mod = @import("host.zig");
const Udp = @import("../udp.zig").Udp;
const Host = host_mod.Host;
const Addr = std.Io.net.IpAddress;

pub const Options = struct {
    port: u16,
    codes: []const []const u8,
    wait: u4 = 2,
    rematch: f32 = 25,
    worker: usize = 0,
    /// Stop after this long; 0 = run until `stop`.
    seconds: f64 = 0,
    stop: ?*const std.atomic.Value(bool) = null,
    /// Answer probes on the local network with the first room's code.
    lan: bool = false,
    gate: ?*host_mod.Gate = null,
    /// Open a room for every match a valid ticket names.
    fleet: ?struct { key: wire.Key, box: *fleet.Mailbox, max_rooms: u32, abandon: f32 = 60 } = null,
    /// One JSON line of numbers every ten seconds.
    report: bool = true,
};

const Socket = struct {
    s: Udp,
    io: std.Io,
    failed: u64 = 0,
    // Outgoing packets gather here and leave together (sendmmsg on Linux).
    n: usize = 0,
    to: [batch]Addr = undefined,
    out: [batch]std.Io.net.OutgoingMessage = undefined,
    bytes: [batch][wire.mtu]u8 = undefined,
    const batch = 64;

    fn send(ctx: *anyopaque, to: Addr, bytes: []const u8) void {
        const k: *Socket = @ptrCast(@alignCast(ctx));
        if (k.n == batch) k.flush();
        @memcpy(k.bytes[k.n][0..bytes.len], bytes);
        k.to[k.n] = to;
        k.out[k.n] = .{ .address = &k.to[k.n], .data_ptr = &k.bytes[k.n], .data_len = bytes.len };
        k.n += 1;
    }
    fn flush(k: *Socket) void {
        k.failed += k.s.sendMany(k.io, k.out[0..k.n]);
        k.n = 0;
    }
};

pub fn work(gpa: std.mem.Allocator, io: std.Io, o: Options) !void {
    const addr: Addr = .{ .ip4 = .unspecified(o.port) };
    var sock: Socket = .{ .s = try Udp.bind(io, addr), .io = io };
    defer sock.s.close(io);
    const out: host_mod.Out = .{ .ctx = &sock, .send = Socket.send };
    var secret: [std.Random.DefaultCsprng.secret_seed_length]u8 = undefined;
    try io.randomSecure(&secret);
    var csprng: std.Random.DefaultCsprng = .init(secret);
    const rng = csprng.random();
    var rooms: std.ArrayList(*Host) = .empty;
    defer rooms.deinit(gpa);
    for (o.codes) |code| try rooms.append(gpa, try Host.init(gpa, .{ .key = wire.roomKey(code), .wait_for = o.wait, .rematch = o.rematch, .gate = o.gate }, rng.int(u64) >> 1, rng));
    defer for (rooms.items) |h| h.deinit();
    if (rooms.items.len == 0 and o.fleet == null) return;
    // Matches already played: their tickets stay valid for a while, and must not open them again.
    var played: [512]wire.Id = @splat(wire.no_id);
    var played_n: usize = 0;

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
            const err, const n = sock.s.receive(io, &messages, &data, due - now);
            const secs = @as(f64, @floatFromInt(now)) / 1e9;
            const ms: u64 = @intCast(@divTrunc(std.Io.Clock.real.now(io).nanoseconds, std.time.ns_per_ms));
            for (messages[0..n]) |m| if (o.lan and lan.isProbe(m.data)) {
                var buf: [lan.probe_len]u8 = undefined;
                Socket.send(&sock, m.from, lan.answer(&buf, o.codes[0], rooms.items[0].humans()));
            } else {
                if (o.fleet) |f| if (rooms.items.len < f.max_rooms) if (arranged(f.key, m.data, ms)) |g| {
                    const known = for (rooms.items) |h| {
                        if (std.mem.eql(u8, &h.cfg.match, &g.match)) break true;
                    } else for (played) |id| {
                        if (std.mem.eql(u8, &id, &g.match)) break true;
                    } else false;
                    if (!known) try rooms.append(gpa, try Host.init(gpa, .{ .key = f.key, .match = g.match, .empty = g.empty, .wait_for = @max(1, g.humans), .patience = 45, .rematch = 0, .abandon = f.abandon }, rng.int(u64) >> 1, rng));
                };
                route(rooms.items, m.from, m.data, secs, ms, out);
            };
            sock.flush();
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
        sock.flush();
        if (o.fleet) |f| {
            var i: usize = 0;
            while (i < rooms.items.len) {
                const h = rooms.items[i];
                if (!h.finished(@as(f64, @floatFromInt(now)) / 1e9) or !f.box.push(outcome(h))) {
                    i += 1;
                    continue;
                }
                played[played_n % played.len] = h.cfg.match;
                played_n += 1;
                h.deinit();
                _ = rooms.swapRemove(i);
            }
            f.box.rooms.store(@intCast(rooms.items.len), .monotonic);
        }
        now = t0.durationTo(clock.now(io)).nanoseconds;
        busy += now - start;
        worst = @max(worst, now - start);
        steps += 1;
        due += period;
        if (now > due + 5 * period) {
            late += 1;
            due = now; // a long stall: drop the backlog instead of racing through it
        }
        if (o.report and now >= next_report) {
            next_report += 10 * std.time.ns_per_s;
            var humans: u32 = 0;
            var st: host_mod.Stats = .{};
            for (rooms.items) |h| {
                humans += h.humans();
                inline for (comptime std.meta.fieldNames(host_mod.Stats)) |n| @field(st, n) += @field(h.stats, n);
            }
            var buf: [1024]u8 = undefined;
            var w = std.Io.File.stdout().writerStreaming(io, &buf);
            try std.json.Stringify.value(.{ .ok = true, .worker = o.worker, .t = @divTrunc(now, std.time.ns_per_s), .rooms = rooms.items.len, .humans = humans, .step_us_avg = @divTrunc(busy, @as(i96, steps) * 1000), .step_us_max = @divTrunc(worst, 1000), .stalls = late, .send_failed = sock.failed, .stats = st }, .{}, &w.interface);
            try w.interface.writeAll("\n");
            try w.interface.flush();
            worst = 0;
            busy = 0;
            steps = 0;
        }
        if (o.seconds > 0 and @as(f64, @floatFromInt(now)) / 1e9 > o.seconds) return;
        if (o.stop) |flag| if (flag.load(.acquire)) return;
    }
}

fn route(rooms: []const *Host, from: Addr, pkt: []const u8, now: f64, ms: u64, out: host_mod.Out) void {
    if (pkt.len == 0) return;
    if (pkt[0] == @intFromEnum(wire.Kind.connect)) {
        for (rooms) |h| {
            _ = wire.openConnect(pkt, h.cfg.key) catch continue;
            return h.receive(from, pkt, now, ms, out);
        }
    } else if (wire.upConn(pkt)) |id| {
        for (rooms) |h| if (h.owns(id)) return h.receive(from, pkt, now, ms, out);
    }
}

/// The grant of a match the control plane arranged, when this is a current request to join one.
fn arranged(key: wire.Key, pkt: []const u8, now_ms: u64) ?wire.Grant {
    if (pkt.len == 0 or pkt[0] != @intFromEnum(wire.Kind.connect)) return null;
    const c = wire.openConnect(pkt, key) catch return null;
    if (!c.same_version or now_ms > c.grant.expires_ms or std.mem.eql(u8, &c.grant.match, &wire.no_id)) return null;
    return c.grant;
}

fn outcome(h: *const Host) fleet.Report {
    var r: fleet.Report = .{ .match = h.cfg.match, .winner = if (h.g.winner) |w| @intCast(w) else null, .duration_s = @intFromFloat(@min(h.g.time, 65535)), .outcomes = undefined, .n = 0 };
    for (h.seat, 0..) |s, i| {
        if (std.mem.eql(u8, &s.ident, &wire.no_id)) continue;
        const p = h.g.w.get(h.g.seatHero(@intCast(i)), .hero).?;
        r.outcomes[r.n] = .{ .seat = @intCast(i), .left = !s.here, .kills = p.kills, .deaths = p.deaths, .assists = p.assists, .cs = p.cs };
        r.n += 1;
    }
    return r;
}
