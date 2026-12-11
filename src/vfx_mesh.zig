const std = @import("std");
const math = @import("math");
const Vec3 = math.Vec3;
const game = @import("sim/game.zig");
const anim = @import("anim.zig");
const scene = @import("gfx/scene.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");

pub const Kind = enum {
    dome,
    sphere,
    pillar,
    blade,
    curtain,
    wall,
    flat_quad,
    tornado,
    beam,
    ring_band,
    spire,
    wave_barrel,
    spiked_wheel,
};

pub const Shell = struct {
    kind: Kind,
    c: Vec3,
    r: f32,
    h: f32,
    dir: f32 = 0,
    half: f32 = 1.2,
    tilt: f32 = 0,
    roll: f32 = 0,
    ground_rest: bool = false,
    pitch_roll: f32 = 0,
    t: f32 = 0,
    dur: f32,
    delay: f32 = 0,
    col: [3]f32,
    col2: ?[3]f32 = null,
    a: f32 = 1,
    tex: vfx.Tex,
    ramp: *const vfx.Ramp = &vfx.ramp.bloom,
    s0: f32 = 0.7,
    spin: f32 = 0,
    wrap: f32 = 2,
    rim: f32 = 1,
    ink: bool = false,
    dark_core: bool = false,
    seed: f32 = 0,
};

const nu = 28;
const nv = 7;

fn rotPitch(local: Vec3, fwd: Vec3, ang: f32) Vec3 {
    const right = Vec3.init(-fwd.z, 0, fwd.x);
    const df = local.x * fwd.x + local.z * fwd.z;
    const du = local.y;
    const dr = local.x * right.x + local.z * right.z;
    const ca = @cos(ang);
    const sa = @sin(ang);
    return fwd.mul(df * ca + du * sa).add(.init(0, -df * sa + du * ca, 0)).add(right.mul(dr));
}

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
            var local = Vec3.init(@cos(th) * @sin(ph) * s.r * k, @cos(ph) * s.r * k, @sin(th) * @sin(ph) * s.r * k);
            if (s.pitch_roll != 0) local = rotPitch(local, vfx.dir3(s.dir), s.pitch_roll);
            const lift: f32 = if (s.ground_rest) s.r * k else 0;
            return s.c.add(.init(0, lift, 0)).add(local);
        },
        .pillar => {
            const th = u * tau;
            const rr = s.r * k * (0.62 + 0.38 * v * v);
            return s.c.add(.init(@cos(th) * rr, s.h * (1 - v), @sin(th) * rr));
        },
        .blade => {
            const off = (u - 0.5) * 2 * s.half;
            const rr = s.r * k * (1 - s.h * v);
            const fwd = vfx.dir3(s.dir);
            const side_ccw = vfx.dir3(s.dir + std.math.pi * 0.5);
            const cr = @cos(s.roll);
            const sr = @sin(s.roll);
            const side_r = side_ccw.mul(cr).add(.init(0, sr, 0));
            const up_r = Vec3.init(0, cr, 0).sub(side_ccw.mul(sr));
            return s.c.add(fwd.mul(@cos(off) * rr)).add(side_r.mul(@sin(off) * rr)).add(up_r.mul(s.tilt * off - 0.12 * v * s.r));
        },
        .curtain => {
            const lat = (u - 0.5) * 2.0 * s.r * k;
            const bow = @cos((u - 0.5) * std.math.pi) * s.r * k * 0.28;
            const fwd = vfx.dir3(s.dir);
            const right = vfx.dir3(s.dir - std.math.pi * 0.5);
            return s.c.add(right.mul(lat)).add(fwd.mul(bow)).add(.init(0, s.h * (1 - v), 0));
        },
        .wall => {
            const lat = (u - 0.5) * 2.0 * s.r * k;
            const right = vfx.dir3(s.dir - std.math.pi * 0.5);
            return s.c.add(right.mul(lat)).add(.init(0, s.h * (1 - v), 0));
        },
        .flat_quad => {
            const fwd = vfx.dir3(s.dir);
            const right = vfx.dir3(s.dir - std.math.pi * 0.5);
            const hw = (if (s.h > 0.01) s.h else s.r) * k;
            return s.c.add(fwd.mul((u - 0.5) * 2.0 * s.r * k)).add(right.mul((v - 0.5) * 2.0 * hw));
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
        .spire => {
            const th = u * tau;
            const facet = 0.84 + 0.16 * @abs(@cos(th * 3.0));
            const rr = s.r * k * (0.04 + 0.96 * v) * facet;
            const lean = (1 - v) * s.tilt;
            const fwd = vfx.dir3(s.dir);
            return s.c.add(.init(@cos(th) * rr, s.h * k * (1 - v), @sin(th) * rr)).add(fwd.mul(lean));
        },
        .wave_barrel => {
            const fwd = vfx.dir3(s.dir);
            const right = Vec3.init(-fwd.z, 0, fwd.x);
            const w_frac = (u - 0.5) * 2.0;
            const lat = w_frac * s.r * k;
            const crown = 0.72 + 0.28 * @cos(w_frac * std.math.pi * 0.5);
            const depth = @max(s.h * 1.45, s.r * 0.45) * k;
            const curl_drop: f32 = if (v < 0.22) ((0.22 - v) / 0.22) * ((0.22 - v) / 0.22) * s.h * 0.26 * k else 0;
            const y = @max(0.04, s.h * k * crown * @sin(std.math.clamp(1.0 - v * 0.88, 0.0, 1.0) * std.math.pi * 0.62) - curl_drop);
            const fwd_off = depth * (0.58 - 1.40 * v + 0.18 * @sin(v * std.math.pi)) - w_frac * w_frac * depth * 0.18;
            return s.c.add(right.mul(lat)).add(fwd.mul(fwd_off)).add(.init(0, y, 0));
        },
        .spiked_wheel => {
            const fwd = vfx.dir3(s.dir);
            const right = Vec3.init(-fwd.z, 0, fwd.x);
            const th = u * tau;
            const hw = if (s.h > 0.05) s.h * 0.5 else s.r * 0.65;
            const ridge_raw = @max(@cos(th * 8.0), 0.0);
            const ridge = ridge_raw * ridge_raw * ridge_raw * ridge_raw * @max(1.0 - @abs(v - 0.5) * 1.35, 0.0);
            const rr = s.r * k * (0.76 + 0.24 * @sin(v * std.math.pi) + 0.34 * ridge);
            var local = fwd.mul(@cos(th) * rr).add(.init(0, @sin(th) * rr, 0)).add(right.mul((v - 0.5) * 2.0 * hw * k));
            if (s.pitch_roll != 0) local = rotPitch(local, fwd, s.pitch_roll);
            const lift: f32 = if (s.ground_rest) s.r * k else 0;
            return s.c.add(.init(0, lift, 0)).add(local);
        },
    }
}

pub fn draw(b: Builder, s: *const Shell, t: f32, time: f32) void {
    const kk = s.ramp.at(t);
    const k = s.s0 + (1 - s.s0) * kk.s;
    const c2 = s.col2 orelse vfx.cool(s.col);
    const col = vfx.k3(vfx.m3(s.col, c2, kk.h), kk.k);
    const al = s.a * kk.a;
    if (al <= 0.004) return;
    const ctr: Vec3 = switch (s.kind) {
        .pillar, .curtain, .wall, .tornado, .spire, .wave_barrel => s.c.add(.init(0, s.h * 0.5, 0)),
        .sphere, .spiked_wheel => if (s.ground_rest) s.c.add(.init(0, s.r, 0)) else s.c,
        .blade => s.c.add(.init(0, -s.r, 0)),
        .beam => s.c.add(vfx.dir3(s.dir).mul(s.h * 0.5)),
        else => s.c,
    };
    const u_off = s.spin * time;
    const nuf: f32 = if (s.kind == .blade or s.kind == .curtain or s.kind == .wall or s.kind == .flat_quad) nu / 2 else nu;
    const n: usize = @intFromFloat(nuf);
    const span: f32 = if (s.kind == .blade or s.kind == .curtain or s.kind == .wall or s.kind == .flat_quad or s.kind == .wave_barrel) 1 else s.wrap;
    const rim_w: f32 = if (s.dark_core) -(10.0 + @max(s.rim, 0.01)) else if (s.kind == .flat_quad) (if (s.ink) -1e-4 else 0.0) else if (s.ink) -@max(s.rim, 0.01) else s.rim;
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

pub const Beam = struct {
    owner: game.Entity = .none,
    p0: Vec3 = .{},
    p1: Vec3 = .{},
    bind_weapon: bool = false,
    shift0: f32 = 0.22,
    shift1: f32 = 0.62,
    r: f32 = 0.16,
    core_r: f32 = 0.058,
    t: f32 = 0,
    dur: f32 = 0.45,
    col: [3]f32,
    col2: [3]f32,
    core_col: [3]f32,
    tex: vfx.Tex,
    seed: f32 = 0,
    fallback_dir: f32 = 0,
};

pub fn resolveBeamAnchor(bm: *Beam, grip: Vec3, tip: Vec3, chest: Vec3) void {
    const blade = tip.sub(grip);
    const blade_len = blade.len();
    if (blade_len > 0.05) {
        const bdir = blade.mul(1.0 / blade_len);
        const proj = bm.p1.sub(grip).dot(bdir);
        if (proj < 0.25) {
            const d_flat = bm.p1.sub(chest);
            const fwd = if (d_flat.len() > 0.05) d_flat.norm() else bdir;
            bm.p0 = grip.add(bdir.mul(0.50 * blade_len));
            bm.p1 = bm.p0.add(fwd.mul(1.65));
        } else {
            const blade_u = std.math.clamp((proj - 0.85) / blade_len, 0.52, 0.96);
            bm.p0 = grip.add(blade.mul(blade_u));
            const span = bm.p1.sub(bm.p0);
            const span_len = span.len();
            const beam_dir = if (span_len > 0.15 and span.dot(bdir) > 0.0) span.mul(1.0 / span_len) else bdir;
            const target_len = @max(span_len + 0.55, 1.65);
            bm.p1 = bm.p0.add(beam_dir.mul(target_len));
        }
        return;
    }
    bm.p0 = tip;
}

pub fn drawBeam(b: Builder, bm: *const Beam) void {
    const u = std.math.clamp(bm.t / @max(bm.dur, 0.01), 0.0, 1.0);
    const raw = bm.p1.sub(bm.p0);
    const raw_len = raw.len();
    if (raw_len <= 0.05) return;
    const dir = raw.mul(1.0 / raw_len);
    const adv = 1.0 - (1.0 - u) * (1.0 - u);
    const p0 = bm.p0.add(dir.mul(bm.shift0 * adv));
    const p1 = bm.p1.add(dir.mul(bm.shift1 * adv));
    const seg = p1.sub(p0);
    const seg_len = seg.len();
    if (seg_len <= 0.05) return;
    const ax = seg.mul(1.0 / seg_len);
    const ctr = p0.add(seg.mul(0.5));

    const fade: f32 = if (u <= 0.42) 1.0 - 0.08 * (u / 0.42) else 0.92 * (1.0 - std.math.pow(f32, (u - 0.42) / 0.58, 1.25));
    if (fade <= 0.004) return;

    const outer_w = bm.r * (1.0 - 0.22 * u);
    const core_w = bm.core_r * (1.0 - 0.34 * u);
    const rim_w = outer_w * 0.72;
    const rim_col = vfx.k3(bm.col2, 0.32);
    const outer_col = vfx.k3(vfx.m3(bm.col, bm.col2, u * 0.70), 1.65 - 0.45 * u);
    const core_col = vfx.k3(vfx.m3(bm.core_col, bm.col, @min(u * 0.75, 1.0)), 2.60 - 0.80 * u);

    const rim_half = ax.mul(@max(0.02, seg_len * 0.5 - rim_w));
    b.s.particles_top.append(b.gpa, .{
        .pos_size = .{ ctr.x, ctr.y, ctr.z, rim_w },
        .color = .{ rim_col[0], rim_col[1], rim_col[2], fade * 0.85 },
        .axis = .{ rim_half.x, rim_half.y, rim_half.z, 0 },
        .param = .{ 1, 0, u, 0.0 },
    }) catch return;

    const outer_half = ax.mul(@max(0.02, seg_len * 0.5 - outer_w));
    b.s.particles_top.append(b.gpa, .{
        .pos_size = .{ ctr.x, ctr.y, ctr.z, outer_w },
        .color = .{ outer_col[0], outer_col[1], outer_col[2], fade },
        .axis = .{ outer_half.x, outer_half.y, outer_half.z, 0 },
        .param = .{ 0, bm.seed, u, 0.35 },
        .tex = bm.tex.pack(),
        .tex2 = bm.tex.pack2(),
    }) catch return;

    const core_half = ax.mul(@max(0.02, seg_len * 0.5 - core_w));
    b.s.particles_top.append(b.gpa, .{
        .pos_size = .{ ctr.x, ctr.y, ctr.z, core_w },
        .color = .{ core_col[0], core_col[1], core_col[2], fade },
        .axis = .{ core_half.x, core_half.y, core_half.z, 0 },
        .param = .{ 1, 0, u, 0.95 },
    }) catch return;

    b.light(p0.add(seg.mul(0.55)), vfx.k3(bm.col, 1.35 * fade), 4.0);
}

pub fn stepBeams(list: []Beam, n: usize, b: Builder, dt: f32, anims: *anim.Anim) usize {
    var m = n;
    var i: usize = 0;
    while (i < m) {
        const bm = &list[i];
        if (bm.bind_weapon) {
            bm.bind_weapon = false;
            const o_opt = if (!bm.owner.isNone()) anims.get(bm.owner).out else null;
            if (o_opt) |o| {
                resolveBeamAnchor(bm, o.grip, o.head, o.chest);
            } else {
                bm.p0 = bm.p0.add(vfx.dir3(bm.fallback_dir).mul(1.25));
            }
        }
        if (bm.t >= bm.dur) {
            m -= 1;
            list[i] = list[m];
            continue;
        }
        drawBeam(b, bm);
        bm.t += dt;
        i += 1;
    }
    return m;
}

test "vfx_mesh: Beam anchors from forward blade/tip, spans across enemy, and advances forward" {
    const style = @import("style.zig");
    var sc: scene.Scene = .{};
    defer sc.deinit(std.testing.allocator);
    const b: Builder = .{ .gpa = std.testing.allocator, .s = &sc };

    const chest: Vec3 = .init(0, 1.4, 0);
    const grip: Vec3 = .init(1.1, 1.5, 0);
    const tip: Vec3 = .init(3.0, 1.5, 0);

    var bm_far: Beam = .{ .p1 = .init(4.5, 1.25, 0), .col = style.gold, .col2 = style.gold, .core_col = style.moon, .tex = .{ .layer = 0 } };
    resolveBeamAnchor(&bm_far, grip, tip, chest);
    try std.testing.expect(bm_far.p0.x > grip.x + 1.7 and bm_far.p0.x <= tip.x);

    var bm_mid: Beam = .{ .p1 = .init(2.45, 1.5, 0), .col = style.gold, .col2 = style.gold, .core_col = style.moon, .tex = .{ .layer = 0 } };
    resolveBeamAnchor(&bm_mid, grip, tip, chest);
    try std.testing.expect(bm_mid.p0.x >= grip.x + (tip.x - grip.x) * 0.50);
    try std.testing.expect(bm_mid.p1.dist(bm_mid.p0) >= 1.60);
    try std.testing.expect(bm_mid.p0.x > chest.x + 1.5);

    drawBeam(b, &bm_mid);
    try std.testing.expect(sc.particles_top.items.len == 3);
    try std.testing.expect(sc.lights.items.len == 1);
    const x0 = sc.particles_top.items[0].pos_size[0];

    bm_mid.t = bm_mid.dur * 0.5;
    drawBeam(b, &bm_mid);
    try std.testing.expect(sc.particles_top.items.len == 6);
    try std.testing.expect(sc.particles_top.items[3].pos_size[0] > x0);
}

test "vfx_mesh: all 10 shell kinds evaluate to finite points" {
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
