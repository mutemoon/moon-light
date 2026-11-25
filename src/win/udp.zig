//! Non-blocking Winsock datagrams with the interface of udp.zig.
const std = @import("std");
const net = std.Io.net;
const IpAddress = net.IpAddress;

const SOCKET = usize;
const invalid: SOCKET = std.math.maxInt(SOCKET);
const PollFd = extern struct { fd: SOCKET, events: i16, revents: i16 = 0 };
extern "ws2_32" fn WSAStartup(u16, *[512]u8) callconv(.winapi) c_int;
extern "ws2_32" fn WSAGetLastError() callconv(.winapi) c_int;
extern "ws2_32" fn socket(c_int, c_int, c_int) callconv(.winapi) SOCKET;
extern "ws2_32" fn closesocket(SOCKET) callconv(.winapi) c_int;
extern "ws2_32" fn ioctlsocket(SOCKET, c_long, *c_ulong) callconv(.winapi) c_int;
extern "ws2_32" fn WSAIoctl(SOCKET, u32, ?*const anyopaque, u32, ?*anyopaque, u32, *u32, ?*anyopaque, ?*anyopaque) callconv(.winapi) c_int;
extern "ws2_32" fn setsockopt(SOCKET, c_int, c_int, *const anyopaque, c_int) callconv(.winapi) c_int;
extern "ws2_32" fn sendto(SOCKET, [*]const u8, c_int, c_int, *const Sockaddr, c_int) callconv(.winapi) c_int;
extern "ws2_32" fn recvfrom(SOCKET, [*]u8, c_int, c_int, *Sockaddr, *c_int) callconv(.winapi) c_int;
extern "ws2_32" fn WSAPoll(*PollFd, c_ulong, c_int) callconv(.winapi) c_int;

const winBind = @extern(*const fn (SOCKET, *const Sockaddr, c_int) callconv(.winapi) c_int, .{ .name = "bind", .library_name = "ws2_32" });

/// Big enough for both families; ports and flow labels in network order.
const Sockaddr = extern struct {
    family: u16 = 0,
    port: [2]u8 = @splat(0),
    body: [24]u8 = @splat(0), // v4: address; v6: flow, address, scope

    fn from(a: *const IpAddress) Sockaddr {
        var s: Sockaddr = .{};
        switch (a.*) {
            .ip4 => |v| {
                s.family = 2;
                std.mem.writeInt(u16, &s.port, v.port, .big);
                s.body[0..4].* = v.bytes;
            },
            .ip6 => |v| {
                s.family = 23;
                std.mem.writeInt(u16, &s.port, v.port, .big);
                s.body[4..20].* = v.bytes;
            },
        }
        return s;
    }
    fn len(s: *const Sockaddr) c_int {
        return if (s.family == 2) 16 else 28;
    }
    fn to(s: *const Sockaddr) IpAddress {
        const port = std.mem.readInt(u16, &s.port, .big);
        if (s.family == 2) return .{ .ip4 = .{ .bytes = s.body[0..4].*, .port = port } };
        return .{ .ip6 = .{ .bytes = s.body[4..20].*, .port = port } };
    }
};

pub const Udp = struct {
    s: SOCKET,

    pub fn bind(_: std.Io, addr: IpAddress) !Udp {
        var data: [512]u8 align(8) = undefined;
        if (WSAStartup(0x0202, &data) != 0) return error.NetworkDown;
        const sa: Sockaddr = .from(&addr);
        const s = socket(sa.family, 2, 17);
        if (s == invalid) return error.NetworkDown;
        errdefer _ = closesocket(s);
        var on: c_ulong = 1;
        if (ioctlsocket(s, @bitCast(@as(u32, 0x8004667E)), &on) != 0) return error.NetworkDown; // non-blocking
        // Answers to packets a vanished peer refused must not surface as receive errors.
        var off: u32 = 0;
        var got: u32 = 0;
        _ = WSAIoctl(s, 0x9800000C, &off, 4, null, 0, &got, null, null);
        if (winBind(s, &sa, sa.len()) != 0) return error.AddressInUse;
        return .{ .s = s };
    }
    pub fn bindBroadcast(io: std.Io, addr: IpAddress) !Udp {
        const u = try bind(io, addr);
        errdefer u.close(io);
        var on: c_int = 1;
        if (setsockopt(u.s, 0xffff, 0x0020, @ptrCast(&on), 4) != 0) return error.NetworkDown; // SOL_SOCKET, SO_BROADCAST
        return u;
    }
    pub fn close(u: *const Udp, _: std.Io) void {
        _ = closesocket(u.s);
    }
    pub fn send(u: *const Udp, _: std.Io, to: *const IpAddress, bytes: []const u8) !void {
        const sa: Sockaddr = .from(to);
        if (sendto(u.s, bytes.ptr, @intCast(bytes.len), 0, &sa, sa.len()) < 0) return error.NetworkUnreachable;
    }
    pub fn sendMany(u: *const Udp, io: std.Io, messages: []net.OutgoingMessage) usize {
        var failed: usize = 0;
        for (messages) |m| u.send(io, m.address, m.data_ptr[0..m.data_len]) catch {
            failed += 1;
        };
        return failed;
    }
    pub fn receive(u: *const Udp, _: std.Io, messages: []net.IncomingMessage, data: []u8, ns: i96) struct { ?net.Socket.ReceiveTimeoutError, usize } {
        const each = data.len / messages.len;
        if (ns > 0) {
            var p: PollFd = .{ .fd = u.s, .events = 0x0100 }; // readable
            // Rounded up, so a short wait never turns into spinning.
            _ = WSAPoll(&p, 1, @intCast(@min(@divTrunc(ns + std.time.ns_per_ms - 1, std.time.ns_per_ms), 1000)));
        }
        for (messages, 0..) |*m, i| {
            var sa: Sockaddr = .{};
            var len: c_int = @sizeOf(Sockaddr);
            const n = recvfrom(u.s, data.ptr + i * each, @intCast(each), 0, &sa, &len);
            if (n < 0) {
                if (i > 0) return .{ null, i };
                return .{ if (WSAGetLastError() == 10035) error.Timeout else error.PortUnreachable, 0 };
            }
            m.* = .init;
            m.from = sa.to();
            m.data = data[i * each ..][0..@intCast(n)];
        }
        return .{ null, messages.len };
    }
};
