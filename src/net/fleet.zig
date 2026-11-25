//! Talking to the control plane: heartbeats and match reports over HTTP, on a thread of their own. Workers only push
//! into a lock-free ring, so nothing here can delay a tick.
const std = @import("std");
const api = @import("api.zig");
const wire = @import("wire.zig");
const rep = @import("rep.zig");
const Hmac = std.crypto.auth.hmac.sha2.HmacSha256;

pub const Outcome = struct { seat: u8, left: bool, kills: u16, deaths: u16, assists: u16, cs: u16 };
pub const Report = struct { match: wire.Id, winner: ?u1, duration_s: u16, outcomes: [rep.seats]Outcome, n: u8 };

/// Written by one worker, read by the link's thread.
pub const Mailbox = struct {
    ring: [64]Report = undefined,
    head: std.atomic.Value(u32) = .init(0),
    tail: std.atomic.Value(u32) = .init(0),
    rooms: std.atomic.Value(u32) = .init(0),

    /// False when full; the caller keeps the match and tries again.
    pub fn push(m: *Mailbox, r: Report) bool {
        const h = m.head.load(.monotonic);
        if (h -% m.tail.load(.acquire) == m.ring.len) return false;
        m.ring[h % m.ring.len] = r;
        m.head.store(h +% 1, .release);
        return true;
    }
    fn peek(m: *Mailbox) ?*const Report {
        const t = m.tail.load(.monotonic);
        return if (t == m.head.load(.acquire)) null else &m.ring[t % m.ring.len];
    }
    fn drop(m: *Mailbox) void {
        _ = m.tail.fetchAdd(1, .release);
    }
};

pub const Options = struct {
    /// Control plane, e.g. http://127.0.0.1:8787
    url: []const u8,
    key: wire.Key,
    server: []const u8,
    host: []const u8,
    port: u16,
    workers: u8,
    capacity: u32,
};

pub fn uuid(id: wire.Id) [36]u8 {
    const hex = std.fmt.bytesToHex(id, .lower);
    return (hex[0..8] ++ "-" ++ hex[8..12] ++ "-" ++ hex[12..16] ++ "-" ++ hex[16..20] ++ "-" ++ hex[20..32]).*;
}

pub fn run(gpa: std.mem.Allocator, io: std.Io, o: Options, boxes: []Mailbox, stop: *const std.atomic.Value(bool)) void {
    var http: std.http.Client = .{ .allocator = gpa, .io = io };
    defer http.deinit();
    var beat: u32 = 0;
    while (!stop.load(.acquire)) : (beat += 1) {
        for (boxes) |*b| while (b.peek()) |r| {
            // Kept until acknowledged; the control plane ignores repeats.
            if (!sendReport(gpa, io, &http, o, r)) break;
            b.drop();
        };
        if (beat % 10 == 0) {
            var rooms: u32 = 0;
            for (boxes) |*b| rooms += b.rooms.load(.monotonic);
            const proto = std.fmt.hex(wire.proto);
            _ = post(gpa, io, &http, o, "/v1/fleet/heartbeat", .{ .server = o.server, .host = o.host, .port = o.port, .workers = o.workers, .proto = &proto, .rooms = rooms, .capacity = o.capacity, .draining = false });
        }
        io.sleep(.fromMilliseconds(500), .awake) catch return;
    }
}

fn sendReport(gpa: std.mem.Allocator, io: std.Io, http: *std.http.Client, o: Options, r: *const Report) bool {
    const id = uuid(r.match);
    return post(gpa, io, http, o, "/v1/fleet/report", .{ .server = o.server, .match = &id, .winner = r.winner, .duration_s = r.duration_s, .outcomes = r.outcomes[0..r.n] });
}

/// The field names must be the ones api.zig declares; checked when this compiles.
fn same(comptime T: type, comptime V: type) void {
    const a = @typeInfo(T).@"struct".field_names;
    const b = @typeInfo(V).@"struct".field_names;
    if (a.len != b.len) @compileError("does not match " ++ @typeName(T));
    for (a, b) |x, y| if (!std.mem.eql(u8, x, y)) @compileError(@typeName(T) ++ " expects " ++ x ++ ", got " ++ y);
}

fn post(gpa: std.mem.Allocator, io: std.Io, http: *std.http.Client, o: Options, comptime path: []const u8, v: anytype) bool {
    comptime for (api.routes) |r| if (std.mem.eql(u8, r.path, path)) same(r.req, @TypeOf(v));
    comptime same(api.Outcome, Outcome);
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    std.json.Stringify.value(v, .{}, &out.writer) catch return false;
    var time_buf: [24]u8 = undefined;
    const time = std.fmt.bufPrint(&time_buf, "{d}", .{@divTrunc(std.Io.Clock.real.now(io).nanoseconds, std.time.ns_per_ms)}) catch return false;
    var mac: [Hmac.mac_length]u8 = undefined;
    var h: Hmac = .init(&o.key);
    h.update(time);
    h.update(".");
    h.update(out.written());
    h.final(&mac);
    const sig = std.fmt.bytesToHex(mac, .lower);
    const url = std.fmt.allocPrint(gpa, "{s}" ++ path, .{o.url}) catch return false;
    defer gpa.free(url);
    const res = http.fetch(.{
        .location = .{ .url = url },
        .method = .POST,
        .payload = out.written(),
        .headers = .{ .content_type = .{ .override = "application/json" } },
        .extra_headers = &.{ .{ .name = "x-moon-time", .value = time }, .{ .name = "x-moon-sig", .value = &sig } },
    }) catch |e| {
        std.debug.print("control plane: {s}\n", .{@errorName(e)});
        return false;
    };
    if (res.status.class() != .success) std.debug.print("control plane: {s} {d}\n", .{ path, @intFromEnum(res.status) });
    return res.status.class() == .success;
}

test "mailbox: first in, first out, full refuses; uuid text" {
    var m: Mailbox = .{};
    var r: Report = .{ .match = @splat(0xab), .winner = 1, .duration_s = 0, .outcomes = undefined, .n = 0 };
    for (0..64) |i| {
        r.duration_s = @intCast(i);
        try std.testing.expect(m.push(r));
    }
    try std.testing.expect(!m.push(r));
    for (0..64) |i| {
        try std.testing.expect(m.peek().?.duration_s == i);
        m.drop();
    }
    try std.testing.expect(m.peek() == null and m.push(r));
    try std.testing.expectEqualStrings("abababab-abab-abab-abab-abababababab", &uuid(r.match));
}
