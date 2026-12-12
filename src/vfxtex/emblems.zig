const F = @import("field.zig");
const m = @import("motif.zig");
const fill = m.fill;
const max2 = m.max2;
const max2k = m.max2k;
const clamp01 = F.clamp01;
const sstep = F.sstep;
const tau = F.tau;
const pi = F.pi;
const f32f = F.f32f;

fn rotRays(p: m.P, n: u32, span: f32, l0: f32, l1: f32, w: f32, bulge: f32, soft: f32) f32 {
    const cnt = @max(n, 1);
    var acc: f32 = 0;
    for (0..cnt) |i| {
        const q = F.rot(p.x, p.y, -(f32f(i) / f32f(cnt) * span));
        acc = @max(acc, fill(F.lens(q[0], q[1], l0, 0, l1, 0, w, bulge), soft));
    }
    return acc;
}
fn polarFold(a: f32, n: u32, comptime shift_pi: bool) struct { ang: f32, sec: f32, nf: f32 } {
    const nf = f32f(@max(n, 3));
    const sec = tau / nf;
    return .{ .ang = @mod(if (shift_pi) a + pi else a + sec * 0.5, sec) - sec * 0.5, .sec = sec, .nf = nf };
}
pub fn eval(c: m.C, prim: anytype) m.Px {
    const p = c.p;
    switch (prim) {
        .fox_flame => |o| {
            var a: [2]f32 = .{ 0, 0 };
            const tn = @max(o.tails, 1);
            for (0..tn) |i| {
                const q = F.rot(p.x, p.y + 0.35, -((f32f(i) - f32f(tn - 1) * 0.5) * o.spread * 0.65));
                const s = clamp01((0.9 - q[1]) / 1.6);
                const wave = @sin(s * pi * 2.2 + f32f(i)) * o.curl * 0.24 * s;
                const w = (0.30 - 0.26 * s * s) * (if (i == tn / 2) @as(f32, 1.15) else 0.85);
                a = max2k(a, fill(@abs(q[0] - wave) - w * (0.8 + 0.3 * F.fbm(q[0] * 5, s * 6, c.sd +% F.u32i(i), 3)), 0.03) * sstep(-0.2, 0.15, -q[1] + 0.45) * sstep(1.0, 0.72, s), sstep(w * 0.7, 0.0, @abs(q[0] - wave)) * (1 - s * 0.5));
            }
            const orb = F.std.math.pow(f32, clamp01(1 - F.len(p.x, p.y + 0.32) / @max(o.core, 0.08)), 1.8);
            return m.px4(@max(a[0], orb), @max(a[1], orb * orb), 1 - clamp01(c.r * 0.8) + c.det * 0.25, F.flowTile(p.u, p.v, 4, 10, c.sd));
        },
        .heart_charm => |o| {
            const s = 1.0 / @max(o.size, 0.1);
            const hx = @abs(p.x) * s;
            const hy = -p.y * s + 0.15;
            const mxy = 0.5 * @max(hx + hy, 0);
            const d_raw = if (hy + hx > 1.0) F.len(hx - 0.25, hy - 0.75) - 0.35355 else @min(F.len(hx, hy - 1.0), F.len(hx - mxy, hy - mxy)) * (if (hx - hy < 0) @as(f32, -1) else 1);
            const pulse = @max(F.band(p.x, 0, 0.015, 0.01) * sstep(0.35, 0, @abs(p.y)), F.band(p.y, 0, 0.015, 0.01) * sstep(0.35, 0, @abs(p.x))) * o.pulse;
            return m.px4(@max(fill(d_raw / s, 0.018) * (if (o.hollow > 0) 1.0 - o.hollow * fill(d_raw / s + 0.10, 0.03) else 1.0), pulse), @max(F.band(d_raw / s, 0, o.rim, 0.015), pulse * 1.2), 1 - clamp01(c.r), c.det);
        },
        .wind_spiral => |o| {
            const arm = F.fract((c.a + F.std.math.log(f32, F.std.math.e, @max(c.r, 0.02)) * o.tight) * f32f(@max(o.arms, 1)) / tau);
            const sw = F.band(arm, 0.5, 0.22 * (1 - o.gap * 0.4), 0.08) * sstep(0.12, 0.28, c.r) * sstep(0.98, 0.72, c.r) * (0.6 + 0.5 * F.fbm(c.r * 6, c.a * 2, c.sd, 3));
            var bc: f32 = 0;
            for (0..@max(o.blades, 1)) |i| {
                const q = F.rot(p.x, p.y, -(f32f(i) / f32f(@max(o.blades, 1)) * tau + 0.4));
                bc = @max(bc, F.band(F.len(q[0] - 0.15, q[1]), 0.66, 0.045, 0.015) * sstep(0.0, 0.35, q[0]) * sstep(0.85, 0.4, q[0]));
            }
            return m.px4(@max(sw, bc), bc * 0.9 + sw * 0.4, arm * 0.6 + (1 - c.r) * 0.4, F.flowTile(p.u, p.v, 3, 20, c.sd));
        },
        .shuriken => |o| {
            const pf = polarFold(c.a, o.blades, true);
            const lx = @cos(pf.ang) * c.r;
            const bd = F.lens(lx, @sin(pf.ang) * c.r - 0.14 * lx, o.bore, 0, o.span, 0.18, 0.12, 0.35);
            return m.px4(@max(fill(@max(bd, o.bore - c.r), 0.012), F.band(c.r, o.span * 0.76, 0.045, 0.03) * o.spin_blur), @max(F.band(bd, 0, 0.025, 0.015) * fill(o.bore - c.r, 0.01), F.band(c.r, o.bore, 0.025, 0.01)), (pf.ang + pf.sec * 0.5) / pf.sec * 0.6 + (1 - c.r) * 0.4, c.det);
        },
        .crown => |o| {
            const bx = p.x / @max(o.width, 0.2);
            var peaks_c: f32 = 0;
            const pn = @max(o.peaks, 1);
            for (0..pn) |i| {
                const t = if (pn == 1) @as(f32, 0) else (f32f(i) / f32f(pn - 1) * 2 - 1) * 0.58;
                peaks_c = @max(peaks_c, fill(F.lens(bx, p.y, t, 0.34, t * 1.15, if (i == pn / 2) -0.58 else -0.36, 0.09, 0.3) + (F.noise(bx * 12, p.y * 12, c.sd +% F.u32i(i)) - 0.5) * o.jag * 0.05, 0.015));
            }
            const gem_c: f32 = if (o.gem) fill(@abs(p.x) / 0.12 + @abs(p.y + 0.05) / 0.18 - 1.0, 0.015) else 0;
            return m.px4(@max(@max(F.band(p.y, 0.36, 0.08, 0.018) * sstep(0.75, 0.65, @abs(bx)), peaks_c), gem_c), @max(gem_c, peaks_c * 0.55), clamp01(0.5 - p.y * 0.5), c.det);
        },
        .mirror_hex => |o| {
            const pf = polarFold(c.a, o.facets, false);
            const hex_d = @cos(pf.ang) * c.r - o.size * @cos(pi / pf.nf);
            const edge = F.band(hex_d, 0, o.bevel, 0.015);
            const ray_c = if (o.rays > 0) rotRays(p, o.rays, tau, 0.14, o.size * 0.92, 0.022, 0.25, 0.01) * 0.75 else 0;
            return m.px4(@max(@max(edge, F.band(hex_d + 0.16, 0, o.bevel * 0.6, 0.015) * 0.85), @max(ray_c, fill(hex_d, 0.02) * 0.25)), @max(edge, ray_c), clamp01(1 - c.r / o.size), c.det);
        },
        .void_eye => |o| {
            const s = 1.0 / @max(o.size, 0.2);
            const lid = F.len(p.x * s * 0.78, @abs(p.y * s) + 0.52) - 0.96;
            const eye_rim = F.band(lid, 0, 0.045, 0.015);
            const iris_c = F.band(c.r, o.iris, 0.04, 0.015);
            const pupil = fill(F.lens(p.x, p.y, 0, -o.iris * 0.9, 0, o.iris * 0.9, o.pupil_w, 0.5), 0.01);
            return m.px4(@max(@max(eye_rim, fill(lid, 0.02) * 0.45), @max(iris_c, if (o.lashes > 0) rotRays(p, o.lashes, tau, o.size * 0.55, o.size * 0.95, 0.018, 0.3, 0.01) * 0.7 else 0)) * (1.0 - pupil * 0.92), @max(eye_rim, iris_c) * (1.0 - pupil), clamp01(1 - c.r), c.det);
        },
        .lotus => |o| {
            const pn = @max(o.petals, 3);
            var ch: [2]f32 = .{ 0, 0 };
            for (0..pn) |i| {
                const q = F.rot(p.x, p.y, -(f32f(i) / f32f(pn) * tau));
                const pd = F.lens(q[0], q[1], o.core * 0.4, 0, o.open, 0, o.width, 0.55);
                const cv = fill(pd, 0.015);
                ch = max2(ch, cv, F.band(pd, 0, 0.028, 0.012) + cv * F.band(q[1], 0, 0.012, 0.01));
            }
            const cr = F.band(c.r, o.core, 0.03, 0.012);
            return m.px4(@max(ch[0], cr), @max(ch[1], cr), clamp01(1 - c.r / @max(o.open, 0.2)), c.det);
        },
        .chain_rune => |o| {
            const rg = F.band(c.r, o.ring, o.thick * 0.6, 0.015);
            var ch: [2]f32 = .{ rg, rg * 0.6 };
            for (0..@max(o.links, 2)) |i| {
                const q = F.rot(p.x, p.y, -(f32f(i) / f32f(@max(o.links, 2)) * pi));
                const bd = @max(@abs(q[0]) - 0.75, @abs(q[1]) - 0.14);
                ch = max2(ch, F.band(bd, 0, o.thick, 0.015), F.band(bd, 0, o.thick * 0.45, 0.01));
            }
            for (0..o.runes) |i| ch = max2k(ch, fill(F.len(p.x - @cos(f32f(i) / f32f(@max(o.runes, 1)) * tau) * (o.ring - 0.14), p.y - @sin(f32f(i) / f32f(@max(o.runes, 1)) * tau) * (o.ring - 0.14)) - 0.045, 0.015), 1);
            return m.px4(ch[0], ch[1], clamp01(1 - c.r * 0.8), c.det);
        },
        .chain_links => |o| {
            const ln = @max(o.links, 2);
            var ch: [2]f32 = .{ 0, 0 };
            for (0..ln) |idx| {
                const qx = @abs(p.x - ((f32f(idx) + 0.5) / f32f(ln) * o.length - o.length * 0.5)) - o.length / f32f(ln) * 0.62;
                const qy = @abs(p.y) - (if (idx % 2 == 0) o.width else o.width * 0.42);
                const bd = F.len(@max(qx, 0), @max(qy, 0)) + @min(@max(qx, qy), 0);
                ch = max2(ch, F.band(bd, 0, o.thick, 0.015), F.band(bd, 0, o.thick * 0.45, 0.01));
            }
            return m.px4(ch[0], ch[1], clamp01(1 - @abs(p.y) / @max(o.width * 1.4, 0.05)), c.det);
        },
        .snowflake => |o| {
            const pf = polarFold(c.a, o.branches, false);
            const qx = @cos(pf.ang) * c.r;
            const arm = F.band(@sin(pf.ang) * c.r, 0, o.thick * 0.5, 0.015) * sstep(o.spread + 0.03, o.spread - 0.03, qx) * sstep(-0.02, 0.05, qx);
            var barbs: f32 = 0;
            for ([_]f32{ 0.38, 0.64 }) |bp| {
                const bl = o.crystal * (1.1 - bp * 0.5);
                barbs = @max(barbs, fill(F.seg(qx, @abs(@sin(pf.ang) * c.r), o.spread * bp, 0, o.spread * bp + bl * 0.65, bl * 0.72)[0] - o.thick * 0.42, 0.014));
            }
            const ring = F.band(qx - o.crystal * @cos(pi / pf.nf), 0, o.thick * 0.55, 0.015);
            return m.px4(@max(@max(arm, barbs), ring), @max(ring, arm * 0.85), clamp01(1 - c.r / @max(o.spread, 0.2)), c.det);
        },
        .bolt_zig => |o| {
            const jn: usize = @max(o.jags, 2);
            const x0: f32 = if (o.tile_x) -1.02 else -0.88;
            var d_min: f32 = 9.0;
            var ax: f32 = x0;
            var ay: f32 = 0.0;
            for (0..jn) |i| {
                const bx = x0 + f32f(i + 1) / f32f(jn) * (if (o.tile_x) @as(f32, 2.04) else 1.76);
                const by: f32 = if (i + 1 == jn) 0 else (if (i % 2 == 0) @as(f32, 1) else -1) * o.amp * (0.65 + 0.7 * F.rnd(F.u32i(i + 3), c.sd));
                d_min = @min(d_min, F.seg(p.x, p.y, ax, ay, bx, by)[0]);
                ax = bx;
                ay = by;
            }
            var fc: f32 = 0;
            for (0..o.forks) |fi| {
                const fx0 = -0.3 + 0.65 * F.rnd(F.u32i(fi) + 21, c.sd);
                fc = @max(fc, fill(F.seg(p.x, p.y, fx0, 0, fx0 + 0.34, (if (fi % 2 == 0) @as(f32, 1) else -1) * (o.amp + 0.22))[0] - o.width * 0.45, 0.015));
            }
            return m.px4(@max(fill(d_min - o.width * 0.55, 0.018), fc * 0.8), @max(fill(d_min - o.width * 0.2, 0.012), fc * 0.4), clamp01(0.5 + p.x * 0.45 - c.r * 0.15), c.det);
        },
        .wave_crest => |o| {
            var ch: [2]f32 = .{ 0, 0 };
            const cn: usize = @max(o.curls, 1);
            for (0..cn) |i| {
                const ox = p.x - (f32f(i) - f32f(cn - 1) * 0.5) * 0.34;
                const oy = p.y + 0.12 - f32f(i) * 0.08;
                const ad = @abs(F.len(ox, oy) - o.arch * (0.7 + 0.22 * @sin(F.angle(ox, oy) * 2.0 + f32f(i))));
                const arc = fill(ad - o.thick * 0.45, 0.025) * sstep(-0.3, 0.5, -oy + 0.35);
                const tip = fill(F.len(ox - o.arch * 0.55, oy + 0.22) - o.thick * 1.1, 0.04) * sstep(0.35, 0.72, F.fbm(ox * 8 + f32f(i), oy * 8, c.sd +% F.u32i(i), 3)) * o.foam * 2.0;
                ch = max2(ch, @max(arc, clamp01(tip)), @max(arc * sstep(o.thick * 0.4, 0, ad), tip * 0.8));
            }
            return m.px4(ch[0], ch[1], clamp01(1 - c.r * 0.75 + c.det * 0.2), F.flowTile(p.u, p.v, 3, 18, c.sd));
        },
        .star_glyph => |o| {
            const pf = polarFold(c.a, o.points, true);
            const sharp = F.std.math.pow(f32, @max(@cos(pf.ang * pf.nf * 0.25), 0.0), 4.0);
            const body = fill(c.r - F.mix(o.inner, o.outer, sharp), 0.018);
            return m.px4(@max(body, F.band(c.r, o.halo, 0.028, 0.015) * (0.4 + 0.6 * sstep(0.3, 0.7, F.fbm(p.x * 4, p.y * 4, c.sd, 2)))), @max(F.std.math.pow(f32, clamp01(1 - c.r / @max(o.inner, 0.06)), 1.6), body * sharp * 0.75), clamp01(1 - c.r / @max(o.outer, 0.2)), c.det);
        },
        .sound_wave => |o| {
            const an = @max(o.arcs, 1);
            var ch: [2]f32 = .{ 0, 0 };
            for (0..an) |i| {
                const f = f32f(i + 1) / f32f(an);
                ch = max2k(ch, F.band(c.r, 0.22 + f * 0.66, o.thick * 0.5 * (1.0 + 0.35 * @sin(c.a * o.freq + f32f(i + 1) * 1.4)), 0.018) * sstep(o.span + 0.15, o.span - 0.15, @abs(c.a)) * (1.05 - f * 0.3), 0.8 / (1.05 - f * 0.3));
            }
            const pulse = F.band(c.r, 0.14, 0.06, 0.02);
            return m.px4(@max(ch[0], pulse), @max(ch[1], pulse), clamp01(1 - c.r * 0.8), c.det);
        },
        .claw_slash => |o| {
            const cn: usize = @max(o.claws, 1);
            var ch: [2]f32 = .{ 0, 0 };
            for (0..cn) |i| {
                const y0 = (f32f(i) - f32f(cn - 1) * 0.5) * o.gap;
                const ld = F.lens(p.x, p.y - o.curve * (1.0 - p.x * p.x), -o.len, y0, o.len, y0, 0.055, 0.45);
                ch = max2(ch, fill(ld, 0.015), F.band(ld, -0.02, 0.018, 0.012));
            }
            return m.px4(ch[0], ch[1], clamp01((p.x + o.len) / @max(2 * o.len, 0.2) * 0.8 + (1 - c.r) * 0.2), F.flowTile(p.u, p.v, 3, 20, c.sd));
        },
        .thorn_vine => |o| {
            const vn: usize = @max(o.vines, 1);
            var ch: [2]f32 = .{ 0, 0 };
            for (0..vn) |vi| {
                const q = F.rot(p.x, p.y, -(f32f(vi) * tau / f32f(vn)));
                ch = max2k(ch, fill(@abs(q[1] - @sin(q[0] * 4.5 + f32f(vi)) * o.curl * 0.35) - o.thick * 0.55 * (1 - @abs(q[0]) * 0.35), 0.015) * sstep(0.95, 0.72, @abs(q[0])) * sstep(-0.08, 0.12, q[0]), 0.55);
            }
            for (0..@max(o.barbs, 1)) |bi| {
                const ba = f32f(bi) / f32f(@max(o.barbs, 1)) * tau + 0.25 * @sin(c.a * 2.0);
                const br = 0.32 + 0.48 * F.rnd(F.u32i(bi + 7), c.sd);
                ch = max2k(ch, fill(F.lens(p.x, p.y, @cos(ba) * br, @sin(ba) * br, @cos(ba) * br + @cos(ba + 0.8) * 0.18, @sin(ba) * br + @sin(ba + 0.8) * 0.18, o.thick * 0.65, 0.25), 0.012), 0.9);
            }
            return m.px4(ch[0], ch[1], clamp01(1 - c.r * 0.85), c.det);
        },
        .crosshair => |o| {
            const lx = F.band(p.y, 0, o.thick * 0.42, 0.01) * sstep(o.gap - 0.02, o.gap + 0.02, @abs(p.x)) * sstep(0.96, 0.86, @abs(p.x));
            const ly = F.band(p.x, 0, o.thick * 0.42, 0.01) * sstep(o.gap - 0.02, o.gap + 0.02, @abs(p.y)) * sstep(0.96, 0.86, @abs(p.y));
            const dot = fill(c.r - o.thick * 1.1, 0.012);
            return m.px4(@max(@max(F.band(c.r, o.ring_r, o.thick * 0.65, 0.014), F.band(c.r, o.ring_r * 0.42, o.thick * 0.45, 0.012)), @max(@max(lx, ly), @max(F.band(F.fract((c.a + pi) / tau * f32f(@max(o.ticks, 1))), 0.5, 0.06, 0.03) * F.band(c.r, o.ring_r - 0.08, 0.06, 0.015), dot))), @max(dot, @max(lx, ly)), clamp01(1 - c.r * 0.8), c.det);
        },
        .feather_fan => |o| {
            const pn: usize = @max(o.plumes, 1);
            var ch: [2]f32 = .{ 0, 0 };
            for (0..pn) |i| {
                const ang = (f32f(i) - f32f(pn - 1) * 0.5) / @max(f32f(pn - 1) * 0.5, 1.0) * o.spread * 0.5;
                const fd = F.lens(p.x, p.y, -0.35, 0, @cos(ang) * o.len - 0.2, @sin(ang) * o.len, o.width * 0.5, 0.62);
                ch = max2(ch, fill(fd, 0.015), @max(fill(F.seg(p.x, p.y, -0.35, 0, @cos(ang) * o.len - 0.25, @sin(ang) * o.len)[0] - o.width * 0.14, 0.01), F.band(fd, 0, 0.02, 0.01) * 0.6));
            }
            return m.px4(ch[0], ch[1], clamp01(1 - c.r * 0.8), c.det);
        },
        .gear_cog => |o| {
            const rim_r = F.mix(o.outer - 0.14, o.outer, sstep(0.22, 0.34, @mod(c.a + pi, tau / f32f(@max(o.teeth, 4))) / (tau / f32f(@max(o.teeth, 4)))) * sstep(0.78, 0.66, @mod(c.a + pi, tau / f32f(@max(o.teeth, 4))) / (tau / f32f(@max(o.teeth, 4)))));
            const mid = F.band(c.r, o.inner, 0.035, 0.014);
            return m.px4(@max(fill(@max(c.r - rim_r, o.bore - c.r), 0.015) * (1 - 0.5 * sstep(o.bore + 0.04, o.inner - 0.04, c.r)), @max(mid, F.band(@sin(c.a * 4.0), 0, 0.08, 0.03) * sstep(o.bore, o.bore + 0.04, c.r) * sstep(o.inner + 0.02, o.inner - 0.02, c.r))), @max(F.band(c.r - rim_r, 0, 0.03, 0.012), mid), clamp01(1 - c.r / @max(o.outer, 0.2)), c.det);
        },
        .crow_silhouette => |o| {
            const ax = @abs(p.x);
            const span = @max(o.wingspan, 0.25);
            const wf = clamp01(ax / span);
            const wy = 0.14 * ax - o.sweep * wf * wf + 0.05;
            const wt = 0.11 * (1.0 - 0.72 * wf * wf) * sstep(span + 0.03, span - 0.03, ax);
            const torso = fill((F.len(p.x / @max(o.body, 0.06), (p.y - 0.02) / 0.34) - 1.0) * 0.18, 0.018);
            return m.px4(clamp01(@max(@max(fill(@abs(p.y - wy) - wt, 0.018) * sstep(span + 0.03, span - 0.03, ax) * (1.0 - sstep(0.65, 0.95, wf) * 0.25 * F.band(@mod(ax * 14.0, 1.0), 0.5, 0.2, 0.1)), torso), @max(fill((F.len(p.x / (@max(o.body, 0.06) * 0.65), (p.y - 0.36) / 0.14) - 1.0) * 0.10, 0.015), fill(ax - ((@max(-p.y - 0.14, 0) / @max(o.tail, 0.1)) * 0.18 + 0.04), 0.015) * sstep(-0.14, -0.22, p.y) * sstep(-0.18 - o.tail - 0.04, -0.18 - o.tail + 0.02, p.y)))), @max(torso * 0.65, fill(@abs(@abs(p.y - wy) - wt), 0.025) * sstep(span, 0.1, ax) * 0.85), clamp01(1 - c.r * 0.75), c.det);
        },
        .anchor => |o| {
            const ay = @abs(p.y);
            const shank_d = F.seg(p.x, p.y, -0.68, 0, 0.76, 0)[0] - o.shank * 0.55;
            const eye = fill(@abs(F.len(p.x + 0.74, p.y) - o.ring) - o.shank * 0.36, 0.015);
            const fluke = fill(F.seg(p.x, ay, 0.02, @max(o.span, 0.35) - 0.06, 0.32, @max(o.span, 0.35) - o.fluke)[0] - o.shank * 0.68, 0.018);
            return m.px4(clamp01(@max(@max(fill(shank_d, 0.015), fill(F.seg(p.x, p.y, -0.44, -0.34, -0.44, 0.34)[0] - o.shank * 0.42, 0.015)), @max(@max(eye, F.band(F.len(p.x - 0.06, ay * 0.85), @max(o.span, 0.35) * 0.85, o.shank * 0.58, 0.016) * sstep(-0.08, 0.08, p.x)), fluke))), @max(F.band(shank_d, 0, 0.02, 0.01) * 0.8, @max(fluke * 0.85, eye * 0.75)), clamp01(1 - c.r * 0.75), c.det);
        },
        .nightmare_face => |o| {
            const ex = @abs(p.x) - 0.36;
            const ew = @max(o.eye_w, 0.08);
            const eh = @max(o.eye_h, 0.06);
            const mw = @max(o.mouth_w, 0.2);
            const cov = clamp01(@max(sstep(ew + 0.02, ew - 0.02, @abs(ex)) * sstep(-0.02, 0.02, p.y - 0.24 + eh * 0.5 - ex * o.slant * 0.35) * sstep(eh + 0.02, eh - 0.02, p.y - 0.24 - ex * o.slant * 0.45), F.band(p.y, -0.26 + 0.14 * (p.x * p.x) / (mw * mw), 0.12 - @abs(@mod((p.x / mw + 1.0) * f32f(@max(o.teeth, 2)) * 0.5, 1.0) - 0.5) * 0.16 * 0.45, 0.018) * sstep(mw + 0.03, mw - 0.03, @abs(p.x))));
            return m.px4(cov, cov, clamp01(1 - c.r * 0.8), c.det);
        },
        else => unreachable,
    }
}
