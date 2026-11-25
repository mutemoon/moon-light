//! One datagram socket. std.Io everywhere except Windows, where its receive cannot wait with a timeout (Zig 0.17.1).
const std = @import("std");
const net = std.Io.net;
const windows = @import("builtin").os.tag == .windows;

pub const Udp = if (windows) @import("win/udp.zig").Udp else struct {
    s: net.Socket,
    const Self = @This();

    pub fn bind(io: std.Io, addr: net.IpAddress) !Self {
        return .{ .s = try addr.bind(io, .{ .mode = .dgram }) };
    }
    pub fn bindBroadcast(io: std.Io, addr: net.IpAddress) !Self {
        return .{ .s = try addr.bind(io, .{ .mode = .dgram, .allow_broadcast = true }) };
    }
    pub fn close(u: *const Self, io: std.Io) void {
        u.s.close(io);
    }
    pub fn send(u: *const Self, io: std.Io, to: *const net.IpAddress, bytes: []const u8) !void {
        return u.s.send(io, to, bytes);
    }
    /// Several datagrams in one system call where there is one. Returns how many could not be sent.
    pub fn sendMany(u: *const Self, io: std.Io, messages: []net.OutgoingMessage) usize {
        var from: usize = 0;
        var failed: usize = 0;
        while (from < messages.len) {
            const err, const done = u.s.sendManyTimeout(io, messages[from..], .{}, .none);
            from += done;
            if (err != null) {
                failed += 1;
                from += 1; // give up on this one only
            }
        }
        return failed;
    }
    /// Waits up to `ns` for the first datagram, then takes what is there.
    pub fn receive(u: *const Self, io: std.Io, messages: []net.IncomingMessage, data: []u8, ns: i96) struct { ?net.Socket.ReceiveTimeoutError, usize } {
        for (messages) |*m| m.* = .init;
        const err, const n = u.s.receiveManyTimeout(io, messages, data, .{}, .{ .duration = .{ .raw = .fromNanoseconds(ns), .clock = .awake } });
        return .{ err, n };
    }
};

test "datagrams arrive and an empty socket times out" {
    const io = std.testing.io;
    const local: net.IpAddress = .{ .ip4 = .loopback(0) };
    const a = try Udp.bind(io, .{ .ip4 = .loopback(27655) });
    defer a.close(io);
    const b = try Udp.bind(io, local);
    defer b.close(io);
    const to: net.IpAddress = .{ .ip4 = .loopback(27655) };
    try b.send(io, &to, "one");
    try b.send(io, &to, "second");
    var data: [4 * 1500]u8 = undefined;
    var ms: [4]net.IncomingMessage = undefined;
    var seen: usize = 0;
    var bytes: usize = 0;
    for (0..20) |_| {
        _, const n = a.receive(io, &ms, &data, 50 * std.time.ns_per_ms);
        for (ms[0..n]) |m| {
            bytes += m.data.len;
            try std.testing.expectEqual([4]u8{ 127, 0, 0, 1 }, m.from.ip4.bytes);
        }
        seen += n;
        if (seen == 2) break;
    }
    try std.testing.expectEqual(2, seen);
    try std.testing.expectEqual(9, bytes);
    const err, const n = a.receive(io, &ms, &data, 0);
    try std.testing.expectEqual(0, n);
    try std.testing.expectEqual(error.Timeout, err.?);
}
