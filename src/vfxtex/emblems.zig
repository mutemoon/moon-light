//! Extra 10 bespoke hero emblem SDF primitives for runtime layered VFX textures.
const std = @import("std");
const F = @import("field.zig");
const m = @import("motif.zig");

const P = m.P;
const Px = m.Px;
const fill = m.fill;
const clamp01 = F.clamp01;
const sstep = F.sstep;
const tau = F.tau;
const pi = F.pi;

fn px4(s: f32, c: f32, e: f32, d: f32) Px {
    return .{ clamp01(s), clamp01(c), clamp01(e), clamp01(d) };
}

pub fn snowflake(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const bn: f32 = @floatFromInt(@max(o.branches, 3));
    const sec = tau / bn;
    const ang_w = @mod(a + sec * 0.5, sec) - sec * 0.5;
    const qx = @cos(ang_w) * r;
    const qy = @sin(ang_w) * r;
    const arm = F.band(qy, 0, o.thick * 0.5, 0.015) * sstep(o.spread + 0.03, o.spread - 0.03, qx) * sstep(-0.02, 0.05, qx);
    var barbs: f32 = 0;
    for ([_]f32{ 0.38, 0.64 }) |bp| {
        const bx = o.spread * bp;
        const bl = o.crystal * (1.1 - bp * 0.5);
        const d1 = F.seg(qx, @abs(qy), bx, 0, bx + bl * 0.65, bl * 0.72)[0];
        barbs = @max(barbs, fill(d1 - o.thick * 0.42, 0.014));
    }
    const hex_d = @cos(ang_w) * r - o.crystal * @cos(pi / bn);
    const core_ring = F.band(hex_d, 0, o.thick * 0.55, 0.015);
    const cov = @max(@max(arm, barbs), core_ring);
    const hot = @max(core_ring, arm * 0.85);
    return px4(cov, hot, clamp01(1 - r / @max(o.spread, 0.2)), det);
}

pub fn boltZig(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const jn: usize = @max(o.jags, 2);
    var d_min: f32 = 9.0;
    const x0: f32 = if (o.tile_x) -1.02 else -0.88;
    const x_span: f32 = if (o.tile_x) 2.04 else 1.76;
    var ax: f32 = x0;
    var ay: f32 = 0.0;
    for (0..jn) |i| {
        const t1 = @as(f32, @floatFromInt(i + 1)) / @as(f32, @floatFromInt(jn));
        const bx: f32 = x0 + t1 * x_span;
        const sgn: f32 = if (i % 2 == 0) 1 else -1;
        const by: f32 = if (i + 1 == jn) 0 else sgn * o.amp * (0.65 + 0.7 * F.rnd(@intCast(i + 3), sd));
        const s = F.seg(p.x, p.y, ax, ay, bx, by);
        d_min = @min(d_min, s[0]);
        ax = bx;
        ay = by;
    }
    var fork_cov: f32 = 0;
    for (0..o.forks) |fi| {
        const f_u: u32 = @intCast(fi);
        const fx0 = -0.3 + 0.65 * F.rnd(f_u + 21, sd);
        const sgn: f32 = if (fi % 2 == 0) 1 else -1;
        const fd = F.seg(p.x, p.y, fx0, 0, fx0 + 0.34, sgn * (o.amp + 0.22))[0];
        fork_cov = @max(fork_cov, fill(fd - o.width * 0.45, 0.015));
    }
    const main_cov = fill(d_min - o.width * 0.55, 0.018);
    const hot = fill(d_min - o.width * 0.2, 0.012);
    return px4(@max(main_cov, fork_cov * 0.8), @max(hot, fork_cov * 0.4), clamp01(0.5 + p.x * 0.45 - r * 0.15), det);
}

pub fn waveCrest(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    var cov: f32 = 0;
    var hot: f32 = 0;
    const cn: usize = @max(o.curls, 1);
    for (0..cn) |i| {
        const fi: f32 = @floatFromInt(i);
        const off_x = (fi - @as(f32, @floatFromInt(cn - 1)) * 0.5) * 0.34;
        const ox = p.x - off_x;
        const oy = p.y + 0.12 - fi * 0.08;
        const lr = F.len(ox, oy);
        const la = F.angle(ox, oy);
        const arch_d = @abs(lr - o.arch * (0.7 + 0.22 * @sin(la * 2.0 + fi)));
        const arc = fill(arch_d - o.thick * 0.45, 0.025) * sstep(-0.3, 0.5, -oy + 0.35);
        const foam = F.fbm(ox * 8 + fi, oy * 8, sd +% @as(u32, @intCast(i)), 3);
        const curl_tip = fill(F.len(ox - o.arch * 0.55, oy + 0.22) - o.thick * 1.1, 0.04) * sstep(0.35, 0.72, foam) * o.foam * 2.0;
        cov = @max(cov, @max(arc, clamp01(curl_tip)));
        hot = @max(hot, @max(arc * sstep(o.thick * 0.4, 0, arch_d), curl_tip * 0.8));
    }
    return px4(cov, hot, clamp01(1 - r * 0.75 + det * 0.2), m.flowTile(p.u, p.v, 3, 18, sd));
}

pub fn starGlyph(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const pn = @max(o.points, 3);
    const pnf: f32 = @floatFromInt(pn);
    const sec = tau / pnf;
    const aw = @mod(a + pi, sec) - sec * 0.5;
    const sharp = std.math.pow(f32, @max(@cos(aw * pnf * 0.25), 0.0), 4.0);
    const rad = F.mix(o.inner, o.outer, sharp);
    const star_d = r - rad;
    const body = fill(star_d, 0.018);
    const core = std.math.pow(f32, clamp01(1 - r / @max(o.inner, 0.06)), 1.6);
    const halo_ring = F.band(r, o.halo, 0.028, 0.015) * (0.4 + 0.6 * sstep(0.3, 0.7, F.fbm(p.x * 4, p.y * 4, sd, 2)));
    return px4(@max(body, halo_ring), @max(core, body * sharp * 0.75), clamp01(1 - r / @max(o.outer, 0.2)), det);
}

pub fn soundWave(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const span_w = sstep(o.span + 0.15, o.span - 0.15, @abs(a));
    const an = @max(o.arcs, 1);
    var cov: f32 = 0;
    var hot: f32 = 0;
    for (0..an) |i| {
        const fi: f32 = @floatFromInt(i + 1);
        const rr = 0.22 + fi / @as(f32, @floatFromInt(an)) * 0.66;
        const mod_w = 1.0 + 0.35 * @sin(a * o.freq + fi * 1.4);
        const b = F.band(r, rr, o.thick * 0.5 * mod_w, 0.018) * span_w;
        cov = @max(cov, b * (1.05 - fi / @as(f32, @floatFromInt(an)) * 0.3));
        hot = @max(hot, b * 0.8);
    }
    const pulse = F.band(r, 0.14, 0.06, 0.02);
    return px4(@max(cov, pulse), @max(hot, pulse), clamp01(1 - r * 0.8), det);
}

pub fn clawSlash(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const cn: usize = @max(o.claws, 1);
    var cov: f32 = 0;
    var hot: f32 = 0;
    for (0..cn) |i| {
        const fi: f32 = @floatFromInt(i);
        const y0 = (fi - @as(f32, @floatFromInt(cn - 1)) * 0.5) * o.gap;
        const bend = o.curve * (1.0 - p.x * p.x);
        const lens_d = F.lens(p.x, p.y - bend, -o.len, y0, o.len, y0, 0.055, 0.45);
        const c = fill(lens_d, 0.015);
        cov = @max(cov, c);
        hot = @max(hot, F.band(lens_d, -0.02, 0.018, 0.012));
    }
    return px4(cov, hot, clamp01((p.x + o.len) / @max(2 * o.len, 0.2) * 0.8 + (1 - r) * 0.2), m.flowTile(p.u, p.v, 3, 20, sd));
}

pub fn thornVine(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const vn: usize = @max(o.vines, 1);
    var cov: f32 = 0;
    var hot: f32 = 0;
    for (0..vn) |vi| {
        const fv: f32 = @floatFromInt(vi);
        const q = F.rot(p.x, p.y, -(fv * tau / @as(f32, @floatFromInt(vn))));
        const yv = @sin(q[0] * 4.5 + fv) * o.curl * 0.35;
        const vd = @abs(q[1] - yv) - o.thick * 0.55 * (1 - @abs(q[0]) * 0.35);
        const vc = fill(vd, 0.015) * sstep(0.95, 0.72, @abs(q[0])) * sstep(-0.08, 0.12, q[0]);
        cov = @max(cov, vc);
        hot = @max(hot, vc * 0.55);
    }
    const bn = @max(o.barbs, 1);
    for (0..bn) |bi| {
        const fb: f32 = @floatFromInt(bi);
        const ba = fb / @as(f32, @floatFromInt(bn)) * tau + 0.25 * @sin(a * 2.0);
        const br = 0.32 + 0.48 * F.rnd(@intCast(bi + 7), sd);
        const tx = @cos(ba) * br;
        const ty = @sin(ba) * br;
        const bd = F.lens(p.x, p.y, tx, ty, tx + @cos(ba + 0.8) * 0.18, ty + @sin(ba + 0.8) * 0.18, o.thick * 0.65, 0.25);
        const bc = fill(bd, 0.012);
        cov = @max(cov, bc);
        hot = @max(hot, bc * 0.9);
    }
    return px4(cov, hot, clamp01(1 - r * 0.85), det);
}

pub fn crosshair(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const outer = F.band(r, o.ring_r, o.thick * 0.65, 0.014);
    const inner = F.band(r, o.ring_r * 0.42, o.thick * 0.45, 0.012);
    const lx = F.band(p.y, 0, o.thick * 0.42, 0.01) * sstep(o.gap - 0.02, o.gap + 0.02, @abs(p.x)) * sstep(0.96, 0.86, @abs(p.x));
    const ly = F.band(p.x, 0, o.thick * 0.42, 0.01) * sstep(o.gap - 0.02, o.gap + 0.02, @abs(p.y)) * sstep(0.96, 0.86, @abs(p.y));
    var ticks_c: f32 = 0;
    const tn = @max(o.ticks, 1);
    const s = (a + pi) / tau * @as(f32, @floatFromInt(tn));
    ticks_c = F.band(F.fract(s), 0.5, 0.06, 0.03) * F.band(r, o.ring_r - 0.08, 0.06, 0.015);
    const dot = fill(r - o.thick * 1.1, 0.012);
    const cov = @max(@max(outer, inner), @max(@max(lx, ly), @max(ticks_c, dot)));
    return px4(cov, @max(dot, @max(lx, ly)), clamp01(1 - r * 0.8), det);
}

pub fn featherFan(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const pn: usize = @max(o.plumes, 1);
    var cov: f32 = 0;
    var hot: f32 = 0;
    for (0..pn) |i| {
        const fi: f32 = @floatFromInt(i);
        const center_i = @as(f32, @floatFromInt(pn - 1)) * 0.5;
        const ang = (fi - center_i) / @max(center_i, 1.0) * o.spread * 0.5;
        const ex = @cos(ang) * o.len;
        const ey = @sin(ang) * o.len;
        const fd = F.lens(p.x, p.y, -0.35, 0, ex - 0.2, ey, o.width * 0.5, 0.62);
        const fc = fill(fd, 0.015);
        const quill = fill(F.seg(p.x, p.y, -0.35, 0, ex - 0.25, ey)[0] - o.width * 0.14, 0.01);
        cov = @max(cov, fc);
        hot = @max(hot, @max(quill, F.band(fd, 0, 0.02, 0.01) * 0.6));
    }
    return px4(cov, hot, clamp01(1 - r * 0.8), det);
}

pub fn gearCog(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const tn: f32 = @floatFromInt(@max(o.teeth, 4));
    const sec = tau / tn;
    const aw = @mod(a + pi, sec) / sec;
    const tooth_wave = sstep(0.22, 0.34, aw) * sstep(0.78, 0.66, aw);
    const rim_r = F.mix(o.outer - 0.14, o.outer, tooth_wave);
    const body_d = @max(r - rim_r, o.bore - r);
    const body = fill(body_d, 0.015);
    const ring_mid = F.band(r, o.inner, 0.035, 0.014);
    const rim_hi = F.band(r - rim_r, 0, 0.03, 0.012);
    const spoke = F.band(@sin(a * 4.0), 0, 0.08, 0.03) * sstep(o.bore, o.bore + 0.04, r) * sstep(o.inner + 0.02, o.inner - 0.02, r);
    const cov = @max(body * (1 - 0.5 * sstep(o.bore + 0.04, o.inner - 0.04, r)), @max(ring_mid, spoke));
    return px4(cov, @max(rim_hi, ring_mid), clamp01(1 - r / @max(o.outer, 0.2)), det);
}

pub fn crowSilhouette(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const ax = @abs(p.x);
    const span = @max(o.wingspan, 0.25);
    const wfrac = clamp01(ax / span);
    const wing_y = 0.14 * ax - o.sweep * wfrac * wfrac + 0.05;
    const wing_mask = sstep(span + 0.03, span - 0.03, ax);
    const wing_thick = 0.11 * (1.0 - 0.72 * wfrac * wfrac) * wing_mask;
    const wing = fill(@abs(p.y - wing_y) - wing_thick, 0.018) * wing_mask;
    // Feathered wingtip notches
    const tip_notch = sstep(0.65, 0.95, wfrac) * 0.25 * F.band(@mod(ax * 14.0, 1.0), 0.5, 0.2, 0.1);
    const body_d = F.len(p.x / @max(o.body, 0.06), (p.y - 0.02) / 0.34) - 1.0;
    const torso = fill(body_d * 0.18, 0.018);
    // Beak & head pointing +y
    const head_d = F.len(p.x / (@max(o.body, 0.06) * 0.65), (p.y - 0.36) / 0.14) - 1.0;
    const head = fill(head_d * 0.10, 0.015);
    // Flared tail pointing -y
    const tail_in = sstep(-0.14, -0.22, p.y) * sstep(-0.18 - o.tail - 0.04, -0.18 - o.tail + 0.02, p.y);
    const tail_w = (@max(-p.y - 0.14, 0) / @max(o.tail, 0.1)) * 0.18 + 0.04;
    const tail = fill(@abs(p.x) - tail_w, 0.015) * tail_in;
    const cov = clamp01(@max(@max(wing * (1.0 - tip_notch), torso), @max(head, tail)));
    const edge = fill(@abs(@abs(p.y - wing_y) - wing_thick), 0.025) * sstep(span, 0.1, ax);
    const hot = @max(torso * 0.65, edge * 0.85);
    return px4(cov, hot, clamp01(1 - r * 0.75), det);
}

pub fn anchor(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const ay = @abs(p.y);
    // Horizontal shank along +x from tail (-0.72) to crown (0.76)
    const shank_d = F.seg(p.x, p.y, -0.68, 0, 0.76, 0)[0] - o.shank * 0.55;
    const shank = fill(shank_d, 0.015);
    // Top crossbar near tail
    const cross_d = F.seg(p.x, p.y, -0.44, -0.34, -0.44, 0.34)[0] - o.shank * 0.42;
    const crossbar = fill(cross_d, 0.015);
    // Eye ring at -0.76
    const ring_d = @abs(F.len(p.x + 0.74, p.y) - o.ring) - o.shank * 0.36;
    const eye_ring = fill(ring_d, 0.015);
    // Symmetric curved crescent arms from crown (0.76, 0) sweeping to (0.08, +-span)
    const span = @max(o.span, 0.35);
    const arm_r = span * 0.85;
    const arm_c_x: f32 = 0.06;
    const adist = F.len(p.x - arm_c_x, ay * 0.85);
    const arm_band = F.band(adist, arm_r, o.shank * 0.58, 0.016) * sstep(-0.08, 0.08, p.x);
    // Arrowhead flukes at tips (0.14, +-span)
    const fluke_d = F.seg(p.x, ay, 0.02, span - 0.06, 0.32, span - o.fluke)[0] - o.shank * 0.68;
    const fluke = fill(fluke_d, 0.018);
    const cov = clamp01(@max(@max(shank, crossbar), @max(@max(eye_ring, arm_band), fluke)));
    const hot = @max(F.band(shank_d, 0, 0.02, 0.01) * 0.8, @max(fluke * 0.85, eye_ring * 0.75));
    return px4(cov, hot, clamp01(1 - r * 0.75), det);
}

pub fn nightmareFace(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    const ax = @abs(p.x);
    // Two jagged slanted eyes above midline (+y)
    const ex = ax - 0.36;
    const ey = p.y - 0.24;
    const ew = @max(o.eye_w, 0.08);
    const eh = @max(o.eye_h, 0.06);
    const brow = (ex) * o.slant;
    const eye_in = sstep(ew + 0.02, ew - 0.02, @abs(ex)) * sstep(-0.02, 0.02, ey + eh * 0.5 - brow * 0.35) * sstep(eh + 0.02, eh - 0.02, ey - brow * 0.45);
    // Wide jagged toothed grin below midline (-y)
    const mw = @max(o.mouth_w, 0.2);
    const grin_y = -0.26 + 0.14 * (p.x * p.x) / (mw * mw);
    const tn: f32 = @floatFromInt(@max(o.teeth, 2));
    const zig = @abs(@mod((p.x / mw + 1.0) * tn * 0.5, 1.0) - 0.5) * 0.16;
    const mouth_band = F.band(p.y, grin_y, 0.12 - zig * 0.45, 0.018) * sstep(mw + 0.03, mw - 0.03, ax);
    const cov = clamp01(@max(eye_in, mouth_band));
    return px4(cov, cov, clamp01(1 - r * 0.8), det);
}
