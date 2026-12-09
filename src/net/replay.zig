//! A match as bytes: seed, roster, and every outside command with its tick, plus state hashes to check against.
//! Bots are part of the deterministic simulation, so only human seats are recorded.
const std = @import("std");
const math = @import("math");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const game = @import("../sim/game.zig");
const data = @import("../sim/data.zig");
const combat = @import("../sim/combat.zig");
const ai = @import("../sim/ai.zig");
const movement = @import("../sim/movement.zig");
const map = @import("../sim/map.zig");
const comp = @import("../sim/components.zig");
const state_hash = @import("../sim/hash.zig");
const Game = game.Game;
const Vec2 = math.Vec2;

pub const Seat = std.math.IntFittingRange(0, 2 * game.team_size - 1);
const checkpoint_ticks = 300;
const std_magic: u32 = 0x4d4f4f4e;
pub const magic_setup: u32 = 0x4d4f4f53;
pub const magic_setup_v2: u32 = 0x4d4f4f54;
pub const magic_setup_v3: u32 = 0x4d4f4f55;
pub const magic_setup_v4: u32 = 0x4d4f4f56;

const SetupV1 = struct {
    seat_mask: u16 = 0,
    start_level: u8 = 1,
    start_gold: u16 = 0,
    spawn_mid: u16 = 0,
    hp_bp: [2 * game.team_size]u16 = @splat(10000),
};

const SetupV2 = struct {
    seat_mask: u16 = 0,
    start_level: u8 = 1,
    start_gold: u16 = 0,
    spawn_mid: u16 = 0,
    hp_bp: [2 * game.team_size]u16 = @splat(10000),
    no_tower_attack: bool = false,
    arena_radius: u16 = 0,
};

const SetupV3 = struct {
    seat_mask: u16 = 0,
    start_level: u8 = 1,
    start_gold: u16 = 0,
    spawn_mid: u16 = 0,
    hp_bp: [2 * game.team_size]u16 = @splat(10000),
    no_tower_attack: bool = false,
    arena_radius: u16 = 0,
    arena_min: u16 = 0,
    arena_rate: u16 = 0,
    arena_delay_ds: u16 = 0,
};

pub const Setup = struct {
    seat_mask: u16 = 0,
    start_level: u8 = 1,
    start_gold: u16 = 0,
    spawn_mid: u16 = 0,
    hp_bp: [2 * game.team_size]u16 = @splat(10000),
    no_tower_attack: bool = false,
    arena_radius: u16 = 0,
    arena_min: u16 = 0,
    arena_rate: u16 = 0,
    arena_delay_ds: u16 = 0,
    arena_cx: u16 = 7400,
    arena_cy: u16 = 7400,
    spawn_angle_deg: u16 = 45,
    skill_cd_ds: [2 * game.team_size][5]u8 = @splat(@splat(0)),
};

pub const Header = struct { magic: u32 = std_magic, proto: u64 = fingerprint, seed: u64, roster: game.Roster, lanes: u8 = 0b111 };

/// Apply deterministic curriculum setup (extra gold/level/upkeep/mid-lane spawn/HP/arena/skill CDs) to `g`.
pub fn applySetup(g: *Game, s: Setup) [2 * game.team_size]comp.Bot {
    var bots: [2 * game.team_size]comp.Bot = @splat(.{ .lane = 1 });
    g.no_tower_attack = s.no_tower_attack;
    g.arena_radius = @floatFromInt(s.arena_radius);
    g.arena_min = @floatFromInt(s.arena_min);
    g.arena_rate = @floatFromInt(s.arena_rate);
    g.arena_delay = @as(f32, @floatFromInt(s.arena_delay_ds)) * 0.1;
    g.arena_center = .{
        .x = if (s.arena_cx > 0) @floatFromInt(s.arena_cx) else map.wf * 0.5,
        .y = if (s.arena_cy > 0) @floatFromInt(s.arena_cy) else map.hf * 0.5,
    };
    if (s.seat_mask == 0) return bots;
    const wf: f32 = map.width;
    const def_center = s.arena_cx == 7400 and s.arena_cy == 7400 and s.spawn_angle_deg == 45;
    for (0..2 * game.team_size) |k| {
        if ((s.seat_mask & (@as(u16, 1) << @intCast(k))) == 0) continue;
        const e = g.seatHero(@intCast(k));
        if (e.isNone()) continue;
        const h = g.w.get(e, .hero).?;
        if (s.start_gold > 0) {
            const gold_f: f32 = @floatFromInt(s.start_gold);
            h.gold += gold_f;
            h.total_gold += gold_f;
        }
        if (s.start_level > 1) {
            var lv_i: u8 = 0;
            while (h.level < s.start_level and lv_i < 20) : (lv_i += 1) {
                g.giveXp(e, data.xpForNext(h.level));
            }
            g.events.clearRetainingCapacity();
        }
        ai.upkeep(g, e, &bots[k], h);
        if (s.spawn_mid > 0) {
            const team: u8 = @intCast(k / game.team_size);
            var sp_p = g.arena_center;
            if (def_center) {
                var s_off: f32 = @as(f32, @floatFromInt(s.spawn_mid)) * 0.70710678;
                sp_p = map.forTeam(.{ .x = wf * 0.5 - s_off, .y = wf * 0.5 - s_off }, team);
                while (!g.nav.walkable(sp_p) and s_off < wf * 0.45) : (s_off += 25.0) {
                    sp_p = map.forTeam(.{ .x = wf * 0.5 - s_off, .y = wf * 0.5 - s_off }, team);
                }
            } else {
                const dir = Vec2.fromAngle(@as(f32, @floatFromInt(s.spawn_angle_deg)) * (std.math.pi / 180.0));
                const sgn: f32 = if (team == 0) -1.0 else 1.0;
                const req: f32 = @floatFromInt(s.spawn_mid);
                var dist = if (g.arena_radius > 0) @min(req, g.arena_radius * 0.92) else req;
                while (dist >= 25.0) : (dist -= 25.0) {
                    const cand = g.arena_center.add(dir.mul(sgn * dist));
                    if (g.nav.walkable(cand)) {
                        sp_p = cand;
                        break;
                    }
                }
            }
            if (g.arena_radius > 0) sp_p = movement.clampArena(g, sp_p);
            const pos_c = g.w.get(e, .pos).?;
            pos_c.p = sp_p;
            pos_c.prev = sp_p;
            pos_c.face = g.arena_center.sub(sp_p).angle();
        }
    }
    combat.statsSystem(g);
    for (0..2 * game.team_size) |k| {
        if ((s.seat_mask & (@as(u16, 1) << @intCast(k))) == 0) continue;
        const e = g.seatHero(@intCast(k));
        if (e.isNone()) continue;
        const h = g.w.get(e, .hero).?;
        const st = g.w.get(e, .stats).?;
        const hp_c = g.w.get(e, .health).?;
        const f_hp = std.math.clamp(@as(f32, @floatFromInt(s.hp_bp[k])) / 10000.0, 0.05, 1.0);
        hp_c.hp = hp_c.max * f_hp;
        h.mp = st.mp;
        for (0..4) |sl| {
            const ds = s.skill_cd_ds[k][sl];
            if (ds == 255) {
                h.cd[sl] = 999.0;
                h.cd_max[sl] = 999.0;
            } else if (ds > 0) {
                const sec = @as(f32, @floatFromInt(ds)) * 0.1;
                h.cd[sl] = sec;
                h.cd_max[sl] = @max(h.cd_max[sl], sec);
            }
        }
        const bds = s.skill_cd_ds[k][4];
        if (bds == 255) {
            h.blink_cd = 180.0;
        } else if (bds > 0) {
            h.blink_cd = @as(f32, @floatFromInt(bds)) * 0.1;
        }
    }
    return bots;
}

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

    pub fn initWithSetup(gpa: std.mem.Allocator, g: *Game, seed: u64, roster: game.Roster, setup: Setup) !Recorder {
        const has_cds = for (setup.skill_cd_ds) |row| {
            if (!std.mem.allEqual(u8, &row, 0)) break true;
        } else false;
        const has_v4 = setup.arena_cx != 7400 or setup.arena_cy != 7400 or setup.spawn_angle_deg != 45 or has_cds;
        if (setup.seat_mask == 0 and !setup.no_tower_attack and setup.arena_radius == 0 and setup.arena_rate == 0 and !has_v4) return init(gpa, g, seed, roster);
        var r: Recorder = .{ .gpa = gpa, .g = g };
        if (!setup.no_tower_attack and setup.arena_radius == 0 and setup.arena_rate == 0 and !has_v4) {
            try r.put(Header{ .magic = magic_setup, .seed = seed, .roster = roster, .lanes = g.lanes });
            try r.put(SetupV1{
                .seat_mask = setup.seat_mask,
                .start_level = setup.start_level,
                .start_gold = setup.start_gold,
                .spawn_mid = setup.spawn_mid,
                .hp_bp = setup.hp_bp,
            });
        } else if (setup.arena_rate == 0 and setup.arena_min == 0 and setup.arena_delay_ds == 0 and !has_v4) {
            try r.put(Header{ .magic = magic_setup_v2, .seed = seed, .roster = roster, .lanes = g.lanes });
            try r.put(SetupV2{
                .seat_mask = setup.seat_mask,
                .start_level = setup.start_level,
                .start_gold = setup.start_gold,
                .spawn_mid = setup.spawn_mid,
                .hp_bp = setup.hp_bp,
                .no_tower_attack = setup.no_tower_attack,
                .arena_radius = setup.arena_radius,
            });
        } else if (!has_v4) {
            try r.put(Header{ .magic = magic_setup_v3, .seed = seed, .roster = roster, .lanes = g.lanes });
            try r.put(SetupV3{
                .seat_mask = setup.seat_mask,
                .start_level = setup.start_level,
                .start_gold = setup.start_gold,
                .spawn_mid = setup.spawn_mid,
                .hp_bp = setup.hp_bp,
                .no_tower_attack = setup.no_tower_attack,
                .arena_radius = setup.arena_radius,
                .arena_min = setup.arena_min,
                .arena_rate = setup.arena_rate,
                .arena_delay_ds = setup.arena_delay_ds,
            });
        } else {
            try r.put(Header{ .magic = magic_setup_v4, .seed = seed, .roster = roster, .lanes = g.lanes });
            try r.put(setup);
        }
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

fn parseHead(bytes: []const u8, at: *usize) !struct { header: Header, setup: ?Setup } {
    const h = try next(bytes, at, Header);
    if (h.magic != std_magic and h.magic != magic_setup and h.magic != magic_setup_v2 and h.magic != magic_setup_v3 and h.magic != magic_setup_v4) return error.NotAReplay;
    if (h.proto != fingerprint) return error.ProtocolMismatch;
    const setup: ?Setup = if (h.magic == magic_setup) blk: {
        const s1 = try next(bytes, at, SetupV1);
        break :blk .{ .seat_mask = s1.seat_mask, .start_level = s1.start_level, .start_gold = s1.start_gold, .spawn_mid = s1.spawn_mid, .hp_bp = s1.hp_bp };
    } else if (h.magic == magic_setup_v2) blk: {
        const s2 = try next(bytes, at, SetupV2);
        break :blk .{ .seat_mask = s2.seat_mask, .start_level = s2.start_level, .start_gold = s2.start_gold, .spawn_mid = s2.spawn_mid, .hp_bp = s2.hp_bp, .no_tower_attack = s2.no_tower_attack, .arena_radius = s2.arena_radius };
    } else if (h.magic == magic_setup_v3) blk: {
        const s3 = try next(bytes, at, SetupV3);
        break :blk .{ .seat_mask = s3.seat_mask, .start_level = s3.start_level, .start_gold = s3.start_gold, .spawn_mid = s3.spawn_mid, .hp_bp = s3.hp_bp, .no_tower_attack = s3.no_tower_attack, .arena_radius = s3.arena_radius, .arena_min = s3.arena_min, .arena_rate = s3.arena_rate, .arena_delay_ds = s3.arena_delay_ds };
    } else if (h.magic == magic_setup_v4) try next(bytes, at, Setup) else null;
    return .{ .header = h, .setup = setup };
}

/// A recording read into memory for playback: commands in tick order, plus the digests to check against.
pub const Tape = struct {
    pub const Cmd = struct { tick: u32, seat: Seat, cmd: game.Command };
    pub const Check = struct { tick: u32, hash: u64 };
    header: Header,
    setup: ?Setup = null,
    cmds: []Cmd,
    checks: []Check,
    /// Ticks in the match; `checks` ends with the digest after the last one.
    end: u32,

    pub fn parse(gpa: std.mem.Allocator, bytes: []const u8) !Tape {
        var at: usize = 0;
        const head = try parseHead(bytes, &at);
        const h = head.header;
        const setup = head.setup;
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
                    return .{ .header = h, .setup = setup, .cmds = try cmds.toOwnedSlice(gpa), .checks = try checks.toOwnedSlice(gpa), .end = c.tick };
                },
            }
        }
    }

    pub fn deinit(t: *Tape, gpa: std.mem.Allocator) void {
        gpa.free(t.cmds);
        gpa.free(t.checks);
    }

    pub fn create(t: *const Tape, gpa: std.mem.Allocator) !*Game {
        const g = try Game.create(gpa, .{ .seed = t.header.seed, .roster = t.header.roster, .lanes = t.header.lanes });
        errdefer g.destroy();
        if (t.setup) |s| _ = applySetup(g, s);
        return g;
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
    const head = try parseHead(bytes, &at);
    const h = head.header;
    const g = try Game.create(gpa, .{ .seed = h.seed, .roster = h.roster, .lanes = h.lanes });
    defer g.destroy();
    if (head.setup) |s| _ = applySetup(g, s);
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
    const p: @import("math").Vec2 = .{ .x = rng.float(f32) * 16384, .y = rng.float(f32) * 16384 };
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
        .place_ward => .{ .place_ward = p },
        .surrender => .{ .surrender = false }, // nobody gives up by accident
    };
}
