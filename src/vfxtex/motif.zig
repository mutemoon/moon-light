//! Texture families. Each family is a comptime-parameterised pixel function returning four channels:
//! shape (coverage), core (0 edge tint -> 1 hot tint), erode (0 dissolves first), detail (flow, tiles over the layer).
//! Streak-like shapes run along +x with the head at x = +1. Rules: docs/art.md#特效贴图.
const std = @import("std");
const F = @import("field.zig");
const sstep = F.sstep;
const clamp01 = F.clamp01;
const mix = F.mix;
const pi = F.pi;
const tau = F.tau;

/// x, y in [-1,1] within the cell; u, v in [0,1) over the whole layer; t = frame / (frames - 1).
pub const P = struct { x: f32, y: f32, u: f32, v: f32, t: f32, frame: u32, frames: u32, px: f32, seed: u32 };
pub const Px = [4]f32;
pub const Gen = *const fn (P) Px;

/// Coverage of a signed distance (negative inside) with a soft edge `soft` in cell units.
pub fn fill(d: f32, soft: f32) f32 {
    return sstep(soft, -soft, d);
}
/// Streaky flow along x that tiles across the layer: `nx` x `ny` lattice cells.
pub fn flowTile(u: f32, v: f32, nx: i32, ny: i32, seed: u32) f32 {
    var s: f32 = 0;
    var a: f32 = 0.55;
    var cx = nx;
    var cy = ny;
    var norm: f32 = 0;
    for (0..3) |o| {
        s += a * tileNoise(u, v, cx, cy, seed +% @as(u32, @intCast(o)) *% 313);
        norm += a;
        a *= 0.5;
        cx *= 2;
        cy *= 2;
    }
    return s / norm;
}
fn tileNoise(u: f32, v: f32, nx: i32, ny: i32, seed: u32) f32 {
    const x = u * @as(f32, @floatFromInt(nx));
    const y = v * @as(f32, @floatFromInt(ny));
    const fx = @floor(x);
    const fy = @floor(y);
    const ix: i32 = @intFromFloat(fx);
    const iy: i32 = @intFromFloat(fy);
    var tx = x - fx;
    var ty = y - fy;
    tx = tx * tx * (3 - 2 * tx);
    ty = ty * ty * (3 - 2 * ty);
    const x0 = @mod(ix, nx);
    const x1 = @mod(ix + 1, nx);
    const y0 = @mod(iy, ny);
    const y1 = @mod(iy + 1, ny);
    return mix(mix(F.hash(x0, y0, seed), F.hash(x1, y0, seed), tx), mix(F.hash(x0, y1, seed), F.hash(x1, y1, seed), tx), ty);
}
/// A pixel from four channels, each clamped to 0..1.
pub fn px4(s: f32, c: f32, e: f32, d: f32) Px {
    return .{ clamp01(s), clamp01(c), clamp01(e), clamp01(d) };
}

// ------------------------------------------------------------------ soft light

pub const GlowO = struct { power: f32 = 2.2, breakup: f32 = 0.35, wisps: f32 = 5, squash: f32 = 1 };
/// Soft bloom whose rim breaks into wisps; the centre burns hot.
pub fn glow(comptime o: GlowO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y * o.squash);
            const a = F.angle(p.x, p.y);
            const n = F.fbm(@cos(a) * o.wisps + r * 2, @sin(a) * o.wisps - r * 3, p.seed, 4);
            const rr = r + (n - 0.5) * o.breakup * r;
            const s = std.math.pow(f32, clamp01(1 - rr), o.power);
            const core = std.math.pow(f32, clamp01(1 - r * 1.7), 2.5);
            return px4(s, core + s * 0.25, 1 - rr * 0.8 + (n - 0.5) * 0.4, F.fbmTile(p.u, p.v, 4, p.seed, 3));
        }
    }.f;
}

// ------------------------------------------------------------------ streaks and cuts

pub const StreakO = struct { width: f32 = 0.32, head: f32 = 0.25, tail: f32 = 1.6, fibres: f32 = 9, kink: f32 = 0, ragged: f32 = 0.35, split: f32 = 0 };
/// A long tapered streak: fibrous body, hot spine near the head, tail dissolves first.
pub fn streak(comptime o: StreakO) Gen {
    return struct {
        fn f(p: P) Px {
            const s = (p.x + 1) * 0.5; // 0 tail .. 1 head
            const bend = o.kink * (s * s - s) * 1.6;
            const y = p.y - bend;
            const prof = std.math.pow(f32, clamp01(s), o.tail) * std.math.pow(f32, clamp01((1 - s) / o.head), 0.5);
            const w = o.width * @min(prof, 1);
            const fib = F.ridge(p.x * 1.4 + 3, y * o.fibres, p.seed, 4);
            const rag = (F.fbm(p.x * 6, y * 3, p.seed +% 9, 3) - 0.5) * o.ragged;
            const d = @abs(y) - w * (0.75 + 0.5 * fib) - rag * w;
            var cov = fill(d, 0.04 + 0.05 * (1 - s));
            if (o.split > 0) cov *= 1 - o.split * F.band(y, 0, w * 0.18, w * 0.12) * sstep(0.2, 0.6, s) * (1 - sstep(0.85, 1, s));
            cov *= 0.55 + 0.45 * fib;
            const spine = F.band(y, 0, w * 0.25, w * 0.35) * sstep(0.35, 0.9, s);
            const erode = s * 0.75 + fib * 0.25 + (F.noise(p.x * 9, p.y * 9, p.seed) - 0.5) * 0.15;
            return px4(cov, spine + cov * 0.2, erode, flowTile(p.u, p.v, 3, 24, p.seed));
        }
    }.f;
}

pub const CrescentO = struct {
    span: f32 = 1.15, // half angle of the sweep
    radius: f32 = 0.86,
    thick: f32 = 0.34,
    lead: f32 = 0.62, // where along the sweep (0 tail .. 1 head) the blade is widest
    teeth: f32 = 0, // ragged chips on the outer edge, 0..1
    fibres: f32 = 14,
    hollow: f32 = 0.35, // dark inner lane between edge and fibres
    curl: f32 = 0, // the head hooks inward
    trail: f32 = 0.5, // soft wake behind the inner edge
};
/// Swept blade crescent: hard outer edge, fibrous body, soft wake; sweeps from tail (-span) to head (+span).
pub fn crescent(comptime o: CrescentO) Gen {
    return struct {
        fn f(p: P) Px {
            const cy: f32 = -0.36;
            const x = p.x;
            const y = p.y - cy;
            const r = F.len(x, y);
            const a = F.angle(y, x); // 0 points down the cell (+y), positive toward +x
            if (@abs(a) > o.span + 0.3) return .{ 0, 0, 0, F.fbmTile(p.u, p.v, 4, p.seed, 2) };
            const s = clamp01((a + o.span) / (2 * o.span)); // 0 tail .. 1 head
            const k = @log(0.5) / @log(o.lead);
            const prof = std.math.pow(f32, @max(std.math.sin(pi * std.math.pow(f32, s, k)), 0), 0.8);
            const R = o.radius - o.curl * s * s * s * 0.25;
            const th = o.thick * prof;
            const chip = if (o.teeth > 0) o.teeth * th * 0.45 * sstep(0.5, 0.85, F.cells(s * 26, 0.5, p.seed, 1).f1) else 0;
            const outer = r - (R - chip);
            const inner = (R - th) - r;
            const edge = @max(outer, inner);
            const end = sstep(-0.01, 0.07, s) * sstep(1.01, 0.93, s);
            const depth = clamp01((R - r) / @max(th, 0.01)); // 0 outer edge .. 1 inner edge
            const fib = F.ridge(s * 3 + 1, depth * o.fibres * 0.35, p.seed, 4);
            const body = fill(edge, 0.010 + 0.02 * (1 - s)) * end;
            const lane = 1 - o.hollow * F.band(depth, 0.5, 0.12, 0.15);
            const wd = inner; // > 0 inside the inner edge
            const wake = if (wd > 0) o.trail * sstep(0.3 * prof + 0.02, 0, wd) * prof * end * (0.35 + 0.65 * F.fbm(s * 9, r * 7, p.seed +% 3, 3)) else 0;
            const cov = @max(body * (0.5 + 0.5 * fib) * lane, wake * 0.5);
            const hot = body * (sstep(0.4, 0, depth) * (0.35 + 0.65 * s) + fib * 0.15);
            const erode = s * 0.7 + (1 - depth) * 0.15 + (F.noise(s * 30, depth * 6, p.seed) - 0.5) * 0.3;
            return px4(cov, hot, erode, flowTile(p.u, p.v, 2, 20, p.seed));
        }
    }.f;
}

// ------------------------------------------------------------------ impacts

pub const BurstO = struct { spikes: u32 = 7, long: f32 = 0.95, short: f32 = 0.45, width: f32 = 0.09, core: f32 = 0.32, ring: f32 = 0, jag: f32 = 0.3, dots: u32 = 0 };
/// Impact star: one long spike, several short ones at uneven angles, hot core, optional broken ring and flecks.
pub fn burst(comptime o: BurstO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y);
            var cov: f32 = 0;
            var hot: f32 = 0;
            var a0: f32 = F.rnd(1, p.seed) * tau;
            for (0..o.spikes) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(o.spikes)) * (0.55 + 0.9 * F.rnd(iu + 11, p.seed));
                const l = if (i == 0) o.long else o.short * (0.6 + 0.8 * F.rnd(iu + 31, p.seed));
                const w = o.width * (if (i == 0) @as(f32, 1.3) else 0.7 + 0.6 * F.rnd(iu + 51, p.seed));
                const bx = @cos(a0) * l;
                const by = @sin(a0) * l;
                const d = F.lens(p.x, p.y, 0, 0, bx, by, w, 0.35) + (F.fbm(p.x * 7, p.y * 7, p.seed +% iu, 2) - 0.5) * o.jag * w * 0.6;
                const c = fill(d, 0.015);
                cov = @max(cov, c);
                const sg = F.seg(p.x, p.y, 0, 0, bx, by);
                hot = @max(hot, c * sstep(w * 0.5, 0, sg[0]) * (1 - sg[1] * 0.7));
            }
            const core = std.math.pow(f32, clamp01(1 - r / o.core), 1.6);
            cov = @max(cov, core);
            hot = @max(hot, core * core);
            if (o.ring > 0) {
                const a = F.angle(p.x, p.y);
                const gap = sstep(0.35, 0.55, F.fbm(@cos(a) * 2.5, @sin(a) * 2.5, p.seed +% 77, 3));
                const rg = F.band(r, o.ring, 0.025 + 0.02 * gap, 0.02) * gap;
                cov = @max(cov, rg * 0.85);
            }
            if (o.dots > 0) {
                const cl = F.cells(p.x * 7, p.y * 7, p.seed +% 5, 0.9);
                const keep = F.rnd(cl.id, 3) < @as(f32, @floatFromInt(o.dots)) / 40.0 and r > 0.3 and r < 0.95;
                if (keep) cov = @max(cov, fill(cl.f1 - 0.07 * F.rnd(cl.id, 9), 0.02));
            }
            const erode = 1 - r * 0.85 + (F.noise(p.x * 8, p.y * 8, p.seed +% 1) - 0.5) * 0.25;
            return px4(cov, hot, erode, F.fbmTile(p.u, p.v, 6, p.seed, 3));
        }
    }.f;
}

pub const RingO = struct { r: f32 = 0.78, w: f32 = 0.06, breaks: f32 = 0.35, ticks: u32 = 0, tick_len: f32 = 0.12, inner: f32 = 0, brush: f32 = 0.5, glow: f32 = 0.35 };
/// Brushed ring with uneven gaps and thickness, optional radial ticks and a second thin inner ring.
pub fn ring(comptime o: RingO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y);
            const a = F.angle(p.x, p.y);
            const s = (a + pi) / tau;
            const n = F.fbm(@cos(a) * 3, @sin(a) * 3, p.seed, 4);
            const w = o.w * (0.55 + 0.9 * n);
            const gap = sstep(o.breaks - 0.08, o.breaks + 0.08, F.fbm(@cos(a) * 1.7 + 4, @sin(a) * 1.7, p.seed +% 21, 3));
            const brush = 1 - o.brush * (1 - F.ridge(s * 40, (r - o.r) / o.w * 2, p.seed +% 2, 3));
            var cov = F.band(r, o.r, w, 0.02) * gap * brush;
            var hot = F.band(r, o.r - w * 0.4, w * 0.25, 0.02) * gap;
            cov = @max(cov, o.glow * gap * std.math.exp(-@abs(r - o.r) * 14) * 0.6);
            if (o.inner > 0) cov = @max(cov, F.band(r, o.inner, 0.012, 0.012) * (0.4 + 0.6 * sstep(0.3, 0.5, n)));
            if (o.ticks > 0) {
                const k: f32 = @floatFromInt(o.ticks);
                const ss = s * k + (F.noise(s * k, 1, p.seed) - 0.5) * 0.8;
                const id: u32 = @intCast(@mod(@as(i32, @intFromFloat(@floor(ss))), @as(i32, @intCast(o.ticks))));
                const keep = F.rnd(id, p.seed) > 0.2;
                const l = o.tick_len * (0.5 + F.rnd(id + 99, p.seed));
                const tw = 0.014 * k / (tau * @max(r, 0.1));
                const tk = F.band(F.fract(ss), 0.5, tw, tw * 0.8) * F.band(r, o.r - o.w - l * 0.5 - 0.02, l * 0.5, 0.02);
                if (keep) {
                    cov = @max(cov, tk);
                    hot = @max(hot, tk * 0.5);
                }
            }
            return px4(cov, hot, s * 0.8 + n * 0.2, F.fbmTile(p.u, p.v, 8, p.seed, 3));
        }
    }.f;
}

pub const CrackO = struct { scale: f32 = 5, radial: u32 = 6, web: f32 = 0.6, width: f32 = 0.022, reach: f32 = 0.95 };
/// Spreading crack web: jagged radial splits plus a cellular web that thins toward the rim; erodes from the tips back.
pub fn crack(comptime o: CrackO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y);
            const a = F.angle(p.x, p.y);
            var line: f32 = 0;
            var a0 = F.rnd(5, p.seed) * tau;
            for (0..o.radial) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(o.radial)) * (0.5 + F.rnd(iu, p.seed));
                const reach = o.reach * (0.55 + 0.45 * F.rnd(iu + 40, p.seed));
                const zig = (F.fbm(r * 6 + @as(f32, @floatFromInt(i)) * 3, 0.5, p.seed +% iu, 3) - 0.5) * 0.55;
                var da = a - a0 - zig * r;
                da = da - tau * @round(da / tau);
                const d = @abs(da) * r;
                const w = o.width * (1.4 - r / reach) * (0.6 + 0.8 * F.noise(r * 20, @floatFromInt(iu), p.seed));
                line = @max(line, fill(d - w, 0.01) * sstep(reach, reach * 0.85, r));
            }
            const cl = F.cells(p.x * o.scale + 3, p.y * o.scale - 1, p.seed +% 7, 0.85);
            const webd = cl.f2 - cl.f1;
            const web = fill(webd - o.width * o.scale * 0.9 * (1 - r), 0.03) * o.web * sstep(o.reach, 0.2, r) * sstep(0.06, 0.2, r);
            const cov = @max(line, web);
            const hot = cov * sstep(o.width * 1.2, 0, @min(webd / o.scale, 1)) * 0.6 + line * (1 - r) * 0.6;
            return px4(cov, hot, 1 - r * 0.9 + (F.noise(p.x * 11, p.y * 11, p.seed) - 0.5) * 0.15, F.fbmTile(p.u, p.v, 5, p.seed +% 3, 4));
        }
    }.f;
}

// ------------------------------------------------------------------ solid bits (sheets of variants: grid 2, random frame)

pub const ShardO = struct { sides: u32 = 5, sharp: f32 = 0.6, facets: u32 = 3, chip: f32 = 0.3, long: f32 = 1.0 };
/// Glazed sherd: irregular polygon, faceted light, bright rim, crazing lines.
pub fn shard(comptime o: ShardO) Gen {
    return struct {
        fn f(p: P) Px {
            const sd = p.seed +% p.frame *% 977;
            const x = p.x / o.long;
            const y = p.y;
            var d: f32 = -9;
            var a0 = F.rnd(1, sd) * tau;
            for (0..o.sides) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(o.sides)) * (0.6 + 0.8 * F.rnd(iu + 3, sd));
                const rr = 0.55 + 0.35 * F.rnd(iu + 17, sd) + (if (i == 0) o.sharp * 0.35 else 0);
                d = @max(d, x * @cos(a0) + y * @sin(a0) - rr * (if (i == 0) @as(f32, 1.0) else 0.75));
            }
            d += (F.fbm(x * 9, y * 9, sd, 3) - 0.5) * o.chip * 0.12;
            const cov = fill(d, 0.012);
            const cl = F.cells(x * 1.6 + 7, y * 1.6, sd, 1);
            const facet = 0.35 + 0.65 * F.rnd(cl.id, 3);
            const rim = sstep(-0.06, -0.01, d);
            const craze = sstep(0.04, 0.0, F.cells(x * 6, y * 6, sd +% 5, 0.9).f2 - F.cells(x * 6, y * 6, sd +% 5, 0.9).f1) * 0.5;
            return px4(cov, cov * (facet * 0.35 + rim * 0.8 - craze), F.rnd(cl.id, 8) * 0.6 + (1 + d) * 0.3, F.fbmTile(p.u, p.v, 6, sd, 3));
        }
    }.f;
}

pub const LeafO = struct { width: f32 = 0.26, curve: f32 = 0.25, veins: f32 = 7, serrate: f32 = 0, feather: bool = false, split: f32 = 0, bulge: f32 = 0.7 };
/// Leaf / feather / petal along x (tip at +x): midrib and veins (or barbs), torn splits; variants per frame.
pub fn leaf(comptime o: LeafO) Gen {
    return struct {
        fn f(p: P) Px {
            const sd = p.seed +% p.frame *% 131;
            const bend = o.curve * (0.6 + 0.8 * F.rnd(1, sd));
            const s = (p.x + 0.92) / 1.84;
            const y = p.y - bend * (s * s - 0.3) * 0.8;
            var d = F.lens(p.x, y, -0.92, 0, 0.92, 0, o.width * (0.8 + 0.4 * F.rnd(2, sd)), o.bulge);
            if (o.serrate > 0) d += o.serrate * 0.03 * @abs(@sin(s * 38 + F.rnd(3, sd) * 6));
            if (o.split > 0) {
                const cut = F.rnd(4, sd) * 0.5 + 0.3;
                const side: f32 = if (F.rnd(5, sd) > 0.5) 1 else -1;
                const sl = F.seg(p.x, y, cut * 1.8 - 0.92, 0, cut * 1.8 - 0.62, side * o.width);
                d = @max(d, -(sl[0] - 0.012 * o.split));
            }
            const cov = fill(d, 0.012);
            const rib = F.band(y, 0, 0.012 + 0.012 * (1 - s), 0.01) * sstep(0.98, 0.6, s);
            const vk = if (o.feather) @abs(y) * 26 - s * 60 else @abs(y) * o.veins * 2.2 - s * o.veins * 2;
            const vein = F.band(F.fract(vk + F.noise(s * 10, y * 4, sd) * 0.4), 0.5, if (o.feather) 0.18 else 0.06, 0.05);
            const edge = sstep(-0.05, 0, d);
            const shade = 0.55 + 0.45 * sstep(-o.width, o.width, y);
            return px4(cov * (0.75 + 0.25 * vein), cov * (rib * 0.9 + vein * 0.25 + edge * 0.35) * shade, s * 0.6 + F.noise(p.x * 7, y * 7, sd) * 0.4, F.fbmTile(p.u, p.v, 4, sd, 3));
        }
    }.f;
}

// ------------------------------------------------------------------ flipbooks (grid 4: 16 frames, t runs 0..1)

pub const SmokeO = struct { grow: f32 = 0.5, warp: f32 = 0.6, lumps: f32 = 3, thin: f32 = 0.7, rise: f32 = 0.2 };
/// Billowing puff: grows, curls and thins out; core = top-lit shading for blended smoke.
pub fn smoke(comptime o: SmokeO) Gen {
    return struct {
        fn f(p: P) Px {
            const t = p.t;
            const x = p.x;
            const y = p.y + o.rise * t;
            const wx = F.fbm(x * 1.8 + t * 1.3, y * 1.8, p.seed, 4) - 0.5;
            const wy = F.fbm(x * 1.8, y * 1.8 - t * 1.1, p.seed +% 9, 4) - 0.5;
            const qx = x + wx * o.warp * (0.5 + t);
            const qy = y + wy * o.warp * (0.5 + t);
            const rad = 0.42 + o.grow * t;
            const lumpy = F.fbm(qx * o.lumps + 4, qy * o.lumps, p.seed +% 3, 5);
            const d = F.len(qx, qy) / rad - 0.55 - lumpy * 0.65;
            const dens = sstep(0.45, -0.25, d) * (1 - o.thin * t * t);
            const holes = sstep(0.25 + 0.6 * t, 0.65 + 0.4 * t, F.fbm(qx * 4, qy * 4 + t, p.seed +% 5, 4));
            const cov = dens * (1 - holes * 0.8);
            const light = clamp01(0.55 - qy * 0.45 - qx * 0.25 + (lumpy - 0.5) * 0.8);
            return px4(cov, light, lumpy, F.fbmTile(p.u, p.v, 4, p.seed, 4));
        }
    }.f;
}

pub const FlameO = struct { tongues: f32 = 3, lean: f32 = 0, height: f32 = 1.0, flicker: f32 = 1 };
/// Rising flame cycling over the frames (loops: frame 0 follows the last): licks split off the top, wisps detach.
pub fn flame(comptime o: FlameO) Gen {
    return struct {
        fn scroll(x: f32, y: f32, t: f32, seed: u32, k: f32) f32 {
            // Two copies scrolling upward, cross-faded, so the cycle loops seamlessly.
            const a = F.fbm(x * k, (y - t) * k * 1.3, seed, 4);
            const b = F.fbm(x * k + 7.3, (y - t + 1) * k * 1.3, seed, 4);
            return mix(a, b, t);
        }
        fn f(p: P) Px {
            const x0 = p.x - o.lean * (p.y + 1) * 0.3;
            const y = (0.85 - p.y) / (1.75 * o.height); // 0 base .. 1 top (image y grows downward)
            const n1 = scroll(x0, y, p.t, p.seed, 2.2 * o.tongues / 3);
            const n2 = scroll(x0 * 2.3, y * 1.7, p.t, p.seed +% 9, 3.5);
            const x = x0 + (n1 - 0.5) * 0.55 * y * o.flicker;
            const width = 0.58 * std.math.pow(f32, clamp01(1 - y), 0.75) * sstep(-0.06, 0.18, y);
            const dens = width - @abs(x) - (n2 - 0.5) * 0.35 * (0.3 + y) - y * 0.12;
            const body = sstep(-0.02, 0.06, dens) * sstep(-0.08, 0.02, y);
            const wisp = sstep(0.62, 0.8, n2) * sstep(0.45, 0.7, y) * sstep(1.05, 0.85, y) * sstep(0.5, 0.1, @abs(x));
            const cov = @max(body, wisp * 0.7);
            const core = sstep(0.05, 0.22, dens) * sstep(0.85, 0.1, y);
            return px4(cov, core + cov * 0.12, clamp01(1 - y) * 0.7 + n2 * 0.3, F.fbmTile(p.u, p.v, 4, p.seed, 3));
        }
    }.f;
}

pub const EmberO = struct { count: u32 = 5, tail: f32 = 0.5 };
/// Glowing embers of uneven size, each with a short drift tail; variants per frame.
pub fn ember(comptime o: EmberO) Gen {
    return struct {
        fn f(p: P) Px {
            const sd = p.seed +% p.frame *% 37;
            var cov: f32 = 0;
            var hot: f32 = 0;
            for (0..o.count) |i| {
                const iu: u32 = @intCast(i);
                const cx = (F.rnd(iu, sd) - 0.5) * 1.2;
                const cy = (F.rnd(iu + 20, sd) - 0.5) * 1.2;
                const sz = if (i == 0) @as(f32, 0.2) else 0.05 + 0.09 * F.rnd(iu + 40, sd);
                const sg = F.seg(p.x, p.y, cx, cy, cx - o.tail * sz * 2.5, cy + o.tail * sz * 1.5);
                const d = sg[0] - sz * (1 - sg[1] * 0.85) * (0.8 + 0.4 * F.fbm(p.x * 9, p.y * 9, sd +% iu, 2));
                const c = fill(d, sz * 0.35);
                cov = @max(cov, c);
                hot = @max(hot, c * sstep(sz * 0.2, -sz * 0.5, d));
            }
            return px4(cov, hot, F.noise(p.x * 5, p.y * 5, sd), F.fbmTile(p.u, p.v, 4, sd, 3));
        }
    }.f;
}

pub const StalkO = struct { width: f32 = 0.16, nodes: f32 = 3, leaves: f32 = 0.6 };
/// Bamboo culm along x: uneven nodes with a swelling ring, cylindrical light, leaf spurs; tiles in u.
pub fn stalk(comptime o: StalkO) Gen {
    return struct {
        fn f(p: P) Px {
            const k = p.u * o.nodes + (F.noise(p.u * o.nodes * 2, 3, p.seed) - 0.5) * 0.25;
            const node = F.band(F.fract(k), 0.5, 0.02, 0.02);
            const w = o.width * (1 + node * 0.18);
            const body = F.band(p.y, 0, w, 0.015);
            const cyl = clamp01(1 - (p.y / w + 0.35) * (p.y / w + 0.35));
            const streaks = 0.75 + 0.25 * F.ridge(p.u * 4, p.y / w * 3, p.seed, 3);
            var cov = body * (0.65 + 0.35 * cyl) * streaks;
            var hot = body * (cyl * cyl * 0.7 + node * 0.6);
            // Leaf spur at some nodes, alternating sides.
            const id: u32 = @intFromFloat(@floor(k));
            if (F.rnd(id, p.seed) < o.leaves) {
                const side: f32 = if (id % 2 == 0) 1 else -1;
                const lx = (F.fract(k) - 0.5) / o.nodes * 2 * 1.0;
                const d = F.lens(lx * 8, p.y * side, 0, w, 1.6, w + 0.55, 0.09, 0.45);
                const c = fill(d, 0.02);
                cov = @max(cov, c * 0.85);
                hot = @max(hot, c * 0.25);
            }
            return px4(cov, hot, F.fract(k) * 0.5 + 0.5 * F.noise(p.u * 9, p.y * 4, p.seed), F.fbmTile(p.u, p.v, 6, p.seed, 3));
        }
    }.f;
}

pub const DustO = struct { clumps: f32 = 5, grain: f32 = 0.5 };
/// Clumpy dust cloud with grit; variants per frame.
pub fn dust(comptime o: DustO) Gen {
    return struct {
        fn f(p: P) Px {
            const sd = p.seed +% p.frame *% 59;
            const r = F.len(p.x, p.y * 1.25);
            const n = F.fbm(p.x * o.clumps * 0.45 + 3, p.y * o.clumps * 0.45, sd, 5);
            const fine = F.fbm(p.x * 9, p.y * 9, sd +% 7, 3);
            const d = r - 0.3 - n * 0.6;
            const body = sstep(0.25, -0.35, d) * (0.55 + 0.45 * fine);
            const cl = F.cells(p.x * 11, p.y * 11, sd +% 3, 1);
            const grit = if (F.rnd(cl.id, 5) < 0.18 * o.grain) fill(cl.f1 - 0.08 * F.rnd(cl.id, 6), 0.03) * sstep(0.5, -0.1, d) else 0;
            return px4(@max(body, grit), clamp01(0.55 - p.y * 0.4 + (n - 0.5) + grit * 0.5), n * 0.7 + fine * 0.3, F.fbmTile(p.u, p.v, 5, sd, 3));
        }
    }.f;
}

// ------------------------------------------------------------------ lines and cords

pub const BoltO = struct { branches: u32 = 3, jag: f32 = 0.35, width: f32 = 0.035, glow: f32 = 0.18 };
/// Forked lightning from x = -1 to +1; erodes in strike order.
pub fn bolt(comptime o: BoltO) Gen {
    return struct {
        fn path(x: f32, seed: u32, amp: f32) f32 {
            return ((F.fbm(x * 2.2, 0.5, seed, 5) - 0.5) * 2 + (F.noise(x * 11, 1.5, seed +% 1) - 0.5) * 0.35) * amp;
        }
        fn f(p: P) Px {
            const env = std.math.sin(pi * clamp01((p.x + 1) * 0.5));
            const yc = path(p.x, p.seed, o.jag) * env;
            var d = @abs(p.y - yc);
            var along = (p.x + 1) * 0.5;
            for (0..o.branches) |i| {
                const iu: u32 = @intCast(i);
                const x0 = -0.6 + F.rnd(iu, p.seed) * 1.1;
                if (p.x > x0) {
                    const y0 = path(x0, p.seed, o.jag) * std.math.sin(pi * clamp01((x0 + 1) * 0.5));
                    const dir: f32 = if (F.rnd(iu + 9, p.seed) > 0.5) 1 else -1;
                    const l = p.x - x0;
                    const yb = y0 + dir * l * (0.6 + 0.6 * F.rnd(iu + 3, p.seed)) + path(p.x * 1.7, p.seed +% iu *% 13, o.jag * 0.5) * l;
                    const fade = sstep(0.55 + 0.3 * F.rnd(iu + 5, p.seed), 0.05, l);
                    const db = @abs(p.y - yb) / @max(fade, 0.05);
                    if (db < d) {
                        d = db;
                        along = (x0 + 1) * 0.5 + l * 0.6;
                    }
                }
            }
            const core = fill(d - o.width * (0.4 + env * 0.6), 0.008);
            const halo = std.math.exp(-d / o.glow) * 0.55;
            return px4(@max(core, halo) * sstep(1.0, 0.92, @abs(p.x)), core, along, F.fbmTile(p.u, p.v, 8, p.seed, 3));
        }
    }.f;
}

pub const CordO = struct { strands: u32 = 3, twist: f32 = 9, width: f32 = 0.05, sag: f32 = 0, links: f32 = 0, beads: f32 = 0 };
/// Twisted cord / silk strands / chain links running along x; tiles in u for long beams.
pub fn cord(comptime o: CordO) Gen {
    return struct {
        fn f(p: P) Px {
            const y = p.y - o.sag * (1 - p.x * p.x) * 0.5;
            var cov: f32 = 0;
            var hot: f32 = 0;
            if (o.links > 0) {
                const k = (p.u * o.links);
                const fi = @floor(k);
                const lx = (F.fract(k) - 0.5) * 2;
                const odd = @mod(fi, 2) > 0.5;
                const ry: f32 = if (odd) 0.06 else 0.22;
                const e = F.len(lx * 0.75, y / ry * 0.75) - 0.75;
                const c = F.band(e, 0, if (odd) 0.35 else 0.12, 0.08) * sstep(0.35, 0.2, @abs(y));
                cov = c;
                hot = c * sstep(0.0, -0.4, y / ry + lx * 0.3);
            } else {
                for (0..o.strands) |i| {
                    const fi: f32 = @floatFromInt(i);
                    const ph = fi / @as(f32, @floatFromInt(o.strands)) * tau;
                    const yy = @sin(p.u * o.twist * tau + ph) * o.width * 1.2;
                    const front = @cos(p.u * o.twist * tau + ph);
                    const tw = o.width * (0.22 + 0.12 * front) * (0.7 + 0.6 * F.noise(p.u * 24 + fi * 3, fi, p.seed));
                    const c = F.band(y, yy, tw, o.width * 0.12) * (0.75 + 0.25 * F.ridge(p.u * 40, (y - yy) / o.width * 4, p.seed +% @as(u32, @intCast(i)), 2));
                    cov = @max(cov, c * (0.55 + 0.45 * front));
                    hot = @max(hot, c * sstep(0.3, 1, front));
                }
            }
            if (o.beads > 0) {
                const bx = F.fract(p.u * o.beads) - 0.5;
                const bd = F.len(bx * 3, y / 0.12) - 0.9;
                cov = @max(cov, fill(bd, 0.15));
                hot = @max(hot, fill(bd + 0.5, 0.2));
            }
            const glowy = std.math.exp(-@abs(y) / @max(o.width * 1.6, 0.03)) * 0.3;
            return px4(@max(cov, glowy), hot, F.fract(p.u), F.fbmTile(p.u, p.v, 6, p.seed, 3));
        }
    }.f;
}

pub const SwirlO = struct { arms: u32 = 3, tight: f32 = 2.2, width: f32 = 0.5, hole: f32 = 0.18, fibres: f32 = 18 };
/// Vortex of brushed spiral arms around a quiet eye.
pub fn swirl(comptime o: SwirlO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y);
            const a = F.angle(p.x, p.y);
            const k: f32 = @floatFromInt(o.arms);
            const sp = (a + std.math.log(f32, std.math.e, @max(r, 0.01)) * o.tight) * k / tau;
            const arm = F.fract(sp);
            const id: u32 = @intFromFloat(@mod(@floor(sp), k));
            const w = o.width * (0.7 + 0.6 * F.rnd(id, p.seed));
            const fib = F.ridge(arm * 3, r * o.fibres, p.seed +% id, 3);
            const c = F.band(arm, 0.5, w * 0.5, 0.12) * sstep(o.hole, o.hole + 0.15, r) * sstep(0.98, 0.7, r);
            const cov = c * (0.5 + 0.5 * fib);
            return px4(cov, cov * sstep(0.2, 0.0, @abs(arm - 0.62)) + c * (1 - r) * 0.3, arm * 0.5 + (1 - r) * 0.5, F.fbmTile(p.u, p.v, 6, p.seed, 3));
        }
    }.f;
}

pub const InkO = struct { drops: f32 = 0.5, spread: f32 = 0.55, rim: f32 = 0.5, streaks: u32 = 5 };
/// Ink splash: lobed blot, thrown droplets and drag streaks; core = a bright rim (moon edge on the ink).
pub fn ink(comptime o: InkO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y);
            const a = F.angle(p.x, p.y);
            const lobes = F.fbm(@cos(a) * 2.5, @sin(a) * 2.5, p.seed, 4);
            const d = r - o.spread * (0.55 + 0.7 * lobes) + (F.fbm(p.x * 8, p.y * 8, p.seed +% 1, 3) - 0.5) * 0.08;
            var cov = fill(d, 0.012);
            var a0 = F.rnd(2, p.seed) * tau;
            for (0..o.streaks) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(o.streaks)) * (0.4 + 1.2 * F.rnd(iu, p.seed));
                const l = 0.6 + 0.35 * F.rnd(iu + 7, p.seed);
                const sd = F.lens(p.x, p.y, @cos(a0) * 0.2, @sin(a0) * 0.2, @cos(a0) * l, @sin(a0) * l, 0.03 + 0.03 * F.rnd(iu + 2, p.seed), 0.3);
                cov = @max(cov, fill(sd, 0.01));
            }
            const cl = F.cells(p.x * 9, p.y * 9, p.seed +% 4, 0.9);
            if (F.rnd(cl.id, 1) < o.drops * 0.35 and r > o.spread * 0.8 and r < 0.95) cov = @max(cov, fill(cl.f1 - 0.05 - 0.08 * F.rnd(cl.id, 2), 0.015));
            const rim = sstep(-0.05 * o.rim - 0.01, -0.005, d) * fill(d, 0.012);
            return px4(cov, rim, 1 - r + (lobes - 0.5) * 0.4, F.fbmTile(p.u, p.v, 5, p.seed, 3));
        }
    }.f;
}

pub const ClawO = struct { n: u32 = 3, curve: f32 = 0.35, width: f32 = 0.07, spacing: f32 = 0.32 };
/// Gouges dragged left to right, each a different length and depth; dark split with hot lips.
pub fn claw(comptime o: ClawO) Gen {
    return struct {
        fn f(p: P) Px {
            var cov: f32 = 0;
            var hot: f32 = 0;
            var er: f32 = 0;
            for (0..o.n) |i| {
                const iu: u32 = @intCast(i);
                const fi = @as(f32, @floatFromInt(i)) - @as(f32, @floatFromInt(o.n - 1)) * 0.5;
                const off = fi * o.spacing * (0.8 + 0.4 * F.rnd(iu, p.seed));
                const l0 = -0.9 + 0.3 * F.rnd(iu + 5, p.seed);
                const l1 = 0.95 - 0.45 * F.rnd(iu + 9, p.seed);
                const s = clamp01((p.x - l0) / (l1 - l0));
                const yc = off + o.curve * (s * s - s) * 1.2 - fi * 0.08 * s;
                const w = o.width * std.math.sin(pi * std.math.pow(f32, s, 0.6)) * (0.7 + 0.6 * F.rnd(iu + 13, p.seed));
                const d = @abs(p.y - yc) - w * (0.8 + 0.4 * F.noise(p.x * 18, fi, p.seed));
                const inside = p.x > l0 and p.x < l1;
                if (inside) {
                    const c = fill(d, 0.01);
                    cov = @max(cov, c);
                    hot = @max(hot, c * sstep(-w * 0.6, 0, d));
                    if (c > 0.5) er = s;
                }
            }
            return px4(cov, hot, er, flowTile(p.u, p.v, 3, 18, p.seed));
        }
    }.f;
}

// ------------------------------------------------------------------ ground glyphs

// ------------------------------------------------------------------ shell veils (wrap around u; v = 1 is the base)

pub const VeilO = struct { cells: i32 = 0, crack_w: f32 = 0.035, streaks: i32 = 9, base: f32 = 0.6, film: f32 = 0.1, jit: f32 = 0.9 };
/// A glowing skin for 3D shells: thin film, vertical flow streaks, optional crack web, a hot band at the base.
pub fn veil(comptime o: VeilO) Gen {
    return struct {
        fn f(p: P) Px {
            const u = p.u;
            const v = p.v;
            const film = o.film * (0.55 + 0.9 * F.fbmTile(u, v, 4, p.seed, 3));
            const st = std.math.pow(f32, flowTile(u, v * 0.35, o.streaks, 2, p.seed +% 3), 3) * 1.4;
            var web: f32 = 0;
            if (o.cells > 0) {
                const n: f32 = @floatFromInt(o.cells);
                const c = F.cellsP(u * n, v * n * 0.55, p.seed +% 11, o.jit, o.cells);
                web = F.band(c.f2 - c.f1, 0, o.crack_w, 0.03) * (0.6 + 0.4 * F.rnd(c.id, p.seed));
            }
            const base = sstep(0.72, 1.0, v) * o.base;
            const top = sstep(0.0, 0.18, v);
            const s = @max(film + st * 0.3 + base, web) * top;
            return px4(s, web * 0.95 + base * 0.7 + st * 0.25, F.fbmTile(u, v, 3, p.seed +% 5, 4) * 0.8 + (1 - v) * 0.2, flowTile(u, v, 6, 3, p.seed +% 9));
        }
    }.f;
}

pub const SwingO = struct { fibres: u32 = 10, edge: f32 = 0.1, reach: f32 = 0.8, teeth: f32 = 0, chips: f32 = 0, wisp: f32 = 0, hollow: f32 = 0, ragged: f32 = 0.3 };
/// Weapon trail laid along a swing: u = age (0 at the weapon, 1 oldest), v = across (0 outer edge, 1 toward the grip).
/// Fibres of uneven length, a hot outer edge that cools fastest, optional saw teeth, chips flaking off, smoke curling off.
pub fn swing(comptime o: SwingO) Gen {
    return struct {
        fn f(p: P) Px {
            const u = p.u;
            const v = p.v;
            const nf: f32 = @floatFromInt(o.fibres);
            // Fibres: fine streaks along the swing, each strand ending at its own age, warped by the stroke.
            const wob = (F.fbm(u * 3, v * 2, p.seed +% 2, 2) - 0.5) * o.ragged;
            const vv = v + wob * 0.25;
            const strand = std.math.pow(f32, F.ridge(u * 1.3, vv * nf * 2.2, p.seed, 3), 1.8) * 1.6 + 0.25 * F.fbm(u * 2, vv * 6, p.seed +% 4, 3);
            const len_ = o.reach * (0.35 + 0.75 * F.fbm(3.7, vv * nf * 0.6, p.seed +% 19, 2)) * (1 - 0.3 * v);
            const fib = clamp01(strand) * sstep(len_, len_ * 0.35, u);
            var cov = fib * sstep(0, 0.04, u) * std.math.pow(f32, clamp01(1 - u), 0.5);
            // The body narrows toward the old end and thins toward the grip; a hollow opens a gap in the middle.
            const vmax = 1 - 0.8 * u;
            cov *= sstep(vmax, vmax - 0.35, v) * (1 - o.hollow * F.band(v, 0.5, 0.14, 0.1));
            const edge = F.band(v, o.edge * 0.6, o.edge * 0.5, 0.05) * sstep(o.reach * 0.6, 0, u + wob * 0.2);
            cov = @max(cov, edge);
            var hot = edge * 0.95 + fib * sstep(0.35, 0, u) * 0.4;
            if (o.teeth > 0) {
                // Saw notches bite the outer edge at uneven spacing.
                const tn = F.fract(u * 14 + F.noise(u * 5, 2, p.seed) * 1.5);
                const tooth = sstep(0.18, 0.0, @abs(tn - 0.5) - (0.32 - v * 1.6)) * sstep(0.3, 0.0, v) * sstep(o.reach, 0.1, u);
                cov = @max(cov, tooth * o.teeth);
                hot = @max(hot, tooth * o.teeth * 0.6);
            }
            if (o.chips > 0) {
                // Chips flaking off behind the tail: cells that survive only past the body's end.
                const c = F.cells(u * 22, v * 7, p.seed +% 17, 0.9);
                const r = F.rnd(c.id, p.seed);
                const chip = sstep(0.16 + 0.12 * r, 0.05, c.f1) * @as(f32, if (r < o.chips) 1 else 0) * sstep(0.2, 0.55, u) * sstep(1.0, 0.75, u) * sstep(0.9, 0.3, v);
                cov = @max(cov, chip * 0.85);
                hot = @max(hot, chip * 0.5 * (1 - u));
            }
            if (o.wisp > 0) {
                // Smoke lifting off the old end of the trail.
                const n = F.fbm(u * 4 - v * 1.5, v * 3, p.seed +% 23, 4);
                const w = sstep(0.45, 0.75, n) * sstep(0.25, 0.7, u) * sstep(1.0, 0.8, u) * sstep(1.0, 0.4, v);
                cov = @max(cov, w * 0.45 * o.wisp);
            }
            return px4(cov, hot, clamp01(u * 0.8 + F.fbm(u * 6, v * 6, p.seed +% 5, 3) * 0.3), F.fbm(u * 8, v * 3, p.seed +% 9, 3));
        }
    }.f;
}

pub const Pan = enum { licks, web, cloud, grain };
pub const PanO = struct { kind: Pan, nx: i32 = 8, ny: i32 = 3, sharp: f32 = 2.5, width: f32 = 0.05 };
/// Mask that tiles both ways, meant to scroll through another texture: licks run along v, web is a cell crack net,
/// cloud is soft clumps, grain is scattered glints. Shape = what survives, core = where it is densest.
pub fn pan(comptime o: PanO) Gen {
    return struct {
        fn f(p: P) Px {
            const u = p.u;
            const v = p.v;
            const warp = (F.fbmTile(u, v, 4, p.seed +% 7, 2) - 0.5) * 0.18;
            var s: f32 = 0;
            var c: f32 = 0;
            switch (o.kind) {
                .licks => {
                    const a = flowTile(u + warp, v, o.nx, o.ny, p.seed);
                    const b = flowTile(u - warp * 0.5, v, o.nx * 2, o.ny, p.seed +% 31);
                    s = std.math.pow(f32, clamp01(a * 0.7 + b * 0.45), o.sharp) * 2.2;
                    c = std.math.pow(f32, clamp01(a), o.sharp * 2) * 2.5;
                },
                .web => {
                    const n: f32 = @floatFromInt(o.nx);
                    const m: f32 = @floatFromInt(o.ny);
                    const k = F.cellsPP((u + warp) * n, (v + warp) * m, p.seed +% 3, 0.95, o.nx, o.ny);
                    const r = F.rnd(k.id, p.seed);
                    s = F.band(k.f2 - k.f1, 0, o.width * (0.6 + 0.8 * r), 0.04) + 0.12 * F.fbmTile(u, v, 6, p.seed, 2);
                    c = F.band(k.f2 - k.f1, 0, o.width * 0.35, 0.02) * r;
                },
                .cloud => {
                    const a = F.fbmTile(u + warp, v, o.nx, p.seed, 5);
                    s = sstep(0.35, 0.35 + 0.6 / o.sharp, a);
                    c = sstep(0.55, 0.8, a);
                },
                .grain => {
                    const n: f32 = @floatFromInt(o.nx);
                    const k = F.cellsPP(u * n, v * n, p.seed +% 5, 1.0, o.nx, o.nx);
                    const r = F.rnd(k.id, p.seed +% 1);
                    s = sstep(o.width * (0.4 + r), 0, k.f1) * @as(f32, if (r > 0.35) 1 else 0) + 0.1 * F.fbmTile(u, v, 4, p.seed, 2);
                    c = sstep(o.width * 0.4, 0, k.f1);
                },
            }
            return px4(s, c, F.fbmTile(u, v, 3, p.seed +% 9, 3), flowTile(u, v, 4, 4, p.seed +% 13));
        }
    }.f;
}

pub const Motif = enum { seams, diamonds, moon_phases, kiln, bolts, feathers, bamboo, flames, threads, axes, fists, needles, snow, none };
pub const SigilO = struct { rings: [3]f32 = .{ 0.92, 0.70, 0 }, spokes: u32 = 0, motif: Motif = .none, motif_n: u32 = 6, rough: f32 = 0.4 };
/// Ground glyph: uneven concentric rings, irregular spokes, and a hero motif; erode = angular draw-in order.
pub fn sigil(comptime o: SigilO) Gen {
    return struct {
        fn f(p: P) Px {
            const r = F.len(p.x, p.y);
            const a = F.angle(p.x, p.y);
            const s = (a + pi) / tau;
            var cov: f32 = 0;
            var hot: f32 = 0;
            for (o.rings, 0..) |rr, i| {
                if (rr <= 0) continue;
                const iu: u32 = @intCast(i);
                const wob = (F.fbm(@cos(a) * 3, @sin(a) * 3, p.seed +% iu, 3) - 0.5) * 0.03 * o.rough;
                const w = (if (i == 0) @as(f32, 0.028) else 0.014) * (0.6 + 0.8 * F.fbm(s * 12, @floatFromInt(iu), p.seed +% 5, 2));
                const gap = sstep(0.18, 0.3, F.fbm(@cos(a) * 2 + @as(f32, @floatFromInt(i)), @sin(a) * 2, p.seed +% 31 +% iu, 3));
                const c = F.band(r, rr + wob, w, 0.012) * gap;
                cov = @max(cov, c);
                if (i == 0) hot = @max(hot, c);
            }
            if (o.spokes > 0) {
                const k: f32 = @floatFromInt(o.spokes);
                var a0 = F.rnd(77, p.seed) * tau;
                for (0..o.spokes) |i| {
                    const iu: u32 = @intCast(i);
                    a0 += tau / k * (0.6 + 0.8 * F.rnd(iu + 1, p.seed));
                    const r0 = o.rings[1] * (0.3 + 0.4 * F.rnd(iu + 50, p.seed));
                    const sg = F.seg(p.x, p.y, @cos(a0) * r0, @sin(a0) * r0, @cos(a0) * o.rings[0], @sin(a0) * o.rings[0]);
                    cov = @max(cov, fill(sg[0] - 0.008 - 0.01 * sg[1], 0.008) * 0.8);
                }
            }
            const m = motifAt(p, r, a);
            cov = @max(cov, m[0]);
            hot = @max(hot, m[1]);
            const fillin = 0.12 * sstep(o.rings[0], o.rings[0] * 0.4, r) * (0.5 + F.fbm(p.x * 5, p.y * 5, p.seed, 3));
            return px4(@max(cov, fillin), hot, s * 0.85 + (1 - r) * 0.15, F.fbmTile(p.u, p.v, 6, p.seed, 3));
        }
        fn motifAt(p: P, r: f32, a: f32) [2]f32 {
            const n = o.motif_n;
            const k: f32 = @floatFromInt(n);
            var best: [2]f32 = .{ 0, 0 };
            switch (o.motif) {
                .none => {},
                .moon_phases => for (0..n) |i| {
                    const iu: u32 = @intCast(i);
                    const aa = @as(f32, @floatFromInt(i)) / k * tau + (F.rnd(iu, p.seed) - 0.5) * 0.4;
                    const rr = 0.81;
                    const cx = @cos(aa) * rr;
                    const cy = @sin(aa) * rr;
                    const sz = 0.075 + 0.04 * F.rnd(iu + 3, p.seed);
                    const ph = @as(f32, @floatFromInt(i)) / k;
                    const disc = F.len(p.x - cx, p.y - cy) - sz;
                    const bite = F.len(p.x - cx - (ph * 2 - 1) * sz * 1.4, p.y - cy) - sz;
                    const c = fill(@max(disc, -bite), 0.008);
                    best = .{ @max(best[0], c), @max(best[1], c * 0.8) };
                },
                .kiln => {
                    // An arched kiln mouth: dome over a flat sill, dark inside with a hot lip.
                    const sx = p.x * 2.2;
                    const y = p.y * 2.2 + 0.1;
                    const dome = @max(F.len(sx, @min(y, 0)) - 0.42, @abs(sx) - 0.42);
                    const mouth = @max(dome, y - 0.32);
                    const lip = F.band(mouth, 0, 0.03, 0.015);
                    const glowin = fill(mouth + 0.06, 0.04) * (0.4 + 0.6 * F.fbm(sx * 6, y * 6, p.seed, 3)) * sstep(0.35, -0.2, y);
                    best = .{ @max(lip, glowin * 0.7), @max(lip * 0.6, glowin) };
                },
                .bolts => for (0..n) |i| {
                    const iu: u32 = @intCast(i);
                    const aa = @as(f32, @floatFromInt(i)) / k * tau + F.rnd(iu, p.seed) * 0.6;
                    const q = F.rot(p.x, p.y, -aa);
                    const along = q[0];
                    if (along > 0.15 and along < 0.75 + 0.15 * F.rnd(iu + 4, p.seed)) {
                        const zz = (F.fbm(along * 6, 0.5, p.seed +% iu, 3) - 0.5) * 0.25 * along;
                        const c = fill(@abs(q[1] - zz) - 0.012 * (1.2 - along), 0.008);
                        best = .{ @max(best[0], c), @max(best[1], c) };
                    }
                },
                .feathers, .bamboo, .needles, .axes => for (0..n) |i| {
                    const iu: u32 = @intCast(i);
                    const aa = @as(f32, @floatFromInt(i)) / k * tau + (F.rnd(iu, p.seed) - 0.5) * 0.5;
                    const q = F.rot(p.x, p.y, -aa);
                    const l0: f32 = 0.25 + 0.1 * F.rnd(iu + 2, p.seed);
                    const l1: f32 = 0.66 + 0.12 * F.rnd(iu + 6, p.seed);
                    const w: f32 = switch (o.motif) {
                        .feathers => 0.07,
                        .bamboo => 0.035,
                        .needles => 0.016,
                        else => 0.09,
                    };
                    var d = F.lens(q[0], q[1], l0, 0, l1, 0, w, if (o.motif == .axes) 0.25 else 0.6);
                    if (o.motif == .bamboo) d = @max(@abs(q[1]) - w * 0.5, @max(l0 - q[0], q[0] - l1)) + F.band(F.fract(q[0] * 9), 0.5, 0.04, 0.02) * 0.02;
                    const c = fill(d, 0.008);
                    best = .{ @max(best[0], c), @max(best[1], c * F.band(q[1], 0, w * 0.3, w * 0.2)) };
                },
                .seams => {
                    const cl = F.cells(p.x * 4 + 2, p.y * 4, p.seed +% 11, 0.9);
                    const c = fill(cl.f2 - cl.f1 - 0.05, 0.02) * sstep(0.7, 0.3, r);
                    best = .{ c, c };
                },
                .diamonds => {
                    // Six crisp faceted diamond shield crests orbiting a central diamond seal (Warden V3 镇岳阵).
                    const cd = @abs(p.x) / 0.16 + @abs(p.y) / 0.22 - 1.0;
                    const core_c = fill(cd, 0.06);
                    best = .{ core_c, core_c };
                    for (0..n) |i| {
                        const aa = @as(f32, @floatFromInt(i)) / k * tau;
                        const q = F.rot(p.x, p.y, -aa);
                        const rx = q[0] - 0.56;
                        const ry = q[1];
                        const d = @abs(rx) / 0.14 + @abs(ry) / 0.075 - 1.0;
                        const rim = F.band(d, 0.0, 0.18, 0.08);
                        const inner = fill(d + 0.52, 0.08);
                        best = .{ @max(best[0], @max(rim, inner)), @max(best[1], inner + rim * 0.45) };
                    }
                },
                .flames => for (0..n) |i| {
                    const iu: u32 = @intCast(i);
                    const aa = @as(f32, @floatFromInt(i)) / k * tau + F.rnd(iu, p.seed) * 0.4;
                    const q = F.rot(p.x, p.y, -aa);
                    const d = F.lens(q[0], q[1] + @sin(q[0] * 10) * 0.03, 0.30, 0, 0.62 + 0.15 * F.rnd(iu + 1, p.seed), 0, 0.07, 0.35);
                    const c = fill(d, 0.01);
                    best = .{ @max(best[0], c), @max(best[1], c * 0.6) };
                },
                .threads => for (0..n) |i| {
                    const iu: u32 = @intCast(i);
                    const aa = @as(f32, @floatFromInt(i)) / k * pi + F.rnd(iu, p.seed) * 0.3;
                    const q = F.rot(p.x, p.y, -aa);
                    const c = fill(@abs(q[1] + @sin(q[0] * 7 + @as(f32, @floatFromInt(i))) * 0.02) - 0.005, 0.005) * sstep(0.7, 0.55, @abs(q[0]));
                    best = .{ @max(best[0], c * 0.9), @max(best[1], c) };
                },
                .fists => for (0..n) |i| {
                    const iu: u32 = @intCast(i);
                    const aa = @as(f32, @floatFromInt(i)) / k * tau + F.rnd(iu, p.seed) * 0.5;
                    const rr = 0.45 + 0.15 * F.rnd(iu + 2, p.seed);
                    const d = F.len(p.x - @cos(aa) * rr, p.y - @sin(aa) * rr) - 0.06 - 0.03 * F.rnd(iu + 3, p.seed);
                    const c = F.band(d, 0, 0.012, 0.01) + fill(d + 0.03, 0.01) * 0.4;
                    best = .{ @max(best[0], c), @max(best[1], c * 0.5) };
                },
                .snow => {
                    const cl = F.cells(p.x * 6, p.y * 6, p.seed +% 2, 1);
                    const q = F.rot(p.x * 6 - cl.cx, p.y * 6 - cl.cy, F.rnd(cl.id, 1) * pi);
                    const aq = @abs(F.angle(q[0], q[1]));
                    const star = F.len(q[0], q[1]) - 0.18 * (0.4 + 0.6 * @abs(@cos(aq * 3)));
                    const c = if (F.rnd(cl.id, 4) < 0.35 and r < 0.8) fill(star, 0.03) else 0;
                    best = .{ c, c };
                },
            }
            _ = a;
            return best;
        }
    }.f;
}
