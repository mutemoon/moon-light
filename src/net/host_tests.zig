const std = @import("std");
const test_cfg = @import("test_config");
const rep = @import("rep.zig");
const wire = @import("wire.zig");
const soak = @import("soak.zig");
const host_mod = @import("host.zig");
const client_mod = @import("client.zig");
const game = @import("../sim/game.zig");
const gpa = std.testing.allocator;
const expect = std.testing.expect;
const here: std.Io.net.IpAddress = .{ .ip4 = .{ .bytes = .{ 127, 0, 0, 1 }, .port = 1 } };

test "soak: frames match under loss, reordering, duplicates and an outage; same seed, same run" {
    if (!test_cfg.slow) return;
    const p: soak.Profile = .{ .clients = 3, .seconds = 48, .loss = 0.08, .delay = 0.04, .jitter = 0.08, .dup = 0.05, .outage = true };
    const a = try soak.run(gpa, p);
    if (!a.ok) std.debug.print("soak: {s}\n", .{a.reason});
    try expect(a.ok and a.frames_compared > 2000 and a.reconnects == 1);
    const b = try soak.run(gpa, p);
    try expect(a.digest == b.digest);
}

test "handshake: wrong key, stale grant, altered bytes and other versions get no seat" {
    const key = wire.roomKey("ABCD");
    const grant: wire.Grant = .{ .match = wire.no_id, .ident = @splat(7), .seat = rep.seats, .humans = 0, .expires_ms = 1000, .key = @splat(9), .empty = 0 };
    var buf: [wire.mtu]u8 = undefined;
    const pkt = wire.sealConnect(&buf, &wire.sealGrant(key, grant, @splat(2)), @splat(1));
    try expect((try wire.openConnect(pkt, key)).grant.ident[3] == 7);
    try std.testing.expectError(error.Forged, wire.openConnect(pkt, wire.roomKey("ABCE")));
    try std.testing.expectError(error.Forged, wire.openConnect(pkt[0..600], key));
    for ([_]usize{ 25, 30, 40, 60, 132 }) |i| {
        var bad = buf;
        bad[i] ^= 1;
        try std.testing.expectError(error.Forged, wire.openConnect(&bad, key));
    }
}

test "handshake: a client from another build is told so, and takes no seat" {
    const Reply = struct {
        var buf: [wire.mtu]u8 = undefined;
        var len: usize = 0;
        fn send(_: *anyopaque, _: std.Io.net.IpAddress, b: []const u8) void {
            @memcpy(buf[0..b.len], b);
            len = b.len;
        }
    };
    var prng: std.Random.DefaultPrng = .init(2);
    const key = wire.roomKey("ABCD");
    const h = try host_mod.Host.init(gpa, .{ .key = key }, 1, prng.random());
    defer h.deinit();
    const grant: wire.Grant = .{ .match = wire.no_id, .ident = @splat(7), .seat = rep.seats, .humans = 0, .expires_ms = 1000, .key = @splat(9), .empty = 0 };
    var dummy: u8 = 0;
    const c = try client_mod.Client.init(gpa, wire.sealGrant(key, grant, @splat(2)), prng.random());
    defer c.deinit();
    var buf: [wire.mtu]u8 = undefined;
    // The bytes a different build would produce.
    h.receive(here, wire.sealConnectAs(&buf, &c.ticket, c.crand, wire.proto ^ 1), 0, 0, .{ .ctx = &dummy, .send = Reply.send });
    try expect(Reply.len > 0 and h.seat[0].ident[0] == 0);
    c.receive(Reply.buf[0..Reply.len], 0);
    try expect(c.state == .wrong_version);
}

test "window: each number once, old ones never" {
    var w: wire.Window = .{};
    try expect(w.fresh(5) and !w.fresh(5) and w.fresh(3) and !w.fresh(3) and w.fresh(200) and !w.fresh(100) and w.fresh(199) and !w.fresh(0));
}

const Null = struct {
    var sent: usize = 0;
    fn send(_: *anyopaque, _: std.Io.net.IpAddress, _: []const u8) void {
        sent += 1;
    }
};

test "fuzz: a host shrugs off garbage and replies to none of it" {
    if (!test_cfg.slow) return;
    var prng: std.Random.DefaultPrng = .init(3);
    const rng = prng.random();
    const h = try host_mod.Host.init(gpa, .{ .key = wire.roomKey("x") }, 1, rng);
    defer h.deinit();
    var dummy: u8 = 0;
    const out: host_mod.Out = .{ .ctx = &dummy, .send = Null.send };
    Null.sent = 0;
    for (0..20000) |_| {
        var b: [wire.mtu]u8 = undefined;
        rng.bytes(&b);
        b[0] = rng.uintLessThan(u8, 6);
        h.receive(here, b[0..if (rng.boolean()) wire.mtu else rng.uintLessThan(usize, 80)], 0, 0, out);
    }
    try expect(Null.sent == 0);
}

test "fuzz: decoding a damaged snapshot errors, never crashes" {
    if (!test_cfg.slow) return;
    var prng: std.Random.DefaultPrng = .init(8);
    const rng = prng.random();
    const h = try host_mod.Host.init(gpa, .{ .key = wire.roomKey("x") }, 1, rng);
    defer h.deinit();
    var dummy: u8 = 0;
    h.started = true;
    for (0..600) |_| try h.step(0, .{ .ctx = &dummy, .send = Null.send });
    const out = try gpa.create(rep.Frame);
    defer gpa.destroy(out);
    const g = try game.Game.create(gpa, .{ .sandbox = true });
    defer g.destroy();
    var m: rep.Mirror = .init(g, 0);
    var buf: [8000]u8 = undefined;
    const cur = &h.frames[h.tick % rep.ring];
    var w: @import("bits.zig").Writer = .{ .buf = &buf };
    try rep.write(&w, h.empty, cur, 0, &.{cur});
    const good = try w.finish();
    for (0..4000) |_| {
        var bad: [8000]u8 = undefined;
        @memcpy(bad[0..good.len], good);
        for (0..rng.intRangeAtMost(u8, 1, 4)) |_| bad[rng.uintLessThan(usize, good.len)] ^= @as(u8, 1) << rng.int(u3);
        var r: @import("bits.zig").Reader = .{ .buf = bad[0..rng.intRangeAtMost(usize, 1, good.len)] };
        rep.read(&r, h.empty, out, 0, h.tick) catch continue;
        m.apply(out);
    }
}

test "room: an abandoned match resets, frees its seats and waits for people again" {
    var prng: std.Random.DefaultPrng = .init(8);
    const h = try host_mod.Host.init(gpa, .{ .key = wire.roomKey("x"), .wait_for = 1 }, 1, prng.random());
    defer h.deinit();
    var dummy: u8 = 0;
    const out: host_mod.Out = .{ .ctx = &dummy, .send = Null.send };
    h.seat[3].ident = @splat(9);
    h.seat[3].last_heard = 0;
    h.control(3, true);
    try h.step(1, out);
    try expect(h.started and h.g.time > 0);
    try h.step(10, out); // silent past the takeover limit: a bot plays, the seat is kept
    try expect(h.started and h.humans() == 0 and h.seat[3].ident[0] == 9);
    const match = h.match;
    try h.step(75, out);
    try expect(!h.started and h.seat[3].ident[0] == 0 and h.match == match + 1 and h.g.time == 0);
}

test "fog: a hero in brush is absent from the enemy's bytes and back when it acts" {
    var prng: std.Random.DefaultPrng = .init(8);
    const h = try host_mod.Host.init(gpa, .{ .key = wire.roomKey("x") }, 1, prng.random());
    defer h.deinit();
    h.started = true;
    for (0..10) |i| h.control(@intCast(i), true);
    var dummy: u8 = 0;
    const out: host_mod.Out = .{ .ctx = &dummy, .send = Null.send };
    // Any brush will do, but deep in its patch: a bot's first step must not carry the hero out of it.
    const T = game.map.terrain;
    const bush = blk: {
        var y: f32 = 5;
        while (y < 135) : (y += 0.5) {
            var x: f32 = 5;
            while (x < 135) : (x += 0.5) {
                const id = T.brushAt(.{ .x = x, .y = y });
                if (id == 0 or !h.g.nav.walkable(.{ .x = x * 100, .y = y * 100 })) continue;
                const deep = for ([_][2]f32{ .{ 1.5, 0 }, .{ -1.5, 0 }, .{ 0, 1.5 }, .{ 0, -1.5 } }) |o| {
                    if (T.brushAt(.{ .x = x + o[0], .y = y + o[1] }) != id) break false;
                } else true;
                if (deep) break :blk @import("../math.zig").Vec2{ .x = x * 100, .y = y * 100 };
            }
        }
        return error.NoBrush;
    };
    const hero = h.g.seatHero(9);
    h.g.teleport(hero, bush);
    // Team 0 sees the bush from a spot outside its patch: one of ours a dozen metres off.
    const id = T.brushAt(bush.mul(0.01));
    for ([_][2]f32{ .{ 1200, 0 }, .{ -1200, 0 }, .{ 0, 1200 }, .{ 0, -1200 } }) |o| {
        const q = bush.add(.{ .x = o[0], .y = o[1] });
        if (T.brushAt(q.mul(0.01)) != id and h.g.nav.walkable(q)) {
            h.g.teleport(h.g.seatHero(0), q);
            break;
        }
    }
    try h.step(0, out);
    const slot = h.track.id(hero).slot;
    const f = &h.frames[h.tick % rep.ring];
    try expect(!f.seen[0].isSet(slot) and f.seen[1].isSet(slot));
    // The raw position must not appear in what team 0 receives, body or event.
    const got = try gpa.create(rep.Frame);
    defer gpa.destroy(got);
    var buf: [8000]u8 = undefined;
    var w: @import("bits.zig").Writer = .{ .buf = &buf };
    try rep.write(&w, h.empty, f, 0, &.{f});
    var r: @import("bits.zig").Reader = .{ .buf = try w.finish() };
    try rep.read(&r, h.empty, got, 0, h.tick);
    try expect(!got.seen[0].isSet(slot));
    h.g.w.get(hero, .unit).?.reveal = 1;
    try h.step(0, out);
    try expect(h.frames[h.tick % rep.ring].seen[0].isSet(slot));
}

test "mirror: what a client draws equals what the server has" {
    if (!test_cfg.slow) return;
    var prng: std.Random.DefaultPrng = .init(8);
    const h = try host_mod.Host.init(gpa, .{ .key = wire.roomKey("x") }, 4, prng.random());
    defer h.deinit();
    h.started = true;
    var dummy: u8 = 0;
    for (0..30 * 150) |_| try h.step(0, .{ .ctx = &dummy, .send = Null.send });
    const g = try game.Game.create(gpa, .{ .sandbox = true });
    defer g.destroy();
    var m: rep.Mirror = .init(g, 0);
    const got = try gpa.create(rep.Frame);
    defer gpa.destroy(got);
    const f = &h.frames[h.tick % rep.ring];
    var buf: [8000]u8 = undefined;
    var w: @import("bits.zig").Writer = .{ .buf = &buf };
    try rep.write(&w, h.empty, f, 0, &.{f});
    var r: @import("bits.zig").Reader = .{ .buf = try w.finish() };
    try rep.read(&r, h.empty, got, 0, h.tick);
    m.apply(got);
    for (0..rep.max_slots) |s| {
        if (!f.seen[0].isSet(s)) continue;
        const mine = m.ents[s];
        const real = h.track.by_slot[s];
        try expect(g.w.get(mine, .pos).?.p.dist(h.g.w.get(real, .pos).?.p) < 0.9);
        const a = g.w.get(mine, .unit) orelse continue;
        const b = h.g.w.get(real, .unit).?;
        try expect(a.kind == b.kind and a.team == b.team and a.alive == b.alive and g.seen(mine, 0));
        try expect(@abs(g.w.get(mine, .health).?.hp - h.g.w.get(real, .health).?.hp) <= 1);
        try expect(@abs(g.w.get(mine, .stats).?.range - h.g.w.get(real, .stats).?.range) < 0.01);
    }
    const a = g.w.get(g.player, .hero).?;
    const b = h.g.w.get(h.g.seatHero(0), .hero).?;
    try expect(a.level == b.level and a.gold == @floor(b.gold) and a.points == b.points and std.meta.eql(a.rank, b.rank));
}

test "prediction: the hero starts walking on the next step despite 200 ms of lag, and ends where the server puts it" {
    var prng: std.Random.DefaultPrng = .init(8);
    const key = wire.roomKey("x");
    const h = try host_mod.Host.init(gpa, .{ .key = key, .wait_for = 1 }, 4, prng.random());
    defer h.deinit();
    const c = try client_mod.Client.init(gpa, wire.sealGrant(key, .{ .match = wire.no_id, .ident = @splat(1), .seat = 0, .humans = 0, .expires_ms = 1, .key = @splat(3), .empty = 0 }, @splat(1)), prng.random());
    defer c.deinit();
    const Pipe = struct {
        const P = struct { at: u32, len: usize, b: [wire.mtu]u8 };
        var down: std.ArrayList(P) = .empty;
        var up: std.ArrayList(P) = .empty;
        var now: u32 = 0;
        fn put(q: *std.ArrayList(P), b: []const u8) void {
            var p: P = .{ .at = now + 3, .len = b.len, .b = undefined };
            @memcpy(p.b[0..b.len], b);
            q.append(gpa, p) catch unreachable;
        }
        fn send(_: *anyopaque, _: std.Io.net.IpAddress, b: []const u8) void {
            put(&down, b);
        }
    };
    defer Pipe.down.deinit(gpa);
    defer Pipe.up.deinit(gpa);
    const Local = struct {
        var g: ?*game.Game = null;
        fn fresh(_: void) anyerror!*game.Game {
            g = try game.Game.create(gpa, .{ .sandbox = true });
            return g.?;
        }
    };
    defer Local.g.?.destroy();
    var dummy: u8 = 0;
    const out: host_mod.Out = .{ .ctx = &dummy, .send = Pipe.send };
    var start: @import("../math.zig").Vec2 = .{};
    for (0..330) |i| {
        Pipe.now = @intCast(i);
        const t = @as(f64, @floatFromInt(i)) / 30.0;
        while (Pipe.up.items.len > 0 and Pipe.up.items[0].at <= i) {
            const p = Pipe.up.orderedRemove(0);
            h.receive(here, p.b[0..p.len], t, 0, out);
        }
        while (Pipe.down.items.len > 0 and Pipe.down.items[0].at <= i) {
            const p = Pipe.down.orderedRemove(0);
            c.receive(p.b[0..p.len], t);
        }
        try h.step(t, out);
        try c.advance({}, Local.fresh);
        const drawn = if (c.mirror) |m| m.g.w.get(m.g.player, .pos).?.p else start;
        if (i == 89) start = drawn;
        if (i == 90) c.command(.{ .move = start.add(.{ .x = 900, .y = 900 }) });
        if (i == 92) try expect(drawn.dist(start) > 10); // long before any answer could be back
        var buf: [wire.mtu]u8 = undefined;
        if (c.poll(t, &buf)) |b| Pipe.put(&Pipe.up, b);
    }
    const real = h.g.w.get(h.g.seatHero(0), .pos).?.p;
    const drawn = c.mirror.?.g.w.get(c.mirror.?.g.player, .pos).?.p;
    try expect(real.dist(start) > 800 and drawn.dist(real) < 10 and c.predictor.snaps == 0);
    try expect(c.predictor.error_sum / @as(f64, @floatFromInt(c.predictor.error_n)) < 25);
}

test "arranged match: one play, its own tickets only, done after the result or when nobody stays" {
    var prng: std.Random.DefaultPrng = .init(8);
    const key = wire.roomKey("fleet");
    const id: wire.Id = @splat(4);
    const h = try host_mod.Host.init(gpa, .{ .key = key, .match = id, .wait_for = 10, .patience = 45, .rematch = 0 }, 1, prng.random());
    defer h.deinit();
    var dummy: u8 = 0;
    const out: host_mod.Out = .{ .ctx = &dummy, .send = Null.send };
    var buf: [wire.mtu]u8 = undefined;
    var grant: wire.Grant = .{ .match = @splat(5), .ident = @splat(7), .seat = 6, .humans = 10, .expires_ms = 1000, .key = @splat(9), .empty = 0 };
    h.receive(here, wire.sealConnect(&buf, &wire.sealGrant(key, grant, @splat(2)), @splat(1)), 0, 0, out);
    try expect(h.seat[6].ident[0] == 0); // another match's ticket
    grant.match = id;
    h.receive(here, wire.sealConnect(&buf, &wire.sealGrant(key, grant, @splat(2)), @splat(1)), 0, 2000, out);
    try expect(h.seat[6].ident[0] == 0); // out of date
    h.receive(here, wire.sealConnect(&buf, &wire.sealGrant(key, grant, @splat(2)), @splat(1)), 0, 0, out);
    try expect(h.seat[6].ident[0] == 7);
    h.control(6, true);
    h.seat[6].last_heard = 1000;
    try h.step(1, out);
    try expect(!h.started);
    try h.step(50, out);
    try expect(h.started and !h.finished(51));
    h.g.winner = 1;
    try h.step(60, out);
    try expect(!h.finished(61) and h.finished(70));
    h.ended = 0;
    h.g.winner = null;
    try expect(h.finished(60 + 61));
}

test "ticket: text survives a round trip and its layout is the one web/proto writes" {
    var k: wire.Key = undefined;
    for (&k, 0..) |*b, i| b.* = @intCast(i);
    const t = wire.sealGrant(k, .{ .match = @splat(0x11), .ident = @splat(0x22), .seat = 3, .humans = 9, .expires_ms = 0x123456789a, .key = k, .empty = 0x201 }, @splat(7));
    var buf: [wire.Ticket.text_len]u8 = undefined;
    const back = try wire.Ticket.parse(t.text(&buf));
    try expect(std.meta.eql(back, t));
    try std.testing.expectError(error.BadTicket, wire.Ticket.parse(buf[1..]));
}

test "gate: nothing starts before the host says so; only chosen seats have heroes, and the mirror knows" {
    var prng: std.Random.DefaultPrng = .init(9);
    var gate: host_mod.Gate = .{};
    const key = wire.roomKey("lan");
    const h = try host_mod.Host.init(gpa, .{ .key = key, .gate = &gate }, 1, prng.random());
    defer h.deinit();
    var dummy: u8 = 0;
    const out: host_mod.Out = .{ .ctx = &dummy, .send = Null.send };
    var buf: [wire.mtu]u8 = undefined;
    for (1..3) |i| h.receive(here, wire.sealConnect(&buf, &wire.sealGrant(key, .{ .match = wire.no_id, .ident = @splat(@intCast(i)), .seat = rep.seats, .humans = 0, .expires_ms = 1000, .key = @splat(9), .empty = 0 }, @splat(2)), @splat(@intCast(i))), 0, 0, out);
    h.control(0, true);
    h.control(5, true);
    try h.step(1, out);
    try expect(!h.started and gate.taken.load(.acquire) == 0b100001);
    try expect(h.frames[h.tick % rep.ring].globals.waiting_for == host_mod.waiting_for_host);
    gate.bots.store(0b10, .monotonic);
    gate.begin.store(true, .release);
    try h.step(1.1, out);
    try expect(h.started and gate.started.load(.acquire) and h.cfg.empty == 0b1111011100);
    try h.step(1.2, out);
    const f = &h.frames[h.tick % rep.ring];
    var bodies: usize = 0;
    var it = f.seen[0].iterator(.{});
    while (it.next()) |s| bodies += @intFromBool(f.bodies[s] == .unit and f.bodies[s].unit.meta.kind == .hero and f.bodies[s].unit.meta.team == 0);
    try expect(bodies == 2 and f.globals.heroes[2].absent and !f.globals.heroes[1].absent);
    const g = try game.Game.create(gpa, .{ .sandbox = true });
    defer g.destroy();
    var m: rep.Mirror = .init(g, 0);
    m.apply(f);
    try expect(g.absent[0][2] and !g.w.get(g.seatHero(2), .unit).?.alive and g.w.get(g.seatHero(1), .unit).?.alive);
    // Nobody can take an empty seat afterwards, but a bot's seat is free.
    h.receive(here, wire.sealConnect(&buf, &wire.sealGrant(key, .{ .match = wire.no_id, .ident = @splat(8), .seat = rep.seats, .humans = 0, .expires_ms = 1000, .key = @splat(9), .empty = 0 }, @splat(2)), @splat(8)), 2, 0, out);
    try expect(h.seat[1].ident[0] == 8);
}
