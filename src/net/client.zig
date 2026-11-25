//! The player's end of a match. Like host.zig it has no sockets and no clock: feed it packets, call `advance` once
//! per 30 Hz step, send what it hands out.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const rep = @import("rep.zig");
const wire = @import("wire.zig");
const events = @import("events.zig");
const predict = @import("predict.zig");
const game = @import("../sim/game.zig");

pub const State = enum { connecting, playing, wrong_version };
/// Frames the view stays behind the newest one, to ride out jitter.
const min_delay = 2;
const max_delay = 8;

pub const Client = struct {
    gpa: std.mem.Allocator,
    server: wire.Key,
    grant: wire.Grant,
    rng: std.Random,
    state: State = .connecting,
    seat: rep.Seat = 0,
    crand: wire.Rand,
    conn: u32 = 0,
    up: wire.Key = undefined,
    down: wire.Key = undefined,
    seq: u32 = 0,
    window: wire.Window = .{},
    last_heard: f64 = 0,
    next_send: f64 = 0,
    rtt: f32 = 0,

    frames: *[rep.ring]rep.Frame,
    /// Events of every tick, kept separately: one snapshot may carry those of many.
    blocks: *[rep.ring]struct { tick: u32 = 0, b: events.Block = .{} },
    empty: *rep.Frame,
    newest: u32 = 0,
    shown: u32 = 0,
    delay: f32 = min_delay,
    match: u8 = 0,
    mirror: ?rep.Mirror = null,
    predictor: predict.Predictor = .{},

    cmds: [64]game.Command = undefined,
    cmd_first: u16 = 0,
    cmd_len: u16 = 0,

    parts: [wire.max_frags][wire.frag_body]u8 = undefined,
    part_len: [wire.max_frags]usize = @splat(0),
    part_tick: u32 = 0,
    part_have: u8 = 0,
    part_count: u8 = 0,

    stats: struct { snapshots: u64 = 0, no_base: u64 = 0, bad: u64 = 0, stalls: u64 = 0, skips: u64 = 0, bytes: u64 = 0 } = .{},

    pub fn init(gpa: std.mem.Allocator, server: wire.Key, grant: wire.Grant, rng: std.Random) !*Client {
        const c = try gpa.create(Client);
        errdefer gpa.destroy(c);
        c.* = .{ .gpa = gpa, .server = server, .grant = grant, .rng = rng, .crand = undefined, .frames = undefined, .blocks = undefined, .empty = undefined };
        c.frames = try gpa.create([rep.ring]rep.Frame);
        errdefer gpa.destroy(c.frames);
        c.blocks = @ptrCast(try gpa.create(@TypeOf(c.blocks.*)));
        errdefer gpa.destroy(c.blocks);
        c.empty = try gpa.create(rep.Frame);
        c.empty.* = .{};
        c.forget();
        rng.bytes(&c.crand);
        return c;
    }
    pub fn deinit(c: *Client) void {
        c.gpa.destroy(c.frames);
        c.gpa.destroy(c.blocks);
        c.gpa.destroy(c.empty);
        c.gpa.destroy(c);
    }
    fn forget(c: *Client) void {
        for (c.frames) |*f| f.tick = 0;
        for (c.blocks) |*b| b.tick = 0;
        c.newest = 0;
        c.shown = 0;
        c.part_count = 0;
        c.part_tick = 0;
    }

    /// The server's newest word on our own hero.
    fn me(c: *Client) ?*const rep.Unit {
        const f = &c.frames[c.newest % rep.ring];
        if (f.tick != c.newest) return null;
        for (0..rep.max_slots) |s| if (f.seen[0].isSet(s) and f.bodies[s] == .unit and f.bodies[s].unit.meta.seat == c.seat) return &f.bodies[s].unit;
        return null;
    }

    /// Queue an order. `m` translates local handles into wire names.
    pub fn command(c: *Client, cmd_in: game.Command) void {
        var cmd = cmd_in;
        const m = &(c.mirror orelse return);
        if (c.me()) |u| c.predictor.order(m, u, cmd);
        if (cmd == .attack) {
            const n = m.id(cmd.attack);
            if (n.gen == 0) return;
            cmd.attack = .{ .index = n.slot, .gen = n.gen };
        }
        if (c.cmd_len == c.cmds.len) return;
        c.cmds[(c.cmd_first +% c.cmd_len) % c.cmds.len] = cmd;
        c.cmd_len += 1;
    }

    /// Bytes to send now, if any. Call often.
    pub fn poll(c: *Client, now: f64, buf: *[wire.mtu]u8) ?[]const u8 {
        if (c.state == .wrong_version or now < c.next_send) return null;
        // A silent server means our link is gone (restart, sleep, new address): start over with the same grant.
        if (c.state == .playing and now - c.last_heard > 3) {
            c.state = .connecting;
            c.rng.bytes(&c.crand);
        }
        if (c.state == .connecting) {
            c.next_send = now + 0.25;
            var rnd: [12]u8 = undefined;
            c.rng.bytes(&rnd);
            return wire.sealConnect(buf, c.server, c.grant, c.crand, rnd);
        }
        c.next_send = @max(c.next_send + game.dt, now);
        var body: [wire.max_body]u8 = undefined;
        var w: bits.Writer = .{ .buf = &body };
        const n = @min(c.cmd_len, wire.max_commands);
        codec.encode(&w, wire.Up{ .match = c.match, .ack = c.newest, .stamp = stampOf(now), .first = c.cmd_first, .count = @intCast(n) }) catch unreachable;
        for (0..n) |k| codec.encode(&w, c.cmds[(c.cmd_first +% @as(u16, @intCast(k))) % c.cmds.len]) catch unreachable;
        c.seq += 1;
        return wire.sealUp(buf, c.conn, c.seq, w.finish() catch unreachable, c.up);
    }
    fn stampOf(now: f64) u16 {
        return @truncate(@as(u64, @intFromFloat(@max(0, now) * 1000)));
    }

    pub fn receive(c: *Client, pkt: []const u8, now: f64) void {
        if (pkt.len == 0) return;
        c.stats.bytes += pkt.len;
        if (pkt[0] == @intFromEnum(wire.Kind.accept) and c.state == .connecting) {
            const a = wire.openAccept(pkt, c.grant.key, c.crand) catch |e| {
                if (e == error.Version) c.state = .wrong_version;
                return;
            };
            if (a.seat >= rep.seats) return;
            c.conn = a.conn;
            c.seat = a.seat;
            c.up = wire.derive(c.grant.key, c.crand, a.srand, "up");
            c.down = wire.derive(c.grant.key, c.crand, a.srand, "down");
            c.seq = 0;
            c.window = .{};
            c.cmd_first = 0;
            c.cmd_len = 0;
            c.state = .playing;
            c.last_heard = now;
            c.next_send = now;
        } else if (pkt[0] == @intFromEnum(wire.Kind.down) and c.state == .playing) {
            var buf: [wire.mtu]u8 = undefined;
            const o = wire.openDown(&buf, pkt, c.down) catch return;
            if (!c.window.fresh(o.seq)) return;
            c.last_heard = now;
            c.fragment(o.body, now) catch {
                c.stats.bad += 1;
            };
        }
    }

    fn fragment(c: *Client, b: []const u8, now: f64) bits.Error!void {
        if (b.len < 5) return error.Truncated;
        const tick = std.mem.readInt(u32, b[0..4], .little);
        const index = b[4] & 15;
        const count = b[4] >> 4;
        if (count == 0 or count > wire.max_frags or index >= count or b.len - 5 > wire.frag_body) return error.BadValue;
        // Whole snapshots need no assembling; a late one still fills a gap in the ring.
        if (count == 1) return c.snapshot(b[5..], now);
        if (tick != c.part_tick or count != c.part_count) {
            // Late pieces of an older snapshot are useless once a newer one is being put together,
            // unless the whole thing restarted.
            if (tick < c.part_tick and c.part_tick - tick < rep.ring) return;
            c.part_tick = tick;
            c.part_count = count;
            c.part_have = 0;
        }
        const bit = @as(u8, 1) << @intCast(index);
        if (c.part_have & bit != 0) return;
        c.part_have |= bit;
        c.part_len[index] = b.len - 5;
        @memcpy(c.parts[index][0 .. b.len - 5], b[5..]);
        if (@popCount(c.part_have) != count) return;
        var whole: [wire.frag_body * wire.max_frags]u8 = undefined;
        var len: usize = 0;
        for (0..count) |i| {
            @memcpy(whole[len..][0..c.part_len[i]], c.parts[i][0..c.part_len[i]]);
            len += c.part_len[i];
        }
        try c.snapshot(whole[0..len], now);
    }

    fn snapshot(c: *Client, payload: []const u8, now: f64) bits.Error!void {
        var r: bits.Reader = .{ .buf = payload };
        const head = try codec.decode(&r, wire.DownHead);
        if (head.seat != c.seat or head.tick == 0 or head.base >= head.tick) return error.BadValue;
        const base = if (head.base == 0) c.empty else blk: {
            const f = &c.frames[head.base % rep.ring];
            if (f.tick != head.base or head.tick - head.base >= rep.ring) {
                c.stats.no_base += 1;
                return;
            }
            break :blk f;
        };
        // Peek at the match first: a new one makes everything we hold meaningless.
        if (head.base == 0) {
            var peek = r;
            const g = try rep.patch(&peek, c.empty.globals);
            if (g.match != c.match) {
                c.forget();
                c.match = g.match;
                c.mirror = null;
            }
        }
        const out = &c.frames[head.tick % rep.ring];
        if (out.tick >= head.tick) return;
        out.tick = 0;
        try rep.read(&r, base, out, c.seat, head.tick);
        const n = try r.int(u6);
        if (n == 0 or n > rep.ring or n > head.tick) return error.BadValue;
        for (0..n) |k| {
            const t = head.tick + 1 - n + @as(u32, @intCast(k));
            const slot = &c.blocks[t % rep.ring];
            var b: events.Block = .{};
            try b.read(&r);
            if (slot.tick < t) slot.* = .{ .tick = t, .b = b };
        }
        try r.finish();
        out.tick = head.tick;
        c.stats.snapshots += 1;
        c.newest = @max(c.newest, head.tick);
        // Commands the server has consumed.
        const done = head.cmd_ack -% c.cmd_first;
        if (done <= c.cmd_len) {
            c.cmd_first +%= done;
            c.cmd_len -= done;
        }
        const ms: f32 = @floatFromInt(stampOf(now) -% head.stamp);
        if (ms < 2000) c.rtt += (ms - c.rtt) * if (c.rtt == 0) 1 else @as(f32, 0.1);
    }

    /// Once per 30 Hz step: move the mirrored game one tick along. `fresh` makes a Game when a match begins.
    pub fn advance(c: *Client, ctx: anytype, comptime fresh: fn (@TypeOf(ctx)) anyerror!*game.Game) !void {
        if (c.newest == 0) return;
        if (c.mirror == null) {
            c.mirror = .init(try fresh(ctx), c.seat);
            c.predictor = .{};
            c.shown = 0;
        }
        const lead = @as(f32, @floatFromInt(c.newest)) - @as(f32, @floatFromInt(c.shown));
        var target = c.shown + 1;
        if (c.shown == 0 or lead > rep.ring - 4) {
            target = c.newest -| @as(u32, @intFromFloat(c.delay)); // first frame, or hopelessly behind
            if (target == 0) target = c.newest;
            if (c.shown != 0) c.stats.skips += 1;
        } else if (c.shown >= c.newest) {
            // Ran dry: hold still and keep more in hand from now on.
            c.stats.stalls += 1;
            c.delay = @min(max_delay, c.delay + 1);
            c.freeze();
            return;
        } else if (lead > c.delay + 2) {
            target += 1; // catch up gently
            c.delay = @max(min_delay, c.delay - 0.02);
        } else c.delay = @max(min_delay, c.delay - 0.002);
        const m = &c.mirror.?;
        const own = m.g.w.get(m.g.player, .pos).?;
        const drawn = own.p;
        // The mirror continues from what the server showed, not from what we drew over it.
        if (c.predictor.raw) |r| own.p = r;
        defer if (c.me()) |u| {
            const lag: u32 = @intFromFloat(@ceil(c.rtt / 1000 * 30) + 1);
            c.predictor.step(m, u, @floatFromInt(c.frames[c.newest % rep.ring].own[c.seat].ms), lag, drawn);
        };
        m.g.fxSystem();
        m.g.w.flush();
        // Events first: they may name things that leave in this very frame.
        var t = if (c.shown == 0) target else c.shown + 1;
        while (t <= target) : (t += 1) {
            const slot = &c.blocks[t % rep.ring];
            if (slot.tick == t) slot.b.emit(m) catch {
                c.stats.bad += 1;
            };
        }
        c.shown = target;
        // A lost frame: move part of the way to the next one we hold, without using it up.
        var next = target;
        while (next <= c.newest and c.frames[next % rep.ring].tick != next) next += 1;
        if (next > c.newest) return c.freeze();
        if (next == target) m.apply(&c.frames[next % rep.ring]) else m.glide(&c.frames[next % rep.ring], 1 / @as(f32, @floatFromInt(next - target + 1)));
    }
    fn freeze(c: *Client) void {
        var all = c.mirror.?.g.w.query(&.{.pos});
        while (all.next()) |r| {
            const p = r.get(.pos);
            p.prev = p.p;
            p.prev_face = p.face;
        }
    }
};
