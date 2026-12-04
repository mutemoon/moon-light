//! LAN play in the client: hosting a room on a thread of our own, and listening for other people's.
const std = @import("std");
const lan = @import("net/lan.zig");
const serve = @import("net/serve.zig");
const Udp = @import("udp.zig").Udp;
const Addr = std.Io.net.IpAddress;

pub const Hosted = struct {
    gpa: std.mem.Allocator,
    thread: std.Thread,
    stop: std.atomic.Value(bool) = .init(false),
    failed: std.atomic.Value(bool) = .init(false),
    gate: @import("net/host.zig").Gate = .{},
    code: [8]u8,
    codes: [1][]const u8 = undefined,

    pub fn start(gpa: std.mem.Allocator, io: std.Io) !*Hosted {
        const h = try gpa.create(Hosted);
        errdefer gpa.destroy(h);
        h.* = .{ .gpa = gpa, .thread = undefined, .code = undefined };
        try io.randomSecure(&h.code);
        for (&h.code) |*c| c.* = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"[c.* % 32];
        h.codes = .{&h.code};
        h.thread = try std.Thread.spawn(.{}, run, .{ h, io });
        return h;
    }
    fn run(h: *Hosted, io: std.Io) void {
        serve.work(h.gpa, io, .{ .port = lan.port, .codes = &h.codes, .stop = &h.stop, .lan = true, .gate = &h.gate, .report = false }) catch h.failed.store(true, .release);
    }
    pub fn finish(h: *Hosted) void {
        h.stop.store(true, .release);
        h.thread.join();
        h.gpa.destroy(h);
    }
};

pub const Room = struct { at: Addr, humans: u8, same_version: bool, code: [lan.max_code]u8, code_len: u8, seen: f64 };

/// Rooms answering on the network; entries fade after three seconds of silence.
pub const Scan = struct {
    io: std.Io,
    sock: Udp,
    rooms: [4]Room = undefined,
    n: usize = 0,
    next: f64 = 0,

    pub fn init(io: std.Io) !Scan {
        return .{ .io = io, .sock = try Udp.bindBroadcast(io, .{ .ip4 = .unspecified(0) }) };
    }
    pub fn deinit(s: *Scan) void {
        s.sock.close(s.io);
    }

    pub fn update(s: *Scan, now: f64) void {
        if (now >= s.next) {
            s.next = now + 1;
            var buf: [lan.probe_len]u8 = undefined;
            const b = lan.probe(&buf);
            s.sock.send(s.io, &.{ .ip4 = .{ .bytes = @splat(255), .port = lan.port } }, b) catch {};
            s.sock.send(s.io, &.{ .ip4 = .loopback(lan.port) }, b) catch {};
        }
        var data: [8 * 1500]u8 = undefined;
        var ms: [8]std.Io.net.IncomingMessage = undefined;
        _, const got = s.sock.receive(s.io, &ms, &data, 0);
        for (ms[0..got]) |m| s.take(m.from, m.data, now);
        var i: usize = 0;
        while (i < s.n) if (now - s.rooms[i].seen > 3) {
            s.n -= 1;
            s.rooms[i] = s.rooms[s.n];
        } else {
            i += 1;
        };
    }
    fn take(s: *Scan, from: Addr, b: []const u8, now: f64) void {
        const f = lan.parse(b) orelse return;
        var r: Room = .{ .at = from, .humans = f.humans, .same_version = f.same_version, .code = undefined, .code_len = @intCast(f.code.len), .seen = now };
        @memcpy(r.code[0..f.code.len], f.code);
        // One room may answer on several addresses; the code tells.
        for (s.rooms[0..s.n]) |*x| if (std.mem.eql(u8, x.code[0..x.code_len], f.code)) {
            x.* = r;
            return;
        };
        if (s.n == s.rooms.len) return;
        s.rooms[s.n] = r;
        s.n += 1;
    }
};

test "a hosted room is found on this machine and goes away when it stops" {
    const io = std.testing.io;
    const h = try Hosted.start(std.heap.smp_allocator, io);
    var s = try Scan.init(io);
    defer s.deinit();
    var t: f64 = 0;
    while (t < 5 and s.n == 0) : (t += 0.05) {
        s.update(t);
        io.sleep(.fromMilliseconds(50), .awake) catch {};
    }
    const found = s.n;
    const same = found > 0 and s.rooms[0].same_version and std.mem.eql(u8, s.rooms[0].code[0..s.rooms[0].code_len], &h.code);
    // Another program may hold the port on a developer's machine.
    const busy = h.failed.load(.acquire);
    h.finish();
    if (busy) return error.SkipZigTest;
    try std.testing.expect(found == 1 and same);
    s.update(t); // drain any duplicate reply sent before h stopped
    s.update(t + 10);
    try std.testing.expect(s.n == 0);
}
