//! What a match looks like on the wire: quantised records captured once per tick, shared by every seat, sent as
//! deltas between two captured frames. A client holds the same frames, so both ends run this file.
const std = @import("std");
const bits = @import("bits.zig");
const codec = @import("codec.zig");
const events = @import("events.zig");
const math = @import("math");
const game = @import("../sim/game.zig");
const combat = @import("../sim/combat.zig");
const kits = game.kits;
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

/// Movement during the last tick, in Pos steps; zero when it was a jump.
pub const Vel = struct {
    x: i11 = 0,
    y: i11 = 0,
    fn of(from: Vec2, to: Vec2) Vel {
        const a: Pos = .of(from);
        const b: Pos = .of(to);
        return .{
            .x = std.math.cast(i11, @as(i32, b.x) - a.x) orelse return .{},
            .y = std.math.cast(i11, @as(i32, b.y) - a.y) orelse return .{},
        };
    }
};

/// Timers travel as simulation ticks, so both ends can count them down.
const hz = 30;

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

pub const AbilityRef = struct { hero: data.HeroKind, slot: u2, alt: bool = false };
pub fn abilityRef(a: *const data.Ability) AbilityRef {
    for (std.enums.values(data.HeroKind)) |k| {
        const hd = data.hero(k);
        for (&hd.abilities, 0..) |*x, i| {
            if (x == a) return .{ .hero = k, .slot = @intCast(i), .alt = false };
        }
        if (hd.alt_abilities) |*alts| {
            for (alts, 0..) |*x, i| {
                if (x == a) return .{ .hero = k, .slot = @intCast(i), .alt = true };
            }
        }
    }
    unreachable;
}
pub fn ability(r: AbilityRef) *const data.Ability {
    const hd = data.hero(r.hero);
    if (r.alt) if (hd.alt_abilities) |*alts| return &alts[r.slot];
    return &hd.abilities[r.slot];
}

pub const Flag = enum { shield, stun, root, slow, burn, empower, regen, lunar, ember };
const flag_count = std.enums.values(Flag).len;

const Casting = struct { slot: u2, t: u8, at: Pos };
/// 隙's kit: 落灰 always, the drawn trunks and perch only while a run or vault is on.
const Ash = struct { stacks: u8 = 0, phase: kits.ash.Phase = .none, n: u3 = 0, seg: u2 = 0, t: u7 = 0, flying: bool = false, pts: [4]Pos = @splat(.{}), aim: Pos = .{}, normal: u9 = 0 };
const Aatrox = struct { passive_cd: u8 = 0, q_stage: u2 = 0, q_win: u6 = 0, tether_t: u5 = 0, tether_p: Pos = .{}, tether_dir: u9 = 0, ult_t: u8 = 0 };
const KitExt = union(enum) {
    riven: struct { stacks: u2 = 0, q_stage: u2 = 0, ult_t: u8 = 0, r2_used: bool = false },
    fiora: struct { vital_dst: NetId = .{}, vital_dir: u2 = 0, parry_t: u5 = 0, e_hits: u2 = 0, r_dst: NetId = .{}, r_mask: u4 = 0, zone_p: Pos = .{}, zone_t: u7 = 0 },
    irelia: struct { stacks: u3 = 0, w_t: u6 = 0, e1_t: u7 = 0, e1_p: Pos = .{}, cage_t: u7 = 0, cage_p: Pos = .{} },
    camille: struct { shield_cd: u8 = 0, q_stage: u2 = 0, q_ready: bool = false, e_wall_t: u5 = 0, r_target: NetId = .{}, r_center: Pos = .{}, r_arena_t: u7 = 0 },
    darius: struct { wrath_t: u7 = 0, w_ready: bool = false, r_win: u7 = 0 },
    mordekaiser: struct { stacks: u2 = 0, aura_t: u7 = 0, pool: u14 = 0, w_shield_t: u7 = 0, realm_t: u7 = 0, realm_dst: NetId = .{}, realm_center: Pos = .{} },
    volibear: struct { q_t: u7 = 0, w_mark_dst: NetId = .{}, w_mark_t: u8 = 0, e_t: u5 = 0, e_p: Pos = .{}, r_t: u8 = 0 },
    sett: struct { grit: u14 = 0, q_hits: u2 = 0, r_t: u5 = 0 },
};
pub const Unit = struct {
    meta: struct { kind: data.UnitKind = .hero, team: u2 = 0, seat: Seat = seats, lane: u2 = 0, tier: u2 = 0, empowered: bool = false } = .{},
    place: struct { pos: Pos = .{}, vel: Vel = .{}, face: u9 = 0 } = .{},
    vital: struct { hp: u14 = 0, max: u14 = 0, shield: u14 = 0, mp: u13 = 0, alive: bool = true, vulnerable: bool = false } = .{},
    act: struct { cd: u10 = 0, windup: u8 = 0, anim: u5 = 0, target: NetId = .{}, as_pct: u9 = 0 } = .{},
    state: struct { flags: [flag_count]bool = @splat(false), dash: ?struct { slot: u3, dir: u9 } = null, recall: u8 = 0, cast: ?Casting = null, cracks: u13 = 0, shell: u7 = 0, ash: ?Ash = null, aatrox: ?Aatrox = null, kit_ext: ?KitExt = null } = .{},
};
pub const Proj = struct {
    shot: struct { src: NetId = .{}, team: u2 = 0, target: NetId = .{}, ability: ?AbilityRef = null, crit: bool = false, dir: u9 = 0, size: u8 = 0 } = .{},
    pos: Pos = .{},
    vel: Vel = .{},
};
pub const Zone = struct {
    made: struct { src: NetId = .{}, team: u1 = 0, pos: Pos = .{}, ability: AbilityRef = .{ .hero = .warden, .slot = 0 }, total: u8 = 0 } = .{},
    delay: u8 = 0,
};
pub const Body = union(enum) { unit: Unit, proj: Proj, zone: Zone };

const Mask = game.surrender.Mask;
/// Scoreboard facts, the same for everybody.
pub const HeroPub = struct {
    kind: data.HeroKind = .warden,
    human: bool = false,
    absent: bool = false,
    level: u5 = 1,
    respawn: u12 = 0,
    items: [6]data.ItemId = @splat(.none),
    score: struct { kills: u8 = 0, deaths: u8 = 0, assists: u8 = 0, cs: u10 = 0, total_gold: u12 = 0 } = .{}, // gold in tens
};
/// Only its owner receives it.
pub const Own = struct {
    ms: u10 = 0,
    purse: struct { gold: u17 = 0, xp: u14 = 0 } = .{},
    ranks: struct { points: u5 = 0, rank: [4]u3 = @splat(0) } = .{},
    cds: struct { cd: [4]u14 = @splat(0), max: [4]u14 = @splat(1), blink: u13 = 0 } = .{},
    can_undo: bool = false,
    vote: struct { left: u11 = 0, cool: u12 = 0, yes: Mask = 0, no: Mask = 0, voters: Mask = 0 } = .{},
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
    /// Previous capture, to keep records on the course already announced.
    last: [max_slots]Body = undefined,
    last_gen: [max_slots]u8 = @splat(0),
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
            var b = t.body(g, e);
            if (t.last_gen[s] == t.gens[s]) settle(&b, &t.last[s]);
            t.last[s] = b;
            t.last_gen[s] = t.gens[s];
            f.bodies[s] = b;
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
            f.globals.heroes[i] = .{ .kind = h.kind, .human = meta.human[i], .absent = g.absent[i / game.team_size][i % game.team_size], .level = @intCast(h.level), .respawn = q(u12, hz, h.respawn), .items = h.items, .score = .{
                .kills = @truncate(h.kills),
                .deaths = @truncate(h.deaths),
                .assists = @truncate(h.assists),
                .cs = @truncate(h.cs),
                .total_gold = q(u12, 0.1, h.total_gold),
            } };
            var own: Own = .{ .ms = q(u10, 1, g.w.get(e, .stats).?.ms), .purse = .{ .gold = q(u17, 1, @floor(h.gold)), .xp = q(u14, 1, h.xp) }, .ranks = .{ .points = @intCast(h.points) }, .can_undo = h.undo_n > 0 };
            for (0..4) |k| {
                own.ranks.rank[k] = @intCast(h.rank[k]);
                own.cds.cd[k] = q(u14, hz, h.cd[k]);
                own.cds.max[k] = q(u14, hz, h.cd_max[k]);
            }
            own.cds.blink = q(u13, hz, h.blink_cd);
            const v = &g.surrender[i / game.team_size];
            own.vote = .{ .left = q(u11, hz, v.left), .cool = q(u12, hz, v.cool), .yes = v.yes, .no = v.no, .voters = v.voters };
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
        }, .pos = .of(pos.p), .vel = .of(pos.prev, pos.p) } };
        if (g.w.get(e, .zone)) |z| return .{ .zone = .{ .made = .{ .src = t.id(z.src), .team = @intCast(z.team), .pos = .of(pos.p), .ability = abilityRef(z.ability), .total = q(u8, hz, z.total_delay) }, .delay = q(u8, hz, z.delay) } };
        const u = g.w.get(e, .unit).?;
        const hp = g.w.get(e, .health).?;
        var out: Unit = .{};
        out.meta = .{ .kind = u.kind, .team = @intCast(u.team), .empowered = u.empowered };
        out.place = .{ .pos = .of(pos.p), .vel = .of(pos.prev, pos.p), .face = qang(pos.face) };
        out.vital = .{ .hp = qhp(hp.hp), .max = qhp(hp.max), .shield = q(u14, 1, hp.shield), .alive = u.alive };
        if (g.w.get(e, .tower)) |w| {
            out.meta.lane = @intCast(w.lane);
            out.meta.tier = @intCast(w.tier);
            out.vital.vulnerable = w.vulnerable;
            out.act.target = t.id(w.target);
        }
        if (g.w.get(e, .attack)) |a| {
            out.act.cd = q(u10, hz, a.cd);
            out.act.windup = q(u8, hz, a.windup);
            out.act.anim = q(u5, 15, a.anim);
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
            out.state.recall = q(u8, hz, h.recall);
            if (h.recall > 0) out.state.recall = @max(1, out.state.recall);
            if (h.cast.slot < 4) out.state.cast = .{ .slot = @intCast(h.cast.slot), .t = q(u8, hz, h.cast.t), .at = .of(h.cast.at) };
            out.state.cracks = q(u13, 1, h.kit.cracks);
            out.state.shell = if (h.kit.shell > 0) @max(1, q(u7, hz, h.kit.shell)) else 0;
            if (h.kind == .ash) {
                const k = &h.kit.ash;
                var o: Ash = .{ .stacks = k.stacks, .phase = k.phase, .n = @intCast(k.n), .seg = @intCast(@min(k.seg, 3)), .t = q(u7, hz, @max(k.t, 0)), .flying = k.t < 0, .aim = .of(k.aim), .normal = qang(k.normal.angle()) };
                for (&o.pts, k.pts) |*d, s| d.* = .of(s);
                out.state.ash = o;
            }
            if (h.kind == .aatrox) {
                const pk = &h.kit.aatrox;
                out.state.aatrox = .{
                    .passive_cd = q(u8, 4, pk.passive_cd),
                    .q_stage = @intCast(@min(pk.q_stage, 2)),
                    .q_win = q(u6, 8, pk.q_win),
                    .tether_t = q(u5, 16, pk.tether_t),
                    .tether_p = .of(pk.tether_p),
                    .tether_dir = qang(pk.tether_dir),
                    .ult_t = q(u8, 16, pk.ult_t),
                };
            }
            out.state.kit_ext = switch (h.kind) {
                .riven => .{ .riven = .{ .stacks = @intCast(@min(h.kit.riven.passive_stacks, 3)), .q_stage = @intCast(@min(h.kit.riven.q_stage, 2)), .ult_t = q(u8, 16, h.kit.riven.ult_t), .r2_used = h.kit.riven.r2_used } },
                .fiora => .{ .fiora = .{ .vital_dst = t.id(h.kit.fiora.vital_dst), .vital_dir = @intCast(h.kit.fiora.vital_dir & 3), .parry_t = q(u5, 16, h.kit.fiora.parry_t), .e_hits = @intCast(@min(h.kit.fiora.e_hits, 2)), .r_dst = t.id(h.kit.fiora.r_dst), .r_mask = @intCast(h.kit.fiora.r_mask & 15), .zone_p = .of(h.kit.fiora.zone_p), .zone_t = q(u7, 16, h.kit.fiora.zone_t) } },
                .irelia => .{ .irelia = .{ .stacks = @intCast(@min(h.kit.irelia.stacks, 4)), .w_t = q(u6, 16, h.kit.irelia.w_t), .e1_t = q(u7, 16, h.kit.irelia.e1_t), .e1_p = .of(h.kit.irelia.e1_p), .cage_t = q(u7, 16, h.kit.irelia.cage_t), .cage_p = .of(h.kit.irelia.cage_p) } },
                .camille => .{ .camille = .{ .shield_cd = q(u8, 4, h.kit.camille.shield_cd), .q_stage = @intCast(@min(h.kit.camille.q_stage, 2)), .q_ready = h.kit.camille.q_ready, .e_wall_t = q(u5, 16, h.kit.camille.e_wall_t), .r_target = t.id(h.kit.camille.r_target), .r_center = .of(h.kit.camille.r_center), .r_arena_t = q(u7, 16, h.kit.camille.r_arena_t) } },
                .darius => .{ .darius = .{ .wrath_t = q(u7, 16, h.kit.darius.wrath_t), .w_ready = h.kit.darius.w_ready, .r_win = q(u7, 16, h.kit.darius.r_win) } },
                .mordekaiser => .{ .mordekaiser = .{ .stacks = @intCast(@min(h.kit.mordekaiser.stacks, 3)), .aura_t = q(u7, 16, h.kit.mordekaiser.aura_t), .pool = q(u14, 1, h.kit.mordekaiser.pool), .w_shield_t = q(u7, 16, h.kit.mordekaiser.w_shield_t), .realm_t = q(u7, 16, h.kit.mordekaiser.realm_t), .realm_dst = t.id(h.kit.mordekaiser.realm_dst), .realm_center = .of(h.kit.mordekaiser.realm_center) } },
                .volibear => .{ .volibear = .{ .q_t = q(u7, 16, h.kit.volibear.q_t), .w_mark_dst = t.id(h.kit.volibear.w_mark_dst), .w_mark_t = q(u8, 16, h.kit.volibear.w_mark_t), .e_t = q(u5, 16, h.kit.volibear.e_t), .e_p = .of(h.kit.volibear.e_p), .r_t = q(u8, 16, h.kit.volibear.r_t) } },
                .sett => .{ .sett = .{ .grit = q(u14, 1, h.kit.sett.grit), .q_hits = @intCast(@min(h.kit.sett.q_hits, 2)), .r_t = q(u5, 16, h.kit.sett.r_t) } },
                else => null,
            };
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

/// What both ends expect `n` ticks later if nothing special happens: things keep moving, timers run down.
/// Anything that follows the expectation costs no bytes.
fn ahead(v: anytype, n: u32) @TypeOf(v) {
    var o = v;
    const k: u6 = @intCast(@min(n, ring));
    switch (@TypeOf(v)) {
        Globals => {
            if (n > 0) o.clock +|= k;
            for (&o.heroes) |*h| h.respawn -|= k;
        },
        Own => {
            for (&o.cds.cd) |*c| c.* -|= k;
            o.cds.blink -|= k;
            o.vote.left -|= k;
            o.vote.cool -|= k;
        },
        Body => switch (o) {
            .unit => |*u| {
                u.place.pos = move(u.place.pos, u.place.vel, k);
                u.act.cd -|= k;
                u.act.windup -|= k;
                u.act.anim = @intCast(@as(u8, u.act.anim) -| @as(u8, k) * 2); // a swing settles in 7.5 ticks
                if (u.state.cast) |*c| c.t -|= k;
                if (u.state.recall > 0) u.state.recall +|= k;
                u.state.shell -|= k;
            },
            .proj => |*p| p.pos = move(p.pos, p.vel, k),
            .zone => |*z| z.delay -|= @intCast(k),
        },
        else => @compileError("no forecast"),
    }
    return o;
}
/// A record that is within a hair of where everyone already expects it stays exactly there: half a unit and a
/// hundredth of a turn are invisible, and cost nothing on the wire.
fn settle(b: *Body, last: *const Body) void {
    if (std.meta.activeTag(b.*) != std.meta.activeTag(last.*)) return;
    switch (b.*) {
        .unit => |*u| {
            const was = last.unit.place;
            course(&u.place.pos, &u.place.vel, was.pos, was.vel);
            const turn: i10 = @bitCast(@as(u10, u.place.face) -% @as(u10, was.face));
            const t9: i9 = @truncate(turn);
            if (@abs(t9) <= 4) u.place.face = was.face;
        },
        .proj => |*p| course(&p.pos, &p.vel, last.proj.pos, last.proj.vel),
        .zone => {},
    }
}
fn course(pos: *Pos, vel: *Vel, was: Pos, was_vel: Vel) void {
    const stopped = vel.x == 0 and vel.y == 0;
    const near = @abs(@as(i32, vel.x) - was_vel.x) <= 3 and @abs(@as(i32, vel.y) - was_vel.y) <= 3;
    // Standing still must be exact, or it would creep.
    if (near and (!stopped or (was_vel.x == 0 and was_vel.y == 0))) vel.* = was_vel;
    const want = move(was, vel.*, 1);
    if (@abs(@as(i32, pos.x) - want.x) <= 4 and @abs(@as(i32, pos.y) - want.y) <= 4) pos.* = want;
}
fn move(p: Pos, v: Vel, n: u6) Pos {
    const top = std.math.maxInt(u17);
    return .{
        .x = @intCast(std.math.clamp(@as(i32, p.x) + @as(i32, v.x) * n, 0, top)),
        .y = @intCast(std.math.clamp(@as(i32, p.y) + @as(i32, v.y) * n, 0, top)),
    };
}

/// One bit per unchanged field, recursively. Positions move as short offsets when they can.
pub noinline fn diff(w: *bits.Writer, base: anytype, cur: @TypeOf(base)) bits.Error!void {
    const T = @TypeOf(base);
    const same = std.meta.eql(base, cur);
    try w.int(u1, @intFromBool(!same));
    if (same) return;
    if (T == Pos) {
        const dx = @as(i32, cur.x) - base.x;
        const dy = @as(i32, cur.y) - base.y;
        const tiny = @abs(dx) < 8 and @abs(dy) < 8;
        try w.int(u1, @intFromBool(tiny));
        if (tiny) {
            try w.int(u4, @bitCast(@as(i4, @intCast(dx))));
            return w.int(u4, @bitCast(@as(i4, @intCast(dy))));
        }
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
        var x: i32 = base.x;
        var y: i32 = base.y;
        if (try r.int(u1) == 1) {
            x += @as(i4, @bitCast(try r.int(u4)));
            y += @as(i4, @bitCast(try r.int(u4)));
        } else {
            if (try r.int(u1) == 0) return codec.decode(r, Pos);
            x += @as(i10, @bitCast(try r.int(u10)));
            y += @as(i10, @bitCast(try r.int(u10)));
        }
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
    const n = if (base.tick == 0) 0 else cur.tick - base.tick;
    try diff(w, ahead(base.globals, n), cur.globals);
    try diff(w, ahead(base.own[seat], n), cur.own[seat]);
    const old = &base.seen[team];
    const now = &cur.seen[team];
    for (0..max_slots) |s| {
        const had = old.isSet(s);
        const has = now.isSet(s);
        if (!had and !has) continue;
        const same = had and has and base.gens[s] == cur.gens[s];
        const op: Op = if (!has) .remove else if (same and std.meta.activeTag(base.bodies[s]) == std.meta.activeTag(cur.bodies[s])) .update else .create;
        const from = if (op == .update) ahead(base.bodies[s], n) else undefined;
        if (op == .update and std.meta.eql(from, cur.bodies[s])) continue;
        try w.int(u1, 1);
        try w.int(u8, @intCast(s));
        try codec.encode(w, op);
        switch (op) {
            .remove => {},
            .update => switch (cur.bodies[s]) {
                inline else => |b, tag| try diff(w, @field(from, @tagName(tag)), b),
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

/// Client side of `write`. `out` must not alias `base`; `out.tick` is not touched.
pub noinline fn read(r: *bits.Reader, base: *const Frame, out: *Frame, seat: Seat, tick: u32) bits.Error!void {
    const n = if (base.tick == 0) 0 else tick - base.tick;
    out.globals = try patch(r, ahead(base.globals, n));
    out.own = base.own;
    out.own[seat] = try patch(r, ahead(base.own[seat], n));
    out.gens = base.gens;
    out.seen = base.seen;
    var it = base.seen[0].iterator(.{});
    while (it.next()) |s| out.bodies[s] = ahead(base.bodies[s], n);
    while (try r.int(u1) == 1) {
        const s = try r.int(u8);
        switch (try codec.decode(r, Op)) {
            .remove => out.seen[0].unset(s),
            .update => {
                if (!base.seen[0].isSet(s)) return error.BadValue;
                switch (out.bodies[s]) {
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
            g.absent[i / game.team_size][i % game.team_size] = p.absent;
            if (p.absent) w.get(e, .unit).?.alive = false;
            h.level = p.level;
            h.respawn = uq(p.respawn, hz);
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
            g.surrender[m.side] = .{ .left = uq(own.vote.left, hz), .cool = uq(own.vote.cool, hz), .yes = own.vote.yes, .no = own.vote.no, .voters = own.vote.voters };
            h.gold = uq(own.purse.gold, 1);
            h.xp = uq(own.purse.xp, 1);
            h.points = own.ranks.points;
            h.undo_n = if (own.can_undo) 1 else 0;
            h.blink_cd = uq(own.cds.blink, hz);
            for (0..4) |k| {
                h.rank[k] = own.ranks.rank[k];
                h.cd[k] = uq(own.cds.cd[k], hz);
                h.cd_max[k] = @max(0.01, uq(own.cds.max[k], hz));
            }
        }
        for (0..max_slots) |s| {
            const live = f.seen[0].isSet(s);
            if (!m.ents[s].isNone() and (!live or m.gens[s] != f.gens[s])) {
                // Heroes are permanent; everything else leaves with its body.
                if (w.get(m.ents[s], .unit)) |u| if (u.kind == .tower) g.nav.circle(w.get(m.ents[s], .pos).?.p, game.map.tower_radius, false);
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
                const team: u8 = u.meta.team & 1; // a damaged frame may say 3
                switch (u.meta.kind) {
                    .tower, .core, .barracks => {
                        const core = u.meta.kind == .core;
                        const barracks = u.meta.kind == .barracks;
                        const st = if (core) data.core_stats else if (barracks) data.barracks_stats else data.towerStats(u.meta.tier);
                        const e = g.w.spawnWith(.{
                            .pos = pos,
                            .unit = comp.Unit{ .kind = u.meta.kind, .team = team, .radius = if (core) game.map.core_radius else if (barracks) game.map.barracks_radius else game.map.tower_radius },
                            .health = comp.Health{ .hp = 1, .max = 1 },
                            .stats = st,
                            .tower = comp.Tower{ .lane = u.meta.lane, .tier = u.meta.tier },
                        });
                        if (core) g.cores[team] = e else if (!barracks) g.w.set(e, .attack, .{ .proj_speed = data.tower_shot_speed });
                        return e;
                    },
                    // A hero without a seat cannot come from our server; show it as nothing much.
                    .hero => return g.w.spawnWith(.{ .pos = pos }),
                    .summon => return g.w.spawnWith(.{ .pos = pos, .unit = comp.Unit{ .kind = .summon, .team = team, .radius = 32 }, .health = comp.Health{ .hp = 1, .max = 1 } }),
                    .blue_buff, .wolf_big, .wolf, .turtle, .red_buff, .hen_big, .hen, .bug_big, .bug, .dragon, .baron => return g.spawnMonster(u.meta.kind, at, pos.face, 0),
                    else => {
                        const e = g.spawnMinion(u.meta.kind, team, 0, at, u.meta.empowered);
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
                .zone = comp.Zone{ .src = .none, .team = z.made.team, .ability = ability(z.made.ability), .dmg = 0, .delay = 0, .total_delay = uq(z.made.total, hz), .ticks = 1 },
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
                x.color = if (x.ability) |a| a.color else if (w.get(x.src, .hero)) |h| data.hero(h.kind).color else if (x.team > 1) @import("../style.zig").moon else @import("../style.zig").team[x.team];
            },
            .zone => |z| {
                const x = w.get(e, .zone) orelse return;
                x.src = m.entity(z.made.src);
                x.delay = uq(z.delay, hz);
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
                    a.cd = uq(u.act.cd, hz);
                    a.windup = uq(u.act.windup, hz);
                    a.anim = uq(u.act.anim, 15);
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
                    h.recall = uq(u.state.recall, hz);
                    h.cast = if (u.state.cast) |c| .{ .slot = c.slot, .t = uq(c.t, hz), .at = c.at.vec() } else .{};
                    h.kit = .{ .cracks = uq(u.state.cracks, 1), .shell = uq(u.state.shell, hz) };
                    if (u.state.ash) |a| {
                        h.kit.ash = .{ .stacks = a.stacks, .phase = a.phase, .n = a.n, .seg = a.seg, .t = if (a.flying) -1 else uq(a.t, hz), .aim = a.aim.vec(), .normal = Vec2.fromAngle(uang(a.normal)) };
                        for (&h.kit.ash.pts, a.pts) |*d, s| d.* = s.vec();
                    }
                    if (u.state.aatrox) |py| {
                        h.kit.aatrox.passive_cd = uq(py.passive_cd, 4);
                        h.kit.aatrox.q_stage = py.q_stage;
                        h.kit.aatrox.q_win = uq(py.q_win, 8);
                        h.kit.aatrox.tether_t = uq(py.tether_t, 16);
                        h.kit.aatrox.tether_p = py.tether_p.vec();
                        h.kit.aatrox.tether_dir = uang(py.tether_dir);
                        h.kit.aatrox.ult_t = uq(py.ult_t, 16);
                        h.kit.aatrox.ult_ms_t = h.kit.aatrox.ult_t;
                    }
                    if (u.state.kit_ext) |kx| switch (kx) {
                        .riven => |x| {
                            h.kit.riven.passive_stacks = x.stacks;
                            h.kit.riven.q_stage = x.q_stage;
                            h.kit.riven.ult_t = uq(x.ult_t, 16);
                            h.kit.riven.r2_used = x.r2_used;
                        },
                        .fiora => |x| {
                            h.kit.fiora.vital_dst = m.entity(x.vital_dst);
                            h.kit.fiora.vital_dir = x.vital_dir;
                            h.kit.fiora.parry_t = uq(x.parry_t, 16);
                            h.kit.fiora.e_hits = x.e_hits;
                            h.kit.fiora.r_dst = m.entity(x.r_dst);
                            h.kit.fiora.r_mask = x.r_mask;
                            h.kit.fiora.zone_p = x.zone_p.vec();
                            h.kit.fiora.zone_t = uq(x.zone_t, 16);
                        },
                        .irelia => |x| {
                            h.kit.irelia.stacks = x.stacks;
                            h.kit.irelia.w_t = uq(x.w_t, 16);
                            h.kit.irelia.e1_t = uq(x.e1_t, 16);
                            h.kit.irelia.e1_p = x.e1_p.vec();
                            h.kit.irelia.cage_t = uq(x.cage_t, 16);
                            h.kit.irelia.cage_p = x.cage_p.vec();
                        },
                        .camille => |x| {
                            h.kit.camille.shield_cd = uq(x.shield_cd, 4);
                            h.kit.camille.q_stage = x.q_stage;
                            h.kit.camille.q_ready = x.q_ready;
                            h.kit.camille.e_wall_t = uq(x.e_wall_t, 16);
                            h.kit.camille.r_target = m.entity(x.r_target);
                            h.kit.camille.r_center = x.r_center.vec();
                            h.kit.camille.r_arena_t = uq(x.r_arena_t, 16);
                        },
                        .darius => |x| {
                            h.kit.darius.wrath_t = uq(x.wrath_t, 16);
                            h.kit.darius.w_ready = x.w_ready;
                            h.kit.darius.r_win = uq(x.r_win, 16);
                        },
                        .mordekaiser => |x| {
                            h.kit.mordekaiser.stacks = x.stacks;
                            h.kit.mordekaiser.aura_t = uq(x.aura_t, 16);
                            h.kit.mordekaiser.pool = uq(x.pool, 1);
                            h.kit.mordekaiser.w_shield_t = uq(x.w_shield_t, 16);
                            h.kit.mordekaiser.realm_t = uq(x.realm_t, 16);
                            h.kit.mordekaiser.realm_dst = m.entity(x.realm_dst);
                            h.kit.mordekaiser.realm_center = x.realm_center.vec();
                        },
                        .volibear => |x| {
                            h.kit.volibear.q_t = uq(x.q_t, 16);
                            h.kit.volibear.w_mark_dst = m.entity(x.w_mark_dst);
                            h.kit.volibear.w_mark_t = uq(x.w_mark_t, 16);
                            h.kit.volibear.e_t = uq(x.e_t, 16);
                            h.kit.volibear.e_p = x.e_p.vec();
                            h.kit.volibear.r_t = uq(x.r_t, 16);
                        },
                        .sett => |x| {
                            h.kit.sett.grit = uq(x.grit, 1);
                            h.kit.sett.q_hits = x.q_hits;
                            h.kit.sett.r_t = uq(x.r_t, 16);
                        },
                    };
                    w.get(e, .stats).?.* = combat.heroStats(h, w.get(e, .buffs).?);
                }
                if (w.get(e, .stats)) |st| st.as_pct = uq(u.act.as_pct, 100);
            },
        }
    }
};
