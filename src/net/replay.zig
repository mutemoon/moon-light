//! A match as bytes: seed, roster, and every outside command with its tick, plus state hashes to check against.
//! Bots are part of the deterministic simulation, so only human seats are recorded.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const game = @import("../sim/game.zig");
const state_hash = @import("../sim/hash.zig");
const Game = game.Game;

pub const Seat = std.math.IntFittingRange(0, 2 * game.team_size - 1);
const checkpoint_ticks = 300;

pub const Header = struct { magic: u32 = 0x4d4f4f4e, proto: u64 = fingerprint, seed: u64, roster: game.Roster };

pub const Record = union(enum) {
    command: struct { tick: u32, seat: Seat, cmd: game.Command },
    checkpoint: struct { tick: u32, hash: u64 },
    end: struct { tick: u32, hash: u64 },
};
/// Excludes Header.proto itself, which would be circular.
pub const fingerprint: u64 = codec.fingerprint(struct { roster: game.Roster, record: Record }) ^ game.map.terrain.fingerprint;

pub const Recorder = struct {
    gpa: std.mem.Allocator,
    out: std.ArrayList(u8) = .empty,
    g: *Game,
    tick: u32 = 0,

    pub fn init(gpa: std.mem.Allocator, g: *Game, seed: u64, roster: game.Roster) !Recorder {
        var r: Recorder = .{ .gpa = gpa, .g = g };
        try r.put(Header{ .seed = seed, .roster = roster });
        return r;
    }
    pub fn deinit(r: *Recorder) void {
        r.out.deinit(r.gpa);
    }

    fn put(r: *Recorder, v: anytype) !void {
        var buf: [255]u8 = undefined;
        const b = try codec.pack(&buf, v);
        try r.out.append(r.gpa, @intCast(b.len));
        try r.out.appendSlice(r.gpa, b);
    }

    /// Apply a command the way a server does: what the simulation sees is exactly what the wire carries.
    pub fn command(r: *Recorder, seat: Seat, c: game.Command) !void {
        var buf: [64]u8 = undefined;
        const cmd = try codec.unpack(game.Command, try codec.pack(&buf, c));
        try r.put(Record{ .command = .{ .tick = r.tick, .seat = seat, .cmd = cmd } });
        r.g.command(r.g.seatHero(seat), cmd);
    }

    pub fn step(r: *Recorder) !void {
        r.g.tick();
        r.tick += 1;
        if (r.tick % checkpoint_ticks == 0) try r.put(Record{ .checkpoint = .{ .tick = r.tick, .hash = state_hash.of(r.g) } });
    }

    pub fn finish(r: *Recorder) ![]const u8 {
        try r.put(Record{ .end = .{ .tick = r.tick, .hash = state_hash.of(r.g) } });
        return r.out.items;
    }
};

pub const Result = struct { ticks: u32, commands: u32 = 0, checkpoints: u32 = 0, hash: u64 = 0, winner: ?u8 = null, diverged_at: ?u32 = null };

fn next(bytes: []const u8, at: *usize, comptime T: type) !T {
    if (at.* >= bytes.len) return error.Truncated;
    const n: usize = bytes[at.*];
    if (at.* + 1 + n > bytes.len) return error.Truncated;
    const v = try codec.unpack(T, bytes[at.* + 1 ..][0..n]);
    at.* += 1 + n;
    return v;
}

/// Re-run a recording. Stops at the first checkpoint whose state differs.
pub fn verify(gpa: std.mem.Allocator, bytes: []const u8) !Result {
    var at: usize = 0;
    const h = try next(bytes, &at, Header);
    if (h.magic != (Header{ .seed = 0, .roster = h.roster }).magic) return error.NotAReplay;
    if (h.proto != fingerprint) return error.ProtocolMismatch;
    const g = try Game.create(gpa, .{ .seed = h.seed, .roster = h.roster });
    defer g.destroy();
    var res: Result = .{ .ticks = 0 };
    while (true) {
        const rec = try next(bytes, &at, Record);
        const tick = switch (rec) {
            inline else => |x| x.tick,
        };
        if (tick < res.ticks or tick - res.ticks > checkpoint_ticks) return error.BadValue;
        while (res.ticks < tick) : (res.ticks += 1) {
            g.tick();
            g.events.clearRetainingCapacity();
        }
        switch (rec) {
            .command => |c| {
                if (c.seat >= 2 * game.team_size) return error.BadValue;
                res.commands += 1;
                g.command(g.seatHero(c.seat), c.cmd);
            },
            inline .checkpoint, .end => |c, tag| {
                res.hash = state_hash.of(g);
                res.winner = g.winner;
                res.checkpoints += 1;
                if (res.hash != c.hash) res.diverged_at = tick;
                if (tag == .end) {
                    if (at != bytes.len) return error.BadValue;
                    return res;
                }
                if (res.diverged_at != null) return res;
            },
        }
    }
}

/// Stand-in for a careless human: random but decodable commands, including nonsense a hostile client could send.
pub fn monkey(rng: std.Random) game.Command {
    const p: @import("../math.zig").Vec2 = .{ .x = rng.float(f32) * 16384, .y = rng.float(f32) * 16384 };
    const e: game.Entity = @bitCast(if (rng.boolean()) rng.int(u32) else (rng.int(u32) & 0x000100ff));
    return switch (rng.enumValue(std.meta.Tag(game.Command))) {
        .move => .{ .move = p },
        .attack => .{ .attack = e },
        .attack_move => .{ .attack_move = p },
        .stop => .stop,
        .cast => .{ .cast = .{ .slot = rng.int(u8), .at = p } },
        .level => .{ .level = rng.int(u8) },
        .blink => .{ .blink = p },
        .aim => .{ .aim = p },
        .recall => .recall,
        .buy => .{ .buy = rng.enumValue(game.data.ItemId) },
        .sell => .{ .sell = rng.int(u8) },
        .undo => .undo,
        .use_item => .{ .use_item = rng.int(u8) },
        .surrender => .{ .surrender = false }, // nobody gives up by accident
    };
}
