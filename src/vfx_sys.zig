const math = @import("math");
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const vfx = @import("vfx.zig");
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
pub const Pt = enum { ground, chest, head, grip, off_head, foot_r, foot_l, shield };
pub const Col = enum { a, b, c, d };
pub const What = union(enum) {
    sprite: struct { tex: vfx.Tex, s0: f32, s1: f32, dur: f32, a: f32 = 1, spin: f32 = 0 },
    stamp: struct { tex: vfx.Tex, r: f32, ry: f32 = 0, dur: f32, a: f32 = 1, spin: f32 = 0, rot: f32 = 0, ramp: *const vfx.Ramp = &vfx.ramp.mark },
    shell: vfx.Shell,
    emit: vfx.Emit,
    flash: struct { r: f32, dur: f32 },
    light: struct { r: f32, dur: f32, k: f32 = 2.5 },
    ripple: struct { r: f32, dur: f32, sign: f32 = 1 },
    shock: struct { r: f32, dur: f32 },
};
pub const Off = struct { fwd: f32 = 0, up: f32 = 0, right: f32 = 0 };
pub const Beat = struct { at: f32 = 0, every: f32 = 0, until: f32 = 0, pt: Pt = .ground, off: Off = .{}, col: Col = .a, k: f32 = 1, col2: ?Col = null, what: What };
pub const System = struct { beats: []const Beat, dur: f32, loop: bool = false };
pub const Anchor = struct { p: Vec2, face: f32 = 0, e: game.Entity = .none, scale: f32 = 1, pal: [4][3]f32 };
pub const Inst = struct { sys: *const System, an: Anchor, t: f32 = 0, held: bool = false, ping: bool = true, fresh: bool = true };

pub fn of(g: *game.Game, e: game.Entity, p: Vec2, face: f32, pal: [4][3]f32) Anchor {
    return .{ .p = p, .face = face, .e = e, .scale = if (g.w.get(e, .hero)) |h| anim.heroScale(h.kind) / anim.heroScale(.warden) else 1, .pal = pal };
}
fn point(v: *vfx.Vfx, an: *const Anchor, b: *const Beat) Vec3 {
    const s = an.scale;
    const fwd = Vec2.fromAngle(an.face);
    const flat = fwd.mul(b.off.fwd * s).add(Vec2.init(fwd.y, -fwd.x).mul(b.off.right * s));
    const base = if (b.pt != .ground and !an.e.isNone()) (if (v.anims.get(an.e).out) |o| ([7]Vec3{ o.chest, o.head, o.grip, o.off_head, o.foot_r, o.foot_l, o.shield })[@backingInt(b.pt) - 1] else vfx.at(an.p, 0)) else vfx.at(an.p, 0);
    return base.add(.init(flat.x, b.off.up * s, -flat.y));
}
fn fire(v: *vfx.Vfx, an: *const Anchor, b: *const Beat) void {
    const s = an.scale;
    const w = point(v, an, b);
    const g2: Vec2 = .{ .x = w.x, .y = -w.z };
    const col = vfx.k3(an.pal[@backingInt(b.col)], b.k);
    const col2 = if (b.col2) |c| an.pal[@backingInt(c)] else vfx.cool(col);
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
fn advance(v: *vfx.Vfx, it: *Inst, dt: f32) bool {
    const t0 = if (it.fresh) -1e-4 else it.t;
    it.fresh = false;
    var t1 = it.t + dt;
    for (it.sys.beats) |*b| {
        if (b.every <= 0) {
            if (b.at > t0 and b.at <= t1) fire(v, &it.an, b);
            continue;
        }
        const end = if (b.until > 0) b.until else it.sys.dur;
        if (t1 < b.at or t0 >= end) continue;
        var k = @max(@floor((@max(t0, b.at - 1e-4) - b.at) / b.every) + 1, 0);
        while (k <= @floor((@min(t1, end) - b.at) / b.every)) : (k += 1) fire(v, &it.an, b);
    }
    if (t1 >= it.sys.dur) {
        if (!it.sys.loop) return false;
        t1 -= it.sys.dur;
        it.fresh = true;
    }
    it.t = t1;
    return true;
}
pub fn step(v: *vfx.Vfx, pool: anytype, dt: f32) void {
    pool.step(.{ .v = v, .dt = dt }, struct {
        fn f(cx: anytype, it: *Inst) bool {
            const alive = !it.held or it.ping;
            it.ping = false;
            return alive and advance(cx.v, it, cx.dt);
        }
    }.f);
}
pub fn hold(pool: anytype, sys: *const System, an: Anchor) void {
    for (pool.live()) |*it| if (it.held and it.sys == sys and it.an.e.eql(an.e) and (!an.e.isNone() or it.an.p.dist(an.p) < 0.5)) {
        it.an = an;
        it.ping = true;
        return;
    };
    pool.push(.{ .sys = sys, .an = an, .held = true });
}
