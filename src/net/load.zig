//! Many cheap clients over real UDP against a running moba-gamed started with `--rooms N`. They keep the protocol
//! honest (handshake, sealing, acknowledgements, orders) but do not decode snapshots.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const rep = @import("rep.zig");
const wire = @import("wire.zig");
const game = @import("../sim/game.zig");
const replay = @import("replay.zig");
const Udp = @import("../udp.zig").Udp;
const Addr = std.Io.net.IpAddress;

pub const Options = struct { rooms: u32 = 10, clients: u32 = 10, seconds: f32 = 20, port: u16 = 27600, workers: u16 = 1 };
pub const Report = struct { ok: bool, seated: u32, rooms: u32, down_packets: u64, down_kbps_per_client: f32, lost_pct: f32 };

const Dumb = struct {
    sock: Udp,
    to: Addr,
    ticket: wire.Ticket,
    crand: wire.Rand,
    conn: ?u32 = null,
    up: wire.Key = undefined,
    down: wire.Key = undefined,
    seq: u32 = 0,
    cmd: u16 = 0,
    newest: u32 = 0,
    top: u32 = 0,
    packets: u64 = 0,
    bytes: u64 = 0,
};

pub fn run(gpa: std.mem.Allocator, io: std.Io, o: Options) !Report {
    var prng: std.Random.DefaultPrng = .init(1);
    const rng = prng.random();
    const cs = try gpa.alloc(Dumb, o.rooms * o.clients);
    defer gpa.free(cs);
    var made: usize = 0;
    defer for (cs[0..made]) |c| c.sock.close(io);
    for (cs, 0..) |*c, i| {
        const room = i / o.clients;
        var name: [32]u8 = undefined;
        const any: Addr = .{ .ip4 = .unspecified(0) };
        var key: wire.Key = undefined;
        rng.bytes(&key);
        var nonce: [12]u8 = undefined;
        rng.bytes(&nonce);
        var ident: wire.Id = wire.no_id;
        std.mem.writeInt(u64, ident[0..8], i + 1, .little);
        c.* = .{
            .sock = try Udp.bind(io, any),
            .to = .{ .ip4 = .loopback(o.port + @as(u16, @intCast(room % o.workers))) },
            .ticket = wire.sealGrant(wire.roomKey(try std.fmt.bufPrint(&name, "LOAD-{d}", .{room})), .{ .match = wire.no_id, .ident = ident, .seat = rep.seats, .humans = 0, .expires_ms = std.math.maxInt(u64), .key = key, .empty = 0 }, nonce),
            .crand = undefined,
        };
        rng.bytes(&c.crand);
        made += 1;
    }
    const clock = std.Io.Clock.awake;
    const t0 = clock.now(io);
    var data: [8 * 1500]u8 = undefined;
    var pkt: [wire.mtu]u8 = undefined;
    var step: u32 = 0;
    const steps: u32 = @intFromFloat(o.seconds * 30);
    while (step < steps) : (step += 1) {
        for (cs) |*c| {
            while (true) {
                var ms: [8]std.Io.net.IncomingMessage = undefined;
                const err, const got = c.sock.receive(io, &ms, &data, 0);
                for (ms[0..got]) |m| take(c, m.data);
                if (err != null or got < ms.len) break;
            }
            if (c.conn) |id| {
                var body: [wire.max_body]u8 = undefined;
                var w: bits.Writer = .{ .buf = &body };
                const order = rng.uintLessThan(u8, 8) == 0;
                try codec.encode(&w, wire.Up{ .match = 1, .ack = c.newest, .stamp = 0, .first = c.cmd, .count = @intFromBool(order) });
                if (order) {
                    try codec.encode(&w, replay.monkey(rng));
                    c.cmd +%= 1;
                }
                c.seq += 1;
                c.sock.send(io, &c.to, wire.sealUp(&pkt, id, c.seq, try w.finish(), c.up)) catch {};
            } else if (step % 8 == 0) {
                c.sock.send(io, &c.to, wire.sealConnect(&pkt, &c.ticket, c.crand)) catch {};
            }
        }
        const next = @divTrunc(@as(i96, step + 1) * std.time.ns_per_s, 30);
        const now = t0.durationTo(clock.now(io)).nanoseconds;
        if (now < next) io.sleep(.fromNanoseconds(next - now), clock) catch {};
    }
    const secs = @as(f32, @floatFromInt(t0.durationTo(clock.now(io)).nanoseconds)) / 1e9;
    var r: Report = .{ .ok = true, .seated = 0, .rooms = o.rooms, .down_packets = 0, .down_kbps_per_client = 0, .lost_pct = 0 };
    var bytes: u64 = 0;
    var sent: u64 = 0;
    for (cs) |c| {
        r.seated += @intFromBool(c.conn != null);
        r.down_packets += c.packets;
        bytes += c.bytes;
        sent += c.top;
    }
    r.down_kbps_per_client = @as(f32, @floatFromInt(bytes)) / secs / 1000 / @as(f32, @floatFromInt(cs.len));
    r.lost_pct = if (sent == 0) 100 else 100 - 100 * @as(f32, @floatFromInt(r.down_packets)) / @as(f32, @floatFromInt(sent));
    r.ok = r.seated == cs.len and r.lost_pct < 1;
    return r;
}

fn take(c: *Dumb, pkt: []const u8) void {
    if (pkt.len == 0) return;
    if (pkt[0] == @intFromEnum(wire.Kind.accept) and c.conn == null) {
        const a = wire.openAccept(pkt, c.ticket.key, c.crand) catch return;
        c.conn = a.conn;
        c.up = wire.derive(c.ticket.key, c.crand, a.srand, "up");
        c.down = wire.derive(c.ticket.key, c.crand, a.srand, "down");
    } else if (pkt[0] == @intFromEnum(wire.Kind.down) and c.conn != null) {
        var buf: [wire.mtu]u8 = undefined;
        const o = wire.openDown(&buf, pkt, c.down) catch return;
        c.packets += 1;
        c.bytes += pkt.len;
        c.top = @max(c.top, o.seq);
        if (o.body.len >= 5) c.newest = @max(c.newest, std.mem.readInt(u32, o.body[0..4], .little));
    }
}
