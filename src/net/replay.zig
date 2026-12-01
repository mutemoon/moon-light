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

pub const Header = struct { magic: u32 = 0x4d4f4f4e, proto: u64 = fingerprint, seed: u64, roster: game.Roster, lanes: u8 = 0b111 };

pub const Record = union(enum) {
    command: struct { tick: u32, seat: Seat, cmd: game.Command },
    checkpoint: struct { tick: u32, hash: u64 },
    end: struct { tick: u32, hash: u64 },
};
/// Excludes Header.proto itself, which would be circular.
pub const fingerprint: u64 = codec.fingerprint(struct { roster: game.Roster, record: Record, lanes: u8 }) ^ game.map.terrain.fingerprint;

pub const Recorder = struct {
    gpa: std.mem.Allocator,
    out: std.ArrayList(u8) = .empty,
    g: *Game,
    tick: u32 = 0,
    inexact: u32 = 0,

    pub fn init(gpa: std.mem.Allocator, g: *Game, seed: u64, roster: game.Roster) !Recorder {
        var r: Recorder = .{ .gpa = gpa, .g = g };
        try r.put(Header{ .seed = seed, .roster = roster, .lanes = g.lanes });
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
        const cmd = try wire(c);
        try r.put(Record{ .command = .{ .tick = r.tick, .seat = seat, .cmd = cmd } });
        r.g.command(r.g.seatHero(seat), cmd);
    }

    /// Write down a command its caller applies itself. It must already be at wire precision (`wire`), or the replay
    /// drifts; such commands are counted in `inexact`.
    pub fn note(r: *Recorder, seat: Seat, c: game.Command) !void {
        const cmd = try wire(c);
        if (!std.meta.eql(cmd, c)) r.inexact += 1;
        try r.put(Record{ .command = .{ .tick = r.tick, .seat = seat, .cmd = cmd } });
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

/// A command as the wire would deliver it.
pub fn wire(c: game.Command) !game.Command {
    var buf: [64]u8 = undefined;
    return codec.unpack(game.Command, try codec.pack(&buf, c));
}

/// A recording read into memory for playback: commands in tick order, plus the digests to check against.
pub const Tape = struct {
    pub const Cmd = struct { tick: u32, seat: Seat, cmd: game.Command };
    pub const Check = struct { tick: u32, hash: u64 };
    header: Header,
    cmds: []Cmd,
    checks: []Check,
    /// Ticks in the match; `checks` ends with the digest after the last one.
    end: u32,

    pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) !Tape {
        var at: usize = 0;
        const h = try next(bytes, &at, Header);
        if (h.magic != (Header{ .seed = 0, .roster = h.roster }).magic) return error.NotAReplay;
        if (h.proto != fingerprint) return error.ProtocolMismatch;
        var cmds: std.ArrayList(Cmd) = .empty;
        errdefer cmds.deinit(gpa);
        var checks: std.ArrayList(Check) = .empty;
        errdefer checks.deinit(gpa);
        var last: u32 = 0;
        while (true) {
            const rec = try next(bytes, &at, Record);
            const tick = switch (rec) {
                inline else => |x| x.tick,
            };
            if (tick < last) return error.BadValue;
            last = tick;
            switch (rec) {
                .command => |c| {
                    if (c.seat >= 2 * game.team_size) return error.BadValue;
                    try cmds.append(gpa, .{ .tick = c.tick, .seat = c.seat, .cmd = c.cmd });
                },
                .checkpoint => |c| try checks.append(gpa, .{ .tick = c.tick, .hash = c.hash }),
                .end => |c| {
                    try checks.append(gpa, .{ .tick = c.tick, .hash = c.hash });
                    if (at != bytes.len) return error.BadValue;
                    return .{ .header = h, .cmds = try cmds.toOwnedSlice(gpa), .checks = try checks.toOwnedSlice(gpa), .end = c.tick };
                },
            }
        }
    }

    pub fn deinit(t: *Tape, gpa: std.mem.Allocator) void {
        gpa.free(t.cmds);
        gpa.free(t.checks);
    }

    pub fn create(t: *const Tape, gpa: std.mem.Allocator) !*Game {
        return Game.create(gpa, .{ .seed = t.header.seed, .roster = t.header.roster, .lanes = t.header.lanes });
    }

    /// Index of the first command at or after `tick`.
    pub fn firstAt(t: *const Tape, tick: u32) usize {
        var lo: usize = 0;
        var hi: usize = t.cmds.len;
        while (lo < hi) {
            const mid = (lo + hi) / 2;
            if (t.cmds[mid].tick < tick) lo = mid + 1 else hi = mid;
        }
        return lo;
    }
};

/// Where a playback stands: `tick` ticks have run and the commands before `next` were given.
pub const Cursor = struct {
    tick: u32 = 0,
    next: usize = 0,

    /// Gives the commands due now, then runs one tick. Events pile up in `g.events` for the caller.
    pub fn step(c: *Cursor, t: *const Tape, g: *Game) void {
        const sealed = g.sealed;
        g.sealed = false;
        while (c.next < t.cmds.len and t.cmds[c.next].tick == c.tick) : (c.next += 1) {
            const x = t.cmds[c.next];
            g.command(g.seatHero(x.seat), x.cmd);
        }
        g.sealed = sealed;
        g.tick();
        c.tick += 1;
    }

    /// After `g` was loaded from a snapshot taken at `tick`.
    pub fn jump(c: *Cursor, t: *const Tape, tick: u32) void {
        c.tick = tick;
        c.next = t.firstAt(tick);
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
    const g = try Game.create(gpa, .{ .seed = h.seed, .roster = h.roster, .lanes = h.lanes });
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
