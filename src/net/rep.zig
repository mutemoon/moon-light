//! What a match looks like on the wire: quantised records captured once per tick, shared by every seat, sent as
//! deltas between two captured frames. A client holds the same frames, so both ends run this file.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const events = @import("events.zig");
const math = @import("../math.zig");
const game = @import("../sim/game.zig");
const combat = @import("../sim/combat.zig");
const data = game.data;
const comp = game.comp;
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = game.Entity;

pub const seats = 2 * game.team_size;
pub const Seat = std.math.IntFittingRange(0, seats); // `seats` itself means nobody
pub const max_slots = 256;
pub const ring = 32; // frames kept as delta baselines: about one second
pub const Slots = std.bit_set.ArrayBitSet(usize, max_slots);

/// Match-wide name of a replicated entity. Sim handles never leave the server.
pub const NetId = packed struct(u16) {
    slot: u8 = 0,
    gen: u8 = 0,
    pub const none: NetId = .{};
};

pub const Pos = struct {
    x: u17 = 0,
    y: u17 = 0,
    pub fn of(v: Vec2) Pos {
        return .{ .x = codec.packPos(v.x), .y = codec.packPos(v.y) };
    }
    pub fn vec(p: Pos) Vec2 {
        return .{ .x = codec.unpackPos(p.x), .y = codec.unpackPos(p.y) };
    }
};

/// Fixed point: `T` counts steps of 1/scale, clamped.
fn q(comptime T: type, scale: f32, v: f32) T {
    if (!std.math.isFinite(v)) return 0;
    return @intFromFloat(std.math.clamp(@round(v * scale), 0, @as(f32, @floatFromInt(std.math.maxInt(T)))));
}
fn uq(v: anytype, scale: f32) f32 {
    return @as(f32, @floatFromInt(v)) / scale;
}
/// Rounds up to at least one step, so a living unit never shows as zero.
fn qhp(v: f32) u14 {
    return if (v > 0) @max(1, q(u14, 1, v)) else 0;
}
fn qang(a: f32) u9 {
    return @intFromFloat(@mod(@round(a / (2 * std.math.pi) * 512), 512));
}
fn uang(a: u9) f32 {
    return @as(f32, @floatFromInt(a)) / 512 * 2 * std.math.pi;
}

pub const AbilityRef = struct { hero: data.HeroKind, slot: u2 };
pub fn abilityRef(a: *const data.Ability) AbilityRef {
    for (std.enums.values(data.HeroKind)) |k| for (&data.hero(k).abilities, 0..) |*x, i| {
        if (x == a) return .{ .hero = k, .slot = @intCast(i) };
    };
    unreachable;
}
pub fn ability(r: AbilityRef) *const data.Ability {
    return &data.hero(r.hero).abilities[r.slot];
}

const Flag = enum { shield, stun, root, slow, burn, empower, regen };
const flag_count = std.enums.values(Flag).len;

pub const Unit = struct {
    meta: struct { kind: data.UnitKind = .hero, team: u1 = 0, seat: Seat = seats, lane: u2 = 0, tier: u2 = 0, empowered: bool = false } = .{},
    place: struct { pos: Pos = .{}, face: u9 = 0 } = .{},
    vital: struct { hp: u14 = 0, max: u14 = 0, shield: u14 = 0, mp: u13 = 0, alive: bool = true, vulnerable: bool = false } = .{},
    act: struct { cd: u10 = 0, windup: u9 = 0, anim: u5 = 0, target: NetId = .{}, as_pct: u9 = 0 } = .{},
    state: struct { flags: [flag_count]bool = @splat(false), dash: ?struct { slot: u3, dir: u9 } = null, recall: u8 = 0, cast: ?struct { slot: u2, t: u9, at: Pos } = null, cracks: u13 = 0, shell: u7 = 0 } = .{},
};
pub const Proj = struct {
    shot: struct { src: NetId = .{}, team: u1 = 0, target: NetId = .{}, ability: ?AbilityRef = null, crit: bool = false, dir: u9 = 0, size: u8 = 0 } = .{},
    pos: Pos = .{},
};
pub const Zone = struct {
    made: struct { src: NetId = .{}, team: u1 = 0, pos: Pos = .{}, ability: AbilityRef = .{ .hero = .warden, .slot = 0 }, total: u8 = 0 } = .{},
    delay: u8 = 0,
};
pub const Body = union(enum) { unit: Unit, proj: Proj, zone: Zone };

/// Scoreboard facts, the same for everybody.
pub const HeroPub = struct {
    kind: data.HeroKind = .warden,
    human: bool = false,
    level: u5 = 1,
    respawn: u10 = 0,
    items: [6]data.ItemId = @splat(.none),
    score: struct { kills: u8 = 0, deaths: u8 = 0, assists: u8 = 0, cs: u10 = 0, total_gold: u12 = 0 } = .{}, // gold in tens
};
/// Only its owner receives it.
pub const Own = struct {
    purse: struct { gold: u17 = 0, xp: u14 = 0 } = .{},
    ranks: struct { points: u5 = 0, rank: [4]u3 = @splat(0) } = .{},
    cds: struct { cd: [4]u14 = @splat(0), max: [4]u14 = @splat(1), blink: u13 = 0 } = .{},
};
pub const Globals = struct {
    match: u8 = 0,
    waiting_for: u4 = 0, // humans still missing before the start
    clock: u20 = 0, // simulation ticks
    tally: struct { kills: [2]u8 = @splat(0), towers: [2]u4 = @splat(0), winner: ?u1 = null } = .{},
    heroes: [seats]HeroPub = @splat(.{}),
};

pub const Frame = struct {
    /// Wire tick: counts captures, never repeats within a match. 0 = empty.
    tick: u32 = 0,
    globals: Globals = .{},
    own: [seats]Own = @splat(.{}),
    gens: [max_slots]u8 = @splat(0),
    bodies: [max_slots]Body = undefined,
    /// What each team may see. A client's own frames use index 0 only.
    seen: [2]Slots = @splat(.empty),
    ev: [2]events.Block = @splat(.{}),
};

/// Server side: names entities and captures frames.
pub const Tracker = struct {
    ids: [comp.World.capacity_n]NetId = @splat(.none),
    owner: [comp.World.capacity_n]Entity = @splat(.none),
    used: Slots = .empty,
    gens: [max_slots]u8 = @splat(0),
    by_slot: [max_slots]Entity = @splat(.none),
    dropped: u32 = 0, // entities that found no slot

    pub fn id(t: *const Tracker, e: Entity) NetId {
        if (e.isNone() or e.index >= t.owner.len or !t.owner[e.index].eql(e)) return .none;
        return t.ids[e.index];
    }
    /// A client's name for something back to the handle; stale names give none.
    pub fn entity(t: *const Tracker, n: NetId) Entity {
        if (n.gen == 0 or !t.used.isSet(n.slot) or t.gens[n.slot] != n.gen) return .none;
        return t.by_slot[n.slot];
    }
    fn adopt(t: *Tracker, e: Entity) ?NetId {
        if (t.id(e).gen != 0) return t.id(e);
        for (0..max_slots) |s| if (!t.used.isSet(s)) {
            t.used.set(s);
            t.gens[s] +%= 1;
            if (t.gens[s] == 0) t.gens[s] = 1;
            t.by_slot[s] = e;
            t.owner[e.index] = e;
            t.ids[e.index] = .{ .slot = @intCast(s), .gen = t.gens[s] };
            return t.ids[e.index];
        };
        t.dropped += 1;
        return null;
    }

    pub fn capture(t: *Tracker, g: *Game, f: *Frame, tick: u32, meta: struct { match: u8, waiting_for: u4, human: [seats]bool }) void {
        f.tick = tick;
        f.seen = @splat(.empty);
        var units = g.w.query(&.{ .unit, .pos });
        while (units.next()) |r| _ = t.adopt(r.e);
        var shots = g.w.query(&.{ .proj, .pos });
        while (shots.next()) |r| _ = t.adopt(r.e);
        var zones = g.w.query(&.{ .zone, .pos });
        while (zones.next()) |r| _ = t.adopt(r.e);
        // Events may name entities that died this tick, so slots are freed after they are encoded.
        for (0..2) |team| f.ev[team].fill(t, g, @intCast(team));
        var it = t.used.iterator(.{});
        while (it.next()) |s| {
            const e = t.by_slot[s];
            if (!g.w.valid(e)) {
                t.used.unset(s);
                t.by_slot[s] = .none;
                continue;
            }
            f.gens[s] = t.gens[s];
            f.bodies[s] = t.body(g, e);
            for (0..2) |team| if (visible(g, e, @intCast(team))) f.seen[team].set(s);
        }
        f.globals = .{ .match = meta.match, .waiting_for = meta.waiting_for, .clock = @intFromFloat(@round(g.time / game.dt)), .tally = .{
            .kills = .{ @truncate(g.team_kills[0]), @truncate(g.team_kills[1]) },
            .towers = .{ @truncate(g.towers_lost[0]), @truncate(g.towers_lost[1]) },
            .winner = if (g.winner) |w| @intCast(w) else null,
        } };
        for (0..seats) |i| {
            const e = g.seatHero(@intCast(i));
            const h = g.w.get(e, .hero).?;
            f.globals.heroes[i] = .{ .kind = h.kind, .human = meta.human[i], .level = @intCast(h.level), .respawn = q(u10, 10, h.respawn), .items = h.items, .score = .{
                .kills = @truncate(h.kills),
                .deaths = @truncate(h.deaths),
                .assists = @truncate(h.assists),
                .cs = @truncate(h.cs),
                .total_gold = q(u12, 0.1, h.total_gold),
            } };
            var own: Own = .{ .purse = .{ .gold = q(u17, 1, @floor(h.gold)), .xp = q(u14, 1, h.xp) }, .ranks = .{ .points = @intCast(h.points) } };
            for (0..4) |k| {
                own.ranks.rank[k] = @intCast(h.rank[k]);
                own.cds.cd[k] = q(u14, 32, h.cd[k]);
                own.cds.max[k] = q(u14, 32, h.cd_max[k]);
            }
            own.cds.blink = q(u13, 32, h.blink_cd);
            f.own[i] = own;
        }
    }

    fn body(t: *const Tracker, g: *Game, e: Entity) Body {
        const pos = g.w.get(e, .pos).?;
        if (g.w.get(e, .proj)) |p| return .{ .proj = .{ .shot = .{
            .src = t.id(p.src),
            .team = @intCast(p.team),
            .target = t.id(p.target),
            .ability = if (p.ability) |a| abilityRef(a) else null,
            .crit = p.flags.crit,
            .dir = qang(p.dir.angle()),
            .size = q(u8, 1, p.size),
        }, .pos = .of(pos.p) } };
        if (g.w.get(e, .zone)) |z| return .{ .zone = .{ .made = .{ .src = t.id(z.src), .team = @intCast(z.team), .pos = .of(pos.p), .ability = abilityRef(z.ability), .total = q(u8, 32, z.total_delay) }, .delay = q(u8, 32, z.delay) } };
        const u = g.w.get(e, .unit).?;
        const hp = g.w.get(e, .health).?;
        var out: Unit = .{};
        out.meta = .{ .kind = u.kind, .team = @intCast(u.team), .empowered = u.empowered };
        out.place = .{ .pos = .of(pos.p), .face = qang(pos.face) };
        out.vital = .{ .hp = qhp(hp.hp), .max = qhp(hp.max), .shield = q(u14, 1, hp.shield), .alive = u.alive };
        if (g.w.get(e, .tower)) |w| {
            out.meta.lane = @intCast(w.lane);
            out.meta.tier = @intCast(w.tier);
            out.vital.vulnerable = w.vulnerable;
            out.act.target = t.id(w.target);
        }
        if (g.w.get(e, .attack)) |a| {
            out.act.cd = q(u10, 128, a.cd);
            out.act.windup = q(u9, 128, a.windup);
            out.act.anim = q(u5, 31, a.anim);
            if (!g.w.has(e, .tower)) out.act.target = t.id(a.target);
        }
        if (g.w.get(e, .buffs)) |b| inline for (comptime std.enums.values(Flag)) |fl| {
            out.state.flags[@intFromEnum(fl)] = b.has(@field(comp.BuffKind, @tagName(fl)));
        };
        if (g.w.get(e, .stats)) |s| out.act.as_pct = q(u9, 100, s.as_pct);
        if (g.w.get(e, .mover)) |m| if (m.dash_t > 0) {
            out.state.dash = .{ .slot = @intCast(@min(m.dash_slot, 7)), .dir = qang(m.dash_vel.angle()) };
        };
        if (g.w.get(e, .hero)) |h| {
            out.meta.seat = @intCast(u.team * game.team_size + h.slot);
            out.vital.mp = q(u13, 1, h.mp);
            out.state.recall = q(u8, 32, h.recall);
            if (h.recall > 0) out.state.recall = @max(1, out.state.recall);
            if (h.cast.slot < 4) out.state.cast = .{ .slot = @intCast(h.cast.slot), .t = q(u9, 128, h.cast.t), .at = .of(h.cast.at) };
            out.state.cracks = q(u13, 1, h.kit.cracks);
            out.state.shell = if (h.kit.shell > 0) @max(1, q(u7, 32, h.kit.shell)) else 0;
        }
        return .{ .unit = out };
    }

    /// Fog rule, the only place it is decided for the network.
    fn visible(g: *Game, e: Entity, team: u8) bool {
        if (g.w.get(e, .proj)) |p| return p.team == team or g.seen(p.src, team) or g.seen(p.target, team);
        if (g.w.has(e, .zone)) return true;
        return g.seen(e, team);
    }
};

// ------------------------------------------------------------------ delta

/// One bit per unchanged field, recursively. Positions move as short offsets when they can.
pub noinline fn diff(w: *bits.Writer, base: anytype, cur: @TypeOf(base)) bits.Error!void {
    const T = @TypeOf(base);
    const same = std.meta.eql(base, cur);
    try w.int(u1, @intFromBool(!same));
    if (same) return;
    if (T == Pos) {
        const dx = @as(i32, cur.x) - base.x;
        const dy = @as(i32, cur.y) - base.y;
        const short = @abs(dx) < 512 and @abs(dy) < 512;
        try w.int(u1, @intFromBool(short));
        if (!short) return codec.encode(w, cur);
        try w.int(u10, @bitCast(@as(i10, @intCast(dx))));
        return w.int(u10, @bitCast(@as(i10, @intCast(dy))));
    }
    switch (@typeInfo(T)) {
        .@"struct" => |s| if (s.backing_integer != null) try codec.encode(w, cur) else inline for (s.field_names) |n| try diff(w, @field(base, n), @field(cur, n)),
        .array => |a| if (a.len > 4 and @typeInfo(a.child) == .@"struct") {
            for (base, cur) |b, c| try diff(w, b, c);
        } else try codec.encode(w, cur),
        else => try codec.encode(w, cur),
    }
}

pub noinline fn patch(r: *bits.Reader, base: anytype) bits.Error!@TypeOf(base) {
    const T = @TypeOf(base);
    if (try r.int(u1) == 0) return base;
    if (T == Pos) {
        if (try r.int(u1) == 0) return codec.decode(r, Pos);
        const x = @as(i32, base.x) + @as(i10, @bitCast(try r.int(u10)));
        const y = @as(i32, base.y) + @as(i10, @bitCast(try r.int(u10)));
        return .{ .x = std.math.cast(u17, x) orelse return error.BadValue, .y = std.math.cast(u17, y) orelse return error.BadValue };
    }
    switch (@typeInfo(T)) {
        .@"struct" => |s| {
            if (s.backing_integer != null) return codec.decode(r, T);
            var out: T = undefined;
            inline for (s.field_names) |n| @field(out, n) = try patch(r, @field(base, n));
            return out;
        },
        .array => |a| if (a.len > 4 and @typeInfo(a.child) == .@"struct") {
            var out: T = undefined;
            for (&out, base) |*o, b| o.* = try patch(r, b);
            return out;
        } else return codec.decode(r, T),
        else => return codec.decode(r, T),
    }
}

const Op = enum { remove, update, create };

/// Everything `seat` may know about `cur`, relative to `base` (an empty frame for a full snapshot).
/// `between` are the frames after base up to and including cur, for their events.
pub noinline fn write(w: *bits.Writer, base: *const Frame, cur: *const Frame, seat: Seat, between: []const *const Frame) bits.Error!void {
    const team = seat / game.team_size;
    try diff(w, base.globals, cur.globals);
    try diff(w, base.own[seat], cur.own[seat]);
    const old = &base.seen[team];
    const now = &cur.seen[team];
    for (0..max_slots) |s| {
        const had = old.isSet(s);
        const has = now.isSet(s);
        if (!had and !has) continue;
        const same = had and has and base.gens[s] == cur.gens[s];
        const op: Op = if (!has) .remove else if (same and std.meta.activeTag(base.bodies[s]) == std.meta.activeTag(cur.bodies[s])) .update else .create;
        if (op == .update and std.meta.eql(base.bodies[s], cur.bodies[s])) continue;
        try w.int(u1, 1);
        try w.int(u8, @intCast(s));
        try codec.encode(w, op);
        switch (op) {
            .remove => {},
            .update => switch (cur.bodies[s]) {
                inline else => |b, tag| try diff(w, @field(base.bodies[s], @tagName(tag)), b),
            },
            .create => {
                try w.int(u8, cur.gens[s]);
                try codec.encode(w, std.meta.activeTag(cur.bodies[s]));
                switch (cur.bodies[s]) {
                    inline else => |b| try diff(w, @TypeOf(b){}, b),
                }
            },
        }
    }
    try w.int(u1, 0);
    try w.int(u6, @intCast(between.len));
    for (between) |f| try f.ev[team].write(w);
}

/// Client side of `write`. `out` must not alias `base`.
pub noinline fn read(r: *bits.Reader, base: *const Frame, out: *Frame, seat: Seat) bits.Error!void {
    out.globals = try patch(r, base.globals);
    out.own = base.own;
    out.own[seat] = try patch(r, base.own[seat]);
    out.gens = base.gens;
    out.seen = base.seen;
    var it = base.seen[0].iterator(.{});
    while (it.next()) |s| out.bodies[s] = base.bodies[s];
    while (try r.int(u1) == 1) {
        const s = try r.int(u8);
        switch (try codec.decode(r, Op)) {
            .remove => out.seen[0].unset(s),
            .update => {
                if (!base.seen[0].isSet(s)) return error.BadValue;
                switch (base.bodies[s]) {
                    inline else => |b, tag| out.bodies[s] = @unionInit(Body, @tagName(tag), try patch(r, b)),
                }
            },
            .create => {
                out.gens[s] = try r.int(u8);
                switch (try codec.decode(r, std.meta.Tag(Body))) {
                    inline else => |tag| out.bodies[s] = @unionInit(Body, @tagName(tag), try patch(r, @FieldType(Body, @tagName(tag)){})),
                }
                out.seen[0].set(s);
            },
        }
    }
}

// ------------------------------------------------------------------ mirror

/// Client side: keeps an ordinary Game looking like the newest frame, so every presentation system works unchanged.
/// The game is never ticked.
pub const Mirror = struct {
    g: *Game,
    side: u8,
    ents: [max_slots]Entity = @splat(.none),
    gens: [max_slots]u8 = @splat(0),

    /// `g` comes from Game.create with sandbox set; its structures are dropped in favour of replicated ones.
    pub fn init(g: *Game, seat: Seat) Mirror {
        var all = g.w.query(&.{.tower});
        while (all.next()) |r| g.w.kill(r.e);
        g.w.flush();
        g.sandbox = false;
        g.player = g.seatHero(seat);
        return .{ .g = g, .side = seat / game.team_size };
    }

    pub fn entity(m: *const Mirror, n: NetId) Entity {
        if (n.gen == 0 or m.gens[n.slot] != n.gen) return .none;
        return m.ents[n.slot];
    }
    /// The wire name of a local entity, for commands.
    pub fn id(m: *const Mirror, e: Entity) NetId {
        for (m.ents, m.gens, 0..) |x, gen, s| if (!x.isNone() and x.eql(e)) return .{ .slot = @intCast(s), .gen = gen };
        return .none;
    }

    pub fn apply(m: *Mirror, f: *const Frame) void {
        const g = m.g;
        const w = g.w;
        g.time = @as(f32, @floatFromInt(f.globals.clock)) * game.dt;
        for (0..2) |t| {
            g.team_kills[t] = f.globals.tally.kills[t];
            g.towers_lost[t] = f.globals.tally.towers[t];
        }
        g.winner = if (f.globals.tally.winner) |x| x else null;
        for (0..seats) |i| {
            const e = g.seatHero(@intCast(i));
            const h = w.get(e, .hero).?;
            const p = &f.globals.heroes[i];
            h.kind = p.kind;
            h.level = p.level;
            h.respawn = uq(p.respawn, 10);
            h.items = p.items;
            h.kills = p.score.kills;
            h.deaths = p.score.deaths;
            h.assists = p.score.assists;
            h.cs = p.score.cs;
            h.total_gold = uq(p.score.total_gold, 0.1);
            // Hidden until its body shows up below.
            w.get(e, .unit).?.brush = 255;
            w.get(e, .unit).?.reveal = 0;
            if (!e.eql(g.player)) continue;
            const own = &f.own[i];
            h.gold = uq(own.purse.gold, 1);
            h.xp = uq(own.purse.xp, 1);
            h.points = own.ranks.points;
            h.blink_cd = uq(own.cds.blink, 32);
            for (0..4) |k| {
                h.rank[k] = own.ranks.rank[k];
                h.cd[k] = uq(own.cds.cd[k], 32);
                h.cd_max[k] = @max(0.01, uq(own.cds.max[k], 32));
            }
        }
        for (0..max_slots) |s| {
            const live = f.seen[0].isSet(s);
            if (!m.ents[s].isNone() and (!live or m.gens[s] != f.gens[s])) {
                // Heroes are permanent; everything else leaves with its body.
                if (!w.has(m.ents[s], .hero)) w.kill(m.ents[s]);
                m.ents[s] = .none;
            }
        }
        w.flush();
        // Names first, so bodies may refer to each other in any order.
        for (0..max_slots) |s| {
            if (!f.seen[0].isSet(s) or !m.ents[s].isNone()) continue;
            m.gens[s] = f.gens[s];
            m.ents[s] = m.make(&f.bodies[s]);
        }
        for (0..max_slots) |s| if (f.seen[0].isSet(s)) m.update(m.ents[s], &f.bodies[s]);
    }

    /// Stand-in for a frame that never arrived: what is already shown moves `k` of the way toward `f`.
    pub fn glide(m: *Mirror, f: *const Frame, k: f32) void {
        for (m.ents, 0..) |e, s| {
            const pos = m.g.w.get(e, .pos) orelse continue;
            pos.prev = pos.p;
            pos.prev_face = pos.face;
            if (!f.seen[0].isSet(s) or f.gens[s] != m.gens[s]) continue;
            switch (f.bodies[s]) {
                .unit => |u| if (u.place.pos.vec().dist(pos.p) < 250) {
                    pos.p = pos.p.lerp(u.place.pos.vec(), k);
                },
                .proj => |p| pos.p = pos.p.lerp(p.pos.vec(), k),
                .zone => {},
            }
        }
    }

    fn make(m: *Mirror, b: *const Body) Entity {
        const g = m.g;
        switch (b.*) {
            .unit => |u| {
                if (u.meta.seat < seats) {
                    const e = g.seatHero(u.meta.seat);
                    const p = g.w.get(e, .pos).?;
                    p.p = u.place.pos.vec();
                    p.prev = p.p;
                    return e;
                }
                const at = u.place.pos.vec();
                const pos: comp.Position = .{ .p = at, .prev = at, .face = uang(u.place.face), .prev_face = uang(u.place.face) };
                switch (u.meta.kind) {
                    .tower, .core, .barracks => {
                        const core = u.meta.kind == .core;
                        const barracks = u.meta.kind == .barracks;
                        const st = if (core) data.core_stats else if (barracks) data.barracks_stats else data.towerStats(u.meta.tier);
                        const e = g.w.spawnWith(.{
                            .pos = pos,
                            .unit = comp.Unit{ .kind = u.meta.kind, .team = u.meta.team, .radius = if (core) game.map.core_radius else if (barracks) game.map.barracks_radius else game.map.tower_radius },
                            .health = comp.Health{ .hp = 1, .max = 1 },
                            .stats = st,
                            .tower = comp.Tower{ .lane = u.meta.lane, .tier = u.meta.tier },
                        });
                        if (core) g.cores[u.meta.team] = e else if (!barracks) g.w.set(e, .attack, .{ .proj_speed = data.tower_shot_speed });
                        return e;
                    },
                    // A hero without a seat cannot come from our server; show it as nothing much.
                    .hero => return g.w.spawnWith(.{ .pos = pos }),
                    else => {
                        const e = g.spawnMinion(u.meta.kind, u.meta.team, 0, at, u.meta.empowered);
                        g.w.get(e, .pos).?.* = pos;
                        return e;
                    },
                }
            },
            .proj => |p| return g.w.spawnWith(.{
                .pos = comp.Position{ .p = p.pos.vec(), .prev = p.pos.vec(), .face = uang(p.shot.dir) },
                .proj = comp.Projectile{ .src = .none, .team = p.shot.team, .speed = 0, .dmg = 0, .dtype = .physical, .flags = .{ .crit = p.shot.crit, .basic = p.shot.ability == null }, .color = @splat(0) },
            }),
            .zone => |z| return g.w.spawnWith(.{
                .pos = comp.Position{ .p = z.made.pos.vec(), .prev = z.made.pos.vec() },
                .zone = comp.Zone{ .src = .none, .team = z.made.team, .ability = ability(z.made.ability), .dmg = 0, .delay = 0, .total_delay = uq(z.made.total, 32), .ticks = 1 },
            }),
        }
    }

    fn update(m: *Mirror, e: Entity, b: *const Body) void {
        const w = m.g.w;
        const pos = w.get(e, .pos) orelse return;
        pos.prev = pos.p;
        pos.prev_face = pos.face;
        switch (b.*) {
            .proj => |p| {
                pos.p = p.pos.vec();
                const x = w.get(e, .proj) orelse return;
                x.src = m.entity(p.shot.src);
                x.target = m.entity(p.shot.target);
                x.ability = if (p.shot.ability) |a| ability(a) else null;
                x.dir = Vec2.fromAngle(uang(p.shot.dir));
                x.size = uq(p.shot.size, 1);
                x.color = if (x.ability) |a| a.color else if (w.get(x.src, .hero)) |h| data.hero(h.kind).color else @import("../style.zig").team[x.team];
            },
            .zone => |z| {
                const x = w.get(e, .zone) orelse return;
                x.src = m.entity(z.made.src);
                x.delay = uq(z.delay, 32);
            },
            .unit => |u| {
                const un = w.get(e, .unit) orelse return;
                const hp = w.get(e, .health).?;
                pos.p = u.place.pos.vec();
                pos.face = uang(u.place.face);
                // A respawn, blink or recall is a cut, not a slide.
                if (pos.p.dist(pos.prev) > 250) pos.prev = pos.p;
                un.alive = u.vital.alive;
                un.brush = 0;
                hp.hp = uq(u.vital.hp, 1);
                hp.max = @max(1, uq(u.vital.max, 1));
                hp.shield = uq(u.vital.shield, 1);
                if (w.get(e, .tower)) |t| {
                    t.vulnerable = u.vital.vulnerable;
                    t.target = m.entity(u.act.target);
                }
                if (w.get(e, .attack)) |a| {
                    a.cd = uq(u.act.cd, 128);
                    a.windup = uq(u.act.windup, 128);
                    a.anim = uq(u.act.anim, 31);
                    a.target = m.entity(u.act.target);
                }
                if (w.get(e, .buffs)) |bf| {
                    bf.* = .{};
                    inline for (comptime std.enums.values(Flag)) |fl| if (u.state.flags[@intFromEnum(fl)]) bf.add(.{ .kind = @field(comp.BuffKind, @tagName(fl)), .time = 1 });
                }
                if (w.get(e, .mover)) |mv| {
                    mv.dash_t = if (u.state.dash != null) 1 else 0;
                    if (u.state.dash) |d| {
                        mv.dash_slot = if (d.slot == 7) 255 else d.slot;
                        mv.dash_vel = Vec2.fromAngle(uang(d.dir));
                    }
                }
                if (w.get(e, .hero)) |h| {
                    h.mp = uq(u.vital.mp, 1);
                    h.recall = uq(u.state.recall, 32);
                    h.cast = if (u.state.cast) |c| .{ .slot = c.slot, .t = uq(c.t, 128), .at = c.at.vec() } else .{};
                    h.kit = .{ .cracks = uq(u.state.cracks, 1), .shell = uq(u.state.shell, 32) };
                    w.get(e, .stats).?.* = combat.heroStats(h, w.get(e, .buffs).?);
                }
                if (w.get(e, .stats)) |st| st.as_pct = uq(u.act.as_pct, 100);
            },
        }
    }
};
