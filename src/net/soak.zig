//! Server and clients in one process on a lossy virtual network and a virtual clock. Deterministic per seed.
const std = @import("std");
const rep = @import("rep.zig");
const wire = @import("wire.zig");
const host_mod = @import("host.zig");
const client_mod = @import("client.zig");
const replay = @import("replay.zig");
const game = @import("../sim/game.zig");
const Addr = std.Io.net.IpAddress;

pub const Profile = struct { loss: f32 = 0, delay: f32 = 0.02, jitter: f32 = 0, dup: f32 = 0, clients: u8 = 10, seconds: f32 = 60, seed: u64 = 1, outage: bool = false };
pub const Report = struct {
    ok: bool = true,
    reason: []const u8 = "",
    frames_compared: u64 = 0,
    hidden_checked: u64 = 0,
    stalls: u64 = 0,
    skips: u64 = 0,
    full: u64 = 0,
    max_snapshot: u32 = 0,
    down_kbps_per_client: f32 = 0, // kilobytes per second
    up_kbps_per_client: f32 = 0,
    commands: u64 = 0,
    reconnects: u32 = 0,
    rtt_ms: f32 = 0,
    dropped_events: u64 = 0,
    predict_error: f32 = 0, // units, mean while predicting
    predict_snaps: u32 = 0,
    digest: u64 = 0,
};

const Packet = struct { at: f64, to: u8, from: u8, len: u16, bytes: [wire.mtu]u8 };
const Net = struct {
    gpa: std.mem.Allocator,
    q: std.ArrayList(Packet) = .empty,
    rng: std.Random,
    p: Profile,
    now: f64 = 0,
    cut: bool = false,
    up_bytes: u64 = 0,

    fn post(n: *Net, from: u8, to: u8, b: []const u8) void {
        if (from != 255) n.up_bytes += b.len;
        if (n.cut and (from == 0 or to == 0)) return;
        if (n.rng.float(f32) < n.p.loss) return;
        const copies: u8 = if (n.rng.float(f32) < n.p.dup) 2 else 1;
        for (0..copies) |_| {
            var k: Packet = .{ .at = n.now + n.p.delay + n.rng.float(f32) * n.p.jitter, .to = to, .from = from, .len = @intCast(b.len), .bytes = undefined };
            @memcpy(k.bytes[0..b.len], b);
            n.q.append(n.gpa, k) catch @panic("oom");
        }
    }
    fn toClient(ctx: *anyopaque, to: Addr, b: []const u8) void {
        const n: *Net = @ptrCast(@alignCast(ctx));
        n.post(255, @intCast(to.getPort()), b);
    }
};

const Seatful = struct { gpa: std.mem.Allocator, g: ?*game.Game = null };
fn fresh(s: *Seatful) anyerror!*game.Game {
    if (s.g) |g| g.destroy();
    s.g = null;
    s.g = try game.Game.create(s.gpa, .{ .seed = 1, .sandbox = true });
    return s.g.?;
}

pub fn run(gpa: std.mem.Allocator, p: Profile) !Report {
    var prng: std.Random.DefaultPrng = .init(p.seed);
    const rng = prng.random();
    const key = wire.roomKey("soak");
    const h = try host_mod.Host.init(gpa, .{ .key = key, .wait_for = @intCast(p.clients) }, p.seed, rng);
    defer h.deinit();
    var net: Net = .{ .gpa = gpa, .rng = rng, .p = p };
    defer net.q.deinit(gpa);
    const cs = try gpa.alloc(*client_mod.Client, p.clients);
    defer gpa.free(cs);
    const gs = try gpa.alloc(Seatful, p.clients);
    defer gpa.free(gs);
    for (cs, gs, 0..) |*c, *s, i| {
        s.* = .{ .gpa = gpa };
        var k: wire.Key = undefined;
        rng.bytes(&k);
        c.* = try client_mod.Client.init(gpa, wire.sealGrant(key, .{ .match = wire.no_id, .ident = @splat(@intCast(i + 1)), .seat = rep.seats, .humans = 0, .expires_ms = 1 << 60, .key = k, .empty = 0 }, @splat(0)), rng);
    }
    defer for (cs, gs) |c, s| {
        c.deinit();
        if (s.g) |g| g.destroy();
    };
    const out: host_mod.Out = .{ .ctx = &net, .send = Net.toClient };
    var res: Report = .{};
    var was: client_mod.State = .connecting;
    const steps: u32 = @intFromFloat(p.seconds * 30);
    var hash: std.hash.Wyhash = .init(0);
    var step: u32 = 0;
    while (step < steps) : (step += 1) {
        net.now = @as(f64, @floatFromInt(step)) * game.dt;
        net.cut = p.outage and step > steps / 3 and step < steps / 3 + 30 * 15;
        // Deliver what is due, in arrival order.
        while (true) {
            var best: ?usize = null;
            for (net.q.items, 0..) |k, i| {
                if (k.at <= net.now and (best == null or k.at < net.q.items[best.?].at)) best = i;
            }
            const k = net.q.swapRemove(best orelse break);
            if (k.to == 255) h.receive(.{ .ip4 = .{ .bytes = .{ 10, 0, 0, 1 }, .port = k.from } }, k.bytes[0..k.len], net.now, 0, out) else cs[k.to].receive(k.bytes[0..k.len], net.now);
        }
        try h.step(net.now, out);
        for (cs, gs, 0..) |c, *s, i| {
            try c.advance(s, fresh);
            if (c.mirror) |m| {
                if (rng.float(f32) < 4 * game.dt) c.command(humanish(rng, m));
                if (audit(h, c, &res, &hash)) |why| {
                    res.ok = false;
                    res.reason = why;
                    return res;
                }
                m.g.events.clearRetainingCapacity();
            }
            var buf: [wire.mtu]u8 = undefined;
            if (c.poll(net.now, &buf)) |b| net.post(@intCast(i), 255, b);
        }
        if (was == .playing and cs[0].state == .connecting) res.reconnects += 1;
        was = cs[0].state;
    }
    for (cs) |c| {
        res.stalls += c.stats.stalls;
        res.skips += c.stats.skips;
        if (c.predictor.error_n > 0) res.predict_error += @as(f32, @floatCast(c.predictor.error_sum / @as(f64, @floatFromInt(c.predictor.error_n)))) / @as(f32, @floatFromInt(cs.len));
        res.predict_snaps += c.predictor.snaps;
        if (c.stats.bad > 0) {
            res.ok = false;
            res.reason = "client rejected a packet";
        }
        // Everyone must end up near live.
        if (h.tick - c.shown > 30) {
            res.ok = false;
            res.reason = "client fell behind";
        }
        res.rtt_ms += c.rtt / @as(f32, @floatFromInt(cs.len));
    }
    if (h.stats.oversize > 0) {
        res.ok = false;
        res.reason = "snapshot did not fit";
    }
    if (h.humans() != p.clients) {
        res.ok = false;
        res.reason = "a client is not seated";
    }
    const denom = p.seconds * @as(f32, @floatFromInt(p.clients)) * 1000;
    res.down_kbps_per_client = @as(f32, @floatFromInt(h.stats.sent_bytes)) / denom;
    res.up_kbps_per_client = @as(f32, @floatFromInt(net.up_bytes)) / denom;
    res.full = h.stats.full;
    res.max_snapshot = h.stats.max_snapshot;
    res.commands = h.stats.commands;
    res.dropped_events = h.stats.dropped_events;
    res.digest = hash.final();
    return res;
}

/// Mostly sensible orders, so heroes meet and fight.
fn humanish(rng: std.Random, m: rep.Mirror) game.Command {
    const g = m.g;
    const me = g.w.get(g.player, .pos).?.p;
    const ahead = game.map.forTeam(game.map.core, 1 - m.side).sub(me).norm().mul(900);
    return switch (rng.uintLessThan(u8, 8)) {
        0, 1, 2 => .{ .attack_move = me.add(ahead) },
        3 => .{ .cast = .{ .slot = rng.uintLessThan(u8, 4), .at = me.add(ahead.mul(0.3)) } },
        4 => .{ .level = rng.uintLessThan(u8, 4) },
        5 => .{ .move = me.add(.{ .x = rng.float(f32) * 800 - 400, .y = rng.float(f32) * 800 - 400 }) },
        6 => replay.monkey(rng),
        else => .{ .buy = rng.enumValue(game.data.ItemId) },
    };
}

/// Decoded frames must equal what the server captured, minus what the seat may not see.
fn audit(h: *host_mod.Host, c: *client_mod.Client, res: *Report, hash: *std.hash.Wyhash) ?[]const u8 {
    const t = c.newest;
    if (t == 0 or h.tick - t >= rep.ring or c.match != h.match) return null;
    const mine = &c.frames[t % rep.ring];
    const real = &h.frames[t % rep.ring];
    if (mine.tick != t or real.tick != t) return "frame ring out of step";
    const team = c.seat / game.team_size;
    if (!std.meta.eql(mine.globals, real.globals)) return "globals differ";
    if (!std.meta.eql(mine.own[c.seat], real.own[c.seat])) return "own state differs";
    for (0..rep.seats) |i| if (i != c.seat and !std.meta.eql(mine.own[i], rep.Own{})) return "leaked another player's private state";
    for (0..rep.max_slots) |s| {
        const sees = real.seen[team].isSet(s);
        if (mine.seen[0].isSet(s) != sees) return "visibility differs";
        if (!sees) {
            res.hidden_checked += @intFromBool(real.seen[1 - team].isSet(s));
            continue;
        }
        if (mine.gens[s] != real.gens[s] or !std.meta.eql(mine.bodies[s], real.bodies[s])) return "body differs";
    }
    res.frames_compared += 1;
    hash.update(std.mem.asBytes(&mine.globals.clock));
    hash.update(std.mem.asBytes(&c.shown));
    return null;
}
