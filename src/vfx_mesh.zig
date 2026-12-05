//! Mesh effects: textured 3D shells (dome, sphere, pillar, blade) drawn as grids of ribbon quads.
//! Same pipeline as weapon trails (ribbon.vert/frag): texture uv on the surface, life curve, dissolve, grazing rim.
const std = @import("std");
const math = @import("math");
const Vec3 = math.Vec3;
const scene = @import("gfx/scene.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");

pub const Kind = enum {
    /// Half sphere on the ground, pole at `c + h`.
    dome,
    /// Full sphere centred on `c` (texture base band at the bottom).
    sphere,
    /// Upright cylinder narrowing toward its top.
    pillar,
    /// Tilted conical slice around `c` facing `dir`: a solid sword arc.
    blade,
    /// Upright curved barrier curtain centered on `c` facing `dir` (`r` half-width, `h` height).
    curtain,
    /// Helical flaring cyclone funnel over `c` (`r` top radius, `h` height).
    tornado,
    /// 3D beam cylinder from `c` along `dir` (`r` beam radius, `h` length).
    beam,
    /// Tilted 3D floating halo ribbon centered on `c` (`r` radius, `h` band width, `tilt` radians).
    ring_band,
};

/// v = 0 is the shell's top or outer edge, v = 1 its base (the texture's hot band). u runs around (or across a blade).
pub const Shell = struct {
    kind: Kind,
    c: Vec3,
    r: f32,
    /// Dome/pillar height; blade thickness (outer to inner, as a fraction of r).
    h: f32,
    /// Blade facing (radians, ground plane) and half arc; blade slant (rise per radian across the arc).
    dir: f32 = 0,
    half: f32 = 1.2,
    tilt: f32 = 0,
    t: f32 = 0,
    dur: f32,
    delay: f32 = 0,
    col: [3]f32,
    /// What the ramp's `h` cools toward; default `vfx.cool(col)`.
    col2: ?[3]f32 = null,
    a: f32 = 1,
    tex: vfx.Tex,
    ramp: *const vfx.Ramp = &vfx.ramp.bloom,
    /// Size at ramp s = 0, as a fraction of the full shell.
    s0: f32 = 0.7,
    /// Texture u turns per second; repeats of the texture around.
    spin: f32 = 0,
    wrap: f32 = 2,
    /// Grazing-angle glow strength.
    rim: f32 = 1,
    /// Ink-underlaid cel outline blend on ribbon.frag (premultiplied ink edge + bright inner core).
    ink: bool = false,
    seed: f32 = 0,
};

const nu = 28;
const nv = 7;

fn point(s: *const Shell, u: f32, v: f32, k: f32) Vec3 {
    const tau = std.math.tau;
    switch (s.kind) {
        .dome => {
            const th = u * tau;
            const ph = v * std.math.pi * 0.5;
            return s.c.add(.init(@cos(th) * @sin(ph) * s.r * k, @cos(ph) * s.h * k, @sin(th) * @sin(ph) * s.r * k));
        },
        .sphere => {
            const th = u * tau;
            const ph = v * std.math.pi;
            return s.c.add(.init(@cos(th) * @sin(ph) * s.r * k, @cos(ph) * s.r * k, @sin(th) * @sin(ph) * s.r * k));
        },
        .pillar => {
            const th = u * tau;
            const rr = s.r * k * (0.62 + 0.38 * v * v);
            return s.c.add(.init(@cos(th) * rr, s.h * (1 - v), @sin(th) * rr));
        },
        .blade => {
            const off = (u - 0.5) * 2 * s.half;
            const a = s.dir + off;
            const rr = s.r * k * (1 - s.h * v);
            // Thicker at mid-arc, thin at both tips; the inner edge sags toward the ground.
            return s.c.add(vfx.dir3(a).mul(rr)).add(.init(0, s.tilt * off - 0.12 * v * s.r, 0));
        },
        .curtain => {
            const lat = (u - 0.5) * 2.0 * s.r * k;
            const bow = @cos((u - 0.5) * std.math.pi) * s.r * k * 0.28;
            const fwd = vfx.dir3(s.dir);
            const right = vfx.dir3(s.dir - std.math.pi * 0.5);
            return s.c.add(right.mul(lat)).add(fwd.mul(bow)).add(.init(0, s.h * (1 - v), 0));
        },
        .tornado => {
            const th = u * tau + (1 - v) * 2.4;
            const rr = s.r * k * (0.34 + 0.82 * (1 - v) * (1 - v));
            return s.c.add(.init(@cos(th) * rr, s.h * (1 - v), @sin(th) * rr));
        },
        .beam => {
            const th = u * tau;
            const fwd = vfx.dir3(s.dir);
            const right = vfx.dir3(s.dir - std.math.pi * 0.5);
            const rr = s.r * (0.72 + 0.28 * @sin(v * std.math.pi));
            const along = (1 - v) * s.h * k;
            return s.c.add(fwd.mul(along)).add(right.mul(@cos(th) * rr)).add(.init(0, @sin(th) * rr, 0));
        },
        .ring_band => {
            const th = u * tau;
            const fwd = vfx.dir3(s.dir);
            const right = vfx.dir3(s.dir - std.math.pi * 0.5);
            const lx = @cos(th) * s.r * k;
            const lz = @sin(th) * s.r * k;
            const ly = (0.5 - v) * s.h * k;
            const cs = @cos(s.tilt);
            const sn = @sin(s.tilt);
            return s.c.add(fwd.mul(lx)).add(right.mul(lz * cs - ly * sn)).add(.init(0, lz * sn + ly * cs, 0));
        },
    }
}

/// Appends one shell at life `t` (0..1) as nu x nv quads.
pub fn draw(b: Builder, s: *const Shell, t: f32, time: f32) void {
    const kk = s.ramp.at(t);
    const k = s.s0 + (1 - s.s0) * kk.s;
    const c2 = s.col2 orelse vfx.cool(s.col);
    const col = vfx.k3(vfx.m3(s.col, c2, kk.h), kk.k);
    const al = s.a * kk.a;
    if (al <= 0.004) return;
    const ctr: Vec3 = switch (s.kind) {
        .pillar, .curtain, .tornado => s.c.add(.init(0, s.h * 0.5, 0)),
        .blade => s.c.add(.init(0, -s.r, 0)),
        .beam => s.c.add(vfx.dir3(s.dir).mul(s.h * 0.5)),
        else => s.c,
    };
    const u_off = s.spin * time;
    const nuf: f32 = if (s.kind == .blade or s.kind == .curtain) nu / 2 else nu;
    const n: usize = @intFromFloat(nuf);
    const span: f32 = if (s.kind == .blade or s.kind == .curtain) 1 else s.wrap;
    const rim_w: f32 = if (s.ink) -@max(s.rim, 0.01) else s.rim;
    for (0..nv) |j| {
        const va = @as(f32, @floatFromInt(j)) / nv;
        const vb = @as(f32, @floatFromInt(j + 1)) / nv;
        for (0..n) |i| {
            const ua = @as(f32, @floatFromInt(i)) / nuf;
            const ub = @as(f32, @floatFromInt(i + 1)) / nuf;
            const pa = point(s, ua, va, k);
            const pb = point(s, ua, vb, k);
            const pc = point(s, ub, va, k);
            const pd = point(s, ub, vb, k);
            const ta = ua * span + u_off;
            const tc = ub * span + u_off;
            b.s.ribbons.append(b.gpa, .{
                .a = .{ pa.x, pa.y, pa.z, ta },
                .b = .{ pb.x, pb.y, pb.z, ta },
                .c = .{ pc.x, pc.y, pc.z, tc },
                .d = .{ pd.x, pd.y, pd.z, tc },
                .color = .{ col[0], col[1], col[2], al },
                .fx = s.tex.pack(),
                .sh = .{ t, s.seed, va, vb },
                .ctr = .{ ctr.x, ctr.y, ctr.z, rim_w },
                .m = s.tex.pack2(),
            }) catch return;
        }
    }
}

/// Ages one-shot shells and draws the live ones; returns the new count.
pub fn step(list: []Shell, n: usize, b: Builder, dt: f32, time: f32) usize {
    var m = n;
    var i: usize = 0;
    while (i < m) {
        const s = &list[i];
        if (s.delay > 0) {
            s.delay -= dt;
            i += 1;
            continue;
        }
        s.t += dt;
        if (s.t >= s.dur) {
            m -= 1;
            list[i] = list[m];
            continue;
        }
        draw(b, s, std.math.clamp(s.t / s.dur, 0, 1), time);
        i += 1;
    }
    return m;
}

test "vfx_mesh: all 8 shell kinds evaluate to finite points" {
    const tex: vfx.Tex = .{ .layer = 0, .toon = true, .distort = true };
    const p2 = tex.pack2();
    try std.testing.expect(p2[3] < 0);
    for (std.enums.values(Kind)) |kd| {
        const sh: Shell = .{ .kind = kd, .c = .init(1, 2, -3), .r = 2.0, .h = 1.5, .dir = 0.5, .tilt = 0.4, .dur = 1.0, .col = .{ 1, 0.5, 0.2 }, .tex = tex, .ink = true };
        for ([_]f32{ 0, 0.5, 1 }) |u| for ([_]f32{ 0, 0.5, 1 }) |v| {
            const pt = point(&sh, u, v, 1.0);
            try std.testing.expect(std.math.isFinite(pt.x) and std.math.isFinite(pt.y) and std.math.isFinite(pt.z));
        };
    }
}
