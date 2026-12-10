//! The client's socket, invite parsing and identity; net/client.zig holds the protocol.
const std = @import("std");
const wire = @import("net/wire.zig");
const rep = @import("net/rep.zig");
const Client = @import("net/client.zig").Client;
const game = @import("sim/game.zig");
const Udp = @import("udp.zig").Udp;

pub const Entry = union(enum) { code: []const u8, ticket: wire.Ticket };
pub const Invite = struct { addr: std.Io.net.IpAddress, entry: Entry };

/// `moon://1.2.3.4:27600/CODE`, or `/t.` and a ticket from the website. The scheme is optional.
pub fn parseInvite(text: []const u8) !Invite {
    var s = std.mem.trim(u8, text, " \t\r\n");
    if (std.mem.startsWith(u8, s, "moon://")) s = s["moon://".len..];
    const slash = std.mem.indexOfScalar(u8, s, '/') orelse return error.BadInvite;
    const colon = std.mem.lastIndexOfScalar(u8, s[0..slash], ':') orelse return error.BadInvite;
    const code = s[slash + 1 ..];
    const port = std.fmt.parseInt(u16, s[colon + 1 .. slash], 10) catch return error.BadInvite;
    const addr = std.Io.net.IpAddress.parse(s[0..colon], port) catch return error.BadInvite;
    if (std.mem.startsWith(u8, code, "t.")) return .{ .addr = addr, .entry = .{ .ticket = wire.Ticket.parse(code[2..]) catch return error.BadInvite } };
    if (code.len < 4 or code.len > 64) return error.BadInvite;
    for (code) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return error.BadInvite;
    return .{ .addr = addr, .entry = .{ .code = code } };
}

pub const NetPlay = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    sock: Udp,
    to: std.Io.net.IpAddress,
    client: *Client,
    csprng: std.Random.DefaultCsprng,
    t0: std.Io.Timestamp,
    last: f64 = 0,

    pub fn init(gpa: std.mem.Allocator, io: std.Io, invite: Invite, ident: u64) !*NetPlay {
        const n = try gpa.create(NetPlay);
        errdefer gpa.destroy(n);
        var secret: [std.Random.DefaultCsprng.secret_seed_length]u8 = undefined;
        try io.randomSecure(&secret);
        const any: std.Io.net.IpAddress = switch (invite.addr) {
            .ip4 => .{ .ip4 = .unspecified(0) },
            .ip6 => .{ .ip6 = .unspecified(0) },
        };
        n.* = .{ .gpa = gpa, .io = io, .sock = try Udp.bind(io, any), .to = invite.addr, .client = undefined, .csprng = .init(secret), .t0 = std.Io.Clock.awake.now(io) };
        errdefer n.sock.close(io);
        const rng = n.csprng.random();
        const ticket = switch (invite.entry) {
            .ticket => |t| t,
            .code => |code| blk: {
                var key: wire.Key = undefined;
                rng.bytes(&key);
                var nonce: [12]u8 = undefined;
                rng.bytes(&nonce);
                var id: wire.Id = wire.no_id;
                std.mem.writeInt(u64, id[0..8], ident, .little);
                break :blk wire.sealGrant(wire.roomKey(code), .{ .match = wire.no_id, .ident = id, .seat = rep.seats, .humans = 0, .expires_ms = std.math.maxInt(u64), .key = key, .empty = 0 }, nonce);
            },
        };
        n.client = try Client.init(gpa, ticket, rng);
        return n;
    }
    pub fn deinit(n: *NetPlay) void {
        n.client.deinit();
        n.sock.close(n.io);
        n.gpa.destroy(n);
    }

    pub fn now(n: *NetPlay) f64 {
        return @as(f64, @floatFromInt(n.t0.durationTo(std.Io.Clock.awake.now(n.io)).nanoseconds)) / 1e9;
    }

    /// Take in whatever has arrived and send what is due. Never waits.
    pub fn pump(n: *NetPlay) void {
        var data: [32 * 1500]u8 = undefined;
        while (true) {
            var ms: [32]std.Io.net.IncomingMessage = undefined;
            const err, const got = n.sock.receive(n.io, &ms, &data, 0);
            for (ms[0..got]) |m| if (m.from.eql(&n.to)) n.client.receive(m.data, n.now());
            if (err != null or got < ms.len) break;
        }
        var buf: [wire.mtu]u8 = undefined;
        if (n.client.poll(n.now(), &buf)) |b| n.sock.send(n.io, &n.to, b) catch {};
    }

    pub fn send(ctx: *anyopaque, c: game.Command) void {
        const n: *NetPlay = @ptrCast(@alignCast(ctx));
        n.client.command(c);
    }

    /// A line for the player while something is missing.
    pub fn status(n: *NetPlay, buf: []u8) ?[]const u8 {
        const c = n.client;
        if (c.state == .wrong_version) return "版本与服务器不一致，请更新客户端";
        if (c.mirror == null) return "正在连接服务器…";
        if (c.state == .connecting or n.now() - c.last_heard > 1.5) return "连接中断，正在重连…";
        const g = &c.frames[c.newest % rep.ring].globals;
        if (c.frames[c.newest % rep.ring].tick == c.newest and g.waiting_for == @import("net/host.zig").waiting_for_host) return "等房主开局";
        if (c.frames[c.newest % rep.ring].tick == c.newest and g.waiting_for > 0) return std.fmt.bufPrint(buf, "还差 {d} 人开局", .{g.waiting_for}) catch null;
        return null;
    }
};

/// Keeps the same seat after a restart.
pub fn identity(io: std.Io, home: ?[]const u8) !u64 {
    var fresh: [8]u8 = undefined;
    try io.randomSecure(&fresh);
    const id = std.mem.readInt(u64, &fresh, .little) | 1;
    const dir_path = home orelse return id;
    var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{}) catch return id;
    defer dir.close(io);
    var buf: [8]u8 = undefined;
    const have = dir.readFile(io, ".moon-light-id", &buf) catch "";
    if (have.len == 8) return std.mem.readInt(u64, &buf, .little) | 1;
    dir.writeFile(io, .{ .sub_path = ".moon-light-id", .data = &fresh }) catch {};
    return id;
}

test "invites" {
    const a = try parseInvite(" moon://10.0.0.2:27600/ABCD-23 \n");
    try std.testing.expect(a.addr.getPort() == 27600 and std.mem.eql(u8, a.entry.code, "ABCD-23"));
    for ([_][]const u8{ "", "moon://", "1.2.3.4/ABCD", "1.2.3.4:1/AB", "host:27600/ABCD", "1.2.3.4:99999/ABCD", "1.2.3.4:1/AB CD", "1.2.3.4:1/t.abcd" }) |s| try std.testing.expectError(error.BadInvite, parseInvite(s));
}
