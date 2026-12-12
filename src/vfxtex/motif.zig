const std = @import("std");
const F = @import("field.zig");
const sstep = F.sstep;
const clamp01 = F.clamp01;
const pi = F.pi;
const tau = F.tau;
const f32f = F.f32f;
const u32i = F.u32i;

pub const P = struct { x: f32, y: f32, u: f32, v: f32, t: f32, frame: u32, frames: u32, px: f32, seed: u32 };
pub const Px = [4]f32;
pub const Gen = *const fn (P) Px;
pub const C = struct { p: P, r: f32, a: f32, sd: u32, det: f32 };
pub fn fill(d: f32, soft: f32) f32 {
    return sstep(soft, -soft, d);
}
pub fn px4(s: f32, c: f32, e: f32, d: f32) Px {
    return .{ clamp01(s), clamp01(c), clamp01(e), clamp01(d) };
}
pub fn max2(a: [2]f32, c: f32, h: f32) [2]f32 {
    return .{ @max(a[0], c), @max(a[1], h) };
}
pub fn max2k(a: [2]f32, c: f32, hk: f32) [2]f32 {
    return .{ @max(a[0], c), @max(a[1], c * hk) };
}
pub fn seedOf(p: P, comptime rt: bool) u32 {
    return if (rt) p.seed +% p.frame *% 193 else p.seed;
}
pub fn makeCtx(p: P, comptime rt: bool, comptime det_cells: i32) C {
    const sd = seedOf(p, rt);
    return .{ .p = p, .r = F.len(p.x, p.y), .a = F.angle(p.x, p.y), .sd = sd, .det = F.fbmTile(p.u, p.v, if (rt) 5 else det_cells, sd, 3) };
}
pub const Pan = enum { licks, web, cloud, grain };
pub const Motif = enum { seams, diamonds, moon_phases, kiln, bolts, feathers, bamboo, flames, threads, axes, fists, needles, snow, none };
pub const Prim = union(enum) {
    glow: struct { power: f32 = 2.2, breakup: f32 = 0.35, wisps: f32 = 5, squash: f32 = 1 },
    streak: struct { width: f32 = 0.32, head: f32 = 0.25, tail: f32 = 1.6, fibres: f32 = 9, kink: f32 = 0, ragged: f32 = 0.35, split: f32 = 0 },
    crescent: struct { span: f32 = 1.15, radius: f32 = 0.86, thick: f32 = 0.34, lead: f32 = 0.62, teeth: f32 = 0, fibres: f32 = 14, hollow: f32 = 0.35, curl: f32 = 0, trail: f32 = 0.5 },
    ring: struct { r: f32 = 0.78, w: f32 = 0.06, breaks: f32 = 0.35, ticks: u32 = 0, tick_len: f32 = 0.12, inner: f32 = 0, brush: f32 = 0.5, glow: f32 = 0.35 },
    burst: struct { spikes: u32 = 7, long: f32 = 0.95, short: f32 = 0.45, width: f32 = 0.09, core: f32 = 0.32, ring: f32 = 0, jag: f32 = 0.3, dots: u32 = 0 },
    swirl: struct { arms: u32 = 3, tight: f32 = 2.2, width: f32 = 0.5, hole: f32 = 0.18, fibres: f32 = 18 },
    crack: struct { scale: f32 = 5, radial: u32 = 6, web: f32 = 0.6, width: f32 = 0.022, reach: f32 = 0.95 },
    shard: struct { sides: u32 = 5, sharp: f32 = 0.6, facets: u32 = 3, chip: f32 = 0.3, long: f32 = 1.0 },
    smoke: struct { grow: f32 = 0.5, warp: f32 = 0.6, lumps: f32 = 3, thin: f32 = 0.7, rise: f32 = 0.2 },
    veil: struct { cells: i32 = 0, crack_w: f32 = 0.035, streaks: i32 = 9, base: f32 = 0.6, film: f32 = 0.1, jit: f32 = 0.9 },
    pan: struct { kind: Pan, nx: i32 = 8, ny: i32 = 3, sharp: f32 = 2.5, width: f32 = 0.05 },
    swing: struct { fibres: u32 = 10, edge: f32 = 0.1, reach: f32 = 0.8, teeth: f32 = 0, chips: f32 = 0, wisp: f32 = 0, hollow: f32 = 0, ragged: f32 = 0.3 },
    leaf: struct { width: f32 = 0.26, curve: f32 = 0.25, veins: f32 = 7, serrate: f32 = 0, feather: bool = false, split: f32 = 0, bulge: f32 = 0.7 },
    flame: struct { tongues: f32 = 3, lean: f32 = 0, height: f32 = 1.0, flicker: f32 = 1 },
    ember: struct { count: u32 = 5, tail: f32 = 0.5 },
    stalk: struct { width: f32 = 0.16, nodes: f32 = 3, leaves: f32 = 0.6 },
    dust: struct { clumps: f32 = 5, grain: f32 = 0.5 },
    bolt: struct { branches: u32 = 3, jag: f32 = 0.35, width: f32 = 0.035, glow: f32 = 0.18 },
    cord: struct { strands: u32 = 3, twist: f32 = 9, width: f32 = 0.05, sag: f32 = 0, links: f32 = 0, beads: f32 = 0 },
    ink: struct { drops: f32 = 0.5, spread: f32 = 0.55, rim: f32 = 0.5, streaks: u32 = 5 },
    claw: struct { n: u32 = 3, curve: f32 = 0.35, width: f32 = 0.07, spacing: f32 = 0.32 },
    sigil: struct { rings: [3]f32 = .{ 0.92, 0.70, 0 }, spokes: u32 = 0, motif: Motif = .none, motif_n: u32 = 6, rough: f32 = 0.4 },
};
const evals = .{ .glow = evalGlow, .streak = evalStreak, .crescent = evalCrescent, .ring = evalRing, .burst = evalBurst, .swirl = evalSwirl, .crack = evalCrack, .shard = evalShard, .smoke = evalSmoke, .veil = evalVeil, .pan = evalPan, .swing = evalSwing, .leaf = evalLeaf, .flame = evalFlame, .ember = evalEmber, .stalk = evalStalk, .dust = evalDust, .bolt = evalBolt, .cord = evalCord, .ink = evalInk, .claw = evalClaw, .sigil = evalSigil };
pub fn evalDispatch(p: P, comptime tag: @typeInfo(Prim).@"union".tag_type.?, o: anytype, comptime rt: bool) Px {
    const f = @field(evals, @tagName(tag));
    return if (@typeInfo(@TypeOf(f)).@"fn".param_types.len == 3) f(p, o, rt) else f(p, o);
}
pub fn g(comptime pr: Prim) Gen {
    return struct {
        fn f(p: P) Px {
            return switch (pr) {
                inline else => |o, tag| evalDispatch(p, tag, o, false),
            };
        }
    }.f;
}
fn evalGlow(p: P, o: anytype, comptime rt: bool) Px {
    const c = makeCtx(p, rt, 4);
    const rsq = F.len(p.x, p.y * o.squash);
    const r0 = if (rt) c.r else rsq;
    const n = F.fbm(@cos(c.a) * o.wisps + r0 * 2, @sin(c.a) * o.wisps - r0 * 3, c.sd, 4);
    const rr = rsq + (n - 0.5) * o.breakup * r0;
    const s = std.math.pow(f32, clamp01(1 - rr), o.power);
    return px4(s, std.math.pow(f32, clamp01(1 - r0 * 1.7), 2.5) + s * 0.25, 1 - rr * 0.8 + (n - 0.5) * 0.4, c.det);
}
fn evalStreak(p: P, o: anytype, comptime rt: bool) Px {
    const sd = seedOf(p, rt);
    const s = (p.x + 1) * 0.5;
    const y = p.y - o.kink * (s * s - s) * 1.6;
    const w = o.width * @min(std.math.pow(f32, clamp01(s), o.tail) * std.math.pow(f32, clamp01((1 - s) / o.head), 0.5), 1);
    const fib = F.ridge(p.x * 1.4 + 3, y * o.fibres, sd, 4);
    var cov = fill(@abs(y) - w * (0.75 + 0.5 * fib) - (F.fbm(p.x * 6, y * 3, sd +% 9, 3) - 0.5) * o.ragged * w, 0.04 + 0.05 * (1 - s)) * (if (rt) 0.55 + 0.45 * fib else 1);
    if (o.split > 0) cov *= 1 - o.split * F.band(y, 0, w * 0.18, w * 0.12) * sstep(0.2, 0.6, s) * (1 - sstep(0.85, 1, s));
    if (!rt) cov *= 0.55 + 0.45 * fib;
    return px4(cov, F.band(y, 0, w * 0.25, w * 0.35) * sstep(0.35, 0.9, s) + cov * 0.2, s * 0.75 + fib * 0.25 + (if (rt) @as(f32, 0) else (F.noise(p.x * 9, p.y * 9, sd) - 0.5) * 0.15), F.flowTile(p.u, p.v, 3, 24, sd));
}
fn evalCrescent(p: P, o: anytype, comptime rt: bool) Px {
    const sd = seedOf(p, rt);
    const y = p.y + 0.36;
    const r = F.len(p.x, y);
    const a = F.angle(y, p.x);
    if (@abs(a) > o.span + 0.3) return if (rt) px4(0, 0, 0, F.fbmTile(p.u, p.v, 5, sd, 3)) else .{ 0, 0, 0, F.fbmTile(p.u, p.v, 4, sd, 2) };
    const s = clamp01((a + o.span) / (2 * o.span));
    const prof = std.math.pow(f32, @max(@sin(pi * std.math.pow(f32, s, @log(0.5) / @log(if (rt) @max(o.lead, 0.05) else o.lead))), 0), 0.8);
    const R = o.radius - (if (rt) @as(f32, 0) else o.curl * s * s * s * 0.25);
    const th = o.thick * prof;
    const inner = (R - th) - r;
    const end = sstep(-0.01, 0.07, s) * sstep(1.01, 0.93, s);
    const depth = clamp01((R - r) / @max(th, 0.01));
    const fib = F.ridge(s * 3 + 1, depth * o.fibres * 0.35, sd, 4);
    const body = fill(@max(r - (R - (if (o.teeth > 0) o.teeth * th * 0.45 * sstep(0.5, 0.85, F.cells(s * 26, 0.5, sd, 1).f1) else 0)), inner), (if (rt) @as(f32, 0.012) else 0.010) + 0.02 * (1 - s)) * end;
    return px4(@max(body * (0.5 + 0.5 * fib) * (1 - o.hollow * F.band(depth, 0.5, 0.12, 0.15)), (if (inner > 0) o.trail * sstep(0.3 * prof + 0.02, 0, inner) * prof * end * (if (rt) @as(f32, 1) else 0.35 + 0.65 * F.fbm(s * 9, r * 7, sd +% 3, 3)) else 0) * 0.5), body * (sstep(0.4, 0, depth) * (0.35 + 0.65 * s) + fib * 0.15), if (rt) s * 0.7 + (1 - depth) * 0.2 else s * 0.7 + (1 - depth) * 0.15 + (F.noise(s * 30, depth * 6, sd) - 0.5) * 0.3, F.flowTile(p.u, p.v, 2, 20, sd));
}
fn evalBurst(p: P, o: anytype, comptime rt: bool) Px {
    const c = makeCtx(p, rt, 6);
    var ch: [2]f32 = .{ 0, 0 };
    var a0 = F.rnd(1, c.sd) * tau;
    const sp_n = if (rt) @max(o.spikes, 1) else o.spikes;
    for (0..sp_n) |i| {
        const iu = u32i(i);
        a0 += tau / f32f(sp_n) * (if (rt) 0.65 + 0.7 * F.rnd(iu + 11, c.sd) else 0.55 + 0.9 * F.rnd(iu + 11, c.sd));
        const l = if (i == 0) o.long else o.short * (0.6 + (if (rt) @as(f32, 0.75) else 0.8) * F.rnd(iu + 31, c.sd));
        const w = o.width * (if (i == 0) (if (rt) @as(f32, 1.25) else 1.3) else (if (rt) @as(f32, 0.75) + 0.5 * F.rnd(iu + 51, c.sd) else 0.7 + 0.6 * F.rnd(iu + 51, c.sd)));
        const bx = @cos(a0) * l;
        const by = @sin(a0) * l;
        const cv = fill(F.lens(p.x, p.y, 0, 0, bx, by, w, 0.35) + (F.fbm(p.x * 7, p.y * 7, c.sd +% iu, 2) - 0.5) * o.jag * w * 0.6, 0.015);
        const sg = F.seg(p.x, p.y, 0, 0, bx, by);
        ch = max2(ch, cv, cv * sstep(w * 0.5, 0, sg[0]) * (if (rt) @as(f32, 1) else 1 - sg[1] * 0.7));
    }
    const core = std.math.pow(f32, clamp01(1 - c.r / (if (rt) @max(o.core, 0.05) else o.core)), 1.6);
    ch = max2(ch, core, core * core);
    if (o.ring > 0) {
        if (rt) ch[0] = @max(ch[0], F.band(c.r, o.ring, 0.025, 0.02) * 0.8) else {
            const gap = sstep(0.35, 0.55, F.fbm(@cos(c.a) * 2.5, @sin(c.a) * 2.5, c.sd +% 77, 3));
            ch[0] = @max(ch[0], F.band(c.r, o.ring, 0.025 + 0.02 * gap, 0.02) * gap * 0.85);
        }
    }
    if (!rt and o.dots > 0) {
        const cl = F.cells(p.x * 7, p.y * 7, c.sd +% 5, 0.9);
        if (F.rnd(cl.id, 3) < f32f(o.dots) / 40.0 and c.r > 0.3 and c.r < 0.95) ch[0] = @max(ch[0], fill(cl.f1 - 0.07 * F.rnd(cl.id, 9), 0.02));
    }
    return px4(ch[0], ch[1], 1 - c.r * 0.85 + (if (rt) @as(f32, 0) else (F.noise(p.x * 8, p.y * 8, c.sd +% 1) - 0.5) * 0.25), c.det);
}
fn evalRing(p: P, o: anytype, comptime rt: bool) Px {
    const c = makeCtx(p, rt, 8);
    const s = (c.a + pi) / tau;
    const n = F.fbm(@cos(c.a) * 3, @sin(c.a) * 3, c.sd, 4);
    const w = o.w * (0.55 + 0.9 * n);
    const gap = sstep(o.breaks - 0.08, o.breaks + 0.08, F.fbm(@cos(c.a) * 1.7 + 4, @sin(c.a) * 1.7, c.sd +% 21, 3));
    const brush = 1 - o.brush * (1 - F.ridge(s * 40, (c.r - o.r) / (if (rt) @max(o.w, 0.01) else o.w) * 2, c.sd +% 2, 3));
    var ch: [2]f32 = .{ F.band(c.r, o.r, w, 0.02) * gap * brush, F.band(c.r, o.r - w * 0.4, w * 0.25, 0.02) * gap };
    if (!rt) ch[0] = @max(ch[0], o.glow * gap * std.math.exp(-@abs(c.r - o.r) * 14) * 0.6);
    if (o.inner > 0) ch[0] = @max(ch[0], F.band(c.r, o.inner, if (rt) 0.014 else 0.012, 0.012) * (0.4 + 0.6 * sstep(0.3, 0.5, n)));
    if (o.ticks > 0) {
        const k = f32f(o.ticks);
        if (rt) ch = max2k(ch, F.band(F.fract(s * k), 0.5, 0.08, 0.04) * F.band(c.r, o.r - o.w - o.tick_len * 0.5, o.tick_len * 0.5, 0.02), 0.5) else {
            const ss = s * k + (F.noise(s * k, 1, c.sd) - 0.5) * 0.8;
            const id = u32i(@mod(@as(i32, @intFromFloat(@floor(ss))), @as(i32, @intCast(o.ticks))));
            const l = o.tick_len * (0.5 + F.rnd(id + 99, c.sd));
            const tw = 0.014 * k / (tau * @max(c.r, 0.1));
            if (F.rnd(id, c.sd) > 0.2) ch = max2k(ch, F.band(F.fract(ss), 0.5, tw, tw * 0.8) * F.band(c.r, o.r - o.w - l * 0.5 - 0.02, l * 0.5, 0.02), 0.5);
        }
    }
    return px4(ch[0], ch[1], s * 0.8 + n * 0.2, c.det);
}
fn evalCrack(p: P, o: anytype, comptime rt: bool) Px {
    const sd = seedOf(p, rt);
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    var line: f32 = 0;
    var a0 = F.rnd(5, sd) * tau;
    const rn = if (rt) @max(o.radial, 1) else o.radial;
    for (0..rn) |i| {
        const iu = u32i(i);
        a0 += tau / f32f(rn) * (0.5 + F.rnd(iu, sd));
        const reach = o.reach * (0.55 + 0.45 * F.rnd(iu + 40, sd));
        var da = a - a0 - (F.fbm(r * 6 + f32f(i) * 3, 0.5, sd +% iu, 3) - 0.5) * 0.55 * r;
        da -= tau * @round(da / tau);
        line = @max(line, fill(@abs(da) * r - o.width * (1.4 - r / reach) * (if (rt) @as(f32, 1) else 0.6 + 0.8 * F.noise(r * 20, f32f(iu), sd)), 0.01) * sstep(reach, reach * 0.85, r));
    }
    const cl = F.cells(p.x * o.scale + 3, p.y * o.scale - 1, sd +% 7, 0.85);
    const webd = cl.f2 - cl.f1;
    const web = fill(webd - o.width * o.scale * 0.9 * (1 - r), 0.03) * o.web * sstep(o.reach, 0.2, r) * sstep(0.06, 0.2, r);
    const cov = @max(line, web);
    return px4(cov, if (rt) line * (1 - r * 0.7) + web * 0.4 else cov * sstep(o.width * 1.2, 0, @min(webd / o.scale, 1)) * 0.6 + line * (1 - r) * 0.6, 1 - r * 0.9 + (if (rt) @as(f32, 0) else (F.noise(p.x * 11, p.y * 11, sd) - 0.5) * 0.15), F.fbmTile(p.u, p.v, 5, if (rt) sd else sd +% 3, if (rt) 3 else 4));
}
fn evalShard(p: P, o: anytype, comptime rt: bool) Px {
    const sd = p.seed +% p.frame *% (if (rt) @as(u32, 193) else 977);
    const x = p.x / (if (rt) @max(o.long, 0.1) else o.long);
    var d: f32 = -9;
    var a0 = F.rnd(1, sd) * tau;
    const sn = if (rt) @max(o.sides, 3) else o.sides;
    for (0..sn) |i| {
        const iu = u32i(i);
        a0 += tau / f32f(sn) * ((if (rt) @as(f32, 0.65) + 0.7 * F.rnd(iu + 3, sd) else 0.6 + 0.8 * F.rnd(iu + 3, sd)));
        d = @max(d, x * @cos(a0) + p.y * @sin(a0) - (0.55 + (if (rt) @as(f32, 0.3) else 0.35) * F.rnd(iu + 17, sd) + (if (i == 0) o.sharp * 0.35 else 0)) * (if (i == 0) @as(f32, 1.0) else 0.75));
    }
    d += (F.fbm(x * 9, p.y * 9, sd, 3) - 0.5) * o.chip * 0.12;
    const cov = fill(d, if (rt) 0.015 else 0.012);
    const rim = sstep(-0.06, -0.01, d);
    const det = F.fbmTile(p.u, p.v, if (rt) 5 else 6, sd, 3);
    if (rt) return px4(cov, cov * (0.35 + rim * 0.75), (1 + d) * 0.5 + F.noise(x * 5, p.y * 5, sd) * 0.3, det);
    const cl = F.cells(x * 1.6 + 7, p.y * 1.6, sd, 1);
    const c2 = F.cells(x * 6, p.y * 6, sd +% 5, 0.9);
    return px4(cov, cov * ((0.35 + 0.65 * F.rnd(cl.id, 3)) * 0.35 + rim * 0.8 - sstep(0.04, 0, c2.f2 - c2.f1) * 0.5), F.rnd(cl.id, 8) * 0.6 + (1 + d) * 0.3, det);
}
fn evalSmoke(p: P, o: anytype, comptime rt: bool) Px {
    const y = p.y + o.rise * p.t;
    if (rt) {
        const sd = seedOf(p, rt);
        const n = F.fbm(p.x * o.lumps + 2, y * o.lumps - p.t * 2, sd, 4);
        const cov = fill(F.len(p.x, y) - (0.35 + o.grow * p.t) * (0.5 + 0.7 * n), 0.12 + 0.08 * p.t) * (1 - o.thin * p.t * 0.65);
        return px4(cov, cov * clamp01(0.65 - y * 0.5), n * 0.7 + (1 - p.t) * 0.3, F.fbmTile(p.u, p.v, 5, sd, 3));
    }
    const qx = p.x + (F.fbm(p.x * 1.8 + p.t * 1.3, y * 1.8, p.seed, 4) - 0.5) * o.warp * (0.5 + p.t);
    const qy = y + (F.fbm(p.x * 1.8, y * 1.8 - p.t * 1.1, p.seed +% 9, 4) - 0.5) * o.warp * (0.5 + p.t);
    const lumpy = F.fbm(qx * o.lumps + 4, qy * o.lumps, p.seed +% 3, 5);
    return px4(sstep(0.45, -0.25, F.len(qx, qy) / (0.42 + o.grow * p.t) - 0.55 - lumpy * 0.65) * (1 - o.thin * p.t * p.t) * (1 - sstep(0.25 + 0.6 * p.t, 0.65 + 0.4 * p.t, F.fbm(qx * 4, qy * 4 + p.t, p.seed +% 5, 4)) * 0.8), clamp01(0.55 - qy * 0.45 - qx * 0.25 + (lumpy - 0.5) * 0.8), lumpy, F.fbmTile(p.u, p.v, 4, p.seed, 4));
}
fn evalSwirl(p: P, o: anytype, comptime rt: bool) Px {
    const c = makeCtx(p, rt, 6);
    const k = f32f(if (rt) @max(o.arms, 1) else o.arms);
    const sp = (c.a + std.math.log(f32, std.math.e, @max(c.r, 0.01)) * o.tight) * k / tau;
    const arm = F.fract(sp);
    const id = u32i(@as(i32, @intFromFloat(@mod(@floor(sp), k))));
    const mask = F.band(arm, 0.5, (if (rt) o.width else o.width * (0.7 + 0.6 * F.rnd(id, c.sd))) * 0.5, 0.12) * sstep(o.hole, o.hole + 0.15, c.r) * sstep(0.98, 0.7, c.r);
    const cov = mask * (0.5 + 0.5 * F.ridge(arm * 3, c.r * o.fibres, c.sd +% id, 3));
    return px4(cov, cov * sstep(0.2, 0, @abs(arm - 0.62)) + mask * (1 - c.r) * 0.3, arm * 0.5 + (1 - c.r) * 0.5, c.det);
}
fn evalVeil(p: P, o: anytype, comptime rt: bool) Px {
    const sd = seedOf(p, rt);
    const st = std.math.pow(f32, F.flowTile(p.u, p.v * 0.35, o.streaks, 2, sd +% 3), 3) * 1.4;
    const web: f32 = if (o.cells <= 0) 0 else blk: {
        const cl = F.cellsPP(p.u * f32f(o.cells), p.v * f32f(o.cells) * 0.55, sd +% 11, if (rt) 0.9 else o.jit, o.cells, 0);
        break :blk F.band(cl.f2 - cl.f1, 0, o.crack_w, 0.03) * (if (rt) @as(f32, 1) else 0.6 + 0.4 * F.rnd(cl.id, sd));
    };
    const base = sstep(0.72, 1.0, p.v) * o.base;
    return px4(@max(o.film * (0.55 + 0.9 * F.fbmTile(p.u, p.v, 4, sd, 3)) + st * 0.3 + base, web) * sstep(0.0, 0.18, p.v), web * (if (rt) @as(f32, 0.9) else 0.95) + base * 0.7 + st * 0.25, F.fbmTile(p.u, p.v, 3, sd +% 5, 4) * 0.8 + (1 - p.v) * 0.2, F.flowTile(p.u, p.v, 6, 3, sd +% 9));
}
fn evalSwing(p: P, o: anytype, comptime rt: bool) Px {
    const sd = seedOf(p, rt);
    const nf = f32f(if (rt) @max(o.fibres, 1) else o.fibres);
    const wob = (F.fbm(p.u * 3, p.v * 2, sd +% 2, 2) - 0.5) * o.ragged;
    const vv = p.v + wob * 0.25;
    const len_ = o.reach * ((if (rt) @as(f32, 0.4) + 0.7 * F.fbm(3.7, vv * nf * 0.6, sd +% 19, 2) else 0.35 + 0.75 * F.fbm(3.7, vv * nf * 0.6, sd +% 19, 2))) * (1 - 0.3 * p.v);
    const fib = clamp01(std.math.pow(f32, F.ridge(p.u * 1.3, vv * nf * 2.2, sd, 3), 1.8) * 1.6 + 0.25 * F.fbm(p.u * 2, vv * 6, sd +% 4, 3)) * sstep(len_, len_ * 0.35, p.u);
    const vmax = 1 - 0.8 * p.u;
    const edge = F.band(p.v, o.edge * 0.6, o.edge * 0.5, 0.05) * sstep(o.reach * 0.6, 0, p.u + wob * 0.2);
    var ch: [2]f32 = .{ @max(fib * sstep(0, 0.04, p.u) * std.math.pow(f32, clamp01(1 - p.u), 0.5) * sstep(vmax, vmax - 0.35, p.v) * (1 - o.hollow * F.band(p.v, 0.5, 0.14, 0.1)), edge), 0 };
    ch[1] = edge * 0.95 + (if (rt) ch[0] else fib) * sstep(0.35, 0, p.u) * 0.4;
    if (!rt and o.teeth > 0) ch = max2k(ch, sstep(0.18, 0.0, @abs(F.fract(p.u * 14 + F.noise(p.u * 5, 2, sd) * 1.5) - 0.5) - (0.32 - p.v * 1.6)) * sstep(0.3, 0.0, p.v) * sstep(o.reach, 0.1, p.u) * o.teeth, 0.6);
    if (!rt and o.chips > 0) {
        const cl = F.cells(p.u * 22, p.v * 7, sd +% 17, 0.9);
        const r = F.rnd(cl.id, sd);
        ch = max2(ch, sstep(0.16 + 0.12 * r, 0.05, cl.f1) * @as(f32, if (r < o.chips) 1 else 0) * sstep(0.2, 0.55, p.u) * sstep(1.0, 0.75, p.u) * sstep(0.9, 0.3, p.v) * 0.85, sstep(0.16 + 0.12 * r, 0.05, cl.f1) * @as(f32, if (r < o.chips) 1 else 0) * sstep(0.2, 0.55, p.u) * sstep(1.0, 0.75, p.u) * sstep(0.9, 0.3, p.v) * 0.5 * (1 - p.u));
    }
    if (!rt and o.wisp > 0) ch[0] = @max(ch[0], sstep(0.45, 0.75, F.fbm(p.u * 4 - p.v * 1.5, p.v * 3, sd +% 23, 4)) * sstep(0.25, 0.7, p.u) * sstep(1.0, 0.8, p.u) * sstep(1.0, 0.4, p.v) * 0.45 * o.wisp);
    return px4(ch[0], ch[1], if (rt) clamp01(p.u * 0.85) else clamp01(p.u * 0.8 + F.fbm(p.u * 6, p.v * 6, sd +% 5, 3) * 0.3), if (rt) F.flowTile(p.u, p.v, 3, 18, sd) else F.fbm(p.u * 8, p.v * 3, sd +% 9, 3));
}
fn panCh(p: P, o: anytype, comptime rt: bool, sd: u32, warp: f32) [2]f32 {
    switch (o.kind) {
        .licks => {
            const a = F.flowTile(p.u + warp, p.v, o.nx, o.ny, sd);
            return .{ std.math.pow(f32, clamp01(if (rt) a * 1.1 else a * 0.7 + F.flowTile(p.u - warp * 0.5, p.v, o.nx * 2, o.ny, sd +% 31) * 0.45), o.sharp) * (if (rt) @as(f32, 2.0) else 2.2), std.math.pow(f32, clamp01(a), o.sharp * 2) * (if (rt) @as(f32, 2.4) else 2.5) };
        },
        .web => {
            const k = F.cellsPP((p.u + warp) * f32f(o.nx), (p.v + warp) * f32f(o.ny), sd +% 3, 0.95, o.nx, o.ny);
            const r = if (rt) @as(f32, 1) else F.rnd(k.id, sd);
            return .{ F.band(k.f2 - k.f1, 0, o.width * (if (rt) @as(f32, 1) else 0.6 + 0.8 * r), 0.04) + 0.12 * F.fbmTile(p.u, p.v, 6, sd, 2), F.band(k.f2 - k.f1, 0, o.width * 0.35, 0.02) * r };
        },
        .cloud => return .{ sstep(0.35, 0.35 + 0.6 / (if (rt) @max(o.sharp, 0.2) else o.sharp), F.fbmTile(p.u + warp, p.v, o.nx, sd, 5)), sstep(0.55, 0.8, F.fbmTile(p.u + warp, p.v, o.nx, sd, 5)) },
        .grain => {
            const k = F.cellsPP(p.u * f32f(o.nx), p.v * f32f(o.nx), sd +% 5, 1.0, o.nx, o.nx);
            const r = F.rnd(k.id, sd +% 1);
            return .{ sstep(o.width * (0.4 + r), 0, k.f1) * @as(f32, if (r > 0.35) 1 else 0) + (if (rt) 0.08 * F.fbmTile(p.u, p.v, 5, sd, 3) else 0.1 * F.fbmTile(p.u, p.v, 4, sd, 2)), sstep(o.width * 0.4, 0, k.f1) };
        },
    }
}
fn evalPan(p: P, o: anytype, comptime rt: bool) Px {
    const sd = seedOf(p, rt);
    const ch = panCh(p, o, rt, sd, (F.fbmTile(p.u, p.v, 4, sd +% 7, 2) - 0.5) * 0.18);
    return px4(ch[0], ch[1], F.fbmTile(p.u, p.v, 3, sd +% 9, 3), F.flowTile(p.u, p.v, 4, 4, sd +% 13));
}
fn evalLeaf(p: P, o: anytype) Px {
    const sd = p.seed +% p.frame *% 131;
    const s = (p.x + 0.92) / 1.84;
    const y = p.y - o.curve * (0.6 + 0.8 * F.rnd(1, sd)) * (s * s - 0.3) * 0.8;
    var d = F.lens(p.x, y, -0.92, 0, 0.92, 0, o.width * (0.8 + 0.4 * F.rnd(2, sd)), o.bulge);
    if (o.serrate > 0) d += o.serrate * 0.03 * @abs(@sin(s * 38 + F.rnd(3, sd) * 6));
    if (o.split > 0) d = @max(d, -(F.seg(p.x, y, (F.rnd(4, sd) * 0.5 + 0.3) * 1.8 - 0.92, 0, (F.rnd(4, sd) * 0.5 + 0.3) * 1.8 - 0.62, (if (F.rnd(5, sd) > 0.5) @as(f32, 1) else -1) * o.width)[0] - 0.012 * o.split));
    const cov = fill(d, 0.012);
    const vein = F.band(F.fract((if (o.feather) @abs(y) * 26 - s * 60 else @abs(y) * o.veins * 2.2 - s * o.veins * 2) + F.noise(s * 10, y * 4, sd) * 0.4), 0.5, if (o.feather) 0.18 else 0.06, 0.05);
    return px4(cov * (0.75 + 0.25 * vein), cov * (F.band(y, 0, 0.012 + 0.012 * (1 - s), 0.01) * sstep(0.98, 0.6, s) * 0.9 + vein * 0.25 + sstep(-0.05, 0, d) * 0.35) * (0.55 + 0.45 * sstep(-o.width, o.width, y)), s * 0.6 + F.noise(p.x * 7, y * 7, sd) * 0.4, F.fbmTile(p.u, p.v, 4, sd, 3));
}
fn flameScroll(x: f32, y: f32, t: f32, seed: u32, k: f32) f32 {
    return F.mix(F.fbm(x * k, (y - t) * k * 1.3, seed, 4), F.fbm(x * k + 7.3, (y - t + 1) * k * 1.3, seed, 4), t);
}
fn evalFlame(p: P, o: anytype) Px {
    const x0 = p.x - o.lean * (p.y + 1) * 0.3;
    const y = (0.85 - p.y) / (1.75 * o.height);
    const n2 = flameScroll(x0 * 2.3, y * 1.7, p.t, p.seed +% 9, 3.5);
    const x = x0 + (flameScroll(x0, y, p.t, p.seed, 2.2 * o.tongues / 3) - 0.5) * 0.55 * y * o.flicker;
    const dens = 0.58 * std.math.pow(f32, clamp01(1 - y), 0.75) * sstep(-0.06, 0.18, y) - @abs(x) - (n2 - 0.5) * 0.35 * (0.3 + y) - y * 0.12;
    const cov = @max(sstep(-0.02, 0.06, dens) * sstep(-0.08, 0.02, y), sstep(0.62, 0.8, n2) * sstep(0.45, 0.7, y) * sstep(1.05, 0.85, y) * sstep(0.5, 0.1, @abs(x)) * 0.7);
    return px4(cov, sstep(0.05, 0.22, dens) * sstep(0.85, 0.1, y) + cov * 0.12, clamp01(1 - y) * 0.7 + n2 * 0.3, F.fbmTile(p.u, p.v, 4, p.seed, 3));
}
fn evalEmber(p: P, o: anytype) Px {
    const sd = p.seed +% p.frame *% 37;
    var ch: [2]f32 = .{ 0, 0 };
    for (0..o.count) |i| {
        const iu = u32i(i);
        const cx = (F.rnd(iu, sd) - 0.5) * 1.2;
        const cy = (F.rnd(iu + 20, sd) - 0.5) * 1.2;
        const sz = if (i == 0) @as(f32, 0.2) else 0.05 + 0.09 * F.rnd(iu + 40, sd);
        const sg = F.seg(p.x, p.y, cx, cy, cx - o.tail * sz * 2.5, cy + o.tail * sz * 1.5);
        const d = sg[0] - sz * (1 - sg[1] * 0.85) * (0.8 + 0.4 * F.fbm(p.x * 9, p.y * 9, sd +% iu, 2));
        const c = fill(d, sz * 0.35);
        ch = max2(ch, c, c * sstep(sz * 0.2, -sz * 0.5, d));
    }
    return px4(ch[0], ch[1], F.noise(p.x * 5, p.y * 5, sd), F.fbmTile(p.u, p.v, 4, sd, 3));
}
fn evalStalk(p: P, o: anytype) Px {
    const k = p.u * o.nodes + (F.noise(p.u * o.nodes * 2, 3, p.seed) - 0.5) * 0.25;
    const node = F.band(F.fract(k), 0.5, 0.02, 0.02);
    const w = o.width * (1 + node * 0.18);
    const body = F.band(p.y, 0, w, 0.015);
    const cyl = clamp01(1 - (p.y / w + 0.35) * (p.y / w + 0.35));
    var ch: [2]f32 = .{ body * (0.65 + 0.35 * cyl) * (0.75 + 0.25 * F.ridge(p.u * 4, p.y / w * 3, p.seed, 3)), body * (cyl * cyl * 0.7 + node * 0.6) };
    const id: u32 = @intFromFloat(@floor(k));
    if (F.rnd(id, p.seed) < o.leaves) ch = max2k(ch, fill(F.lens((F.fract(k) - 0.5) / o.nodes * 2 * 8, p.y * (if (id % 2 == 0) @as(f32, 1) else -1), 0, w, 1.6, w + 0.55, 0.09, 0.45), 0.02) * 0.85, 0.25 / 0.85);
    return px4(ch[0], ch[1], F.fract(k) * 0.5 + 0.5 * F.noise(p.u * 9, p.y * 4, p.seed), F.fbmTile(p.u, p.v, 6, p.seed, 3));
}
fn evalDust(p: P, o: anytype) Px {
    const sd = p.seed +% p.frame *% 59;
    const n = F.fbm(p.x * o.clumps * 0.45 + 3, p.y * o.clumps * 0.45, sd, 5);
    const fine = F.fbm(p.x * 9, p.y * 9, sd +% 7, 3);
    const d = F.len(p.x, p.y * 1.25) - 0.3 - n * 0.6;
    const cl = F.cells(p.x * 11, p.y * 11, sd +% 3, 1);
    const grit = if (F.rnd(cl.id, 5) < 0.18 * o.grain) fill(cl.f1 - 0.08 * F.rnd(cl.id, 6), 0.03) * sstep(0.5, -0.1, d) else 0;
    return px4(@max(sstep(0.25, -0.35, d) * (0.55 + 0.45 * fine), grit), clamp01(0.55 - p.y * 0.4 + (n - 0.5) + grit * 0.5), n * 0.7 + fine * 0.3, F.fbmTile(p.u, p.v, 5, sd, 3));
}
fn boltPath(x: f32, seed: u32, amp: f32) f32 {
    return ((F.fbm(x * 2.2, 0.5, seed, 5) - 0.5) * 2 + (F.noise(x * 11, 1.5, seed +% 1) - 0.5) * 0.35) * amp;
}
fn evalBolt(p: P, o: anytype) Px {
    const env = std.math.sin(pi * clamp01((p.x + 1) * 0.5));
    var d = @abs(p.y - boltPath(p.x, p.seed, o.jag) * env);
    var along = (p.x + 1) * 0.5;
    for (0..o.branches) |i| {
        const iu = u32i(i);
        const x0 = -0.6 + F.rnd(iu, p.seed) * 1.1;
        if (p.x > x0) {
            const l = p.x - x0;
            const db = @abs(p.y - (boltPath(x0, p.seed, o.jag) * std.math.sin(pi * clamp01((x0 + 1) * 0.5)) + (if (F.rnd(iu + 9, p.seed) > 0.5) @as(f32, 1) else -1) * l * (0.6 + 0.6 * F.rnd(iu + 3, p.seed)) + boltPath(p.x * 1.7, p.seed +% iu *% 13, o.jag * 0.5) * l)) / @max(sstep(0.55 + 0.3 * F.rnd(iu + 5, p.seed), 0.05, l), 0.05);
            if (db < d) {
                d = db;
                along = (x0 + 1) * 0.5 + l * 0.6;
            }
        }
    }
    const core = fill(d - o.width * (0.4 + env * 0.6), 0.008);
    return px4(@max(core, std.math.exp(-d / o.glow) * 0.55) * sstep(1.0, 0.92, @abs(p.x)), core, along, F.fbmTile(p.u, p.v, 8, p.seed, 3));
}
fn evalCord(p: P, o: anytype) Px {
    const y = p.y - o.sag * (1 - p.x * p.x) * 0.5;
    var ch: [2]f32 = .{ 0, 0 };
    if (o.links > 0) {
        const k = p.u * o.links;
        const odd = @mod(@floor(k), 2) > 0.5;
        const ry: f32 = if (odd) 0.06 else 0.22;
        const lx = (F.fract(k) - 0.5) * 2;
        ch[0] = F.band(F.len(lx * 0.75, y / ry * 0.75) - 0.75, 0, if (odd) 0.35 else 0.12, 0.08) * sstep(0.35, 0.2, @abs(y));
        ch[1] = ch[0] * sstep(0.0, -0.4, y / ry + lx * 0.3);
    } else for (0..o.strands) |i| {
        const fi = f32f(i);
        const ph = fi / f32f(o.strands) * tau;
        const yy = @sin(p.u * o.twist * tau + ph) * o.width * 1.2;
        const front = @cos(p.u * o.twist * tau + ph);
        const c = F.band(y, yy, o.width * (0.22 + 0.12 * front) * (0.7 + 0.6 * F.noise(p.u * 24 + fi * 3, fi, p.seed)), o.width * 0.12) * (0.75 + 0.25 * F.ridge(p.u * 40, (y - yy) / o.width * 4, p.seed +% u32i(i), 2));
        ch = max2(ch, c * (0.55 + 0.45 * front), c * sstep(0.3, 1, front));
    }
    if (o.beads > 0) {
        const bd = F.len((F.fract(p.u * o.beads) - 0.5) * 3, y / 0.12) - 0.9;
        ch = max2(ch, fill(bd, 0.15), fill(bd + 0.5, 0.2));
    }
    return px4(@max(ch[0], std.math.exp(-@abs(y) / @max(o.width * 1.6, 0.03)) * 0.3), ch[1], F.fract(p.u), F.fbmTile(p.u, p.v, 6, p.seed, 3));
}
fn evalInk(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const lobes = F.fbm(@cos(a) * 2.5, @sin(a) * 2.5, p.seed, 4);
    const d = r - o.spread * (0.55 + 0.7 * lobes) + (F.fbm(p.x * 8, p.y * 8, p.seed +% 1, 3) - 0.5) * 0.08;
    var cov = fill(d, 0.012);
    var a0 = F.rnd(2, p.seed) * tau;
    for (0..o.streaks) |i| {
        const iu = u32i(i);
        a0 += tau / f32f(o.streaks) * (0.4 + 1.2 * F.rnd(iu, p.seed));
        const l = 0.6 + 0.35 * F.rnd(iu + 7, p.seed);
        cov = @max(cov, fill(F.lens(p.x, p.y, @cos(a0) * 0.2, @sin(a0) * 0.2, @cos(a0) * l, @sin(a0) * l, 0.03 + 0.03 * F.rnd(iu + 2, p.seed), 0.3), 0.01));
    }
    const cl = F.cells(p.x * 9, p.y * 9, p.seed +% 4, 0.9);
    if (F.rnd(cl.id, 1) < o.drops * 0.35 and r > o.spread * 0.8 and r < 0.95) cov = @max(cov, fill(cl.f1 - 0.05 - 0.08 * F.rnd(cl.id, 2), 0.015));
    return px4(cov, sstep(-0.05 * o.rim - 0.01, -0.005, d) * fill(d, 0.012), 1 - r + (lobes - 0.5) * 0.4, F.fbmTile(p.u, p.v, 5, p.seed, 3));
}
fn evalClaw(p: P, o: anytype) Px {
    var ch: [2]f32 = .{ 0, 0 };
    var er: f32 = 0;
    for (0..o.n) |i| {
        const iu = u32i(i);
        const fi = f32f(i) - f32f(o.n - 1) * 0.5;
        const l0 = -0.9 + 0.3 * F.rnd(iu + 5, p.seed);
        const l1 = 0.95 - 0.45 * F.rnd(iu + 9, p.seed);
        const s = clamp01((p.x - l0) / (l1 - l0));
        const w = o.width * std.math.sin(pi * std.math.pow(f32, s, 0.6)) * (0.7 + 0.6 * F.rnd(iu + 13, p.seed));
        const d = @abs(p.y - (fi * o.spacing * (0.8 + 0.4 * F.rnd(iu, p.seed)) + o.curve * (s * s - s) * 1.2 - fi * 0.08 * s)) - w * (0.8 + 0.4 * F.noise(p.x * 18, fi, p.seed));
        if (p.x > l0 and p.x < l1) {
            const c = fill(d, 0.01);
            ch = max2(ch, c, c * sstep(-w * 0.6, 0, d));
            if (c > 0.5) er = s;
        }
    }
    return px4(ch[0], ch[1], er, F.flowTile(p.u, p.v, 3, 18, p.seed));
}
fn evalSigil(p: P, o: anytype) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const s = (a + pi) / tau;
    var ch: [2]f32 = .{ 0, 0 };
    for (o.rings, 0..) |rr, i| if (rr > 0) {
        const iu = u32i(i);
        const c = F.band(r, rr + (F.fbm(@cos(a) * 3, @sin(a) * 3, p.seed +% iu, 3) - 0.5) * 0.03 * o.rough, (if (i == 0) @as(f32, 0.028) else 0.014) * (0.6 + 0.8 * F.fbm(s * 12, f32f(iu), p.seed +% 5, 2)), 0.012) * sstep(0.18, 0.3, F.fbm(@cos(a) * 2 + f32f(i), @sin(a) * 2, p.seed +% 31 +% iu, 3));
        ch = max2(ch, c, if (i == 0) c else 0);
    };
    if (o.spokes > 0) {
        var a0 = F.rnd(77, p.seed) * tau;
        for (0..o.spokes) |i| {
            const iu = u32i(i);
            a0 += tau / f32f(o.spokes) * (0.6 + 0.8 * F.rnd(iu + 1, p.seed));
            const r0 = o.rings[1] * (0.3 + 0.4 * F.rnd(iu + 50, p.seed));
            const sg = F.seg(p.x, p.y, @cos(a0) * r0, @sin(a0) * r0, @cos(a0) * o.rings[0], @sin(a0) * o.rings[0]);
            ch[0] = @max(ch[0], fill(sg[0] - 0.008 - 0.01 * sg[1], 0.008) * 0.8);
        }
    }
    const m = sigilMotif(p, r, o);
    return px4(@max(@max(ch[0], m[0]), 0.12 * sstep(o.rings[0], o.rings[0] * 0.4, r) * (0.5 + F.fbm(p.x * 5, p.y * 5, p.seed, 3))), @max(ch[1], m[1]), s * 0.85 + (1 - r) * 0.15, F.fbmTile(p.u, p.v, 6, p.seed, 3));
}
fn sigilMotif(p: P, r: f32, o: anytype) [2]f32 {
    const n = o.motif_n;
    const k = f32f(n);
    var best: [2]f32 = .{ 0, 0 };
    switch (o.motif) {
        .none => {},
        .kiln => {
            const sx = p.x * 2.2;
            const y = p.y * 2.2 + 0.1;
            const mouth = @max(@max(F.len(sx, @min(y, 0)) - 0.42, @abs(sx) - 0.42), y - 0.32);
            const lip = F.band(mouth, 0, 0.03, 0.015);
            const gl = fill(mouth + 0.06, 0.04) * (0.4 + 0.6 * F.fbm(sx * 6, y * 6, p.seed, 3)) * sstep(0.35, -0.2, y);
            return .{ @max(lip, gl * 0.7), @max(lip * 0.6, gl) };
        },
        .seams => {
            const cl = F.cells(p.x * 4 + 2, p.y * 4, p.seed +% 11, 0.9);
            const c = fill(cl.f2 - cl.f1 - 0.05, 0.02) * sstep(0.7, 0.3, r);
            return .{ c, c };
        },
        .snow => {
            const cl = F.cells(p.x * 6, p.y * 6, p.seed +% 2, 1);
            const q = F.rot(p.x * 6 - cl.cx, p.y * 6 - cl.cy, F.rnd(cl.id, 1) * pi);
            const c = if (F.rnd(cl.id, 4) < 0.35 and r < 0.8) fill(F.len(q[0], q[1]) - 0.18 * (0.4 + 0.6 * @abs(@cos(@abs(F.angle(q[0], q[1])) * 3))), 0.03) else 0;
            return .{ c, c };
        },
        .diamonds => {
            const core_c = fill(@abs(p.x) / 0.16 + @abs(p.y) / 0.22 - 1.0, 0.06);
            best = .{ core_c, core_c };
            for (0..n) |i| {
                const q = F.rot(p.x, p.y, -(f32f(i) / k * tau));
                const d = @abs(q[0] - 0.56) / 0.14 + @abs(q[1]) / 0.075 - 1.0;
                const rim = F.band(d, 0.0, 0.18, 0.08);
                const inner = fill(d + 0.52, 0.08);
                best = max2(best, @max(rim, inner), inner + rim * 0.45);
            }
        },
        else => for (0..n) |i| {
            const iu = u32i(i);
            const base_a = f32f(i) / k * (if (o.motif == .threads) pi else tau);
            const jit: f32 = if (o.motif == .bolts) F.rnd(iu, p.seed) * 0.6 else if (o.motif == .flames) F.rnd(iu, p.seed) * 0.4 else if (o.motif == .threads) F.rnd(iu, p.seed) * 0.3 else (F.rnd(iu, p.seed) - 0.5) * 0.5;
            const q = F.rot(p.x, p.y, -(base_a + jit));
            switch (o.motif) {
                .moon_phases => {
                    const aa = base_a + (F.rnd(iu, p.seed) - 0.5) * 0.4;
                    const sz = 0.075 + 0.04 * F.rnd(iu + 3, p.seed);
                    best = max2k(best, fill(@max(F.len(p.x - @cos(aa) * 0.81, p.y - @sin(aa) * 0.81) - sz, -(F.len(p.x - @cos(aa) * 0.81 - (f32f(i) / k * 2 - 1) * sz * 1.4, p.y - @sin(aa) * 0.81) - sz)), 0.008), 0.8);
                },
                .fists => {
                    const aa = base_a + F.rnd(iu, p.seed) * 0.5;
                    const rr = 0.45 + 0.15 * F.rnd(iu + 2, p.seed);
                    const d = F.len(p.x - @cos(aa) * rr, p.y - @sin(aa) * rr) - 0.06 - 0.03 * F.rnd(iu + 3, p.seed);
                    best = max2k(best, F.band(d, 0, 0.012, 0.01) + fill(d + 0.03, 0.01) * 0.4, 0.5);
                },
                .bolts => if (q[0] > 0.15 and q[0] < 0.75 + 0.15 * F.rnd(iu + 4, p.seed)) {
                    best = max2k(best, fill(@abs(q[1] - (F.fbm(q[0] * 6, 0.5, p.seed +% iu, 3) - 0.5) * 0.25 * q[0]) - 0.012 * (1.2 - q[0]), 0.008), 1);
                },
                .flames => best = max2k(best, fill(F.lens(q[0], q[1] + @sin(q[0] * 10) * 0.03, 0.30, 0, 0.62 + 0.15 * F.rnd(iu + 1, p.seed), 0, 0.07, 0.35), 0.01), 0.6),
                .threads => best = max2k(best, fill(@abs(q[1] + @sin(q[0] * 7 + f32f(i)) * 0.02) - 0.005, 0.005) * sstep(0.7, 0.55, @abs(q[0])) * 0.9, 1.0 / 0.9),
                else => {
                    const l0 = 0.25 + 0.1 * F.rnd(iu + 2, p.seed);
                    const l1 = 0.66 + 0.12 * F.rnd(iu + 6, p.seed);
                    const w: f32 = if (o.motif == .feathers) 0.07 else if (o.motif == .bamboo) 0.035 else if (o.motif == .needles) 0.016 else 0.09;
                    var d = F.lens(q[0], q[1], l0, 0, l1, 0, w, if (o.motif == .axes) 0.25 else 0.6);
                    if (o.motif == .bamboo) d = @max(@abs(q[1]) - w * 0.5, @max(l0 - q[0], q[0] - l1)) + F.band(F.fract(q[0] * 9), 0.5, 0.04, 0.02) * 0.02;
                    best = max2k(best, fill(d, 0.008), F.band(q[1], 0, w * 0.3, w * 0.2));
                },
            }
        },
    }
    return best;
}
