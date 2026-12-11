const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const kits = @import("kits.zig");
const items = @import("items.zig");

const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;

pub const RecastWindow = struct {
    stage: u8 = 0,
    max_stages: u8 = 1,
    timer: f32 = 0,
    full_cd: f32 = 0,
    elapsed: f32 = 0,

    pub fn arm(w: *RecastWindow, full_cd: f32, win_dur: f32, max_stages: u8) void {
        if (max_stages <= 1 or win_dur <= 0) return w.reset();
        w.* = .{ .stage = 1, .max_stages = max_stages, .timer = win_dur, .full_cd = full_cd, .elapsed = 0 };
    }

    pub fn advance(w: *RecastWindow, win_dur: f32) u8 {
        if (!w.active()) return 0;
        const fired = w.stage;
        w.stage += 1;
        if (w.stage >= w.max_stages) w.reset() else w.timer = win_dur;
        return fired;
    }

    pub fn tick(w: *RecastWindow, step: f32) ?f32 {
        if (!w.active()) return null;
        w.timer -= step;
        w.elapsed += step;
        if (w.timer > 0) return null;
        const cd = w.full_cd;
        w.reset();
        return cd;
    }

    pub fn active(w: *const RecastWindow) bool { return w.timer > 0 and w.stage > 0; }
    pub fn reset(w: *RecastWindow) void { w.* = .{}; }
};

pub const StackCounter = struct {
    count: u8 = 0,
    timer: f32 = 0,

    pub fn add(c: *StackCounter, cap: u8, dur: f32) u8 {
        if (cap == 0) { c.* = .{}; return 0; }
        c.count = @min(cap, c.count +| 1);
        c.timer = dur;
        return c.count;
    }

    pub fn consume(c: *StackCounter, n: u8) u8 {
        const taken = @min(c.count, n);
        c.count -= taken;
        if (c.count == 0) c.timer = 0;
        return taken;
    }

    pub fn tick(c: *StackCounter, step: f32) void {
        if (c.timer <= 0) return;
        c.timer -= step;
        if (c.timer <= 0) c.* = .{};
    }
};

pub const ChargeBank = struct {
    charges: u8 = 0,
    max: u8 = 1,
    timer: f32 = 0,
    recharge: f32 = 1,

    pub fn init(max: u8, recharge: f32) ChargeBank { return .{ .charges = max, .max = max, .timer = 0, .recharge = recharge }; }

    pub fn spend(b: *ChargeBank) bool {
        if (b.charges == 0) return false;
        b.charges -= 1;
        if (b.timer <= 0 and b.charges < b.max) b.timer = b.recharge;
        return true;
    }

    pub fn tick(b: *ChargeBank, step: f32) void {
        if (b.charges >= b.max or b.recharge <= 0) {
            if (b.recharge <= 0) b.charges = b.max;
            b.timer = 0;
            return;
        }
        if (b.timer <= 0) b.timer = b.recharge;
        b.timer -= step;
        while (b.timer <= 0 and b.charges < b.max) {
            b.charges += 1;
            b.timer = if (b.charges < b.max) b.timer + b.recharge else 0;
        }
    }
};

pub const TargetFilter = struct {
    heroes_only: bool = false,
    include_structures: bool = false,
    exclude: Entity = .none,
};

pub const TargetList = struct {
    items: [32]Entity = @splat(.none),
    len: u8 = 0,

    pub fn slice(self: *const TargetList) []const Entity { return self.items[0..self.len]; }

    fn append(self: *TargetList, e: Entity) void {
        if (self.len < self.items.len) { self.items[self.len] = e; self.len += 1; }
    }
};

fn validTarget(g: *Game, src: Entity, dst: Entity, u: *const comp.Unit, team: u8, filter: TargetFilter) bool {
    if (!g.targetable(dst, team) or dst.eql(filter.exclude)) return false;
    if (filter.heroes_only and u.kind != .hero) return false;
    if (!filter.include_structures and u.kind.structure()) return false;
    return !kits.realmIsolated(g, src, dst);
}

fn queryWith(g: *Game, src: Entity, team: u8, filter: TargetFilter, ctx: anytype, comptime pred: fn (@TypeOf(ctx), Vec2, f32) bool) TargetList {
    var out: TargetList = .{};
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (validTarget(g, src, r.e, u, team, filter) and pred(ctx, r.get(.pos).p, u.radius)) out.append(r.e);
    }
    return out;
}

pub fn queryCircle(g: *Game, src: Entity, team: u8, center: Vec2, radius: f32, filter: TargetFilter) TargetList {
    return queryRing(g, src, team, center, 0, radius, filter);
}

pub fn queryCone(g: *Game, src: Entity, team: u8, origin: Vec2, dir_angle: f32, range: f32, half_angle: f32, filter: TargetFilter) TargetList {
    const Ctx = struct { origin: Vec2, dir_angle: f32, range: f32, half_angle: f32 };
    return queryWith(g, src, team, filter, Ctx{ .origin = origin, .dir_angle = dir_angle, .range = range, .half_angle = half_angle }, struct {
        fn hit(c: Ctx, p: Vec2, rad: f32) bool {
            const d = p.sub(c.origin);
            const len = d.len();
            if (len > c.range + rad) return false;
            return len <= @max(80.0, rad) or @abs(math.lerpAngle(0, d.angle() - c.dir_angle, 1)) <= c.half_angle;
        }
    }.hit);
}

pub fn queryRect(g: *Game, src: Entity, team: u8, origin: Vec2, dir_angle: f32, length: f32, half_width: f32, filter: TargetFilter) TargetList {
    const dir = Vec2.fromAngle(dir_angle);
    const Ctx = struct { origin: Vec2, dir: Vec2, perp: Vec2, length: f32, half_width: f32 };
    return queryWith(g, src, team, filter, Ctx{ .origin = origin, .dir = dir, .perp = Vec2.init(-dir.y, dir.x), .length = length, .half_width = half_width }, struct {
        fn hit(c: Ctx, p: Vec2, rad: f32) bool {
            const rel = p.sub(c.origin);
            const along = rel.dot(c.dir);
            return along >= -rad and along <= c.length + rad and @abs(rel.dot(c.perp)) <= c.half_width + rad;
        }
    }.hit);
}

pub fn queryRing(g: *Game, src: Entity, team: u8, center: Vec2, inner_r: f32, outer_r: f32, filter: TargetFilter) TargetList {
    const Ctx = struct { center: Vec2, inner_r: f32, outer_r: f32 };
    return queryWith(g, src, team, filter, Ctx{ .center = center, .inner_r = inner_r, .outer_r = outer_r }, struct {
        fn hit(c: Ctx, p: Vec2, rad: f32) bool {
            const d = p.dist(c.center);
            return d + rad >= c.inner_r and d <= c.outer_r + rad;
        }
    }.hit);
}

pub fn nearestTarget(g: *Game, src: Entity, team: u8, center: Vec2, range: f32, filter: TargetFilter) Entity {
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!validTarget(g, src, r.e, u, team, filter)) continue;
        const d = r.get(.pos).p.dist(center) - u.radius;
        if (d <= range and d < best_dist) { best_dist = d; best = r.e; }
    }
    return best;
}

pub fn levelLerp(level: u8, min_v: f32, max_v: f32) f32 {
    const lv = std.math.clamp(level, 1, data.max_level);
    const t = @as(f32, @floatFromInt(lv - 1)) / @as(f32, data.max_level - 1);
    return min_v + (max_v - min_v) * t;
}

pub fn healUnit(g: *Game, src: Entity, dst: Entity, raw_amount: f32) f32 {
    if (raw_amount <= 0 or g.aliveUnit(dst) == null) return 0;
    const hp = g.w.get(dst, .health) orelse return 0;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| kits.healAmp(dh) * items.healAmp(dh, g.w.get(dst, .buffs)) else 1.0;
    const before = hp.hp;
    hp.hp = @min(hp.max, hp.hp + raw_amount * amp);
    const healed = @max(0.0, hp.hp - before);
    if (healed > 0) {
        if (g.w.get(src, .hero)) |sh| sh.healing_done += healed;
        if (g.w.get(dst, .pos)) |pos| g.emit(.{ .heal = .{ .p = pos.p, .amount = healed } });
    }
    return healed;
}

pub fn shieldUnit(g: *Game, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) { total += x.value; };
        hp.shield = total;
    }
}

pub const WallMode = enum { cross_if_landable, stop_at_wall, free };

pub const DashOpts = struct {
    cursor: Vec2,
    range: f32,
    speed: f32,
    slot: u8 = 255,
    min_dist: f32 = 0,
    wall_mode: WallMode = .cross_if_landable,
    arc_h: f32 = 0,
    hide_body: bool = false,
    surf_y: f32 = 0,
};

pub fn dashUnit(g: *Game, e: Entity, opts: DashOpts) bool {
    if (opts.speed <= 0 or opts.range <= 0 or g.aliveUnit(e) == null) return false;
    if (g.w.get(e, .buffs)) |b| if (blocksDash(b)) return false;
    const pos = g.w.get(e, .pos) orelse return false;
    const m = g.w.get(e, .mover) orelse return false;

    const from = pos.p;
    const delta = opts.cursor.sub(from);
    const raw_len = delta.len();
    const dir = if (raw_len < 1e-5) Vec2.fromAngle(pos.face) else delta.mul(1.0 / raw_len);
    const target_dist = @min(opts.range, @max(opts.min_dist, raw_len));

    var dist: f32 = target_dist;
    switch (opts.wall_mode) {
        .free => {},
        .cross_if_landable => {
            while (dist > 25.0 and !g.nav.walkable(from.add(dir.mul(dist)))) dist -= 25.0;
            if (!g.nav.walkable(from.add(dir.mul(dist)))) return false;
        },
        .stop_at_wall => {
            dist = 0;
            while (dist < target_dist) {
                const next = @min(target_dist, dist + 20.0);
                if (!g.nav.walkable(from.add(dir.mul(next)))) break;
                dist = next;
            }
        },
    }

    const to = kits.clampPos(g, e, from.add(dir.mul(dist)));
    if (to.dist(from) < 1.0) return false;
    movement.dashTo(m, from, to, opts.speed, opts.slot);
    m.dash_arc_h = opts.arc_h;
    m.dash_hide_body = opts.hide_body;
    m.dash_surf_y = opts.surf_y;
    if (!(if (g.w.get(e, .hero)) |h| h.cast.slot < 4 else false)) pos.face = to.sub(from).angle();
    return true;
}

pub fn displaceUnit(g: *Game, dst: Entity, origin: Vec2, amount: f32) void {
    if (amount == 0) return;
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure()) return;
    if (g.w.get(dst, .buffs)) |b| if (b.has(.unstoppable) or b.has(.stasis)) return;
    const m = g.w.get(dst, .mover) orelse return;
    if (m.dash_t > 0) return;
    const pos = g.w.get(dst, .pos) orelse return;

    const p = pos.p;
    const d = p.sub(origin);
    const l = d.len();
    const dir = if (l < 5.0) Vec2.init(1, 0) else d.mul(1.0 / l);
    var step = if (amount < 0) -@min(-amount, @max(0.0, l - 60.0)) else amount;
    while (@abs(step) > 30.0 and !g.nav.walkable(p.add(dir.mul(step)))) step *= 0.75;
    if (@abs(step) > 30.0) movement.dashTo(m, p, kits.clampPos(g, dst, p.add(dir.mul(step))), 1500, 254);
}

pub fn applyCc(g: *Game, src: Entity, dst: Entity, cc: data.Cc, dur: f32, amt: f32) bool {
    if (cc == .none or dur <= 0) return false;
    const u = g.aliveUnit(dst) orelse return false;
    if (u.kind.structure()) return false;
    const b = g.w.get(dst, .buffs) orelse return false;
    if (b.has(.unstoppable) or b.has(.stasis)) return false;
    if (b.has(.spell_shield)) { b.remove(.spell_shield); return false; }
    if (kits.onIncomingCc(g, dst, cc)) return false;

    const ignores_ten = cc == .knockup or cc == .suppress or cc == .stasis;
    const ten: f32 = if (!ignores_ten) (if (g.w.get(dst, .hero)) |dh| items.tenacity(dh) else 0) else 0;
    const final_dur = dur * (1.0 - ten);
    if (final_dur <= 0) return false;

    const kind: comp.BuffKind = switch (cc) {
        .none => return false,
        .slow => .slow, .root => .root, .grounded => .grounded, .silence => .silence, .disarm => .disarm,
        .blind => .blind, .stun => .stun, .knockup => .knockup, .fear => .fear, .charm => .charm,
        .taunt => .taunt, .suppress => .suppress, .stasis => .stasis, .polymorph => .polymorph,
    };
    b.add(.{ .kind = kind, .value = amt, .time = final_dur, .dur = if (cc == .knockup) final_dur else 0, .src = src });
    return true;
}

fn hasAny(b: *const comp.Buffs, comptime kinds: []const comp.BuffKind) bool {
    inline for (kinds) |k| if (b.has(k)) return true;
    return false;
}

pub fn blocksMove(b: *const comp.Buffs) bool { return hasAny(b, &.{ .stun, .root, .knockup, .fear, .charm, .taunt, .suppress, .stasis }); }
pub fn blocksCast(b: *const comp.Buffs) bool { return hasAny(b, &.{ .stun, .silence, .knockup, .fear, .charm, .taunt, .suppress, .stasis, .polymorph }); }
pub fn blocksAttack(b: *const comp.Buffs) bool { return hasAny(b, &.{ .stun, .disarm, .knockup, .fear, .charm, .suppress, .stasis, .polymorph }); }
pub fn blocksDash(b: *const comp.Buffs) bool { return hasAny(b, &.{ .stun, .root, .grounded, .knockup, .fear, .charm, .taunt, .suppress, .stasis }); }

pub fn isHardCc(cc: data.Cc) bool {
    return switch (cc) {
        .root, .stun, .knockup, .fear, .charm, .taunt, .suppress, .stasis, .polymorph => true,
        .none, .slow, .grounded, .silence, .disarm, .blind => false,
    };
}

pub fn isDisplacementCc(cc: data.Cc) bool { return cc == .knockup; }

pub const CcKind = enum(u8) {
    stasis,
    suppress,
    knockup,
    knockback,
    stun,
    charm,
    fear,
    taunt,
    polymorph,
    root,
    grounded,
    silence,
    disarm,
    blind,
    nearsight,
    slow,

    pub fn buffKind(k: CcKind) ?comp.BuffKind {
        return switch (k) {
            .stasis => .stasis,
            .suppress => .suppress,
            .knockup => .knockup,
            .knockback => null,
            .stun => .stun,
            .charm => .charm,
            .fear => .fear,
            .taunt => .taunt,
            .polymorph => .polymorph,
            .root => .root,
            .grounded => .grounded,
            .silence => .silence,
            .disarm => .disarm,
            .blind => .blind,
            .nearsight => .nearsight,
            .slow => .slow,
        };
    }

    pub fn fromBuff(k: comp.BuffKind) ?CcKind {
        return switch (k) {
            .stasis => .stasis,
            .suppress => .suppress,
            .knockup => .knockup,
            .stun => .stun,
            .charm => .charm,
            .fear => .fear,
            .taunt => .taunt,
            .polymorph => .polymorph,
            .root => .root,
            .grounded => .grounded,
            .silence => .silence,
            .disarm => .disarm,
            .blind => .blind,
            .nearsight => .nearsight,
            .slow => .slow,
            else => null,
        };
    }

    pub fn priority(k: CcKind) u8 {
        return switch (k) {
            .stasis => 10,
            .suppress => 9,
            .knockup, .knockback => 8,
            .stun => 7,
            .charm, .fear, .taunt => 6,
            .polymorph => 5,
            .root => 4,
            .silence, .grounded => 3,
            .disarm, .blind => 2,
            .nearsight => 1,
            .slow => 0,
        };
    }

    pub fn blocksMove(k: CcKind) bool {
        return switch (k) {
            .stasis, .suppress, .knockup, .knockback, .stun, .charm, .fear, .taunt, .root => true,
            .polymorph, .grounded, .silence, .disarm, .blind, .nearsight, .slow => false,
        };
    }
};

pub const ActiveCc = struct {
    kind: CcKind,
    time: f32,
    dur: f32,
};

fn betterCc(cand: ActiveCc, cur: ?ActiveCc) bool {
    const prev = cur orelse return true;
    const cp = cand.kind.priority();
    const pp = prev.kind.priority();
    if (cp != pp) return cp > pp;
    if (@abs(cand.time - prev.time) > 1e-4) return cand.time > prev.time;
    return @intFromEnum(cand.kind) < @intFromEnum(prev.kind);
}

pub fn activeCc(b_opt: ?*const comp.Buffs, m_opt: ?*const comp.Mover, self: Entity) ?ActiveCc {
    var best: ?ActiveCc = null;
    if (b_opt) |b| {
        for (b.list) |x| {
            if (x.time <= 0) continue;
            const ck = CcKind.fromBuff(x.kind) orelse continue;
            if (ck == .disarm and !self.isNone() and x.src.eql(self)) continue;
            const cand: ActiveCc = .{ .kind = ck, .time = x.time, .dur = x.dur };
            if (betterCc(cand, best)) best = cand;
        }
    }
    if (m_opt) |m| {
        if (m.dash_t > 0 and m.dash_slot == 254) {
            const cand: ActiveCc = .{ .kind = .knockback, .time = m.dash_t, .dur = m.dash_dur };
            if (betterCc(cand, best)) best = cand;
        }
    }
    return best;
}

test "activeCc: hard CC outranks soft CC and same-tier ties break by longest remaining duration" {
    const self: Entity = .{ .index = 3, .gen = 1 };
    const foe: Entity = .{ .index = 9, .gen = 1 };
    var b: comp.Buffs = .{};
    b.add(.{ .kind = .slow, .value = 0.5, .time = 4.0, .src = foe });
    try std.testing.expectEqual(CcKind.slow, activeCc(&b, null, self).?.kind);

    b.add(.{ .kind = .blind, .time = 1.2, .src = foe });
    b.add(.{ .kind = .disarm, .time = 2.0, .src = foe });
    try std.testing.expectEqual(CcKind.disarm, activeCc(&b, null, self).?.kind);

    b.add(.{ .kind = .silence, .time = 0.8, .src = foe });
    try std.testing.expectEqual(CcKind.silence, activeCc(&b, null, self).?.kind);

    b.add(.{ .kind = .root, .time = 0.5, .src = foe });
    try std.testing.expectEqual(CcKind.root, activeCc(&b, null, self).?.kind);

    b.add(.{ .kind = .fear, .time = 1.0, .src = foe });
    b.add(.{ .kind = .charm, .time = 1.6, .src = foe });
    try std.testing.expectEqual(CcKind.charm, activeCc(&b, null, self).?.kind);

    b.add(.{ .kind = .stun, .time = 0.4, .src = foe });
    try std.testing.expectEqual(CcKind.stun, activeCc(&b, null, self).?.kind);

    var m: comp.Mover = .{ .dash_t = 0.25, .dash_dur = 0.30, .dash_slot = 254 };
    try std.testing.expectEqual(CcKind.knockback, activeCc(&b, &m, self).?.kind);

    b.add(.{ .kind = .knockup, .time = 0.25, .dur = 0.5, .src = foe });
    try std.testing.expectEqual(CcKind.knockup, activeCc(&b, &m, self).?.kind);

    b.add(.{ .kind = .suppress, .time = 1.5, .src = foe });
    try std.testing.expectEqual(CcKind.suppress, activeCc(&b, &m, self).?.kind);

    b.add(.{ .kind = .stasis, .time = 2.0, .src = foe });
    try std.testing.expectEqual(CcKind.stasis, activeCc(&b, &m, self).?.kind);

    var b2: comp.Buffs = .{};
    b2.add(.{ .kind = .disarm, .time = 2.0, .src = self });
    const m2: comp.Mover = .{ .dash_t = 0.2, .dash_dur = 0.2, .dash_slot = 0 };
    try std.testing.expect(activeCc(&b2, &m2, self) == null);
}
