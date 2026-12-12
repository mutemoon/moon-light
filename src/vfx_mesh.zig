const std = @import("std");
const math = @import("math");
const Vec3 = math.Vec3;
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const scene = @import("gfx/scene.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
pub const Kind = enum { dome, sphere, pillar, blade, curtain, wall, flat_quad, tornado, beam, ring_band, spire, wave_barrel, spiked_wheel };
pub const Shell = struct { kind: Kind, c: Vec3, r: f32, h: f32, dir: f32 = 0, half: f32 = 1.2, tilt: f32 = 0, roll: f32 = 0, ground_rest: bool = false, pitch_roll: f32 = 0, t: f32 = 0, dur: f32, delay: f32 = 0, col: [3]f32, col2: ?[3]f32 = null, a: f32 = 1, tex: vfx.Tex, ramp: *const vfx.Ramp = &vfx.ramp.bloom, s0: f32 = 0.7, spin: f32 = 0, wrap: f32 = 2, rim: f32 = 1, ink: bool = false, dark_core: bool = false, seed: f32 = 0 };
const nu = 28;
const nv = 7;

fn placeSphereLocal(s: *const Shell, fwd: Vec3, k: f32, loc_in: Vec3) Vec3 {
    const base = s.c.add(.init(0, if (s.ground_rest) s.r * k else 0, 0));
    if (s.pitch_roll == 0) return base.add(loc_in);
    const right = Vec3.init(-fwd.z, 0, fwd.x);
    const df = loc_in.x * fwd.x + loc_in.z * fwd.z;
    const ca = @cos(s.pitch_roll);
    const sa = @sin(s.pitch_roll);
    return base.add(fwd.mul(df * ca + loc_in.y * sa).add(.init(0, -df * sa + loc_in.y * ca, 0)).add(right.mul(loc_in.x * right.x + loc_in.z * right.z)));
}
fn point(s: *const Shell, u: f32, v: f32, k: f32) Vec3 {
    const th = u * std.math.tau;
    const fwd = vfx.dir3(s.dir);
    const right = Vec3.init(-fwd.z, 0, fwd.x);
    switch (s.kind) {
        .dome => {
            const ph = v * std.math.pi * 0.5;
            return s.c.add(.init(@cos(th) * @sin(ph) * s.r * k, @cos(ph) * s.h * k, @sin(th) * @sin(ph) * s.r * k));
        },
        .sphere => {
            const ph = v * std.math.pi;
            return placeSphereLocal(s, fwd, k, Vec3.init(@cos(th) * @sin(ph) * s.r * k, @cos(ph) * s.r * k, @sin(th) * @sin(ph) * s.r * k));
        },
        .pillar => {
            const rr = s.r * k * (0.62 + 0.38 * v * v);
            return s.c.add(.init(@cos(th) * rr, s.h * (1 - v), @sin(th) * rr));
        },
        .blade => {
            const off = (u - 0.5) * 2 * s.half;
            const rr = s.r * k * (1 - s.h * v);
            const side_ccw = vfx.dir3(s.dir + std.math.pi * 0.5);
            const cr = @cos(s.roll);
            const sr = @sin(s.roll);
            return s.c.add(fwd.mul(@cos(off) * rr)).add(side_ccw.mul(cr).add(.init(0, sr, 0)).mul(@sin(off) * rr)).add(Vec3.init(0, cr, 0).sub(side_ccw.mul(sr)).mul(s.tilt * off - 0.12 * v * s.r));
        },
        .curtain, .wall => return s.c.add(right.mul((u - 0.5) * 2.0 * s.r * k)).add(fwd.mul(if (s.kind == .curtain) @cos((u - 0.5) * std.math.pi) * s.r * k * 0.28 else 0)).add(.init(0, s.h * (1 - v), 0)),
        .flat_quad => return s.c.add(fwd.mul((u - 0.5) * 2.0 * s.r * k)).add(right.mul((v - 0.5) * 2.0 * (if (s.h > 0.01) s.h else s.r) * k)),
        .tornado => {
            const t2 = th + (1 - v) * 2.4;
            const rr = s.r * k * (0.34 + 0.82 * (1 - v) * (1 - v));
            return s.c.add(.init(@cos(t2) * rr, s.h * (1 - v), @sin(t2) * rr));
        },
        .beam => {
            const rr = s.r * (0.72 + 0.28 * @sin(v * std.math.pi));
            return s.c.add(fwd.mul((1 - v) * s.h * k)).add(right.mul(@cos(th) * rr)).add(.init(0, @sin(th) * rr, 0));
        },
        .ring_band => {
            const lz = @sin(th) * s.r * k;
            const ly = (0.5 - v) * s.h * k;
            return s.c.add(fwd.mul(@cos(th) * s.r * k)).add(right.mul(lz * @cos(s.tilt) - ly * @sin(s.tilt))).add(.init(0, lz * @sin(s.tilt) + ly * @cos(s.tilt), 0));
        },
        .spire => {
            const rr = s.r * k * (0.04 + 0.96 * v) * (0.84 + 0.16 * @abs(@cos(th * 3.0)));
            return s.c.add(.init(@cos(th) * rr, s.h * k * (1 - v), @sin(th) * rr)).add(fwd.mul((1 - v) * s.tilt));
        },
        .wave_barrel => {
            const w_frac = (u - 0.5) * 2.0;
            const depth = @max(s.h * 1.45, s.r * 0.45) * k;
            const drop: f32 = if (v < 0.22) ((0.22 - v) / 0.22) * ((0.22 - v) / 0.22) * s.h * 0.26 * k else 0;
            return s.c.add(right.mul(w_frac * s.r * k)).add(fwd.mul(depth * (0.58 - 1.40 * v + 0.18 * @sin(v * std.math.pi)) - w_frac * w_frac * depth * 0.18)).add(.init(0, @max(0.04, s.h * k * (0.72 + 0.28 * @cos(w_frac * std.math.pi * 0.5)) * @sin(std.math.clamp(1.0 - v * 0.88, 0.0, 1.0) * std.math.pi * 0.62) - drop), 0));
        },
        .spiked_wheel => {
            const ridge_raw = @max(@cos(th * 8.0), 0.0);
            const rr = s.r * k * (0.76 + 0.24 * @sin(v * std.math.pi) + 0.34 * ridge_raw * ridge_raw * ridge_raw * ridge_raw * @max(1.0 - @abs(v - 0.5) * 1.35, 0.0));
            return placeSphereLocal(s, fwd, k, fwd.mul(@cos(th) * rr).add(.init(0, @sin(th) * rr, 0)).add(right.mul((v - 0.5) * 2.0 * (if (s.h > 0.05) s.h * 0.5 else s.r * 0.65) * k)));
        },
    }
}
pub fn draw(b: Builder, s: *const Shell, t: f32, time: f32) void {
    const kk = s.ramp.at(t);
    const k = s.s0 + (1 - s.s0) * kk.s;
    const col = vfx.k3(vfx.m3(s.col, s.col2 orelse vfx.cool(s.col), kk.h), kk.k);
    const al = s.a * kk.a;
    if (al <= 0.004) return;
    const ctr: Vec3 = switch (s.kind) {
        .pillar, .curtain, .wall, .tornado, .spire, .wave_barrel => s.c.add(.init(0, s.h * 0.5, 0)),
        .sphere, .spiked_wheel => if (s.ground_rest) s.c.add(.init(0, s.r, 0)) else s.c,
        .blade => s.c.add(.init(0, -s.r, 0)),
        .beam => s.c.add(vfx.dir3(s.dir).mul(s.h * 0.5)),
        else => s.c,
    };
    const half_u = s.kind == .blade or s.kind == .curtain or s.kind == .wall or s.kind == .flat_quad;
    const nuf: f32 = if (half_u) nu / 2 else nu;
    const span: f32 = if (half_u or s.kind == .wave_barrel) 1 else s.wrap;
    const rim_w: f32 = if (s.dark_core) -(10.0 + @max(s.rim, 0.01)) else if (s.kind == .flat_quad) (if (s.ink) -1e-4 else 0.0) else if (s.ink) -@max(s.rim, 0.01) else s.rim;
    for (0..nv) |j| {
        const va = @as(f32, @floatFromInt(j)) / nv;
        const vb = @as(f32, @floatFromInt(j + 1)) / nv;
        for (0..@intFromFloat(nuf)) |i| {
            const ua = @as(f32, @floatFromInt(i)) / nuf;
            const ub = @as(f32, @floatFromInt(i + 1)) / nuf;
            if (!vfx.addRibbon(b, point(s, ua, va, k), point(s, ua, vb, k), point(s, ub, va, k), point(s, ub, vb, k), ua * span + s.spin * time, ub * span + s.spin * time, .{ col[0], col[1], col[2], al }, s.tex.pack(), .{ t, s.seed, va, vb }, .{ ctr.x, ctr.y, ctr.z, rim_w }, s.tex.pack2())) return;
        }
    }
}
pub fn step(pool: anytype, b: Builder, dt: f32, time: f32) void {
    pool.step(.{ .b = b, .dt = dt, .time = time }, struct {
        fn f(cx: anytype, s: *Shell) bool {
            if (vfx.delayed(&s.delay, cx.dt)) return true;
            s.t += cx.dt;
            if (s.t >= s.dur) return false;
            draw(cx.b, s, std.math.clamp(s.t / s.dur, 0, 1), cx.time);
            return true;
        }
    }.f);
}
pub const Beam = struct { owner: game.Entity = .none, p0: Vec3 = .{}, p1: Vec3 = .{}, bind_weapon: bool = false, shift0: f32 = 0.22, shift1: f32 = 0.62, r: f32 = 0.16, core_r: f32 = 0.058, t: f32 = 0, dur: f32 = 0.45, col: [3]f32, col2: [3]f32, core_col: [3]f32, tex: vfx.Tex, seed: f32 = 0, fallback_dir: f32 = 0 };

pub fn resolveBeamAnchor(bm: *Beam, grip: Vec3, tip: Vec3, chest: Vec3) void {
    const blade = tip.sub(grip);
    const blade_len = blade.len();
    if (blade_len <= 0.05) {
        bm.p0 = tip;
        return;
    }
    const bdir = blade.mul(1.0 / blade_len);
    const proj = bm.p1.sub(grip).dot(bdir);
    if (proj < 0.25) {
        const d_flat = bm.p1.sub(chest);
        bm.p0 = grip.add(bdir.mul(0.50 * blade_len));
        bm.p1 = bm.p0.add((if (d_flat.len() > 0.05) d_flat.norm() else bdir).mul(1.65));
    } else {
        bm.p0 = grip.add(blade.mul(std.math.clamp((proj - 0.85) / blade_len, 0.52, 0.96)));
        const span = bm.p1.sub(bm.p0);
        bm.p1 = bm.p0.add((if (span.len() > 0.15 and span.dot(bdir) > 0.0) span.mul(1.0 / span.len()) else bdir).mul(@max(span.len() + 0.55, 1.65)));
    }
}
pub fn drawBeam(b: Builder, bm: *const Beam) void {
    const u = std.math.clamp(bm.t / @max(bm.dur, 0.01), 0.0, 1.0);
    const raw = bm.p1.sub(bm.p0);
    if (raw.len() <= 0.05) return;
    const dir = raw.mul(1.0 / raw.len());
    const adv = 1.0 - (1.0 - u) * (1.0 - u);
    const p0 = bm.p0.add(dir.mul(bm.shift0 * adv));
    const seg = bm.p1.add(dir.mul(bm.shift1 * adv)).sub(p0);
    const seg_len = seg.len();
    const fade: f32 = if (u <= 0.42) 1.0 - 0.08 * (u / 0.42) else 0.92 * (1.0 - std.math.pow(f32, (u - 0.42) / 0.58, 1.25));
    if (seg_len <= 0.05 or fade <= 0.004) return;
    const ax = seg.mul(1.0 / seg_len);
    const ctr = p0.add(seg.mul(0.5));
    const outer_w = bm.r * (1.0 - 0.22 * u);
    for ([_]struct { w: f32, c: [3]f32, a: f32, param: [4]f32, tx: [4]f32, tx2: [4]f32 }{
        .{ .w = outer_w * 0.72, .c = vfx.k3(bm.col2, 0.32), .a = fade * 0.85, .param = .{ 1, 0, u, 0 }, .tx = .{ -1, 0, 0, 0 }, .tx2 = .{ -1, 0, 0, 1 } },
        .{ .w = outer_w, .c = vfx.k3(vfx.m3(bm.col, bm.col2, u * 0.70), 1.65 - 0.45 * u), .a = fade, .param = .{ 0, bm.seed, u, 0.35 }, .tx = bm.tex.pack(), .tx2 = bm.tex.pack2() },
        .{ .w = bm.core_r * (1.0 - 0.34 * u), .c = vfx.k3(vfx.m3(bm.core_col, bm.col, @min(u * 0.75, 1.0)), 2.60 - 0.80 * u), .a = fade, .param = .{ 1, 0, u, 0.95 }, .tx = .{ -1, 0, 0, 0 }, .tx2 = .{ -1, 0, 0, 1 } },
    }) |ps| {
        const h = ax.mul(@max(0.02, seg_len * 0.5 - ps.w));
        vfx.addParticle(b, true, .{ ctr.x, ctr.y, ctr.z, ps.w }, .{ ps.c[0], ps.c[1], ps.c[2], ps.a }, .{ h.x, h.y, h.z, 0 }, ps.param, ps.tx, ps.tx2);
    }
    b.light(p0.add(seg.mul(0.55)), vfx.k3(bm.col, 1.35 * fade), 4.0);
}
pub fn stepBeams(pool: anytype, b: Builder, dt: f32, anims: *anim.Anim) void {
    pool.step(.{ .b = b, .dt = dt, .anims = anims }, struct {
        fn f(cx: anytype, bm: *Beam) bool {
            if (bm.bind_weapon) {
                bm.bind_weapon = false;
                if (if (!bm.owner.isNone()) cx.anims.get(bm.owner).out else null) |o| resolveBeamAnchor(bm, o.grip, o.head, o.chest) else bm.p0 = bm.p0.add(vfx.dir3(bm.fallback_dir).mul(1.25));
            }
            if (bm.t >= bm.dur) return false;
            drawBeam(cx.b, bm);
            bm.t += cx.dt;
            return true;
        }
    }.f);
}
test "vfx_mesh: Beam anchors from forward blade/tip, spans across enemy, and advances forward" {
    const style = @import("style.zig");
    var sc: scene.Scene = .{};
    defer sc.deinit(std.testing.allocator);
    const chest: Vec3 = .init(0, 1.4, 0);
    const grip: Vec3 = .init(1.1, 1.5, 0);
    const tip: Vec3 = .init(3.0, 1.5, 0);
    var bm_far: Beam = .{ .p1 = .init(4.5, 1.25, 0), .col = style.gold, .col2 = style.gold, .core_col = style.moon, .tex = .{ .layer = 0 } };
    resolveBeamAnchor(&bm_far, grip, tip, chest);
    try std.testing.expect(bm_far.p0.x > grip.x + 1.7 and bm_far.p0.x <= tip.x);
    var bm_mid: Beam = .{ .p1 = .init(2.45, 1.5, 0), .col = style.gold, .col2 = style.gold, .core_col = style.moon, .tex = .{ .layer = 0 } };
    resolveBeamAnchor(&bm_mid, grip, tip, chest);
    try std.testing.expect(bm_mid.p0.x >= grip.x + (tip.x - grip.x) * 0.50 and bm_mid.p1.dist(bm_mid.p0) >= 1.60 and bm_mid.p0.x > chest.x + 1.5);
    drawBeam(.{ .gpa = std.testing.allocator, .s = &sc }, &bm_mid);
    try std.testing.expect(sc.particles_top.items.len == 3 and sc.lights.items.len == 1);
    const x0 = sc.particles_top.items[0].pos_size[0];
    bm_mid.t = bm_mid.dur * 0.5;
    drawBeam(.{ .gpa = std.testing.allocator, .s = &sc }, &bm_mid);
    try std.testing.expect(sc.particles_top.items.len == 6 and sc.particles_top.items[3].pos_size[0] > x0);
}
test "vfx_mesh: all 10 shell kinds evaluate to finite points" {
    const tex: vfx.Tex = .{ .layer = 0, .toon = true, .distort = true };
    try std.testing.expect(tex.pack2()[3] < 0);
    for (std.enums.values(Kind)) |kd| {
        const sh: Shell = .{ .kind = kd, .c = .init(1, 2, -3), .r = 2.0, .h = 1.5, .dir = 0.5, .tilt = 0.4, .dur = 1.0, .col = .{ 1, 0.5, 0.2 }, .tex = tex, .ink = true };
        for ([_]f32{ 0, 0.5, 1 }) |u| for ([_]f32{ 0, 0.5, 1 }) |v| try std.testing.expect(std.math.isFinite(point(&sh, u, v, 1.0).x) and std.math.isFinite(point(&sh, u, v, 1.0).y) and std.math.isFinite(point(&sh, u, v, 1.0).z));
    }
}
