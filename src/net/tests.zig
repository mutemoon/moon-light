const std = @import("std");
const test_cfg = @import("test_config");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const replay = @import("replay.zig");
const game = @import("../sim/game.zig");
const state_hash = @import("../sim/hash.zig");
const gpa = std.testing.allocator;
const expect = std.testing.expect;

const humans: game.Roster = @splat(@splat(.{ .control = .human, .hero = .warden }));

test "bits: every width survives, reads past the end fail" {
    var buf: [64]u8 = undefined;
    var w: bits.Writer = .{ .buf = &buf };
    inline for (.{ u1, u7, u17, u32, u53, u64, u3 }) |T| try w.int(T, std.math.maxInt(T) - 1);
    var r: bits.Reader = .{ .buf = try w.finish() };
    inline for (.{ u1, u7, u17, u32, u53, u64, u3 }) |T| try expect(try r.int(T) == std.math.maxInt(T) - 1);
    try std.testing.expectError(error.Truncated, r.int(u16));
    var tiny: [1]u8 = undefined;
    var s: bits.Writer = .{ .buf = &tiny };
    try std.testing.expectError(error.NoSpace, s.int(u16, 1));
}

test "codec: commands settle after one round trip; positions keep an eighth of a unit; NaN cannot pass" {
    var prng: std.Random.DefaultPrng = .init(9);
    var a: [64]u8 = undefined;
    var b: [64]u8 = undefined;
    for (0..20000) |_| {
        const one = try codec.pack(&a, replay.monkey(prng.random()));
        const two = try codec.pack(&b, try codec.unpack(game.Command, one));
        try expect(std.mem.eql(u8, one, two));
        try expect(one.len <= 8);
    }
    const c = try codec.unpack(game.Command, try codec.pack(&a, game.Command{ .move = .{ .x = 7000.1, .y = std.math.nan(f32) } }));
    try std.testing.expectApproxEqAbs(7000.1, c.move.x, 0.0626);
    try expect(c.move.y == 0);
}

test "codec: the wire layout only changes on purpose" {
    // Bytes are the contract. If this fails after an intended change, update both values together.
    var a: [64]u8 = undefined;
    const b = try codec.pack(&a, game.Command{ .cast = .{ .slot = 2, .at = .{ .x = 100, .y = 200 } } });
    try std.testing.expectEqualSlices(u8, &golden_cast, b);
    try std.testing.expectEqual(golden_fingerprint, replay.fingerprint ^ game.map.terrain.fingerprint);
}
const golden_cast = [_]u8{ 0x24, 0x00, 0x32, 0x00, 0xC8, 0x00 };
const golden_fingerprint: u64 = 5430710830852336433;

test "fuzz: arbitrary bytes decode to an error or a command the simulation survives" {
    if (!test_cfg.slow) return;
    const g = try game.Game.create(gpa, .{ .seed = 5, .roster = humans });
    defer g.destroy();
    var prng: std.Random.DefaultPrng = .init(77);
    const rng = prng.random();
    var ok: u32 = 0;
    for (0..30000) |i| {
        var buf: [10]u8 = undefined;
        rng.bytes(&buf);
        // One message in three is well formed; the rest is noise.
        const msg = if (i % 3 == 0) try codec.pack(&buf, replay.monkey(rng)) else buf[0..rng.uintAtMost(usize, buf.len)];
        const c = codec.unpack(game.Command, msg) catch continue;
        ok += 1;
        g.command(g.seatHero(rng.uintLessThan(u8, 6)), c);
        if (i % 10 == 0) {
            g.tick();
            g.events.clearRetainingCapacity();
        }
    }
    try expect(ok > 10000);
}

test "replay: six clumsy humans reproduce bit for bit, and a changed byte is noticed" {
    if (!test_cfg.slow) return;
    const g = try game.Game.create(gpa, .{ .seed = 11, .roster = humans });
    defer g.destroy();
    var rec = try replay.Recorder.init(gpa, g, 11, humans);
    defer rec.deinit();
    var prng: std.Random.DefaultPrng = .init(4);
    for (0..1800) |t| {
        for (0..6) |s| if ((t + s) % 8 == 0) try rec.command(@intCast(s), replay.monkey(prng.random()));
        try rec.step();
        g.events.clearRetainingCapacity();
    }
    const bytes = try rec.finish();
    const r = try replay.verify(gpa, bytes);
    try expect(r.diverged_at == null and r.ticks == 1800 and r.commands == 1350 and r.hash == state_hash.of(g));

    const bad = try gpa.dupe(u8, bytes);
    defer gpa.free(bad);
    bad[bad.len - 2] ^= 1; // inside the final hash
    const broken = replay.verify(gpa, bad) catch return;
    try expect(broken.diverged_at != null);
}

test "replay: a snapshot played on from another game lands on the recorded digest" {
    var ro: game.Roster = @splat(@splat(.{ .control = .bot, .hero = .warden }));
    ro[0][0] = .{ .control = .human, .hero = .ash };
    ro[1][2].control = .none;
    const g = try game.Game.create(gpa, .{ .seed = 5, .roster = ro });
    defer g.destroy();
    var rec = try replay.Recorder.init(gpa, g, 5, ro);
    defer rec.deinit();
    var prng: std.Random.DefaultPrng = .init(9);
    const n = if (test_cfg.slow) 3000 else 600;
    for (0..n) |t| {
        if (t % 5 == 0) try rec.command(0, replay.monkey(prng.random()));
        try rec.step();
        g.events.clearRetainingCapacity();
    }
    var tape = try replay.Tape.parse(gpa, try rec.finish());
    defer tape.deinit(gpa);
    try expect(tape.end == n and tape.checks[tape.checks.len - 1].hash == state_hash.of(g));

    const a = try tape.create(gpa);
    defer a.destroy();
    var ca: replay.Cursor = .{};
    var snap: std.ArrayList(u8) = .empty;
    defer snap.deinit(gpa);
    const at = n * 3 / 4;
    while (ca.tick < tape.end) {
        if (ca.tick == at) try a.save(gpa, &snap);
        ca.step(&tape, a);
        a.events.clearRetainingCapacity();
    }
    try expect(state_hash.of(a) == state_hash.of(g));

    // A game far ahead of the snapshot goes back to it.
    const b = try tape.create(gpa);
    defer b.destroy();
    for (0..n / 2) |_| b.tick();
    b.load(snap.items);
    var cb: replay.Cursor = .{};
    cb.jump(&tape, at);
    while (cb.tick < tape.end) {
        cb.step(&tape, b);
        b.events.clearRetainingCapacity();
    }
    try expect(state_hash.of(b) == state_hash.of(g));
}

test "replay: truncation at every byte of the head is an error, never a crash" {
    const g = try game.Game.create(gpa, .{ .seed = 2, .roster = humans });
    defer g.destroy();
    var rec = try replay.Recorder.init(gpa, g, 2, humans);
    defer rec.deinit();
    try rec.command(0, .stop);
    const bytes = try rec.finish();
    for (0..bytes.len) |n| if (replay.verify(gpa, bytes[0..n])) |_| return error.TestUnexpectedResult else |_| {};
}

test "replay: curriculum setup reproduces bit for bit" {
    var ro: game.Roster = @splat(@splat(.{ .hero = .warden, .control = .none }));
    ro[0][0] = .{ .hero = .riven, .control = .human };
    ro[1][0] = .{ .hero = .darius, .control = .human };
    const g = try game.Game.create(gpa, .{ .seed = 9, .roster = ro, .lanes = 0b010 });
    defer g.destroy();
    var setup: replay.Setup = .{
        .seat_mask = (1 << 0) | (1 << game.team_size),
        .start_level = 6,
        .start_gold = 1200,
        .spawn_mid = 500,
    };
    setup.hp_bp[0] = 7000;
    setup.hp_bp[game.team_size] = 7000;
    _ = replay.applySetup(g, setup);
    var rec = try replay.Recorder.initWithSetup(gpa, g, 9, ro, setup);
    defer rec.deinit();
    for (0..620) |t| {
        if (t % 20 == 0) try rec.command(0, .{ .move = .{ .x = 7000, .y = 7000 } });
        try rec.step();
        g.events.clearRetainingCapacity();
    }
    const bytes = try rec.finish();
    const res = try replay.verify(gpa, bytes);
    try expect(res.diverged_at == null);
    var tape = try replay.Tape.parse(gpa, bytes);
    defer tape.deinit(gpa);
    try expect(tape.setup != null);
    const g2 = try tape.create(gpa);
    defer g2.destroy();
    var c: replay.Cursor = .{};
    while (c.tick < tape.end) {
        c.step(&tape, g2);
        g2.events.clearRetainingCapacity();
    }
    try expect(state_hash.of(g2) == state_hash.of(g));
}

test "state hash: sensitive to one unit, blind to cosmetics" {
    const g = try game.Game.create(gpa, .{ .seed = 2, .roster = humans });
    defer g.destroy();
    const h = state_hash.of(g);
    g.fx(.{}, .{ .kind = .ring, .dur = 1, .radius = 1, .color = @splat(0) });
    g.w.get(g.seatHero(4), .pos).?.p.x += 0.001;
    try expect(h != state_hash.of(g));
    g.w.get(g.seatHero(4), .pos).?.p.x = g.w.get(g.seatHero(4), .pos).?.prev.x;
    try expect(h == state_hash.of(g));
}
