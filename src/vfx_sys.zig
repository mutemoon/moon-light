//! Effect systems as data: a table of timed beats, each one vfx word placed on a body point, scaled by the body,
//! turned with the facing, coloured from a four-slot palette. One-shot, looping, or held while a state lasts.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const vfx = @import("vfx.zig");
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;

/// Where a beat sits: the floor under the anchor, or a point of the anchor's pose (falls back to the floor + height).
pub const Pt = enum { ground, chest, head, grip, off_head, foot_r, foot_l, shield };
/// Palette slot, filled when the system is played (`a` hero hue, `b` second, `c` moon, `d` ink by convention).
pub const Col = enum { a, b, c, d };

pub const What = union(enum) {
    sprite: struct { tex: vfx.Tex, s0: f32, s1: f32, dur: f32, a: f32 = 1, spin: f32 = 0 },
    stamp: struct { tex: vfx.Tex, r: f32, ry: f32 = 0, dur: f32, a: f32 = 1, spin: f32 = 0, rot: f32 = 0, ramp: *const vfx.Ramp = &vfx.ramp.mark },
    /// Template: `c`, `col`, `col2`, `dir` (relative) are set from the beat; `r`, `h` scale with the body.
    shell: vfx.Shell,
    /// Template: `p`, `col` set from the beat; `dir` is turned with the facing; sizes, speeds scale with the body.
    emit: vfx.Emit,
    flash: struct { r: f32, dur: f32 },
    light: struct { r: f32, dur: f32, k: f32 = 2.5 },
    ripple: struct { r: f32, dur: f32, sign: f32 = 1 },
    shock: struct { r: f32, dur: f32 },
};

pub const Off = struct { fwd: f32 = 0, up: f32 = 0, right: f32 = 0 };
pub const Beat = struct {
    /// Seconds after the start (of each loop).
    at: f32 = 0,
    /// Fire again every `every` seconds until `until` (0 = once). Repeats follow a moving body point.
    every: f32 = 0,
    until: f32 = 0,
    pt: Pt = .ground,
    /// Offset in metres before body scaling: forward, up, right of the facing.
    off: Off = .{},
    col: Col = .a,
    /// Brightness along the hue; `col2` = what the ramp cools toward (default `vfx.cool`).
    k: f32 = 1,
    col2: ?Col = null,
    what: What,
};

pub const System = struct {
    beats: []const Beat,
    dur: f32,
    /// Restarts every `dur` until stopped (or until its holder stops refreshing it).
    loop: bool = false,
};

/// What a system is played on: a fixed spot, or a unit whose pose it follows.
pub const Anchor = struct {
    p: Vec2,
    face: f32 = 0,
    e: game.Entity = .none,
    /// Body scale (1 = the reference body); `of` fills it from the hero's size.
    scale: f32 = 1,
    pal: [4][3]f32,
};

pub const Inst = struct {
    sys: *const System,
    an: Anchor,
    t: f32 = 0,
    /// Held instances die the frame after their holder stops calling `hold`.
    held: bool = false,
    ping: bool = true,
    fresh: bool = true,
};

/// Anchor on a unit: its pose, facing and body size.
pub fn of(g: *game.Game, e: game.Entity, p: Vec2, face: f32, pal: [4][3]f32) Anchor {
    const s = if (g.w.get(e, .hero)) |h| anim.heroScale(h.kind) / anim.heroScale(.warden) else 1;
    return .{ .p = p, .face = face, .e = e, .scale = s, .pal = pal };
}

fn point(v: *Vfx, an: *const Anchor, b: *const Beat) Vec3 {
    const s = an.scale;
    const fwd = Vec2.fromAngle(an.face);
    const right = Vec2.init(fwd.y, -fwd.x);
    const flat = fwd.mul(b.off.fwd * s).add(right.mul(b.off.right * s));
    var base = vfx.at(an.p, 0);
    if (b.pt != .ground and !an.e.isNone()) {
        if (v.anims.get(an.e).out) |o| base = switch (b.pt) {
            .ground => unreachable,
            .chest => o.chest,
            .head => o.head,
            .grip => o.grip,
            .off_head => o.off_head,
            .foot_r => o.foot_r,
            .foot_l => o.foot_l,
            .shield => o.shield,
        };
    }
    return base.add(.init(flat.x, b.off.up * s, -flat.y));
}

fn fire(v: *Vfx, an: *const Anchor, b: *const Beat) void {
    const s = an.scale;
    const w = point(v, an, b);
    const g2: Vec2 = .{ .x = w.x, .y = -w.z };
    const col = vfx.k3(an.pal[@intFromEnum(b.col)], b.k);
    const col2 = if (b.col2) |c| an.pal[@intFromEnum(c)] else vfx.cool(col);
    switch (b.what) {
        .sprite => |x| v.sprite(w, x.tex, x.s0 * s, x.s1 * s, x.dur, col, x.a, x.spin),
        .stamp => |x| v.stampR(g2, x.r * s, (if (x.ry > 0) x.ry else x.r) * s, an.face + x.rot, x.tex, x.dur, col, col2, x.a, x.spin, x.ramp),
        .shell => |x| {
            var sh = x;
            sh.c = w;
            sh.r *= s;
            sh.h *= s;
            sh.dir += an.face;
            sh.col = col;
            sh.col2 = col2;
            sh.seed = v.rnd();
            v.shell(sh);
        },
        .emit => |x| {
            var e = x;
            e.p = w;
            e.col = col;
            if (e.col2 == null and b.col2 != null) e.col2 = col2;
            // Template dir: x forward, z right of the facing.
            const fwd = Vec2.fromAngle(an.face);
            const d = fwd.mul(x.dir.x).add(Vec2.init(fwd.y, -fwd.x).mul(x.dir.z));
            e.dir = .init(d.x, x.dir.y, -d.y);
            e.s0 *= s;
            e.s1 *= s;
            e.jitter *= s;
            e.speed = .{ x.speed[0] * s, x.speed[1] * s };
            v.emit(e);
        },
        .flash => |x| v.flash(w, x.r * s, col, x.dur),
        .light => |x| v.light(w, vfx.k3(col, x.k), x.r * s, x.dur),
        .ripple => |x| v.ripple(g2, x.r * s, x.dur, col, x.sign),
        .shock => |x| v.shock(g2, x.r * s, x.dur, col),
    }
}

/// Fires every beat whose time falls in (t0, t1]; returns false once a one-shot has run out.
fn advance(v: *Vfx, it: *Inst, dt: f32) bool {
    const sys = it.sys;
    const t0 = if (it.fresh) -1e-4 else it.t;
    it.fresh = false;
    var t1 = it.t + dt;
    for (sys.beats) |*b| {
        if (b.every <= 0) {
            if (b.at > t0 and b.at <= t1) fire(v, &it.an, b);
            continue;
        }
        const end = if (b.until > 0) b.until else sys.dur;
        if (t1 < b.at or t0 >= end) continue;
        // Fire on each multiple of `every` after `at` that this step crosses.
        const k0 = @floor((@max(t0, b.at - 1e-4) - b.at) / b.every) + 1;
        const k1 = @floor((@min(t1, end) - b.at) / b.every);
        var k = @max(k0, 0);
        while (k <= k1) : (k += 1) fire(v, &it.an, b);
    }
    if (t1 >= sys.dur) {
        if (!sys.loop) return false;
        t1 -= sys.dur;
        it.fresh = true;
    }
    it.t = t1;
    return true;
}

/// Steps every instance; drops finished one-shots and held instances nobody refreshed.
pub fn step(v: *Vfx, list: []Inst, n: usize, dt: f32) usize {
    var m = n;
    var i: usize = 0;
    while (i < m) {
        const it = &list[i];
        const alive = !it.held or it.ping;
        it.ping = false;
        if (!alive or !advance(v, it, dt)) {
            m -= 1;
            list[i] = list[m];
            continue;
        }
        i += 1;
    }
    return m;
}

/// Starts a system (`vfx.Vfx.play`).
pub fn start(list: []Inst, n: *usize, sys: *const System, an: Anchor, held: bool) void {
    if (n.* == list.len) return;
    list[n.*] = .{ .sys = sys, .an = an, .held = held };
    n.* += 1;
}
/// Keeps a held system alive for this frame, moving its anchor; starts it if it is not running.
pub fn hold(list: []Inst, n: *usize, sys: *const System, an: Anchor) void {
    for (list[0..n.*]) |*it| if (it.held and it.sys == sys and it.an.e.eql(an.e) and (!an.e.isNone() or it.an.p.dist(an.p) < 0.5)) {
        it.an = an;
        it.ping = true;
        return;
    };
    start(list, n, sys, an, true);
}
