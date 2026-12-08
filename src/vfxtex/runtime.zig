//! Runtime layered SDF texture generator (O(1) compile cost for all 160 heroes + live hot-reload).
const std = @import("std");
const root = @import("root.zig");
const F = @import("field.zig");
const m = @import("motif.zig");
const emblems = @import("emblems.zig");

const P = m.P;
const Px = m.Px;
const sstep = F.sstep;
const clamp01 = F.clamp01;
const mix = F.mix;
const fill = m.fill;
const pi = F.pi;
const tau = F.tau;

pub const max_per_hero: u32 = 16;
pub const dyn_slots: u32 = 16;
pub const dyn_base: u32 = root.count;
pub const total_layers: u32 = dyn_base + dyn_slots * max_per_hero;

pub fn slotLayer(slot_idx: u32, tex_idx: u32) u16 {
    return @intCast(dyn_base + slot_idx * max_per_hero + tex_idx);
}

pub const Prim = union(enum) {
    glow: struct { power: f32 = 2.2, breakup: f32 = 0.35, wisps: f32 = 5, squash: f32 = 1 },
    streak: struct { width: f32 = 0.32, head: f32 = 0.25, tail: f32 = 1.6, fibres: f32 = 9, kink: f32 = 0, ragged: f32 = 0.35, split: f32 = 0 },
    crescent: struct { span: f32 = 1.15, radius: f32 = 0.86, thick: f32 = 0.34, lead: f32 = 0.62, teeth: f32 = 0, fibres: f32 = 14, hollow: f32 = 0.35, trail: f32 = 0.5 },
    ring: struct { r: f32 = 0.78, w: f32 = 0.06, breaks: f32 = 0.35, ticks: u32 = 0, tick_len: f32 = 0.12, inner: f32 = 0, brush: f32 = 0.5 },
    burst: struct { spikes: u32 = 7, long: f32 = 0.95, short: f32 = 0.45, width: f32 = 0.09, core: f32 = 0.32, ring: f32 = 0, jag: f32 = 0.3 },
    swirl: struct { arms: u32 = 3, tight: f32 = 2.2, width: f32 = 0.5, hole: f32 = 0.18, fibres: f32 = 18 },
    crack: struct { scale: f32 = 5, radial: u32 = 6, web: f32 = 0.6, width: f32 = 0.022, reach: f32 = 0.95 },
    shard: struct { sides: u32 = 5, sharp: f32 = 0.6, chip: f32 = 0.3, long: f32 = 1.0 },
    smoke: struct { grow: f32 = 0.5, warp: f32 = 0.6, lumps: f32 = 3, thin: f32 = 0.7, rise: f32 = 0.2 },
    veil: struct { cells: i32 = 0, crack_w: f32 = 0.035, streaks: i32 = 9, base: f32 = 0.6, film: f32 = 0.1 },
    pan: struct { kind: m.Pan = .licks, nx: i32 = 8, ny: i32 = 3, sharp: f32 = 2.5, width: f32 = 0.05 },
    swing: struct { fibres: u32 = 10, edge: f32 = 0.1, reach: f32 = 0.8, teeth: f32 = 0, hollow: f32 = 0, ragged: f32 = 0.3 },
    // Bespoke hero emblem & elemental SDFs
    fox_flame: struct { tails: u32 = 3, curl: f32 = 0.55, spread: f32 = 0.75, core: f32 = 0.34 },
    heart_charm: struct { size: f32 = 0.68, hollow: f32 = 0.18, rim: f32 = 0.08, pulse: f32 = 0.3 },
    wind_spiral: struct { arms: u32 = 4, tight: f32 = 2.4, blades: u32 = 3, gap: f32 = 0.25 },
    shuriken: struct { blades: u32 = 4, spin_blur: f32 = 0.35, bore: f32 = 0.16, span: f32 = 0.88 },
    crown: struct { peaks: u32 = 3, width: f32 = 0.72, jag: f32 = 0.35, gem: bool = true },
    mirror_hex: struct { facets: u32 = 6, size: f32 = 0.78, rays: u32 = 6, bevel: f32 = 0.08 },
    void_eye: struct { size: f32 = 0.78, pupil_w: f32 = 0.09, lashes: u32 = 8, iris: f32 = 0.28 },
    lotus: struct { petals: u32 = 6, open: f32 = 0.78, width: f32 = 0.24, core: f32 = 0.18 },
    chain_rune: struct { links: u32 = 4, thick: f32 = 0.07, ring: f32 = 0.80, runes: u32 = 6 },
    snowflake: struct { branches: u32 = 6, spread: f32 = 0.78, thick: f32 = 0.045, crystal: f32 = 0.28 },
    bolt_zig: struct { jags: u32 = 5, amp: f32 = 0.22, width: f32 = 0.06, forks: u32 = 2, tile_x: bool = false },
    wave_crest: struct { curls: u32 = 3, foam: f32 = 0.35, arch: f32 = 0.72, thick: f32 = 0.14 },
    star_glyph: struct { points: u32 = 4, inner: f32 = 0.22, outer: f32 = 0.90, halo: f32 = 0.55 },
    sound_wave: struct { arcs: u32 = 4, span: f32 = 1.1, freq: f32 = 6.0, thick: f32 = 0.045 },
    claw_slash: struct { claws: u32 = 3, curve: f32 = 0.35, gap: f32 = 0.22, len: f32 = 0.85 },
    thorn_vine: struct { vines: u32 = 3, barbs: u32 = 6, curl: f32 = 0.45, thick: f32 = 0.05 },
    crosshair: struct { ring_r: f32 = 0.72, gap: f32 = 0.18, ticks: u32 = 4, thick: f32 = 0.035 },
    feather_fan: struct { plumes: u32 = 5, spread: f32 = 1.2, len: f32 = 0.86, width: f32 = 0.12 },
    gear_cog: struct { teeth: u32 = 8, outer: f32 = 0.84, inner: f32 = 0.42, bore: f32 = 0.18 },
    crow_silhouette: struct { wingspan: f32 = 0.86, sweep: f32 = 0.35, body: f32 = 0.14, tail: f32 = 0.24 },
    anchor: struct { span: f32 = 0.78, shank: f32 = 0.12, fluke: f32 = 0.34, ring: f32 = 0.18 },
    nightmare_face: struct { eye_w: f32 = 0.24, eye_h: f32 = 0.14, slant: f32 = 0.45, mouth_w: f32 = 0.56, teeth: u32 = 5 },
    chain_links: struct { links: u32 = 5, length: f32 = 1.6, thick: f32 = 0.055, width: f32 = 0.14 },
};

pub const BlendOp = enum { add, mul, max, sub };

pub const Layer = struct {
    prim: Prim,
    op: BlendOp = .add,
    scale: f32 = 1.0,
    rot: f32 = 0.0,
    ox: f32 = 0.0,
    oy: f32 = 0.0,
    weight: f32 = 1.0,
    warp: f32 = 0.0,
};

pub const TexDef = struct {
    name: []const u8,
    grid: u8 = 1,
    variants: bool = false,
    tile_u: bool = false,
    tile: bool = false,
    toon: bool = false,
    layers: []const Layer,
};

fn px4(s: f32, c: f32, e: f32, d: f32) Px {
    return .{ clamp01(s), clamp01(c), clamp01(e), clamp01(d) };
}

fn evalLayer(ly: Layer, p0: P) Px {
    var x = (p0.x - ly.ox) / @max(ly.scale, 0.05);
    var y = (p0.y - ly.oy) / @max(ly.scale, 0.05);
    if (ly.rot != 0) {
        const q = F.rot(x, y, -ly.rot);
        x = q[0];
        y = q[1];
    }
    if (ly.warp > 0) {
        const wx = F.fbm(x * 3.2, y * 3.2, p0.seed +% 19, 3) - 0.5;
        const wy = F.fbm(x * 3.2 + 4.1, y * 3.2 - 2.3, p0.seed +% 53, 3) - 0.5;
        x += wx * ly.warp;
        y += wy * ly.warp;
    }
    var p = p0;
    p.x = x;
    p.y = y;
    return evalPrim(ly.prim, p);
}

pub fn evalPrim(prim: Prim, p: P) Px {
    const r = F.len(p.x, p.y);
    const a = F.angle(p.x, p.y);
    const sd = p.seed +% p.frame *% 193;
    const det = F.fbmTile(p.u, p.v, 5, sd, 3);
    switch (prim) {
        .glow => |o| {
            const n = F.fbm(@cos(a) * o.wisps + r * 2, @sin(a) * o.wisps - r * 3, sd, 4);
            const rr = F.len(p.x, p.y * o.squash) + (n - 0.5) * o.breakup * r;
            const s = std.math.pow(f32, clamp01(1 - rr), o.power);
            const core = std.math.pow(f32, clamp01(1 - r * 1.7), 2.5);
            return px4(s, core + s * 0.25, 1 - rr * 0.8 + (n - 0.5) * 0.4, det);
        },
        .streak => |o| {
            const s = (p.x + 1) * 0.5;
            const y = p.y - o.kink * (s * s - s) * 1.6;
            const prof = std.math.pow(f32, clamp01(s), o.tail) * std.math.pow(f32, clamp01((1 - s) / o.head), 0.5);
            const w = o.width * @min(prof, 1);
            const fib = F.ridge(p.x * 1.4 + 3, y * o.fibres, sd, 4);
            const rag = (F.fbm(p.x * 6, y * 3, sd +% 9, 3) - 0.5) * o.ragged;
            var cov = fill(@abs(y) - w * (0.75 + 0.5 * fib) - rag * w, 0.04 + 0.05 * (1 - s)) * (0.55 + 0.45 * fib);
            if (o.split > 0) cov *= 1 - o.split * F.band(y, 0, w * 0.18, w * 0.12) * sstep(0.2, 0.6, s) * (1 - sstep(0.85, 1, s));
            const spine = F.band(y, 0, w * 0.25, w * 0.35) * sstep(0.35, 0.9, s);
            return px4(cov, spine + cov * 0.2, s * 0.75 + fib * 0.25, m.flowTile(p.u, p.v, 3, 24, sd));
        },
        .crescent => |o| {
            const cy: f32 = -0.36;
            const cr = F.len(p.x, p.y - cy);
            const ca = F.angle(p.y - cy, p.x);
            if (@abs(ca) > o.span + 0.3) return px4(0, 0, 0, det);
            const s = clamp01((ca + o.span) / (2 * o.span));
            const k = @log(0.5) / @log(@max(o.lead, 0.05));
            const prof = std.math.pow(f32, @max(@sin(pi * std.math.pow(f32, s, k)), 0), 0.8);
            const th = o.thick * prof;
            const chip = if (o.teeth > 0) o.teeth * th * 0.45 * sstep(0.5, 0.85, F.cells(s * 26, 0.5, sd, 1).f1) else 0;
            const outer = cr - (o.radius - chip);
            const inner = (o.radius - th) - cr;
            const end = sstep(-0.01, 0.07, s) * sstep(1.01, 0.93, s);
            const depth = clamp01((o.radius - cr) / @max(th, 0.01));
            const fib = F.ridge(s * 3 + 1, depth * o.fibres * 0.35, sd, 4);
            const body = fill(@max(outer, inner), 0.012 + 0.02 * (1 - s)) * end;
            const lane = 1 - o.hollow * F.band(depth, 0.5, 0.12, 0.15);
            const wake = if (inner > 0) o.trail * sstep(0.3 * prof + 0.02, 0, inner) * prof * end else 0;
            const cov = @max(body * (0.5 + 0.5 * fib) * lane, wake * 0.5);
            const hot = body * (sstep(0.4, 0, depth) * (0.35 + 0.65 * s) + fib * 0.15);
            return px4(cov, hot, s * 0.7 + (1 - depth) * 0.2, m.flowTile(p.u, p.v, 2, 20, sd));
        },
        .ring => |o| {
            const s = (a + pi) / tau;
            const n = F.fbm(@cos(a) * 3, @sin(a) * 3, sd, 4);
            const w = o.w * (0.55 + 0.9 * n);
            const gap = sstep(o.breaks - 0.08, o.breaks + 0.08, F.fbm(@cos(a) * 1.7 + 4, @sin(a) * 1.7, sd +% 21, 3));
            const brush = 1 - o.brush * (1 - F.ridge(s * 40, (r - o.r) / @max(o.w, 0.01) * 2, sd +% 2, 3));
            var cov = F.band(r, o.r, w, 0.02) * gap * brush;
            var hot = F.band(r, o.r - w * 0.4, w * 0.25, 0.02) * gap;
            if (o.inner > 0) cov = @max(cov, F.band(r, o.inner, 0.014, 0.012) * (0.4 + 0.6 * sstep(0.3, 0.5, n)));
            if (o.ticks > 0) {
                const kf: f32 = @floatFromInt(o.ticks);
                const ss = s * kf;
                const tk = F.band(F.fract(ss), 0.5, 0.08, 0.04) * F.band(r, o.r - o.w - o.tick_len * 0.5, o.tick_len * 0.5, 0.02);
                cov = @max(cov, tk);
                hot = @max(hot, tk * 0.5);
            }
            return px4(cov, hot, s * 0.8 + n * 0.2, det);
        },
        .burst => |o| {
            var cov: f32 = 0;
            var hot: f32 = 0;
            var a0 = F.rnd(1, sd) * tau;
            const sp_n = @max(o.spikes, 1);
            for (0..sp_n) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(sp_n)) * (0.65 + 0.7 * F.rnd(iu + 11, sd));
                const l = if (i == 0) o.long else o.short * (0.6 + 0.75 * F.rnd(iu + 31, sd));
                const w = o.width * (if (i == 0) @as(f32, 1.25) else 0.75 + 0.5 * F.rnd(iu + 51, sd));
                const bx = @cos(a0) * l;
                const by = @sin(a0) * l;
                const d = F.lens(p.x, p.y, 0, 0, bx, by, w, 0.35) + (F.fbm(p.x * 7, p.y * 7, sd +% iu, 2) - 0.5) * o.jag * w * 0.6;
                const c = fill(d, 0.015);
                cov = @max(cov, c);
                hot = @max(hot, c * sstep(w * 0.5, 0, F.seg(p.x, p.y, 0, 0, bx, by)[0]));
            }
            const core = std.math.pow(f32, clamp01(1 - r / @max(o.core, 0.05)), 1.6);
            cov = @max(cov, core);
            hot = @max(hot, core * core);
            if (o.ring > 0) cov = @max(cov, F.band(r, o.ring, 0.025, 0.02) * 0.8);
            return px4(cov, hot, 1 - r * 0.85, det);
        },
        .swirl => |o| {
            const k: f32 = @floatFromInt(@max(o.arms, 1));
            const sp = (a + std.math.log(f32, std.math.e, @max(r, 0.01)) * o.tight) * k / tau;
            const arm = F.fract(sp);
            const id: u32 = @intFromFloat(@mod(@floor(sp), k));
            const fib = F.ridge(arm * 3, r * o.fibres, sd +% id, 3);
            const c = F.band(arm, 0.5, o.width * 0.5, 0.12) * sstep(o.hole, o.hole + 0.15, r) * sstep(0.98, 0.7, r);
            const cov = c * (0.5 + 0.5 * fib);
            return px4(cov, cov * sstep(0.2, 0, @abs(arm - 0.62)) + c * (1 - r) * 0.3, arm * 0.5 + (1 - r) * 0.5, det);
        },
        .crack => |o| {
            var line: f32 = 0;
            var a0 = F.rnd(5, sd) * tau;
            const rn = @max(o.radial, 1);
            for (0..rn) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(rn)) * (0.5 + F.rnd(iu, sd));
                const reach = o.reach * (0.55 + 0.45 * F.rnd(iu + 40, sd));
                const zig = (F.fbm(r * 6 + @as(f32, @floatFromInt(i)) * 3, 0.5, sd +% iu, 3) - 0.5) * 0.55;
                var da = a - a0 - zig * r;
                da = da - tau * @round(da / tau);
                line = @max(line, fill(@abs(da) * r - o.width * (1.4 - r / reach), 0.01) * sstep(reach, reach * 0.85, r));
            }
            const cl = F.cells(p.x * o.scale + 3, p.y * o.scale - 1, sd +% 7, 0.85);
            const web = fill((cl.f2 - cl.f1) - o.width * o.scale * 0.9 * (1 - r), 0.03) * o.web * sstep(o.reach, 0.2, r) * sstep(0.06, 0.2, r);
            return px4(@max(line, web), line * (1 - r * 0.7) + web * 0.4, 1 - r * 0.9, det);
        },
        .shard => |o| {
            const x = p.x / @max(o.long, 0.1);
            var d: f32 = -9;
            var a0 = F.rnd(1, sd) * tau;
            const sn = @max(o.sides, 3);
            for (0..sn) |i| {
                const iu: u32 = @intCast(i);
                a0 += tau / @as(f32, @floatFromInt(sn)) * (0.65 + 0.7 * F.rnd(iu + 3, sd));
                const rr = 0.55 + 0.3 * F.rnd(iu + 17, sd) + (if (i == 0) o.sharp * 0.35 else 0);
                d = @max(d, x * @cos(a0) + p.y * @sin(a0) - rr * (if (i == 0) @as(f32, 1.0) else 0.75));
            }
            d += (F.fbm(x * 9, p.y * 9, sd, 3) - 0.5) * o.chip * 0.12;
            const cov = fill(d, 0.015);
            const rim = sstep(-0.06, -0.01, d);
            return px4(cov, cov * (0.35 + rim * 0.75), (1 + d) * 0.5 + F.noise(x * 5, p.y * 5, sd) * 0.3, det);
        },
        .smoke => |o| {
            const t = p.t;
            const y = p.y + o.rise * t;
            const n = F.fbm(p.x * o.lumps + 2, y * o.lumps - t * 2, sd, 4);
            const rr = F.len(p.x, y) - (0.35 + o.grow * t) * (0.5 + 0.7 * n);
            const cov = fill(rr, 0.12 + 0.08 * t) * (1 - o.thin * t * 0.65);
            return px4(cov, cov * clamp01(0.65 - y * 0.5), n * 0.7 + (1 - t) * 0.3, det);
        },
        .veil => |o| {
            const film = o.film * (0.55 + 0.9 * F.fbmTile(p.u, p.v, 4, sd, 3));
            const st = std.math.pow(f32, m.flowTile(p.u, p.v * 0.35, o.streaks, 2, sd +% 3), 3) * 1.4;
            var web: f32 = 0;
            if (o.cells > 0) {
                const n: f32 = @floatFromInt(o.cells);
                const c = F.cellsP(p.u * n, p.v * n * 0.55, sd +% 11, 0.9, o.cells);
                web = F.band(c.f2 - c.f1, 0, o.crack_w, 0.03);
            }
            const base = sstep(0.72, 1.0, p.v) * o.base;
            const top = sstep(0.0, 0.18, p.v);
            const s = @max(film + st * 0.3 + base, web) * top;
            return px4(s, web * 0.9 + base * 0.7 + st * 0.25, F.fbmTile(p.u, p.v, 3, sd +% 5, 4) * 0.8 + (1 - p.v) * 0.2, m.flowTile(p.u, p.v, 6, 3, sd +% 9));
        },
        .pan => |o| {
            const warp = (F.fbmTile(p.u, p.v, 4, sd +% 7, 2) - 0.5) * 0.18;
            var s: f32 = 0;
            var c: f32 = 0;
            switch (o.kind) {
                .licks => {
                    const f0 = m.flowTile(p.u + warp, p.v, o.nx, o.ny, sd);
                    s = std.math.pow(f32, clamp01(f0 * 1.1), o.sharp) * 2.0;
                    c = std.math.pow(f32, clamp01(f0), o.sharp * 2) * 2.4;
                },
                .web => {
                    const k = F.cellsPP((p.u + warp) * @as(f32, @floatFromInt(o.nx)), (p.v + warp) * @as(f32, @floatFromInt(o.ny)), sd +% 3, 0.95, o.nx, o.ny);
                    s = F.band(k.f2 - k.f1, 0, o.width, 0.04) + 0.12 * F.fbmTile(p.u, p.v, 6, sd, 2);
                    c = F.band(k.f2 - k.f1, 0, o.width * 0.35, 0.02);
                },
                .cloud => {
                    const cld = F.fbmTile(p.u + warp, p.v, o.nx, sd, 5);
                    s = sstep(0.35, 0.35 + 0.6 / @max(o.sharp, 0.2), cld);
                    c = sstep(0.55, 0.8, cld);
                },
                .grain => {
                    const nf: f32 = @floatFromInt(o.nx);
                    const k = F.cellsPP(p.u * nf, p.v * nf, sd +% 5, 1.0, o.nx, o.nx);
                    const rndv = F.rnd(k.id, sd +% 1);
                    s = sstep(o.width * (0.4 + rndv), 0, k.f1) * @as(f32, if (rndv > 0.35) 1 else 0) + 0.08 * det;
                    c = sstep(o.width * 0.4, 0, k.f1);
                },
            }
            return px4(s, c, F.fbmTile(p.u, p.v, 3, sd +% 9, 3), m.flowTile(p.u, p.v, 4, 4, sd +% 13));
        },
        .swing => |o| {
            const nf: f32 = @floatFromInt(@max(o.fibres, 1));
            const wob = (F.fbm(p.u * 3, p.v * 2, sd +% 2, 2) - 0.5) * o.ragged;
            const vv = p.v + wob * 0.25;
            const strand = std.math.pow(f32, F.ridge(p.u * 1.3, vv * nf * 2.2, sd, 3), 1.8) * 1.6 + 0.25 * F.fbm(p.u * 2, vv * 6, sd +% 4, 3);
            const len_ = o.reach * (0.4 + 0.7 * F.fbm(3.7, vv * nf * 0.6, sd +% 19, 2)) * (1 - 0.3 * p.v);
            var cov = clamp01(strand) * sstep(len_, len_ * 0.35, p.u) * sstep(0, 0.04, p.u) * std.math.pow(f32, clamp01(1 - p.u), 0.5);
            const vmax = 1 - 0.8 * p.u;
            cov *= sstep(vmax, vmax - 0.35, p.v) * (1 - o.hollow * F.band(p.v, 0.5, 0.14, 0.1));
            const edge = F.band(p.v, o.edge * 0.6, o.edge * 0.5, 0.05) * sstep(o.reach * 0.6, 0, p.u + wob * 0.2);
            cov = @max(cov, edge);
            return px4(cov, edge * 0.95 + cov * sstep(0.35, 0, p.u) * 0.4, clamp01(p.u * 0.85), m.flowTile(p.u, p.v, 3, 18, sd));
        },
        // --------------------------------------------------- Unique Emblem SDFs
        .fox_flame => |o| {
            const tn: usize = @max(o.tails, 1);
            var cov: f32 = 0;
            var hot: f32 = 0;
            for (0..tn) |i| {
                const fi: f32 = @floatFromInt(i);
                const center_i: f32 = @as(f32, @floatFromInt(tn - 1)) * 0.5;
                const ang = (fi - center_i) * o.spread * 0.65;
                const q = F.rot(p.x, p.y + 0.35, -ang);
                const s = clamp01((0.9 - q[1]) / 1.6);
                const wave = @sin(s * pi * 2.2 + fi) * o.curl * 0.24 * s;
                const w = (0.30 - 0.26 * s * s) * (if (i == tn / 2) @as(f32, 1.15) else 0.85);
                const d = @abs(q[0] - wave) - w * (0.8 + 0.3 * F.fbm(q[0] * 5, s * 6, sd +% @as(u32, @intCast(i)), 3));
                const tongue = fill(d, 0.03) * sstep(-0.2, 0.15, q[1] * -1 + 0.45) * sstep(1.0, 0.72, s);
                cov = @max(cov, tongue);
                hot = @max(hot, tongue * sstep(w * 0.7, 0.0, @abs(q[0] - wave)) * (1 - s * 0.5));
            }
            const orb = std.math.pow(f32, clamp01(1 - F.len(p.x, p.y + 0.32) / @max(o.core, 0.08)), 1.8);
            cov = @max(cov, orb);
            hot = @max(hot, orb * orb);
            return px4(cov, hot, 1 - clamp01(r * 0.8) + det * 0.25, m.flowTile(p.u, p.v, 4, 10, sd));
        },
        .heart_charm => |o| {
            const s = 1.0 / @max(o.size, 0.1);
            const hx = @abs(p.x) * s;
            const hy = -p.y * s + 0.15;
            const d_raw = if (hy + hx > 1.0)
                F.len(hx - 0.25, hy - 0.75) - 0.35355
            else
                @min(F.len(hx, hy - 1.0), F.len(hx - 0.5 * @max(hx + hy, 0), hy - 0.5 * @max(hx + hy, 0))) * (if (hx - hy < 0) @as(f32, -1) else 1);
            const outer = fill(d_raw / s, 0.018);
            const inner_rim = F.band(d_raw / s, 0, o.rim, 0.015);
            const hollow_cut = if (o.hollow > 0) 1.0 - o.hollow * fill(d_raw / s + 0.10, 0.03) else 1.0;
            const star_cx = F.band(p.x, 0, 0.015, 0.01) * sstep(0.35, 0, @abs(p.y));
            const star_cy = F.band(p.y, 0, 0.015, 0.01) * sstep(0.35, 0, @abs(p.x));
            const pulse = @max(star_cx, star_cy) * o.pulse;
            return px4(@max(outer * hollow_cut, pulse), @max(inner_rim, pulse * 1.2), 1 - clamp01(r), det);
        },
        .wind_spiral => |o| {
            const arms_f: f32 = @floatFromInt(@max(o.arms, 1));
            const sp = (a + std.math.log(f32, std.math.e, @max(r, 0.02)) * o.tight) * arms_f / tau;
            const arm = F.fract(sp);
            const n = F.fbm(r * 6, a * 2, sd, 3);
            const sw = F.band(arm, 0.5, 0.22 * (1 - o.gap * 0.4), 0.08) * sstep(0.12, 0.28, r) * sstep(0.98, 0.72, r) * (0.6 + 0.5 * n);
            var blades_cov: f32 = 0;
            const bn = @max(o.blades, 1);
            for (0..bn) |i| {
                const ba = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(bn)) * tau + 0.4;
                const q = F.rot(p.x, p.y, -ba);
                const arc_r = F.len(q[0] - 0.15, q[1]);
                const c = F.band(arc_r, 0.66, 0.045, 0.015) * sstep(0.0, 0.35, q[0]) * sstep(0.85, 0.4, q[0]);
                blades_cov = @max(blades_cov, c);
            }
            const cov = @max(sw, blades_cov);
            return px4(cov, blades_cov * 0.9 + sw * 0.4, arm * 0.6 + (1 - r) * 0.4, m.flowTile(p.u, p.v, 3, 20, sd));
        },
        .shuriken => |o| {
            const bn: f32 = @floatFromInt(@max(o.blades, 3));
            const sec = tau / bn;
            const ang_w = @mod(a + pi, sec) - sec * 0.5;
            const lx = @cos(ang_w) * r;
            const ly = @sin(ang_w) * r;
            const blade_d = F.lens(lx, ly - 0.14 * lx, o.bore, 0, o.span, 0.18, 0.12, 0.35);
            const bore_cut = o.bore - r;
            const blade = fill(@max(blade_d, bore_cut), 0.012);
            const blur_ring = F.band(r, o.span * 0.76, 0.045, 0.03) * o.spin_blur;
            const rim = F.band(blade_d, 0, 0.025, 0.015) * fill(bore_cut, 0.01);
            return px4(@max(blade, blur_ring), @max(rim, F.band(r, o.bore, 0.025, 0.01)), (ang_w + sec * 0.5) / sec * 0.6 + (1 - r) * 0.4, det);
        },
        .crown => |o| {
            const bx = p.x / @max(o.width, 0.2);
            const by = p.y;
            const band_y = F.band(by, 0.36, 0.08, 0.018) * sstep(0.75, 0.65, @abs(bx));
            var peaks_c: f32 = 0;
            const pn = @max(o.peaks, 1);
            for (0..pn) |i| {
                const t = if (pn == 1) @as(f32, 0) else (@as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(pn - 1)) * 2 - 1) * 0.58;
                const h = if (i == pn / 2) @as(f32, -0.58) else -0.36;
                const d = F.lens(bx, by, t, 0.34, t * 1.15, h, 0.09, 0.3) + (F.noise(bx * 12, by * 12, sd +% @as(u32, @intCast(i))) - 0.5) * o.jag * 0.05;
                peaks_c = @max(peaks_c, fill(d, 0.015));
            }
            var gem_c: f32 = 0;
            if (o.gem) gem_c = fill(@abs(p.x) / 0.12 + @abs(p.y + 0.05) / 0.18 - 1.0, 0.015);
            const cov = @max(@max(band_y, peaks_c), gem_c);
            return px4(cov, @max(gem_c, peaks_c * 0.55), clamp01(0.5 - by * 0.5), det);
        },
        .mirror_hex => |o| {
            const fn_f: f32 = @floatFromInt(@max(o.facets, 3));
            const sec = tau / fn_f;
            const ca = @mod(a + sec * 0.5, sec) - sec * 0.5;
            const hex_r = @cos(ca) * r;
            const hex_d = hex_r - o.size * @cos(pi / fn_f);
            const edge = F.band(hex_d, 0, o.bevel, 0.015);
            const inner = F.band(hex_d + 0.16, 0, o.bevel * 0.6, 0.015) * 0.85;
            var ray_c: f32 = 0;
            for (0..o.rays) |i| {
                const ra = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(@max(o.rays, 1))) * tau;
                const q = F.rot(p.x, p.y, -ra);
                ray_c = @max(ray_c, fill(F.lens(q[0], q[1], 0.14, 0, o.size * 0.92, 0, 0.022, 0.25), 0.01) * 0.75);
            }
            const glass = fill(hex_d, 0.02) * 0.25;
            return px4(@max(@max(edge, inner), @max(ray_c, glass)), @max(edge, ray_c), clamp01(1 - r / o.size), det);
        },
        .void_eye => |o| {
            const s = 1.0 / @max(o.size, 0.2);
            const qx = p.x * s;
            const qy = p.y * s;
            const lid = F.len(qx * 0.78, @abs(qy) + 0.52) - 0.96;
            const eye_rim = F.band(lid, 0, 0.045, 0.015);
            const sclera = fill(lid, 0.02) * 0.45;
            const iris_c = F.band(r, o.iris, 0.04, 0.015);
            const pupil = fill(F.lens(p.x, p.y, 0, -o.iris * 0.9, 0, o.iris * 0.9, o.pupil_w, 0.5), 0.01);
            var lashes: f32 = 0;
            for (0..o.lashes) |i| {
                const la = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(@max(o.lashes, 1))) * tau;
                const lq = F.rot(p.x, p.y, -la);
                lashes = @max(lashes, fill(F.lens(lq[0], lq[1], o.size * 0.55, 0, o.size * 0.95, 0, 0.018, 0.3), 0.01) * 0.7);
            }
            const cov = @max(@max(eye_rim, sclera), @max(iris_c, lashes)) * (1.0 - pupil * 0.92);
            return px4(cov, @max(eye_rim, iris_c) * (1.0 - pupil), clamp01(1 - r), det);
        },
        .lotus => |o| {
            const pn = @max(o.petals, 3);
            var cov: f32 = 0;
            var hot: f32 = 0;
            for (0..pn) |i| {
                const pa = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(pn)) * tau;
                const q = F.rot(p.x, p.y, -pa);
                const pd = F.lens(q[0], q[1], o.core * 0.4, 0, o.open, 0, o.width, 0.55);
                const c = fill(pd, 0.015);
                const vein = F.band(pd, 0, 0.028, 0.012);
                cov = @max(cov, c);
                hot = @max(hot, vein + c * F.band(q[1], 0, 0.012, 0.01));
            }
            const c_ring = F.band(r, o.core, 0.03, 0.012);
            return px4(@max(cov, c_ring), @max(hot, c_ring), clamp01(1 - r / @max(o.open, 0.2)), det);
        },
        .chain_rune => |o| {
            const rg = F.band(r, o.ring, o.thick * 0.6, 0.015);
            var cov = rg;
            var hot = rg * 0.6;
            const ln = @max(o.links, 2);
            for (0..ln) |i| {
                const la = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(ln)) * pi;
                const q = F.rot(p.x, p.y, -la);
                const box_d = @max(@abs(q[0]) - 0.75, @abs(q[1]) - 0.14);
                const link = F.band(box_d, 0, o.thick, 0.015);
                cov = @max(cov, link);
                hot = @max(hot, F.band(box_d, 0, o.thick * 0.45, 0.01));
            }
            for (0..o.runes) |i| {
                const ra = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(@max(o.runes, 1))) * tau;
                const rx = @cos(ra) * (o.ring - 0.14);
                const ry = @sin(ra) * (o.ring - 0.14);
                const dot = fill(F.len(p.x - rx, p.y - ry) - 0.045, 0.015);
                cov = @max(cov, dot);
                hot = @max(hot, dot);
            }
            return px4(cov, hot, clamp01(1 - r * 0.8), det);
        },
        .snowflake => |o| return emblems.snowflake(p, o),
        .bolt_zig => |o| return emblems.boltZig(p, o),
        .wave_crest => |o| return emblems.waveCrest(p, o),
        .star_glyph => |o| return emblems.starGlyph(p, o),
        .sound_wave => |o| return emblems.soundWave(p, o),
        .claw_slash => |o| return emblems.clawSlash(p, o),
        .thorn_vine => |o| return emblems.thornVine(p, o),
        .crosshair => |o| return emblems.crosshair(p, o),
        .feather_fan => |o| return emblems.featherFan(p, o),
        .gear_cog => |o| return emblems.gearCog(p, o),
        .crow_silhouette => |o| return emblems.crowSilhouette(p, o),
        .anchor => |o| return emblems.anchor(p, o),
        .nightmare_face => |o| return emblems.nightmareFace(p, o),
        .chain_links => |o| {
            const ln = @max(o.links, 2);
            const span_step = o.length / @as(f32, @floatFromInt(ln));
            const hx = span_step * 0.62;
            var cov: f32 = 0;
            var hot: f32 = 0;
            for (0..ln) |idx| {
                const cx = (@as(f32, @floatFromInt(idx)) + 0.5) / @as(f32, @floatFromInt(ln)) * o.length - o.length * 0.5;
                const hy = if (idx % 2 == 0) o.width else o.width * 0.42;
                const qx = @abs(p.x - cx) - hx;
                const qy = @abs(p.y) - hy;
                const box_d = F.len(@max(qx, 0), @max(qy, 0)) + @min(@max(qx, qy), 0);
                const link = F.band(box_d, 0, o.thick, 0.015);
                cov = @max(cov, link);
                hot = @max(hot, F.band(box_d, 0, o.thick * 0.45, 0.01));
            }
            return px4(cov, hot, clamp01(1 - @abs(p.y) / @max(o.width * 1.4, 0.05)), det);
        },
    }
}

fn seedOf(name: []const u8) u32 {
    var h: u32 = 2166136261;
    for (name) |ch| h = (h ^ ch) *% 16777619;
    return h;
}

/// Paints all pixels + mip levels for one TexDef into a layer slice across mips.
pub fn paintDef(def: *const TexDef, out_mip0: []u8) void {
    const n = root.size;
    const g: u32 = @max(def.grid, 1);
    const cs = n / g;
    const frames = g * g;
    const seed = seedOf(def.name);
    const px = 2.0 / @as(f32, @floatFromInt(cs));
    for (0..n) |j| for (0..n) |i| {
        const ci: u32 = @intCast(i / cs);
        const cj: u32 = @intCast(j / cs);
        const x = (@as(f32, @floatFromInt(i % cs)) + 0.5) / @as(f32, @floatFromInt(cs)) * 2 - 1;
        const y = (@as(f32, @floatFromInt(j % cs)) + 0.5) / @as(f32, @floatFromInt(cs)) * 2 - 1;
        const frame = cj * g + ci;
        const p: P = .{
            .x = x,
            .y = y,
            .u = (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(n)),
            .v = (@as(f32, @floatFromInt(j)) + 0.5) / @as(f32, @floatFromInt(n)),
            .t = if (frames <= 1) 0 else @as(f32, @floatFromInt(frame)) / @as(f32, @floatFromInt(frames - 1)),
            .frame = frame,
            .frames = frames,
            .px = px,
            .seed = seed,
        };
        var acc: Px = .{ 0, 0, 0, 0 };
        for (def.layers, 0..) |ly, li| {
            const c = evalLayer(ly, p);
            const w = ly.weight;
            if (li == 0) {
                acc = .{ clamp01(c[0] * w), clamp01(c[1] * w), c[2], c[3] };
                continue;
            }
            switch (ly.op) {
                .add => {
                    acc[0] = clamp01(acc[0] + c[0] * w);
                    acc[1] = clamp01(acc[1] + c[1] * w);
                    acc[2] = clamp01(mix(acc[2], c[2], clamp01(c[0] * w)));
                    acc[3] = mix(acc[3], c[3], 0.5);
                },
                .mul => {
                    acc[0] = clamp01(acc[0] * mix(1.0 - clamp01(w), c[0], 1.0));
                    acc[1] = clamp01(acc[1] * (0.5 + 0.7 * c[0]));
                },
                .max => {
                    if (c[0] * w > acc[0]) acc[2] = c[2];
                    acc[0] = @max(acc[0], clamp01(c[0] * w));
                    acc[1] = @max(acc[1], clamp01(c[1] * w));
                },
                .sub => {
                    acc[0] = clamp01(acc[0] - c[0] * w);
                    acc[1] = clamp01(acc[1] - c[1] * w * 0.5);
                },
            }
        }
        const ex = if (def.tile_u) @as(f32, 0) else @abs(x);
        if (!def.tile) acc[0] *= F.sstep(1.0, 0.93, @max(ex, @abs(y)));
        const o = (j * n + i) * 4;
        for (0..4) |k| out_mip0[o + k] = @intFromFloat(clamp01(acc[k]) * 255 + 0.5);
    };
}

fn downLayer(src: []const u8, dst: []u8, s: u32) void {
    const h = s / 2;
    for (0..h) |y| for (0..h) |x| for (0..4) |k| {
        var sum: u32 = 0;
        for (0..2) |dy| for (0..2) |dx| {
            sum += src[((y * 2 + dy) * s + x * 2 + dx) * 4 + k];
        };
        dst[(y * h + x) * 4 + k] = @intCast((sum + 2) / 4);
    };
}

/// Computes mip-level byte offsets for a contiguous `max_per_hero` slot upload buffer.
pub fn slotMipOffsets(offsets: *[root.mips]usize) usize {
    var total: usize = 0;
    for (0..root.mips) |m_i| {
        offsets[m_i] = total;
        const s = root.size >> @intCast(m_i);
        total += @as(usize, s) * s * 4 * max_per_hero;
    }
    return total;
}

const SlotJob = struct {
    defs: []const TexDef,
    buf: []u8,
    offsets: [root.mips]usize,
    next: *std.atomic.Value(u32),

    fn run(j: SlotJob) void {
        while (true) {
            const idx = j.next.fetchAdd(1, .monotonic);
            if (idx >= max_per_hero) return;
            const n0 = @as(usize, root.size) * root.size * 4;
            const dst0 = j.buf[j.offsets[0] + n0 * idx ..][0..n0];
            if (idx < j.defs.len) paintDef(&j.defs[idx], dst0) else @memset(dst0, 0);
            var s = root.size;
            for (1..root.mips) |mi| {
                const src_n = @as(usize, s) * s * 4;
                const dst_n = @as(usize, s / 2) * (s / 2) * 4;
                const src = j.buf[j.offsets[mi - 1] + src_n * idx ..][0..src_n];
                const dst = j.buf[j.offsets[mi] + dst_n * idx ..][0..dst_n];
                downLayer(src, dst, s);
                s /= 2;
            }
        }
    }
};

/// Paints `defs` (up to `max_per_hero`) in parallel across CPU cores into a mip-grouped slot buffer.
pub fn buildSlotMips(defs: []const TexDef, buf: []u8, offsets: [root.mips]usize) void {
    var next = std.atomic.Value(u32).init(0);
    const nt = @min(@min(std.Thread.getCpuCount() catch 4, 8), max_per_hero);
    var hs: [8]?std.Thread = @splat(null);
    for (0..nt) |i| hs[i] = std.Thread.spawn(.{}, SlotJob.run, .{SlotJob{ .defs = defs, .buf = buf, .offsets = offsets, .next = &next }}) catch null;
    SlotJob.run(.{ .defs = defs, .buf = buf, .offsets = offsets, .next = &next });
    for (hs[0..nt]) |h| if (h) |t| t.join();
}

test "runtime: paints layered emblem textures cleanly across all 9 unique hero SDFs" {
    const prims = [_]Prim{
        .{ .fox_flame = .{} },
        .{ .heart_charm = .{} },
        .{ .wind_spiral = .{} },
        .{ .shuriken = .{} },
        .{ .crown = .{} },
        .{ .mirror_hex = .{} },
        .{ .void_eye = .{} },
        .{ .lotus = .{} },
        .{ .chain_rune = .{} },
        .{ .snowflake = .{} },
        .{ .bolt_zig = .{} },
        .{ .wave_crest = .{} },
        .{ .star_glyph = .{} },
        .{ .sound_wave = .{} },
        .{ .claw_slash = .{} },
        .{ .thorn_vine = .{} },
        .{ .crosshair = .{} },
        .{ .feather_fan = .{} },
        .{ .gear_cog = .{} },
        .{ .crow_silhouette = .{} },
        .{ .anchor = .{} },
        .{ .nightmare_face = .{} },
        .{ .chain_links = .{} },
    };
    const px = try std.testing.allocator.alloc(u8, @as(usize, root.size) * root.size * 4);
    defer std.testing.allocator.free(px);
    for (prims, 0..) |pr, idx| {
        const layers = [_]Layer{
            .{ .prim = pr, .warp = 0.05 },
            .{ .prim = .{ .glow = .{ .power = 2.0 } }, .weight = 0.25 },
        };
        const def: TexDef = .{ .name = if (idx == 0) "a" else "b", .layers = &layers };
        paintDef(&def, px);
        var sum: u64 = 0;
        for (px) |b| sum += b;
        try std.testing.expect(sum > 0);
    }
}
