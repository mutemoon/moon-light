pub const std = @import("std");
pub const math = @import("math");
pub const game = @import("sim/game.zig");
pub const state = @import("view_state.zig");
pub const Builder = @import("gfx/builder.zig").Builder;
pub const vfx = @import("vfx.zig");
pub const anim = @import("anim.zig");
pub const rig = @import("rig.zig");
pub const sk = @import("skeleton.zig");
pub const zon_play = @import("vfx_zon_play.zig");
pub const style = @import("style.zig");
pub const data = game.data;
pub const map = game.map;
pub const kits = game.kits;
pub const Vec2 = math.Vec2;
pub const Vec3 = math.Vec3;
pub const Mat4 = math.Mat4;
pub const Game = game.Game;
pub const Vfx = vfx.Vfx;
pub const wm = vfx.wm;
pub const mm = vfx.mm;
pub const at = vfx.at;
pub const dir3 = vfx.dir3;
pub const k3 = vfx.k3;
pub const m3 = vfx.m3;
pub const tx = vfx.tex;
pub const pi = std.math.pi;
pub const gold = style.gold;
pub const moon = style.moon;
pub const ink = style.ink;
pub const toM: f32 = 1.0 / map.unit_per_m;

const warden_col = style.hue[@backingInt(data.HeroKind.warden)];
const ash_col = style.hue[@backingInt(data.HeroKind.ash)];
pub fn hueOf(kind: data.HeroKind) [3]f32 {
    return style.hue[@backingInt(kind)];
}
pub fn frac(rem: f32, dur: f32) f32 {
    return std.math.clamp(1 - rem / @max(dur, 0.01), 0, 1);
}
pub fn castFrac(h: anytype, slot: usize) f32 {
    return frac(h.cast.t, data.hero(h.kind).abilities[slot].windup);
}
pub fn dirAng(d: Vec2, fallback: f32) f32 {
    return if (d.len() > 0.05) d.angle() else fallback;
}
pub fn aim3(yaw: f32, pitch: f32) Vec3 {
    return dir3(yaw).add(.init(0, pitch, 0)).norm();
}
pub fn visPos(v: *Vfx, g: *game.Game, e: game.Entity, alive_only: bool) ?Vec2 {
    if (alive_only and g.aliveUnit(e) == null) return null;
    const ps = g.w.get(e, .pos) orelse return null;
    const wp = wm(ps.p);
    return if (v.visible(wp)) wp else null;
}
pub fn topY(g: *game.Game, e: game.Entity, add: f32) f32 {
    return (if (g.w.get(e, .hero)) |h| anim.heroTop(h.kind) else 1.5) + add;
}
pub fn inClips(c: *const rig.Clip, list: []const *const rig.Clip) bool {
    return std.mem.indexOfScalar(*const rig.Clip, list, c) != null;
}
pub fn swingWin(c: *const rig.Clip, t: f32, zero_max: f32, half: f32) bool {
    return if (c.hit == 0) t < zero_max else @abs(t - c.hit) < half;
}
pub fn swingEnv(t: f32, lo: f32, hi: f32, rise: f32, fall: f32) f32 {
    return std.math.clamp((t - lo) * rise, 0, 1) * std.math.clamp((hi - t) * fall, 0, 1);
}
pub fn envRibbon(v: *Vfx, b: Builder, tex_: vfx.Tex, trail: []const [2]Vec3, n: usize, cap: usize, t: f32, lo: f32, hi: f32, rise: f32, fall: f32, w: f32, fade: f32, col: [3]f32, a: f32) f32 {
    const e = swingEnv(t, lo, hi, rise, fall);
    if (e > 0) ribbon(v, b, tex_, trail, n, cap, w, fade, col, a * e);
    return e;
}
pub fn ribbon(v: *Vfx, b: Builder, tex_: vfx.Tex, trail: []const [2]Vec3, n: usize, cap: usize, w: f32, fade: f32, col: [3]f32, a: f32) void {
    if (n >= 3) v.ribbonT(b, tex_, trail[0..@min(n, cap)], w, fade, col, a);
}
pub fn ribbons(v: *Vfx, b: Builder, st: *anim.State, tex_: vfx.Tex, r_on: bool, l_on: bool, cap: usize, w: f32, fade: f32, c0: [3]f32, c1: [3]f32, a: f32) void {
    if (r_on) ribbon(v, b, tex_, &st.trail, st.nt, cap, w, fade, c0, a);
    if (l_on) ribbon(v, b, tex_, &st.trail_l, st.nt_l, cap, w, fade, c1, a);
}
pub fn dualLine(v: *Vfx, b: Builder, p0: Vec3, p1: Vec3, w0: f32, c0: [3]f32, a0: f32, w1: f32, c1: [3]f32, a1: f32) void {
    v.line(b, p0, p1, w0, c0, a0);
    v.line(b, p0, p1, w1, c1, a1);
}
pub fn hands(v: *Vfx, b: Builder, out: ?rig.Out, w: f32, c0: [3]f32, a0: f32, c1: [3]f32, a1: f32) void {
    if (out) |o| {
        v.line(b, o.grip, o.head, w, c0, a0);
        v.line(b, o.off_grip, o.off_head, w, c1, a1);
    }
}
pub fn stripCast(b: Builder, p: Vec2, ang: f32, len: f32, hw: f32, col: [3]f32, a: f32, f: f32) void {
    b.decalX(p.add(Vec2.fromAngle(ang).mul(len * 0.5)), len * 0.5, hw, col, a, .strip, ang, 0, 0.05, 0, f, 0);
}
pub fn decal2(b: Builder, p: Vec2, r: f32, ry: f32, rot: f32, param: f32, k: vfx.DK, c0: [3]f32, a0: f32, h0: f32, add0: f32, c1: [3]f32, a1: f32, h1: f32, prog: f32, seed: f32) void {
    b.decalX(p, r, ry, c0, a0, k, rot, param, h0, add0, prog, seed);
    b.decalX(p, r, ry, c1, a1, k, rot, param, h1, 1, prog, seed);
}
pub fn mark2(v: *Vfx, p: Vec2, r: f32, ry: f32, rot: f32, param: f32, k: vfx.DK, d0: f32, a0: f32, h0: f32, s0: f32, c1: [3]f32, d1: f32, a1: f32, h1: f32, s1: f32) void {
    v.mark(.{ .p = p, .r = r, .ry = ry, .dur = d0, .col = ink, .a = a0, .kind = k, .rot = rot, .param = param, .seed = s0, .height = h0, .add = 0 });
    v.mark(.{ .p = p, .r = r, .ry = ry, .dur = d1, .col = c1, .a = a1, .kind = k, .rot = rot, .param = param, .seed = s1, .height = h1, .add = 1 });
}
pub fn orbitOrbs(v: *Vfx, p: Vec2, n: usize, slots: usize, speed: f32, r: f32, y: f32, s: f32, col: [3]f32) void {
    for (0..@min(n, slots)) |i| v.part1(at(p.add(Vec2.fromAngle(v.time * speed + @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, @floatFromInt(slots)))).mul(r)), y), s, col);
}
pub fn inwardSparks(v: *Vfx, p: Vec2, n: usize, r: f32, y0: f32, y_jit: f32, sp0: f32, sp1: f32, spread: f32, up: f32, drag: f32, l0: f32, l1: f32, s0: f32, col: [3]f32) void {
    for (0..n) |_| {
        const an = v.rnd() * std.math.tau;
        v.emit(.{ .kind = .spark, .n = 1, .p = at(p.add(Vec2.fromAngle(an).mul(r)), y0 + v.rnd() * y_jit), .dir = dir3(an + pi), .speed = .{ sp0, sp1 }, .spread = spread, .up = up, .drag = drag, .life = .{ l0, l1 }, .s0 = s0, .col = col, .stretch = if (up > 0) 0.05 else 0.06 });
    }
}
pub const Slam = struct { scorch: ?struct { f32, f32, f32, f32, f32, u16 } = null, swirl: ?struct { f32, f32, f32, f32 } = null, ripple: ?struct { f32, f32, [3]f32, f32 } = null, s0: ?struct { f32, f32, [3]f32 } = null, s1: ?struct { f32, f32, [3]f32 } = null, dial: ?struct { f32, f32, [3]f32, f32 } = null, halo: ?struct { f32, f32, [3]f32, f32 } = null, stamp0: ?struct { f32, f32, f32, vfx.Tex, f32, [3]f32, f32, f32 } = null, stamp1: ?struct { f32, f32, f32, vfx.Tex, f32, [3]f32, f32, f32 } = null, stampR: ?struct { f32, f32, f32, vfx.Tex, f32, [3]f32, [3]f32, f32, f32, *const vfx.Ramp } = null, shell: ?vfx.Shell = null, shell2: ?vfx.Shell = null, sprite: ?struct { f32, vfx.Tex, f32, f32, f32, [3]f32, f32, f32 } = null, fiss: ?struct { usize, f32, f32, f32, f32, [3]f32, [3]f32 } = null, tiles0: ?struct { f32, f32, f32, usize, [3]f32, f32, f32, f32 } = null, tiles1: ?struct { f32, f32, f32, usize, [3]f32, f32, f32, f32 } = null, shards0: ?struct { f32, usize, [3]f32, f32, f32 } = null, shards1: ?struct { f32, usize, [3]f32, f32, f32 } = null, teeth: ?struct { f32, usize, [3]f32, f32, f32, f32 } = null, mist: ?struct { f32, usize, f32 } = null, motes: ?struct { f32, usize, f32, [3]f32, f32 } = null, flecks: ?struct { f32, usize, [3]f32, f32 } = null, flash: ?struct { f32, f32, [3]f32, f32 } = null, light: ?struct { f32, [3]f32, f32, f32 } = null, emits: []const vfx.Emit = &.{}, bump: f32 = 0 };
pub fn slam(v: *Vfx, p: Vec2, s: Slam) void {
    if (s.scorch) |x| v.mark(.{ .p = p, .r = x[0], .ry = x[1], .dur = x[2], .col = ink, .a = x[3], .kind = .scorch, .rot = x[4], .height = 0.05, .add = 0, .tex = x[5] });
    if (s.swirl) |x| v.mark(.{ .p = p, .r = x[0], .ry = 0, .dur = x[1], .col = ink, .a = x[2], .kind = .swirl, .height = x[3], .add = 0 });
    if (s.ripple) |x| v.mark(.{ .p = p, .r = x[0], .ry = 0, .dur = x[1], .col = x[2], .a = x[3], .kind = .ripple, .param = -1 });
    inline for (.{ s.s0, s.s1 }) |ms| if (ms) |x| v.shock(p, x[0], x[1], x[2]);
    if (s.dial) |x| v.dial(p, x[0], x[1], x[2], x[3]);
    if (s.halo) |x| v.halo(at(p, x[0]), x[1], x[2], x[3]);
    inline for (.{ s.stamp0, s.stamp1 }) |ms| if (ms) |x| v.stamp(p, x[0], x[1], x[2], x[3], x[4], x[5], x[6], x[7]);
    if (s.stampR) |x| v.stampR(p, x[0], x[1], x[2], x[3], x[4], x[5], x[6], x[7], x[8], x[9]);
    inline for (.{ s.shell, s.shell2 }) |ms| if (ms) |sh| v.shell(sh);
    if (s.sprite) |x| v.sprite(at(p, x[0]), x[1], x[2], x[3], x[4], x[5], x[6], x[7]);
    if (s.fiss) |x| for (0..x[0]) |i| v.fissure(p, @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, @floatFromInt(x[0]))) + x[1], x[2], x[3], x[4], if (i % 2 == 0) x[5] else x[6]);
    inline for (.{ s.tiles0, s.tiles1 }) |mt| if (mt) |x| v.tiles(p, x[0], x[1], x[2], x[3], x[4], x[5], x[6], x[7]);
    inline for (.{ s.shards0, s.shards1 }) |ms| if (ms) |x| v.shards(p, x[0], x[1], x[2], x[3], x[4]);
    if (s.teeth) |x| v.teeth(p, x[0], x[1], x[2], x[3], x[4], x[5]);
    if (s.mist) |x| v.mist(p, x[0], x[1], x[2]);
    if (s.motes) |x| v.motes(at(p, x[0]), x[1], x[2], x[3], x[4]);
    if (s.flecks) |x| v.flecks(at(p, x[0]), .init(0, 1, 0), x[1], x[2], x[3]);
    if (s.flash) |x| v.flash(at(p, x[0]), x[1], x[2], x[3]);
    if (s.light) |x| v.light(at(p, x[0]), x[1], x[2], x[3]);
    for (s.emits) |e| {
        var em = e;
        em.p = at(p.add(.{ .x = e.p.x, .y = e.p.z }), e.p.y);
        v.emit(em);
    }
    if (s.bump > 0) v.bump(p, s.bump);
}
pub const Lane = struct { ink_m: ?struct { f32, f32, f32, vfx.DK } = null, lit_m: ?struct { f32, f32, [3]f32, f32, vfx.DK } = null, lit_m2: ?struct { f32, f32, [3]f32, f32, vfx.DK } = null, cut0: ?struct { f32, f32, f32, [3]f32, f32 } = null, cut1: ?struct { f32, f32, f32, [3]f32, f32 } = null, stamp0: ?struct { f32, vfx.Tex, f32, [3]f32, f32 } = null, stamp1: ?struct { f32, vfx.Tex, f32, [3]f32, f32 } = null, sprite: ?struct { f32, f32, vfx.Tex, f32, f32, f32, [3]f32, f32, f32 } = null, tiles: ?struct { f32, f32, f32, usize, [3]f32, f32, f32, f32 } = null, flecks: ?struct { f32, f32, f32, usize, [3]f32, f32 } = null, flash: ?struct { f32, f32, f32, [3]f32, f32 } = null, light: ?struct { f32, f32, [3]f32, f32, f32 } = null, bump: f32 = 0 };
pub fn lane(v: *Vfx, p: Vec2, ang: f32, len: f32, l: Lane) void {
    const dir = Vec2.fromAngle(ang);
    const mid = p.add(dir.mul(len * 0.5));
    if (l.ink_m) |x| v.mark(.{ .p = mid, .r = len * 0.5, .ry = x[0], .dur = x[1], .col = ink, .a = x[2], .kind = x[3], .rot = ang, .add = 0 });
    inline for (.{ l.lit_m, l.lit_m2 }) |ml| if (ml) |x| v.mark(.{ .p = mid, .r = len * 0.5, .ry = x[0], .dur = x[1], .col = x[2], .a = x[3], .kind = x[4], .rot = ang, .add = 1 });
    inline for (.{ l.cut0, l.cut1 }) |mc| if (mc) |x| v.splinter(at(p, x[0]), dir3(ang), x[1], x[2], x[3], x[4], .cut);
    if (l.tiles) |x| v.tiles(p.add(dir.mul(x[0])), x[1], ang, x[2], x[3], x[4], x[5], x[6], x[7]);
    inline for (.{ l.stamp0, l.stamp1 }) |ms| if (ms) |x| v.stamp(mid, len * 0.5, x[0], ang, x[1], x[2], x[3], x[4], 0);
    if (l.sprite) |x| v.sprite(at(p.add(dir.mul(x[0])), x[1]), x[2], x[3], x[4], x[5], x[6], x[7], x[8]);
    if (l.flecks) |x| v.flecks(at(p.add(dir.mul(x[0])), x[1]), dir3(ang + x[2]), x[3], x[4], x[5]);
    if (l.flash) |x| v.flash(at(p.add(dir.mul(x[0])), x[1]), x[2], x[3], x[4]);
    if (l.light) |x| v.light(at(p.add(dir.mul(x[0])), x[1]), x[2], x[3], x[4]);
    if (l.bump > 0) v.bump(p, l.bump);
}
pub const Cone = struct { half: f32, k0: vfx.DK = .cone, d0: f32, a0: f32, h0: f32 = 0.05, s0: f32 = 0, c1: [3]f32, d1: f32, a1: f32, s1: f32 = 0, arc0: ?struct { f32, f32, f32, [3]f32, f32, f32 } = null, arc1: ?struct { f32, f32, f32, [3]f32, f32, f32 } = null, arc2: ?struct { f32, f32, f32, [3]f32, f32, f32 } = null, stamp0: ?struct { f32, f32, f32, vfx.Tex, f32, [3]f32, f32, f32 } = null, tiles: ?struct { f32, f32, usize, [3]f32, f32, f32, f32 } = null, light: ?struct { f32, f32, [3]f32, f32, f32 } = null, bump: f32 = 0 };
pub fn cone(v: *Vfx, p: Vec2, ang: f32, r: f32, c: Cone) void {
    v.mark(.{ .p = p, .r = r, .ry = r, .dur = c.d0, .col = ink, .a = c.a0, .kind = c.k0, .rot = ang, .param = c.half, .seed = c.s0, .height = c.h0, .add = 0 });
    v.mark(.{ .p = p, .r = r, .ry = r, .dur = c.d1, .col = c.c1, .a = c.a1, .kind = .arc_band, .rot = ang, .param = c.half, .seed = c.s1, .height = 0.07, .add = 1 });
    inline for (.{ c.arc0, c.arc1, c.arc2 }) |ma| if (ma) |x| v.arc(p, x[0], ang, x[1], x[2], x[3], x[4], x[5]);
    if (c.stamp0) |x| v.stamp(p.add(Vec2.fromAngle(ang).mul(x[0])), x[1], x[2], ang, x[3], x[4], x[5], x[6], x[7]);
    if (c.tiles) |x| v.tiles(p, x[0], ang, x[1], x[2], x[3], x[4], x[5], x[6]);
    if (c.light) |x| v.light(at(p.add(Vec2.fromAngle(ang).mul(x[0])), x[1]), x[2], x[3], x[4]);
    if (c.bump > 0) v.bump(p, c.bump);
}
pub const Arena = struct { ring: struct { f32, [3]f32, f32 }, dial: struct { [3]f32, f32, f32 }, col: struct { usize, f32, f32, f32, f32, [3]f32, f32 }, rim0: ?struct { f32, f32, [3]f32, f32 } = null, rim1: ?struct { f32, f32, [3]f32, f32 } = null, tip: ?struct { f32, [3]f32 } = null, motes: struct { f32, f32, f32, [3]f32, f32 } };
pub fn arenaLive(v: *Vfx, b: Builder, cp: Vec2, r: f32, dt: f32, a: Arena) void {
    b.ring(cp, r, a.ring[0], a.ring[1], a.ring[2]);
    b.decalX(cp, r, r, a.dial[0], a.dial[1], .dial, a.dial[2], 1, 0.07, 1, 0, 2);
    const step = std.math.tau / @as(f32, @floatFromInt(a.col[0]));
    for (0..a.col[0]) |i| {
        const v0 = cp.add(Vec2.fromAngle(a.col[1] + @as(f32, @floatFromInt(i)) * step).mul(r));
        const v1 = cp.add(Vec2.fromAngle(a.col[1] + @as(f32, @floatFromInt((i + 1) % a.col[0])) * step).mul(r));
        v.line(b, at(v0, a.col[2]), at(v0, a.col[3]), a.col[4], a.col[5], a.col[6]);
        inline for (.{ a.rim0, a.rim1 }) |mr| if (mr) |rm| v.line(b, at(v0, rm[0]), at(v1, rm[0]), rm[1], rm[2], rm[3]);
        if (a.tip) |tp| v.part1(at(v0, a.col[3]), tp[0], tp[1]);
    }
    v.motes(at(cp, a.motes[0]), v.rate(a.motes[1], dt), r * a.motes[2], a.motes[3], a.motes[4]);
}
fn crom(pts: []const [2]Vec3, i: usize, t: f32, w: usize) Vec3 {
    const t2 = t * t;
    return pts[if (i == 0) i else i - 1][w].mul(-0.5 * t + t2 - 0.5 * t2 * t).add(pts[i][w].mul(1 - 2.5 * t2 + 1.5 * t2 * t)).add(pts[i + 1][w].mul(0.5 * t + 2 * t2 - 1.5 * t2 * t)).add(pts[if (i + 2 >= pts.len) i + 1 else i + 2][w].mul(-0.5 * t2 + 0.5 * t2 * t));
}
pub fn ribbonInk(v: *Vfx, b: Builder, tx_: vfx.Tex, trail: []const [2]Vec3, n: usize, cap: usize, inner: f32, over: f32, col: [3]f32, a: f32) void {
    if (n < 3) return;
    const pts = trail[0..@min(n, cap)];
    const total: f32 = @floatFromInt((pts.len - 1) * 4);
    var prev: [2]Vec3 = undefined;
    for (0..(pts.len - 1) * 4 + 1) |k| {
        const i = @min(k / 4, pts.len - 2);
        const t = (@as(f32, @floatFromInt(k)) - @as(f32, @floatFromInt(i * 4))) / 4;
        const head = crom(pts, i, t, 0);
        const d = head.sub(crom(pts, i, t, 1));
        const e = [2]Vec3{ head.add(d.mul(over)), head.sub(d.mul(inner)) };
        if (k > 0) _ = vfx.addRibbon(b, prev[0], prev[1], e[0], e[1], @as(f32, @floatFromInt(k - 1)) / total, @as(f32, @floatFromInt(k)) / total, .{ col[0], col[1], col[2], a }, tx_.pack(), .{ 0, @floor(v.time * 0.5) * 0.37, 0, 1 }, .{ 0, 0, 0, -0.01 }, tx_.pack2());
        prev = e;
    }
}
pub const Strike = struct { s0: ?struct { f32, f32, f32, f32, [3]f32, f32, f32 } = null, s1: ?struct { f32, f32, f32, f32, [3]f32, f32, f32 } = null, s2: ?struct { f32, f32, f32, f32, [3]f32, f32, f32 } = null, lean_slash: bool = false, tang_slash: bool = false, slash_k: bool = false, k_scale: bool = true, cut: ?struct { f32, f32, f32, f32, [3]f32, f32, u8 } = null, halo: ?struct { f32, [3]f32, f32, f32 } = null, flash: ?struct { f32, [3]f32, f32 } = null, light: ?struct { [3]f32, f32, f32, f32 } = null, flecks: ?struct { usize, usize, [3]f32, f32, u8 } = null, sprite: ?struct { vfx.Tex, f32, f32, f32, [3]f32, f32, f32 } = null, stamp: ?struct { f32, f32, vfx.Tex, f32, [3]f32, f32 } = null, smoke: ?struct { usize, f32, f32, f32, f32, f32, f32, f32, f32, f32, [3]f32, f32, f32, f32, ?bool, ?vfx.Tex } = null, spark: ?struct { usize, usize, f32, f32, f32, bool, f32, f32, f32, f32, f32, f32, f32, f32, [3]f32, f32 } = null, sliver: ?struct { usize, f32, f32, f32, f32, f32, f32, f32, f32, [3]f32, f32, f32 } = null, glow: ?struct { usize, f32, f32, f32, f32, f32, f32, f32, f32, f32, [3]f32, f32, [3]f32, f32, vfx.Tex } = null, star: ?struct { usize, f32, f32, f32, f32, f32, f32, [3]f32, f32, [3]f32 } = null, chip0: ?struct { usize, usize, bool, [3]f32, f32, bool } = null, chip1: ?struct { usize, [3]f32, f32 } = null, shards: ?struct { f32, usize, [3]f32, f32, f32 } = null, rubble: bool = false, crit_k: f32 = 0 };
pub fn runStrike(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, lean: f32, power: f32, big: bool, crit: bool, k: f32, s: Strike) void {
    const sz = if (s.k_scale) size * k else size;
    const base_y = if (s.tang_slash) push + pi * 0.5 else push;
    const lm: f32 = if (s.lean_slash) lean else 1;
    inline for (.{ s.s0, s.s1, s.s2 }) |ms| if (ms) |x| {
        const d = aim3(base_y + lm * x[0], x[1]);
        v.splinter(hit.sub(d.mul(x[2] * sz * 0.45)), d, x[2] * sz, x[3] * sz, k3(x[4], x[5] + if (s.slash_k) 0.2 * k else 0), x[6], .cut);
    };
    if (s.cut) |x| v.splinter(hit, if (x[6] == 0 and x[0] == 0 and x[1] == 0) dir3(push) else aim3(push + x[0], x[1]), x[2] * size, x[3] * size, x[4], x[5], if (x[6] == 0) .cut else .sliver);
    if (s.halo) |x| v.halo(hit, x[0] * sz, k3(x[1], x[2]), x[3]);
    if (s.flash) |x| v.flash(hit, x[0] * sz, x[1], x[2]);
    if (s.light) |x| v.light(hit, k3(x[0], x[1] * k), x[2], x[3]);
    if (s.sprite) |x| v.sprite(hit, x[0], x[1] * size, x[2] * size, x[3], x[4], x[5], x[6]);
    if (s.stamp) |x| v.stamp(p, x[0] + x[1] * size, x[0] + x[1] * size, v.rnd() * 6, x[2], x[3], x[4], x[5], 0);
    if (s.flecks) |x| v.flecks(hit, ([3]Vec3{ fwd, fwd.mul(-1), dir3(push + pi * 0.5) })[@min(x[4], 2)], x[0] + @as(usize, @intFromFloat(power * @as(f32, @floatFromInt(x[1])))), x[2], x[3]);
    if (s.smoke) |x| v.emit(.{ .kind = .smoke, .n = x[0], .p = hit, .dir = fwd, .speed = .{ x[1], x[2] }, .spread = x[3], .up = x[4], .drag = x[5], .life = .{ x[6], x[7] }, .s0 = x[8] * size, .s1 = x[9] * size, .col = k3(x[10], x[11]), .alpha = x[12], .add = 0, .spin = x[13], .over = x[14], .tex = x[15] });
    if (s.spark) |x| v.emit(.{ .kind = .spark, .n = x[0] + @as(usize, @intFromFloat(power * @as(f32, @floatFromInt(x[1])))), .p = if (x[3] > 0) at(p, x[3]) else hit, .jitter = x[2], .dir = if (x[3] > 0) .init(0, 1, 0) else dir3(base_y + (if (x[5]) lean else 1) * x[4]), .speed = if (x[3] > 0) .{ 0.5, 2.5 } else .{ x[6], x[7] }, .spread = x[8], .up = if (x[3] > 0) 0.4 else 0, .grav = x[9], .drag = x[10], .life = .{ x[11], x[12] }, .s0 = x[13], .col = k3(x[14], x[15]) });
    if (s.sliver) |x| v.emit(.{ .kind = .sliver, .n = x[0], .p = hit, .jitter = x[1], .dir = fwd, .speed = .{ x[2], x[3] }, .spread = x[4], .drag = x[5], .life = .{ x[6], x[7] }, .s0 = x[8], .col = k3(x[9], x[10]), .stretch = x[11] });
    if (s.glow) |x| v.emit(.{ .kind = .glow, .n = x[0], .p = hit, .jitter = x[1], .dir = if (x[2] > 0) fwd else .init(0, 1, 0), .speed = if (x[2] > 0) .{ x[2], x[3] } else .{ 0.5, 2.5 }, .spread = if (x[2] > 0) @as(f32, 0.5) else 1, .up = x[4], .grav = x[5], .drag = x[6], .life = .{ x[7], x[8] }, .s0 = x[9] * size, .col = k3(x[10], x[11]), .col2 = x[12], .alpha = if (x[5] >= 6.5) 1 else 0.85, .add = if (x[5] >= 6.5) 0 else 1, .spin = x[13], .tex = x[14] });
    if (s.star) |x| v.emit(.{ .kind = .star, .n = x[0], .p = hit, .jitter = x[1] * size, .up = x[2], .drag = x[3], .life = .{ x[4], x[5] }, .s0 = x[6] * size, .col = k3(x[7], x[8]), .col2 = x[9] });
    if (s.chip0) |x| if (!x[2] or big) chips(v, p, if (x[5]) push + pi else push, x[0] + @as(usize, @intFromFloat(power * @as(f32, @floatFromInt(x[1])))), x[3], x[4]);
    if (s.chip1) |x| chips(v, p, push, x[0], x[1], x[2]);
    if (s.shards) |x| v.shards(p, x[0], x[1], x[2], x[3], x[4]);
    if (s.rubble) v.prop(.{ .kind = .rubble, .p = at(p, 0.6), .v = fwd.mul(4.0).add(.init(0, 3.8, 0)), .s = .init(0.24, 0.24, 0.24), .col = style.slate, .yaw = push, .roll = v.rnd() * 6, .spin = 9, .dur = 0.85, .spike = false });
    if (s.crit_k > 0 and crit) critBurst(v, hit, p, push, lean, size * s.crit_k);
}
pub fn damage(v: *Vfx, g: *game.Game, d: anytype, comptime heroHit: anytype) void {
    const u = g.w.get(d.dst, .unit) orelse return;
    const max = g.w.get(d.dst, .health).?.max;
    const p = d.p.mul(toM);
    const s = v.anims.get(d.dst);
    const sh = g.w.get(d.src, .hero);
    const built = u.kind.structure();
    if (d.dst.eql(g.player)) {
        v.hurt = @min(1, v.hurt + d.amount / max * 3);
        if (d.amount > max * 0.08) v.shake = @min(1, v.shake + 0.18);
    }
    if (!v.visible(p)) return;
    var push = (if (g.w.get(d.dst, .pos)) |ps| ps.face else 0) + pi;
    var gap: f32 = 1e9;
    if (g.w.get(d.src, .pos)) |sp| {
        gap = p.sub(sp.p.mul(toM)).dist(.{});
        if (gap > 0.05) push = p.sub(sp.p.mul(toM)).angle();
    }
    const share = d.amount / @max(max, 1);
    const power = std.math.clamp(@sqrt(share / 0.16), 0.12, 1) * (if (d.crit) @as(f32, 1.15) else 1);
    s.hit.take(if (built) 0.35 else power * 0.42, push, d.dtype);
    if (sh != null and !built and (d.crit or ((!d.basic or d.style != null) and (share > 0.06 or d.dtype == .true_damage)))) {
        const hang: f32 = if (d.crit) 0.045 else std.math.clamp(0.03 + share * 0.2, 0.04, 0.07);
        s.stop = @max(s.stop, hang);
        if (gap < 6) v.anims.get(d.src).stop = @max(v.anims.get(d.src).stop, hang);
    }
    if (s.hit.last < 0.07 and !d.crit and share < 0.06) return;
    s.hit.last = 0;
    const surface = if (g.w.get(d.dst, .hero)) |h| (if (@backingInt(h.kind) < 11) ([11]f32{ 0.90, 0.48, 0.62, 0.48, 0.48, 0.48, 0.48, 0.62, 0.62, 0.90, 0.90 })[@backingInt(h.kind)] else 0.58) else u.radius * toM;
    const hit_p = p.sub(Vec2.fromAngle(push).mul(if (g.w.get(d.src, .pos) != null and gap > 0.05) @min(surface * 0.92, gap * 0.55) else 0));
    const big = u.kind == .hero or built;
    const hit = at(hit_p, if (u.kind == .hero) 1.25 else if (u.kind == .core) 2.2 else if (built) 1.7 else @max(0.65, surface * 1.15));
    const full = sh != null or u.kind == .hero;
    const size = (if (big) @as(f32, 1) else 0.6) * (0.35 + 0.85 * power);
    v.overlay = true;
    defer v.overlay = false;
    const zon_handled = if (sh) |hs| blk: {
        const zh = @backingInt(hs.kind) >= data.core_hero_count and zon_play.onHit(v, g, hs.kind, d.dst, hit, hit_p, push, size, d.crit, d.basic and d.style == null, d.style, d.variant);
        if (!zh) signature(v, hs.kind, hit, size, d.crit, d.basic and d.style == null);
        break :blk zh;
    } else false;
    if (built and sh != null) runStrike(v, hit, hit_p, dir3(push), push, size, 1, 0, false, false, 1, .{ .smoke = .{ 2, 0.6, 1.8, 0.55, 0.45, 3.2, 0.25, 0.45, 0.20, 0.52, style.mist, 0.65, 0.26, 0, false, null }, .chip0 = .{ 2, 0, false, style.slate, 0.14, false } });
    if (d.style) |st| if (sh) |hs| {
        if (hs.kind == .aatrox and st == .aatrox_q and d.dtype == .magic) return aatroxPassive(v, g, d.src, hit, hit_p, dir3(push), push, size, d.crit);
        if (st == .cleave) return fanHit(v, hit, hit_p, dir3(push), push, size, power, true, false, big, 2);
        if (st == .mend) return fanHit(v, hit, hit_p, dir3(push), push, size, power, true, d.crit, big, 0);
        const si: ?usize = switch (st) {
            .charge => 0,
            .sunder => if (hs.kit.shell <= 0) 1 else 2,
            .whet => 4,
            .whirl => 5,
            .vault => 6,
            .grove => 7,
            .aatrox_q => 9,
            .aatrox_w, .aatrox_e, .aatrox_r => 10,
            else => null,
        };
        if (si) |i| return runStrike(v, hit, hit_p, dir3(push), push, size, if (st == .whet) randLean(v) else if (st == .grove) (if (hs.kit.ash.seg % 2 == 0) @as(f32, 1) else -1) else 1, 0, st == .charge or st == .sunder or (big and (st == .whet or st == .whirl or st == .aatrox_q)), d.crit and (st == .whet or st == .whirl or st == .aatrox_q), if (st == .grove) 1.0 + 0.22 * @as(f32, @floatFromInt(@min(hs.kit.ash.seg, 2))) else 1, strikes[i]);
        switch (st) {
            .arc_slash, .bolt_magic, .bolt_phys, .zone_magic, .zone_phys, .dash_strike, .buff_shield, .buff_haste, .wall_field, .summon_cast, .ult_burst, .ult_control => if (!zon_handled) {
                signature(v, hs.kind, hit, size, d.crit, false);
                fanHit(v, hit, hit_p, dir3(push), push, size, power, true, d.crit, big, 0);
            },
            else => heroHit(v, st, hit, hit_p, dir3(push), push, size, d.crit),
        }
        return;
    };
    switch (d.dtype) {
        .physical => if (d.basic and sh != null) switch (@backingInt(sh.?.kind)) {
            0 => fanHit(v, hit, hit_p, dir3(push), push, size, power, true, d.crit, big, 1),
            1 => runStrike(v, hit, hit_p, dir3(push), push, size, randLean(v), power, big and power > 0.45, d.crit, 1, strikes[3]),
            2 => runStrike(v, hit, hit_p, dir3(push), push, size, randLean(v), power, big, d.crit, 1, strikes[8]),
            3...10 => |idx| heroHit(v, ([_]data.Style{ .riven_q, .fiora_w, .irelia_q, .camille_w, .darius_w, .mordekaiser_w, .volibear_q, .sett_q })[idx - 3], hit, hit_p, dir3(push), push, size * ([_]f32{ 0.85, 0.85, 0.85, 0.85, 0.90, 0.85, 0.85, 0.90 })[idx - 3], d.crit),
            else => fanHit(v, hit, hit_p, dir3(push), push, size, power, full, d.crit, big, 0),
        } else fanHit(v, hit, hit_p, dir3(push), push, size, power, full, d.crit, big, 0),
        .magic => {
            v.halo(hit, 0.95 * size, k3(style.ui.magic, 1.1), 0.22);
            if (full) v.emit(.{ .kind = .star, .n = 4, .p = hit, .jitter = 0.4 * size, .up = 1.3, .drag = 2, .life = .{ 0.25, 0.55 }, .s0 = 0.17 * size, .col = k3(moon, 1.3), .col2 = style.ui.magic });
        },
        .true_damage => runStrike(v, hit, hit_p, dir3(push), push, size, 1, 0, false, false, 1, .{ .s0 = .{ 0.65, 0.72, 1.95, 0.24, m3(moon, gold, 0.7), 0.95, 0.26 }, .s1 = .{ -0.85, -0.58, 1.45, 0.14, gold, 1.25, 0.22 }, .flash = .{ 0.6, k3(gold, 0.7), 0.14 } }),
    }
}
const hero_tex = blk: {
    var t: [data.core_hero_count][2]vfx.Tex = undefined;
    for (0..data.core_hero_count) |i| {
        const S = @field(vfx.vt, @tagName(@as(data.HeroKind, @fromBackingInt(@intCast(i)))));
        t[i] = .{ tx(S, .hit, .{ .erode = 0.55 }), if (@hasField(S.T, "strike")) tx(S, .strike, .{ .erode = 0.5 }) else tx(S, .slash, .{ .erode = 0.5 }) };
    }
    break :blk t;
};
fn signature(v: *Vfx, k: data.HeroKind, hit: Vec3, size: f32, crit: bool, basic: bool) void {
    const col = data.hero(k).color;
    const big: f32 = if (crit) 1.4 else 1;
    const htx = hero_tex[@backingInt(data.visualBase(k))];
    if (basic) v.sprite(hit, htx[1], 0.6 * size * big, 1.3 * size * big, 0.16, k3(col, 1.1), 0.85, (v.rnd() - 0.5) * 2);
    v.sprite(hit, htx[0], 0.45 * size * big, 1.15 * size * big, 0.17, k3(col, 1.15), 0.95, 0.3);
    if (crit) v.shell(.{ .kind = .sphere, .c = hit, .r = 0.62 * size, .h = 0, .dur = 0.24, .col = k3(col, 1.1), .tex = tx(vfx.vt.shared, .veil, .{ .erode = 0.6, .flow = 1.2 }).masked(tx(vfx.vt.shared, .pan_grain, .{}), .{ .scroll = .{ 0.4, 0.8 } }), .ramp = &vfx.ramp.strike, .s0 = 0.3, .spin = 0.6, .wrap = 2, .rim = 1.4, .seed = v.rnd() });
    v.emit(.{ .kind = .smoke, .n = 1, .p = hit, .up = 0.3, .drag = 3, .life = .{ 0.3, 0.45 }, .s0 = 0.25 * size, .s1 = 0.7 * size, .col = k3(style.mist, 0.7), .alpha = 0.3, .add = 0, .spin = 1, .over = false, .tex = tx(vfx.vt.shared, .dust, .{ .erode = 0.6 }) });
}
fn randLean(v: *Vfx) f32 {
    return if (v.rnd() < 0.5) -1 else 1;
}
pub fn critBurst(v: *Vfx, hit: Vec3, p: Vec2, push: f32, lean: ?f32, size: f32) void {
    const d = dir3(push - (lean orelse randLean(v)) * 0.9).add(.init(0, 0.8, 0)).mul(0.75);
    v.splinter(hit, d, 2.1 * size, 0.30 * size, k3(gold, 1.5), 0.24, .sliver);
    v.splinter(hit, d.mul(-1), 0.8 * size, 0.22 * size, k3(gold, 1.5), 0.18, .sliver);
    v.light(hit, k3(gold, 1.6), 3.5, 0.18);
    chips(v, p, push, 2, style.porcelain, 0.13);
}
const fan_pts = [_][3]f32{ .{ 0.45, 1.00, 0.55 }, .{ -1.25, 0.62, 0.30 }, .{ 2.10, 0.42, 0.50 }, .{ -2.6, 0.30, 0.90 }, .{ 0.35, 0.95, 0.25 }, .{ -1.10, 0.65, 0.65 }, .{ 2.40, 0.45, 0.20 }, .{ 0.20, 1.25, 0.40 }, .{ -0.85, 0.85, 0.70 }, .{ 1.55, 0.55, 0.25 } };
const fan_tbl = [3]struct { off: usize, col: [3]f32, ck: f32, lk: f32, wk: f32, wb: f32, ws: f32, db: f32, ds: f32, flk_b: usize, flk_p: f32, flk_c: [3]f32, flk_s: f32, chip_n: usize, chip_p: f32, chip_sz: f32 }{
    .{ .off = 0, .col = style.ui.physical, .ck = 1.2, .lk = 1.5, .wk = 0.20, .wb = 0.4, .ws = 0.6, .db = 0.16, .ds = 0.05, .flk_b = 2, .flk_p = 4, .flk_c = style.ui.physical, .flk_s = 5, .chip_n = 1, .chip_p = 4, .chip_sz = 0.12 },
    .{ .off = 4, .col = warden_col, .ck = 1.2, .lk = 1.2, .wk = 0.24, .wb = 0.5, .ws = 0.5, .db = 0.18, .ds = 0, .flk_b = 3, .flk_p = 4, .flk_c = warden_col, .flk_s = 5.5, .chip_n = 2, .chip_p = 3, .chip_sz = 0.14 },
    .{ .off = 7, .col = warden_col, .ck = 1.45, .lk = 1.65, .wk = 0.26, .wb = 0, .ws = 1, .db = 0.22, .ds = 0, .flk_b = 5, .flk_p = 5, .flk_c = gold, .flk_s = 6.5, .chip_n = 4, .chip_p = 0, .chip_sz = 0.15 },
};
fn fanHit(v: *Vfx, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, power: f32, full: bool, crit: bool, big: bool, idx: usize) void {
    const s = fan_tbl[idx];
    const lean = randLean(v);
    const n: usize = if (idx > 0) 3 else if (!full) 1 else if (power > 0.45) 4 else 2;
    for (fan_pts[s.off .. s.off + n]) |f| v.splinter(hit, aim3(push + lean * f[0], f[2]), s.lk * size * f[1], s.wk * size * (s.wb + s.ws * f[1]), k3(s.col, s.ck), s.db + s.ds * f[1], .sliver);
    if (full) v.flecks(hit, fwd, s.flk_b + @as(usize, @intFromFloat(power * s.flk_p)), s.flk_c, s.flk_s);
    if (idx == 1) v.emit(.{ .kind = .smoke, .n = 2, .p = hit, .dir = fwd, .speed = .{ 0.8, 2.0 }, .spread = 0.5, .up = 0.4, .drag = 3.5, .life = .{ 0.28, 0.48 }, .s0 = 0.22 * size, .s1 = 0.58 * size, .col = k3(style.mist, 0.7), .alpha = 0.28, .add = 0, .over = false });
    if (idx == 2) v.flash(hit, 0.85 * size, warden_col, 0.15);
    if (big and (idx > 0 or (full and power > 0.35))) chips(v, p, push, s.chip_n + @as(usize, @intFromFloat(power * s.chip_p)), style.clay, s.chip_sz);
    if (idx == 2 and big) chips(v, p, push, 1, style.porcelain, 0.14);
    if (crit) critBurst(v, hit, p, push, lean, size);
}
const strikes = [11]Strike{
    .{ .halo = .{ 1.15, warden_col, 1.4, 0.20 }, .flash = .{ 1.05, warden_col, 0.18 }, .light = .{ warden_col, 2.5, 4.5, 0.22 }, .flecks = .{ 9, 0, warden_col, 8, 0 }, .smoke = .{ 4, 2.0, 4.5, 0.35, 0.6, 3, 0.35, 0.6, 0.32, 0.85, style.mist, 0.75, 0.32, 0, false, null }, .chip0 = .{ 5, 0, false, style.clay, 0.16, false }, .rubble = true },
    .{ .halo = .{ 1.35, gold, 1.6, 0.24 }, .flash = .{ 0.9, gold, 0.16 }, .flecks = .{ 6, 0, gold, 6, 1 }, .chip0 = .{ 3, 0, false, style.clay, 0.13, true } },
    .{ .s0 = .{ 0.6, 0.7, 2.1, 0.28, gold, 1.6, 0.24 }, .s1 = .{ -0.8, -0.5, 1.7, 0.24, warden_col, 1.5, 0.22 }, .halo = .{ 1.3, warden_col, 1.4, 0.22 }, .flash = .{ 1.2, gold, 0.20 }, .flecks = .{ 10, 0, gold, 9, 0 }, .chip0 = .{ 5, 0, false, style.clay, 0.16, false }, .chip1 = .{ 2, style.porcelain, 0.15 } },
    .{ .s0 = .{ 1.1, 0.65, 1.65, 0.14, moon, 1.4, 0.18 }, .s1 = .{ 1.15, 0.65, 1.35, 0.08, ash_col, 1.3, 0.20 }, .lean_slash = true, .k_scale = false, .spark = .{ 4, 3, 0.22, 0, 1.2, true, 0.6, 2.2, 0.45, 3.5, 1.8, 0.30, 0.65, 0.035, style.ash, 1.15 }, .chip0 = .{ 1, 0, true, style.clay, 0.10, false }, .crit_k = 1.0 },
    .{ .s0 = .{ 0.95, 0.75, 2.15, 0.18, moon, 1.6, 0.22 }, .s1 = .{ 1.0, 0.75, 2.35, 0.26, ash_col, 1.5, 0.25 }, .lean_slash = true, .flash = .{ 0.85, ash_col, 0.15 }, .flecks = .{ 6, 0, ash_col, 6.5, 0 }, .spark = .{ 8, 0, 0.28, 0, 1.1, true, 0.8, 2.8, 0.5, 3.2, 1.6, 0.4, 0.8, 0.04, style.ash, 1.25 }, .chip0 = .{ 2, 0, true, style.clay, 0.11, false }, .crit_k = 1.1 },
    .{ .s0 = .{ 0, 0.18, 1.95, 0.16, moon, 1.5, 0.20 }, .s1 = .{ 0.12, -0.15, 1.65, 0.12, ash_col, 1.5, 0.22 }, .tang_slash = true, .flecks = .{ 6, 0, m3(ash_col, moon, 0.4), 7, 2 }, .spark = .{ 6, 0, 0.25, 0, pi * 0.5, false, 1.0, 3.0, 0.4, 3.0, 1.8, 0.35, 0.7, 0.035, style.ash, 1.2 }, .crit_k = 1.0 },
    .{ .s0 = .{ 0.25, 0.45, 2.0, 0.16, moon, 1.55, 0.22 }, .s1 = .{ -0.35, -0.40, 1.8, 0.14, ash_col, 1.55, 0.24 }, .flash = .{ 0.9, ash_col, 0.16 }, .sliver = .{ 7, 0.2, 5, 9, 0.25, 6, 0.14, 0.24, 0.045, m3(ash_col, moon, 0.5), 1.7, 0.05 }, .spark = .{ 8, 0, 0.25, 0.8, 0, false, 1.5, 4.0, 0.35, 3.5, 2.0, 0.35, 0.65, 0.035, style.ash, 1.2 } },
    .{ .s0 = .{ 0.75, 0.85, 2.25, 0.20, moon, 1.6, 0.26 }, .s1 = .{ 0.78, 0.85, 2.50, 0.28, ash_col, 1.5, 0.30 }, .lean_slash = true, .slash_k = true, .halo = .{ 1.05, ash_col, 1.4, 0.22 }, .flash = .{ 0.95, ash_col, 0.16 }, .light = .{ ash_col, 2.2, 4.5, 0.24 }, .star = .{ 5, 0.35, 1.1, 2.5, 0.22, 0.48, 0.15, moon, 1.5, ash_col }, .spark = .{ 7, 0, 0.3, 0.9, 0, false, 0.5, 2.5, 0.5, 3.0, 1.6, 0.4, 0.8, 0.04, style.ash, 1.25 } },
    .{ .s0 = .{ 0.9, 0.55, 1.95, 0.24, ink, 0.9, 0.22 }, .s1 = .{ 0.9, 0.55, 1.85, 0.18, style.vfx_pal.blood, 1.5, 0.20 }, .lean_slash = true, .flecks = .{ 5, 4, style.vfx_pal.orange_fire, 7, 0 }, .chip0 = .{ 2, 0, true, style.soot, 0.12, false }, .crit_k = 1.0 },
    .{ .s0 = .{ 0.7, 0.85, 2.4, 0.34, ink, 0.95, 0.26 }, .s1 = .{ 0.7, 0.85, 2.3, 0.26, style.vfx_pal.blood, 1.7, 0.24 }, .s2 = .{ -0.6, -0.45, 1.9, 0.18, style.vfx_pal.orange_fire, 1.6, 0.22 }, .flash = .{ 1.15, style.vfx_pal.orange_fire, 0.18 }, .flecks = .{ 10, 0, style.vfx_pal.blood, 8.5, 0 }, .smoke = .{ 3, 1.5, 3.0, 1, 0, 2.8, 0.25, 0.45, 0.28, 0.72, ink, 0.95, 0.44, 0, null, null }, .chip0 = .{ 3, 0, true, style.soot, 0.14, false }, .crit_k = 1.15 },
    .{ .halo = .{ 1.05, style.vfx_pal.blood, 1.5, 0.22 }, .flash = .{ 0.95, style.vfx_pal.orange_fire, 0.18 }, .flecks = .{ 8, 0, style.vfx_pal.orange_fire, 7, 0 }, .smoke = .{ 3, 1.2, 2.5, 1, 0, 2.8, 0.25, 0.45, 0.26, 0.68, ink, 0.95, 0.45, 0, null, null }, .chip0 = .{ 2, 0, false, style.soot, 0.12, false } },
};
fn aatroxPassive(v: *Vfx, g: *game.Game, src: game.Entity, hit: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, crit: bool) void {
    runStrike(v, hit, p, fwd, push, size, 1, 0, false, crit, 1, .{ .s0 = .{ 0.15, 0.35, 2.35, 0.30, ink, 0.95, 0.24 }, .s1 = .{ 0.15, 0.35, 2.25, 0.22, style.vfx_pal.blood, 1.75, 0.22 }, .s2 = .{ -0.55, -0.35, 1.65, 0.14, style.vfx_pal.orange_fire, 1.6, 0.18 }, .flash = .{ 1.1, style.vfx_pal.orange_fire, 0.18 }, .flecks = .{ 8, 0, style.vfx_pal.blood, 7.5, 0 }, .smoke = .{ 3, 1.5, 3.0, 0.4, 0, 2.8, 0.24, 0.45, 0.26, 0.68, ink, 0.95, 0.45, 0, null, null }, .crit_k = 1.0 });
    v.emit(.{ .kind = .sliver, .n = 7, .p = hit, .jitter = 0.22, .dir = fwd, .speed = .{ 4.5, 8.5 }, .spread = 0.48, .grav = 9.0, .drag = 2.0, .life = .{ 0.22, 0.38 }, .s0 = 0.085, .col = k3(style.vfx_pal.dark_red, 1.4), .col2 = style.vfx_pal.blood, .stretch = 0.04, .add = 0 });
    if (g.w.get(src, .pos)) |sp| {
        const dst_p = at(sp.p.mul(toM), 1.25);
        const delta = dst_p.sub(hit);
        const dist = delta.len();
        if (dist > 0.15) {
            const fly_t = std.math.clamp(dist / 10.5, 0.20, 0.36);
            const spd = dist / fly_t;
            const d = delta.mul(1.0 / dist);
            v.emit(.{ .kind = .glow, .n = 1, .p = hit, .dir = d, .speed = .{ spd, spd }, .spread = 0, .drag = 0.1, .life = .{ fly_t, fly_t }, .s0 = 0.28, .s1 = 0.14, .col = k3(style.vfx_pal.emerald, 2.0), .col2 = style.vfx_pal.jade, .stretch = 0.04 });
            v.emit(.{ .kind = .spark, .n = 8, .p = hit, .jitter = 0.20, .dir = d, .speed = .{ spd * 0.85, spd * 1.15 }, .spread = 0.10, .drag = 0.2, .life = .{ fly_t * 0.85, fly_t * 1.05 }, .s0 = 0.075, .s1 = 0.02, .col = k3(style.vfx_pal.jade, 1.9), .col2 = style.vfx_pal.emerald, .stretch = 0.045 });
        }
        v.flash(dst_p, 0.85, style.vfx_pal.emerald, 0.24);
        v.motes(dst_p, 6, 0.45, style.vfx_pal.jade, 1.9);
    }
}
fn chips(v: *Vfx, p: Vec2, push: f32, n: usize, col: [3]f32, size: f32) void {
    for (0..n) |_| v.prop(.{ .kind = .sherd, .p = at(p, 0.9), .v = dir3(push + (v.rnd() - 0.5) * 1.5).mul(1.6 + 2.6 * v.rnd()).add(.init(0, 1.5 + 2 * v.rnd(), 0)), .s = .init(size * (0.45 + v.rnd()), size * (0.45 + v.rnd()), size * (0.45 + v.rnd())), .col = col, .yaw = push + (v.rnd() - 0.5) * 1.5, .roll = v.rnd() * 6, .spin = (v.rnd() - 0.5) * 16, .dur = 0.8 + v.rnd() * 0.4, .spike = false });
}
