const std = @import("std");
const ecs = @import("ecs.zig");
const ui = @import("ui.zig");
const style = @import("style.zig");

const Entity = ecs.Entity;
const Rect = ui.Rect;

const hold_s = 0.4;
const trail_rate = 3.5;
const damage_rate = 16.0;
const heal_rate = 6.0;
const sweep_s = 0.6;
const jolt_min = 0.04;
const jolt_full = 0.2;
const jolt_decay = 9.0;
const vis_rate = 14.0;
pub const wrap_s = 0.4;
pub const death_s = 0.5;

pub const Gauge = struct {
    cur: f32 = 1,
    trail: f32 = 1,
    goal: f32 = 1,
    hold: f32 = 0,
    sweep: f32 = 0,
    jolt: f32 = 0,
    fresh: bool = true,

    pub fn reset(g: *Gauge, v: f32) void {
        g.* = .{ .cur = v, .trail = v, .goal = v, .fresh = false };
    }

    pub fn step(g: *Gauge, goal: f32, dt: f32) void {
        if (g.fresh) {
            g.reset(goal);
            return;
        }
        const rise = goal - g.goal;
        g.goal = goal;
        if (-rise > jolt_min) g.jolt = @max(g.jolt, @min(1, -rise / jolt_full));
        if (rise > 0.01) g.sweep = sweep_s;
        if (goal < g.cur - 0.002) g.hold = @max(g.hold, hold_s);
        const rate: f32 = if (goal < g.cur) damage_rate else heal_rate;
        g.cur += (goal - g.cur) * (1 - @exp(-dt * rate));
        if (g.trail < g.cur) g.trail = g.cur;
        if (g.hold > 0) {
            g.hold -= dt;
        } else {
            g.trail += (g.cur - g.trail) * (1 - @exp(-dt * trail_rate));
        }
        g.jolt *= @exp(-dt * jolt_decay);
        g.sweep = @max(0, g.sweep - dt);
    }
};

pub fn shake(g: *const Gauge, clock: f32) f32 {
    return @sin(clock * 52) * g.jolt * 2.5;
}

pub const Slot = struct {
    e: Entity = .none,
    stamp: u32 = 0,
    vis: f32 = 0,
    alive: bool = true,
    dying: f32 = -1,
    bar_r: Rect = .{ .x = 0, .y = 0, .w = 0, .h = 0 },
    level: u8 = 0,
    wrap: f32 = 0,
    cc_kind: u8 = 255,
    cc_peak: f32 = 0,
    cc_prev: f32 = 0,
    hp: Gauge = .{},
    shield: Gauge = .{},
    mp: Gauge = .{},
    xp: Gauge = .{},

    pub fn ccFrac(sl: *Slot, kind_id: ?u8, time: f32, dur: f32) f32 {
        const k = kind_id orelse {
            sl.cc_kind = 255;
            sl.cc_peak = 0;
            sl.cc_prev = 0;
            return 0;
        };
        if (sl.cc_kind != k or time > sl.cc_prev + 0.05) {
            sl.cc_kind = k;
            sl.cc_peak = @max(dur, time);
        } else {
            sl.cc_peak = @max(sl.cc_peak, @max(dur, time));
        }
        sl.cc_prev = time;
        return std.math.clamp(time / @max(@max(dur, sl.cc_peak), 0.05), 0, 1);
    }

    pub fn live(sl: *Slot, alive: bool, seen: bool, dt: f32) void {
        const want: f32 = if (seen) 1 else 0;
        sl.vis += (want - sl.vis) * (1 - @exp(-dt * vis_rate));
        if (alive and !sl.alive) {
            sl.alive = true;
            sl.dying = -1;
            sl.cc_kind = 255;
            sl.cc_peak = 0;
            sl.cc_prev = 0;
            sl.hp.fresh = true;
            sl.shield.fresh = true;
            sl.mp.fresh = true;
            sl.xp.fresh = true;
        } else if (!alive and sl.alive) {
            sl.alive = false;
            sl.cc_kind = 255;
            sl.cc_peak = 0;
            sl.cc_prev = 0;
            if (sl.vis > 0.05) sl.dying = 0;
        }
    }
};

pub const Store = struct {
    pub const capacity = 512;
    slots: [capacity]Slot = undefined,
    frame: u32 = 0,
    ready: bool = false,

    pub fn begin(s: *Store) void {
        if (!s.ready) {
            for (&s.slots) |*sl| sl.* = .{};
            s.ready = true;
        }
        s.frame +%= 1;
    }

    pub fn slot(s: *Store, e: Entity) *Slot {
        const sl = &s.slots[e.index % capacity];
        if (!sl.e.eql(e)) sl.* = .{ .e = e };
        sl.stamp = s.frame;
        return sl;
    }

    pub fn finish(s: *Store, dt: f32) void {
        for (&s.slots) |*sl| {
            if (sl.e.isNone()) continue;
            const here = sl.stamp == s.frame;
            if (!here) {
                if (sl.alive and sl.vis > 0.05) sl.dying = 0;
                sl.alive = false;
                sl.vis *= @exp(-dt * vis_rate);
            }
            if (sl.dying >= 0) {
                sl.dying = @min(sl.dying + dt, death_s);
                if (!here and sl.dying >= death_s) sl.e = .none;
            }
        }
    }
};

fn mix(c: ui.Color, to: [3]f32, t: f32) ui.Color {
    return .{ c[0] + (to[0] - c[0]) * t, c[1] + (to[1] - c[1]) * t, c[2] + (to[2] - c[2]) * t, c[3] };
}

pub const Kind = enum { head, hp, mp, xp };

fn phase(r: Rect) f32 {
    return @mod(r.x * 0.618 + r.y * 0.377, 1.0);
}

pub fn meter(u: *ui.Ui, r: Rect, g: *const Gauge, col: ui.Color, a: f32, pulse: bool, kind: Kind, max_hp: f32) void {
    const f = std.math.clamp(g.cur, 0, 1);
    const t = std.math.clamp(g.trail, f, 1);
    const k: f32 = if (g.sweep > 0) g.sweep / sweep_s else 0;
    const kind_id: f32 = switch (kind) {
        .head => 0,
        .hp => 1,
        .mp => 2,
        .xp => 3,
    };
    const p: f32 = if (pulse) 1 else 0;
    const mode: f32 = if (kind == .head) 8 else 10;
    const ph: f32 = if (kind == .head) 0.25 else phase(r);
    u.quad(r, .{ p, kind_id, p, kind_id }, .{ col[0], col[1], col[2], a }, .{ t, g.jolt, k, ph }, .{ mode, 0, 0, f });
    if (max_hp > 100 and r.w >= 30) {
        const px_s = 1.0 / u.k;
        const inner_h = @max(2.0 * px_s, r.h - 2 * px_s);
        const px_per_100 = r.w * 100.0 / max_hp;
        const minor_w: f32 = if (max_hp > 2000) @max(px_s, u.snap(1.4)) else px_s;
        const major_w: f32 = if (max_hp > 2000) u.snap(2.0) else @max(px_s, u.snap(1.5));
        var v: u32 = 100;
        while (@as(f32, @floatFromInt(v)) < max_hp) : (v += 100) {
            const major = (v % 1000 == 0);
            if (!major and px_per_100 < 2.5) continue;
            const tw: f32 = if (major) major_w else minor_w;
            const rel_x = u.snap(r.w * (@as(f32, @floatFromInt(v)) / max_hp) - tw * 0.5);
            const th: f32 = u.snap(if (major) inner_h * 0.85 else inner_h * 0.45);
            const ta: f32 = if (major) 0.82 * a else 0.52 * a;
            u.rect(.{ .x = r.x + rel_x, .y = r.y + px_s, .w = tw, .h = th }, ui.rgba(style.ink, ta));
        }
    }
}

pub fn shield(u: *ui.Ui, r: Rect, a: f32, panel: bool) void {
    if (panel) {
        u.quad(r, @splat(0), ui.rgba(style.moon, 0.6 * a), .{ 0, 0, 0, phase(r) }, .{ 11, 0, 0, 1 });
        return;
    }
    u.quad(r, .{ 0, 2, 0, 2 }, ui.rgba(style.moon, 0.95 * a), .{ 0, 0, 0, 0.25 }, .{ 8, 0, 0, 1 });
}

pub fn dying(u: *ui.Ui, sl: *const Slot) void {
    const k = std.math.clamp(sl.dying / death_s, 0, 1);
    const e = 1 - (1 - k) * (1 - k) * (1 - k);
    const r = sl.bar_r;
    const w = r.w * (1 - e);
    if (w < 0.5) return;
    const rr: Rect = .{ .x = r.x + (r.w - w) / 2, .y = r.y, .w = w, .h = r.h };
    u.rect(rr, ui.rgba(style.ui.slot, 0.95 * (1 - k)));
    if (w > 2) u.rect(.{ .x = rr.x + 1, .y = rr.y + 1, .w = w - 2, .h = rr.h - 2 }, ui.rgba(style.slate, 1 - k));
}

test "gauge trail holds after damage, then drops" {
    var g: Gauge = .{};
    g.step(1, 0);
    g.step(0, 1.0 / 30.0);
    try std.testing.expect(g.cur < 0.9);
    try std.testing.expect(g.trail > 0.85);
    var i: usize = 0;
    while (i < 120) : (i += 1) g.step(0, 1.0 / 30.0);
    try std.testing.expect(g.trail < 0.05);
}

test "gauge ease is frame-rate independent" {
    var a: Gauge = .{};
    var b: Gauge = .{};
    a.step(1, 0);
    b.step(1, 0);
    var i: usize = 0;
    while (i < 6) : (i += 1) a.step(0, 1.0 / 60.0);
    i = 0;
    while (i < 3) : (i += 1) b.step(0, 1.0 / 30.0);
    try std.testing.expectApproxEqAbs(a.cur, b.cur, 0.01);
}

test "store frees a dead unit's slot after its death fade" {
    var s: Store = .{};
    s.begin();
    const e: Entity = .{ .index = 7, .gen = 1 };
    const sl = s.slot(e);
    sl.live(true, true, 1);
    sl.vis = 1;
    s.finish(0.1);
    try std.testing.expect(sl.alive);
    s.begin();
    s.finish(0.1);
    try std.testing.expect(!sl.alive);
    try std.testing.expect(sl.dying > 0 and sl.dying < 0.2);
    var n: usize = 0;
    while (n < 10) : (n += 1) s.finish(0.1);
    try std.testing.expect(sl.e.isNone());
}

test "slot ccFrac tracks peak duration, refreshes on reapplication, and resets when cleared" {
    var sl: Slot = .{};
    try std.testing.expectApproxEqAbs(@as(f32, 0.6), sl.ccFrac(2, 0.6, 1.0), 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), sl.ccFrac(4, 2.0, 0), 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 0.5), sl.ccFrac(4, 1.0, 0), 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 0.1), sl.ccFrac(4, 0.2, 0), 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), sl.ccFrac(4, 1.2, 0), 1e-4);
    try std.testing.expectEqual(@as(f32, 0), sl.ccFrac(null, 0, 0));
    try std.testing.expectEqual(@as(u8, 255), sl.cc_kind);
}
