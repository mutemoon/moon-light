//! One match on the server: seats, connections, commands in, snapshots out. No sockets and no clock of its own,
//! so tests and the soak drive it with virtual time. One thread owns it.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const rep = @import("rep.zig");
const wire = @import("wire.zig");
const game = @import("../sim/game.zig");
const Game = game.Game;
const Addr = std.Io.net.IpAddress;

pub const Out = struct {
    ctx: *anyopaque,
    send: *const fn (ctx: *anyopaque, to: Addr, bytes: []const u8) void,
};

/// A host's own hand on a room: nothing starts until they say so, with the bots they chose. Shared with their screen.
pub const Gate = struct {
    bots: std.atomic.Value(u16) = .init(0),
    begin: std.atomic.Value(bool) = .init(false),
    /// Seats with a person, and whether the match is on. Written by the room.
    taken: std.atomic.Value(u16) = .init(0),
    started: std.atomic.Value(bool) = .init(false),
};

pub const Config = struct {
    key: wire.Key,
    /// Set for a match the control plane arranged: it is played once and reported.
    match: wire.Id = wire.no_id,
    /// Seats without a hero, by bit.
    empty: u10 = 0,
    /// Start without the missing once this many seconds have passed and somebody is here; 0 = wait forever.
    patience: f64 = 0,
    gate: ?*Gate = null,
    /// Humans to wait for before the clock starts.
    wait_for: u4 = 2,
    /// Seconds after the last packet before a bot takes over.
    takeover: f32 = 8,
    /// Seconds without any human before the room resets and waits again.
    abandon: f32 = 60,
    /// Seconds the result stays up before the next match begins; 0 = never.
    rematch: f32 = 25,
};

const Link = struct {
    id: u32,
    addr: Addr,
    up: wire.Key,
    down: wire.Key,
    crand: wire.Rand,
    srand: wire.Rand,
    window: wire.Window = .{},
    seq: u32 = 0,
};

const SeatState = struct {
    ident: wire.Id = wire.no_id,
    live: ?Link = null,
    /// A newer handshake, promoted by the first packet sealed with its keys.
    pending: ?Link = null,
    last_heard: f64 = -1e9,
    here: bool = false,
    ack: u32 = 0,
    stamp: u16 = 0,
    next_cmd: u16 = 0,
    tokens: f32 = 60,
};

/// `Globals.waiting_for` while only the host's word is missing.
pub const waiting_for_host = 15;
pub const Stats = struct { sent_bytes: u64 = 0, packets: u64 = 0, snapshots: u64 = 0, full: u64 = 0, commands: u64 = 0, forged: u64 = 0, limited: u64 = 0, max_snapshot: u32 = 0, oversize: u64 = 0, dropped_events: u64 = 0 };

pub const Host = struct {
    gpa: std.mem.Allocator,
    cfg: Config,
    g: *Game,
    track: *rep.Tracker,
    frames: *[rep.ring]rep.Frame,
    empty: *rep.Frame,
    tick: u32 = 0,
    match: u8 = 1,
    seed: u64,
    started: bool = false,
    over: f64 = 0,
    last_human: f64 = 0,
    born: f64 = 0,
    ended: f64 = 0,
    seat: [rep.seats]SeatState = @splat(.{}),
    rng: std.Random,
    stats: Stats = .{},

    pub fn init(gpa: std.mem.Allocator, cfg: Config, seed: u64, rng: std.Random) !*Host {
        const h = try gpa.create(Host);
        errdefer gpa.destroy(h);
        h.* = .{ .gpa = gpa, .cfg = cfg, .seed = seed, .rng = rng, .g = undefined, .track = undefined, .frames = undefined, .empty = undefined };
        h.track = try gpa.create(rep.Tracker);
        errdefer gpa.destroy(h.track);
        h.frames = try gpa.create([rep.ring]rep.Frame);
        errdefer gpa.destroy(h.frames);
        h.empty = try gpa.create(rep.Frame);
        errdefer gpa.destroy(h.empty);
        h.empty.* = .{};
        try h.begin();
        return h;
    }
    pub fn deinit(h: *Host) void {
        h.g.destroy();
        h.gpa.destroy(h.track);
        h.gpa.destroy(h.frames);
        h.gpa.destroy(h.empty);
        h.gpa.destroy(h);
    }

    fn begin(h: *Host) !void {
        var roster: game.Roster = @splat(@splat(.{ .control = .bot, .hero = .warden }));
        for (0..rep.seats) |i| if (h.vacant(i)) {
            roster[i / game.team_size][i % game.team_size].control = .none;
        };
        h.g = try Game.create(h.gpa, .{ .seed = h.seed, .roster = roster });
        h.track.* = .{};
        for (h.frames) |*f| f.tick = 0;
        h.tick = 0;
        h.over = 0;
        for (0..rep.seats) |i| {
            h.seat[i].ack = 0;
            h.control(@intCast(i), h.seat[i].here);
        }
    }

    fn vacant(h: *const Host, seat: usize) bool {
        return h.cfg.empty >> @intCast(seat) & 1 != 0;
    }
    /// Bots sit in every seat that is not empty; a present human only silences one.
    pub fn control(h: *Host, seat: rep.Seat, human: bool) void {
        h.seat[seat].here = human;
        if (h.vacant(seat)) return;
        h.g.w.get(h.g.seatHero(seat), .bot).?.think = if (human) 1e9 else 0;
    }

    pub fn humans(h: *const Host) u4 {
        var n: u4 = 0;
        for (h.seat) |s| n += @intFromBool(s.here);
        return n;
    }

    // -------------------------------------------------------------- packets

    pub fn receive(h: *Host, from: Addr, pkt: []const u8, now: f64, now_ms: u64, out: Out) void {
        if (pkt.len == 0) return;
        switch (pkt[0]) {
            @intFromEnum(wire.Kind.connect) => h.connect(from, pkt, now, now_ms, out),
            @intFromEnum(wire.Kind.up) => h.up(from, pkt, now),
            else => h.stats.forged += 1,
        }
    }

    fn connect(h: *Host, from: Addr, pkt: []const u8, now: f64, now_ms: u64, out: Out) void {
        var buf: [wire.mtu]u8 = undefined;
        var rnd: [12]u8 = undefined;
        h.rng.bytes(&rnd);
        // Nothing is ever sent to somebody who does not hold a valid grant.
        const c = wire.openConnect(pkt, h.cfg.key) catch {
            h.stats.forged += 1;
            return;
        };
        if (now_ms > c.grant.expires_ms) return;
        if (!c.same_version) return h.emit(out, from, wire.sealAccept(&buf, c.grant.key, c.crand, null, rnd));
        const seat = h.assign(c.grant) orelse return;
        const s = &h.seat[seat];
        // A repeated request repeats the answer. An old one of ours must not reset a working link.
        var link = blk: {
            if (s.pending) |p| if (std.mem.eql(u8, &p.crand, &c.crand)) break :blk p;
            if (s.live) |l| if (std.mem.eql(u8, &l.crand, &c.crand)) break :blk l;
            var srand: wire.Rand = undefined;
            h.rng.bytes(&srand);
            const l: Link = .{ .id = h.rng.int(u32), .addr = from, .crand = c.crand, .srand = srand, .up = wire.derive(c.grant.key, c.crand, srand, "up"), .down = wire.derive(c.grant.key, c.crand, srand, "down") };
            s.pending = l;
            if (s.live == null) s.last_heard = now;
            break :blk l;
        };
        link.addr = from;
        const a = wire.sealAccept(&buf, c.grant.key, c.crand, .{ .conn = link.id, .seat = seat, .srand = link.srand }, rnd);
        h.emit(out, from, a);
    }

    pub fn owns(h: *const Host, conn: u32) bool {
        for (h.seat) |s| {
            if (s.live) |l| if (l.id == conn) return true;
            if (s.pending) |l| if (l.id == conn) return true;
        }
        return false;
    }

    fn idle(id: wire.Id) bool {
        return std.mem.eql(u8, &id, &wire.no_id);
    }

    fn assign(h: *Host, grant: wire.Grant) ?rep.Seat {
        if (idle(grant.ident) or !std.mem.eql(u8, &grant.match, &h.cfg.match)) return null;
        for (h.seat, 0..) |s, i| if (std.mem.eql(u8, &s.ident, &grant.ident)) return @intCast(i);
        if (grant.seat < rep.seats) {
            if (!idle(h.seat[grant.seat].ident) or h.vacant(grant.seat)) return null;
            h.seat[grant.seat].ident = grant.ident;
            return grant.seat;
        }
        // Any seat: fill the sides evenly.
        for (0..rep.seats) |k| {
            const i = (k % 2) * game.team_size + k / 2;
            if (!idle(h.seat[i].ident) or h.vacant(i)) continue;
            h.seat[i].ident = grant.ident;
            return @intCast(i);
        }
        return null;
    }

    fn up(h: *Host, from: Addr, pkt: []const u8, now: f64) void {
        const id = wire.upConn(pkt) orelse return;
        for (&h.seat, 0..) |*s, i| {
            var body: [wire.mtu]u8 = undefined;
            for ([_]*?Link{ &s.live, &s.pending }) |slot| {
                const l = if (slot.*) |*x| x else continue;
                if (l.id != id) continue;
                const o = wire.openUp(&body, pkt, l.up) catch {
                    h.stats.forged += 1;
                    return;
                };
                if (!l.window.fresh(o.seq)) return;
                l.addr = from; // authenticated, so a roaming client just keeps going
                if (slot == &s.pending) {
                    s.live = s.pending;
                    s.pending = null;
                    s.ack = 0;
                    s.next_cmd = 0;
                }
                s.last_heard = now;
                if (!s.here) h.control(@intCast(i), true);
                h.input(@intCast(i), o.body) catch {
                    h.stats.forged += 1;
                };
                return;
            }
        }
        h.stats.forged += 1;
    }

    fn input(h: *Host, seat: rep.Seat, body: []const u8) bits.Error!void {
        const s = &h.seat[seat];
        var r: bits.Reader = .{ .buf = body };
        const head = try codec.decode(&r, wire.Up);
        s.stamp = head.stamp;
        if (head.match == h.match and head.ack <= h.tick and head.ack > s.ack) s.ack = head.ack;
        for (0..head.count) |k| {
            var cmd = try codec.decode(&r, game.Command);
            const seq = head.first +% @as(u16, @intCast(k));
            if (seq != s.next_cmd) continue; // already done
            s.next_cmd +%= 1;
            if (head.match != h.match or !h.started) continue;
            if (s.tokens < 1) {
                h.stats.limited += 1;
                continue;
            }
            s.tokens -= 1;
            h.stats.commands += 1;
            if (cmd == .attack) {
                const n = cmd.attack;
                if (n.index >= rep.max_slots or n.gen > 255) continue;
                cmd.attack = h.track.entity(.{ .slot = @intCast(n.index), .gen = @intCast(n.gen) });
            }
            h.g.command(h.g.seatHero(seat), cmd);
        }
    }

    // ----------------------------------------------------------------- time

    /// One 30 Hz step: simulate, capture, send.
    pub fn step(h: *Host, now: f64, out: Out) !void {
        if (h.humans() > 0) h.last_human = now;
        const abandoned = h.cfg.rematch > 0 and h.started and now - h.last_human > h.cfg.abandon;
        if (abandoned or (h.over > 0 and now >= h.over)) {
            h.started = !abandoned;
            // Seats are kept for people who are here, or may still be reconnecting.
            for (&h.seat) |*s| if (!s.here) {
                s.* = .{};
            };
            h.g.destroy();
            h.match +%= 1;
            if (h.match == 0) h.match = 1;
            h.seed +%= 1;
            try h.begin();
        }
        for (&h.seat, 0..) |*s, i| {
            s.tokens = @min(60, s.tokens + 30 * game.dt);
            if (s.here and now - s.last_heard > h.cfg.takeover) h.control(@intCast(i), false);
            // Before the start an absent player frees the seat for somebody else.
            if (!h.started and !s.here and !idle(s.ident) and now - s.last_heard > h.cfg.takeover) s.* = .{};
        }
        if (h.born == 0) h.born = now;
        const tired = h.cfg.patience > 0 and now - h.born > h.cfg.patience and h.humans() > 0;
        if (h.cfg.gate) |gate| {
            var taken: u16 = 0;
            for (h.seat, 0..) |s, i| if (!idle(s.ident)) {
                taken |= @as(u16, 1) << @intCast(i);
            };
            if (!h.started and h.humans() > 0 and gate.begin.load(.acquire)) {
                h.cfg.empty = @truncate(~(taken | gate.bots.load(.monotonic)));
                h.g.destroy();
                h.match +%= 1;
                try h.begin();
                h.started = true;
            }
            gate.taken.store(taken, .release);
            gate.started.store(h.started, .release);
        } else if (!h.started and (tired or h.humans() >= h.cfg.wait_for)) h.started = true;
        h.g.events.clearRetainingCapacity();
        if (h.started) h.g.tick();
        if (h.g.winner != null and h.over == 0 and h.cfg.rematch > 0) h.over = now + h.cfg.rematch;
        if (h.g.winner != null and h.ended == 0) h.ended = now;
        h.tick += 1;
        const f = h.frame(h.tick);
        var human: [rep.seats]bool = undefined;
        for (h.seat, &human) |s, *x| x.* = s.here;
        h.track.capture(h.g, f, h.tick, .{ .match = h.match, .waiting_for = if (h.started) 0 else if (h.cfg.gate != null) waiting_for_host else h.cfg.wait_for -| h.humans(), .human = human });
        for (f.ev) |b| h.stats.dropped_events += b.dropped;
        for (&h.seat, 0..) |*s, i| if (s.live != null and s.here) h.snapshot(s, @intCast(i), f, out);
    }

    /// An arranged match that has run its course and may be reported and dropped.
    pub fn finished(h: *const Host, now: f64) bool {
        if (idle(h.cfg.match)) return false;
        if (h.ended > 0) return now - h.ended > 8; // leave the result on screen a moment
        return h.born > 0 and now - @max(h.born, h.last_human) > h.cfg.abandon;
    }

    fn frame(h: *Host, tick: u32) *rep.Frame {
        return &h.frames[tick % rep.ring];
    }

    fn snapshot(h: *Host, s: *SeatState, seat: rep.Seat, cur: *const rep.Frame, out: Out) void {
        const held = s.ack != 0 and h.tick - s.ack < rep.ring;
        const base = if (held) h.frame(s.ack) else h.empty;
        var between: [rep.ring]*const rep.Frame = undefined;
        // Without a baseline only the newest tick's events go along.
        const from = if (held) s.ack + 1 else h.tick;
        const n = h.tick + 1 - from;
        for (0..n) |k| between[k] = h.frame(from + @as(u32, @intCast(k)));
        var buf: [wire.frag_body * wire.max_frags]u8 = undefined;
        var w: bits.Writer = .{ .buf = &buf };
        const payload = blk: {
            codec.encode(&w, wire.DownHead{ .tick = h.tick, .base = if (held) s.ack else 0, .cmd_ack = s.next_cmd, .stamp = s.stamp, .seat = seat }) catch unreachable;
            rep.write(&w, base, cur, seat, between[0..n]) catch {
                h.stats.oversize += 1;
                return;
            };
            break :blk w.finish() catch return;
        };
        h.stats.snapshots += 1;
        h.stats.full += @intFromBool(!held);
        h.stats.max_snapshot = @max(h.stats.max_snapshot, @as(u32, @intCast(payload.len)));
        const l = &s.live.?;
        const count = (payload.len + wire.frag_body - 1) / wire.frag_body;
        for (0..count) |i| {
            var body: [wire.max_body]u8 = undefined;
            const part = payload[i * wire.frag_body ..][0..@min(wire.frag_body, payload.len - i * wire.frag_body)];
            wire.fragHead(&body, h.tick, i, count);
            @memcpy(body[5..][0..part.len], part);
            l.seq += 1;
            var pkt: [wire.mtu]u8 = undefined;
            h.emit(out, l.addr, wire.sealDown(&pkt, l.seq, body[0 .. 5 + part.len], l.down));
        }
    }

    fn emit(h: *Host, out: Out, to: Addr, bytes: []const u8) void {
        h.stats.packets += 1;
        h.stats.sent_bytes += bytes.len;
        out.send(out.ctx, to, bytes);
    }
};
