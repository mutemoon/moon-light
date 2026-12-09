//! Effect engine: particles, ground marks, debris, lights, corpses, camera shake, and the shared vocabulary
//! (arc seam shard mist mote dial ripple line). Recipes that combine the words live in recipes.zig. Rules: docs/art.md.
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const scene = @import("gfx/scene.zig");
const Builder = @import("gfx/builder.zig").Builder;
const state = @import("view_state.zig");
const anim = @import("anim.zig");
const recipes = @import("recipes.zig");
const style = @import("style.zig");
const Asset = @import("assets.zig").Asset;
const mesh = @import("vfx_mesh.zig");
pub const Shell = mesh.Shell;
pub const sys = @import("vfx_sys.zig");
pub const vt = @import("vfxtex/root.zig");
const data = game.data;
const map = game.map;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;
const Game = game.Game;
const pi = std.math.pi;

pub const PK = enum(u8) { glow, spark, smoke, star, ring, flame, sliver, cut };
/// Must match decal.frag.
pub const DK = scene.DK;

const Particle = struct {
    p: Vec3,
    v: Vec3,
    age: f32 = 0,
    life: f32,
    s0: f32,
    s1: f32,
    c0: [3]f32,
    c1: [3]f32,
    alpha: f32,
    add: f32,
    grav: f32,
    drag: f32,
    kind: PK,
    rot: f32,
    spin: f32,
    stretch: f32,
    seed: f32,
    over: bool = false,
    tex: [4]f32 = .{ -1, 0, 0, 0 },
    tex2: [4]f32 = .{ -1, 0, 0, 1 },
    ramp: ?*const Ramp = null,
};

/// A procedural texture for a particle or mark: `tex(vt.warden, .cleave, .{ .erode = 0.4 })`. Shaders: vfxtex.glsl.
pub const Tex = struct {
    layer: u16,
    grid: u8 = 1,
    variants: bool = false,
    toon: bool = false,
    /// Detail scroll speed along the texture's x (uv per second).
    flow: f32 = 0,
    /// > 0 dissolves over the last `erode` of life; < 0 draws in over the first |erode|.
    erode: f32 = 0,
    /// Second texture (layer, -1 none): its shape, scrolled by `scroll` uv/s and tiled `mscale` times, multiplies this one.
    mask: f32 = -1,
    scroll: [2]f32 = .{ 0, 0 },
    mscale: f32 = 1,
    distort: bool = false,
    pub fn pack(t: Tex) [4]f32 {
        const y = @as(f32, @floatFromInt(t.grid)) + (if (t.variants) @as(f32, 16) else 0) + (if (t.toon) @as(f32, 32) else 0);
        return .{ @floatFromInt(t.layer), y, t.flow, t.erode };
    }
    pub fn pack2(t: Tex) [4]f32 {
        return .{ t.mask, t.scroll[0], t.scroll[1], if (t.distort) -@abs(t.mscale) else t.mscale };
    }
    /// `tex(W, .cleave, .{}).masked(tex(sh, .pan_flow, .{}), .{ .scroll = .{ 1.5, 0 }, .scale = 2 })`; the mask must tile.
    pub fn masked(t: Tex, m: Tex, o: MaskOpt) Tex {
        var r = t;
        r.mask = @floatFromInt(m.layer);
        r.scroll = o.scroll;
        r.mscale = o.scale;
        r.distort = o.distort;
        return r;
    }
};
pub const MaskOpt = struct { scroll: [2]f32 = .{ 0, 0 }, scale: f32 = 1, distort: bool = false };
pub const TexOpt = struct { flow: f32 = 0, erode: f32 = 0 };
pub fn tex(comptime S: type, comptime t: S.T, o: TexOpt) Tex {
    const e = comptime @field(S.list, @tagName(t));
    return .{ .layer = vt.id(S, t), .grid = e.grid, .variants = e.variants, .flow = o.flow, .erode = o.erode };
}
const sh = vt.shared;

/// One key of a life curve: at life `t`, brightness `k` (along the hue, never toward white), `h` toward the second colour,
/// alpha `a`, size `s` (0 = s0, 1 = s1; overshoot allowed). Keys ease into each other.
pub const Key = struct { t: f32, k: f32 = 1, h: f32 = 0, a: f32 = 1, s: f32 = 1 };
pub const Ramp = struct {
    keys: []const Key,
    pub fn at(r: *const Ramp, t: f32) Key {
        const ks = r.keys;
        if (t <= ks[0].t) return ks[0];
        for (ks[1..], 1..) |b, i| {
            if (t > b.t) continue;
            const a = ks[i - 1];
            const u = std.math.clamp((t - a.t) / @max(b.t - a.t, 1e-4), 0, 1);
            const e = u * u * (3 - 2 * u);
            return .{ .t = t, .k = a.k + (b.k - a.k) * e, .h = a.h + (b.h - a.h) * e, .a = a.a + (b.a - a.a) * e, .s = a.s + (b.s - a.s) * e };
        }
        return ks[ks.len - 1];
    }
};
/// Shared life curves: every beat flares, settles into its hue, then cools darker toward its second colour.
pub const ramp = struct {
    /// Blade and streak: snaps in hot, holds, cools and thins.
    pub const strike: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.35, .a = 0, .s = 0.55 }, .{ .t = 0.07, .k = 1.35, .s = 0.92 }, .{ .t = 0.3, .k = 1.0, .h = 0.15, .a = 0.9 }, .{ .t = 0.7, .k = 0.75, .h = 0.55, .a = 0.5, .s = 1.04 }, .{ .t = 1, .k = 0.45, .h = 1, .a = 0, .s = 1.08 } } };
    /// Burst sprite: pops past its size, settles, fades while still growing.
    pub const bloom: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.3, .a = 0, .s = 0 }, .{ .t = 0.06, .k = 1.3, .s = 0.75 }, .{ .t = 0.22, .k = 1.05, .h = 0.1, .s = 0.98 }, .{ .t = 0.6, .k = 0.75, .h = 0.5, .a = 0.55, .s = 1.05 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0, .s = 1.12 } } };
    /// Ground mark: flashes in, glows, cools to a dark hue-tinted scar.
    pub const mark: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.3, .s = 0.94 }, .{ .t = 0.1, .k = 1.25, .s = 1 }, .{ .t = 0.35, .k = 0.9, .h = 0.3 }, .{ .t = 0.75, .k = 0.6, .h = 0.75, .a = 0.85 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0.7, .s = 1.02 } } };
    /// Smoke and dust: thickens late, spreads, thins out.
    pub const smoke: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.1, .a = 0, .s = 0.15 }, .{ .t = 0.15, .a = 0.9, .s = 0.45 }, .{ .t = 0.5, .k = 0.85, .h = 0.4, .a = 0.6, .s = 0.8 }, .{ .t = 1, .k = 0.6, .h = 1, .a = 0, .s = 1 } } };
    /// Embers, chips, flashes: bright, then cooling to the second colour; size follows life (s0 -> s1).
    pub const ember: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.2, .s = 0 }, .{ .t = 0.35, .k = 1.0, .h = 0.3, .s = 0.35 }, .{ .t = 0.8, .k = 0.6, .h = 0.85, .a = 0.7, .s = 0.8 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0 } } };
};

pub const Mark = struct {
    p: Vec2,
    r: f32,
    ry: f32,
    t: f32 = 0,
    dur: f32,
    delay: f32 = 0,
    col: [3]f32,
    a: f32 = 1,
    kind: DK,
    rot: f32 = 0,
    param: f32 = 0,
    height: f32 = 0.07,
    add: f32 = 1,
    seed: f32 = 0,
    grow: f32 = 0, // radius added over life
    /// Procedural texture layer + 1 (0 = analytic `kind`); `param` then turns the mark over its life.
    tex: u16 = 0,
    tex2: [4]f32 = .{ -1, 0, 0, 1 },
    ramp: ?*const Ramp = null,
    /// What the ramp's `h` cools toward; default `cool(col)`.
    col2: ?[3]f32 = null,
};

const Prop = struct {
    kind: Asset,
    p: Vec3,
    v: Vec3 = .{},
    s: Vec3,
    col: [3]f32,

    yaw: f32,
    roll: f32,
    spin: f32 = 0,
    t: f32 = 0,
    dur: f32,
    spike: bool, // rises from the ground then sinks; otherwise ballistic debris
    delay: f32 = 0,
};

const Light = struct { p: Vec3, col: [3]f32, r: f32, t: f32 = 0, dur: f32 };

pub const Corpse = struct { p: Vec2, face: f32, kind: data.UnitKind, hero: data.HeroKind, team: u8, t: f32 = 0 };

pub const Emit = struct {
    kind: PK,
    n: usize,
    p: Vec3,
    jitter: f32 = 0,
    flat: bool = false, // jitter only in the ground plane
    dir: Vec3 = .{},
    speed: [2]f32 = .{ 0, 0 },
    spread: f32 = 1, // 0 = exactly along dir, 1 = sphere
    up: f32 = 0,
    grav: f32 = 0,
    drag: f32 = 1.5,
    life: [2]f32 = .{ 0.4, 0.8 },
    s0: f32 = 0.2,
    s1: f32 = 0,
    col: [3]f32,
    col2: ?[3]f32 = null,
    alpha: f32 = 1,
    add: f32 = 1,
    stretch: f32 = 0,
    rot: ?f32 = null,
    spin: f32 = 0,
    over: ?bool = null,
    tex: ?Tex = null,
    /// Life curve; textured particles default to `ramp.smoke` (smoke) or `ramp.ember`.
    ramp: ?*const Ramp = null,
};

const toM: f32 = 1.0 / map.unit_per_m;
/// Sim units -> metres.
pub fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}
pub fn mm(x: f32) f32 {
    return x * toM;
}
/// `h` metres above the floor (or the water) at `p`.
pub fn at(p: Vec2, h: f32) Vec3 {
    return .init(p.x, h + @max(state.gy(p), map.terrain.water_level), -p.y);
}
pub fn dir3(a: f32) Vec3 {
    return .init(@cos(a), 0, -@sin(a));
}
pub fn k3(c: [3]f32, k: f32) [3]f32 {
    return .{ c[0] * k, c[1] * k, c[2] * k };
}
pub fn m3(a: [3]f32, b: [3]f32, t: f32) [3]f32 {
    return .{ a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t };
}
/// The colour a hot hue cools to: deeper, more saturated, darker (squares each channel against the peak).
pub fn cool(c: [3]f32) [3]f32 {
    const pk = @max(c[0], @max(c[1], @max(c[2], 1e-4)));
    return .{ c[0] * c[0] / pk * 0.8, c[1] * c[1] / pk * 0.8, c[2] * c[2] / pk * 0.8 };
}

pub const Vfx = struct {
    parts: [7000]Particle = undefined,
    np: usize = 0,
    marks: [256]Mark = undefined,
    nm: usize = 0,
    props: [400]Prop = undefined,
    npr: usize = 0,
    lights: [32]Light = undefined,
    nl: usize = 0,
    corpses: [96]Corpse = undefined,
    nc: usize = 0,
    shells: [48]Shell = undefined,
    ns: usize = 0,
    systems: [64]sys.Inst = undefined,
    nsys: usize = 0,
    anims: anim.Anim = .{},
    rng: std.Random.DefaultPrng = .init(42),
    shake: f32 = 0,
    hurt: f32 = 0,
    time: f32 = 0,
    focus: Vec2 = .{},
    range: f32 = 40,
    /// When true, newly emitted particles default to drawing above the model layer.
    overlay: bool = false,

    pub fn reset(v: *Vfx) void {
        v.np = 0;
        v.nm = 0;
        v.npr = 0;
        v.nl = 0;
        v.nc = 0;
        v.ns = 0;
        v.nsys = 0;
        v.shake = 0;
        v.hurt = 0;
        v.overlay = false;
        v.anims = .{};
    }

    pub fn rnd(v: *Vfx) f32 {
        return v.rng.random().float(f32);
    }
    fn range2(v: *Vfx, r: [2]f32) f32 {
        return r[0] + (r[1] - r[0]) * v.rnd();
    }
    fn sph(v: *Vfx) Vec3 {
        const z = v.rnd() * 2 - 1;
        const a = v.rnd() * std.math.tau;
        const r = @sqrt(1 - z * z);
        return .init(r * @cos(a), z, r * @sin(a));
    }
    pub fn visible(v: *const Vfx, p: Vec2) bool {
        return p.dist(v.focus) < v.range;
    }

    pub fn emit(v: *Vfx, e: Emit) void {
        if (!v.visible(.{ .x = e.p.x, .y = -e.p.z })) return;
        for (0..e.n) |_| {
            if (v.np == v.parts.len) return;
            var j = v.sph().mul(e.jitter * v.rnd());
            if (e.flat) j.y = 0;
            const s = v.sph();
            const d = e.dir.mul(1 - e.spread).add(s.mul(e.spread));
            const vel = d.mul(v.range2(e.speed)).add(.init(0, e.up * (0.6 + 0.8 * v.rnd()), 0));
            v.parts[v.np] = .{
                .p = e.p.add(j),
                .v = vel,
                .life = v.range2(e.life),
                .s0 = e.s0 * (0.7 + 0.6 * v.rnd()),
                .s1 = e.s1,
                .c0 = e.col,
                .c1 = e.col2 orelse e.col,
                .alpha = e.alpha,
                .add = e.add,
                .grav = e.grav,
                .drag = e.drag,
                .kind = e.kind,
                .rot = e.rot orelse (v.rnd() * std.math.tau),
                .spin = if (e.rot != null) e.spin else (v.rnd() - 0.5) * 2 * e.spin,
                .stretch = e.stretch,
                .seed = v.rnd(),
                .over = e.over orelse v.overlay,
                .tex = if (e.tex) |t| t.pack() else .{ -1, 0, 0, 0 },
                .tex2 = if (e.tex) |t| t.pack2() else .{ -1, 0, 0, 1 },
                .ramp = e.ramp orelse if (e.tex == null) null else if (e.kind == .smoke) &ramp.smoke else &ramp.ember,
            };
            v.np += 1;
        }
    }
    /// Frame-rate independent trickle.
    pub fn rate(v: *Vfx, per_sec: f32, dt: f32) usize {
        const x = per_sec * dt;
        return @as(usize, @intFromFloat(x)) + @intFromBool(v.rnd() < @mod(x, 1));
    }
    pub fn mark(v: *Vfx, m: Mark) void {
        if (!v.visible(m.p) or v.nm == v.marks.len) return;
        v.marks[v.nm] = m;
        if (m.seed == 0) v.marks[v.nm].seed = v.rnd() * 10;
        if (m.ry == 0) v.marks[v.nm].ry = m.r;
        v.nm += 1;
    }
    pub fn prop(v: *Vfx, p: Prop) void {
        if (v.npr == v.props.len) return;
        v.props[v.npr] = p;
        v.npr += 1;
    }
    pub fn light(v: *Vfx, p: Vec3, col: [3]f32, r: f32, dur: f32) void {
        if (v.nl == v.lights.len or !v.visible(.{ .x = p.x, .y = -p.z })) return;
        v.lights[v.nl] = .{ .p = p, .col = col, .r = r, .dur = dur };
        v.nl += 1;
    }
    pub fn bump(v: *Vfx, p: Vec2, amt: f32) void {
        const d = p.dist(v.focus);
        v.shake = @min(1, v.shake + amt * std.math.clamp(1.4 - d / 18, 0, 1));
    }

    // ------------------------------------------------------------ vocabulary

    /// Bright flecks thrown along `dir`.
    pub fn flecks(v: *Vfx, p: Vec3, dir: Vec3, n: usize, col: [3]f32, speed: f32) void {
        v.emit(.{ .kind = .spark, .n = n, .p = p, .dir = dir, .speed = .{ speed * 0.3, speed }, .spread = 0.7, .up = 1.2, .grav = 9, .drag = 2.5, .life = .{ 0.18, 0.45 }, .s0 = 0.045, .col = k3(col, 2.4), .col2 = k3(col, 0.8), .stretch = 0.035 });
    }
    /// Hard-edged splinter of light that shoots out along `dir` and shrinks as it brakes.
    pub fn splinter(v: *Vfx, p: Vec3, dir: Vec3, len: f32, width: f32, col: [3]f32, dur: f32, kind: PK) void {
        v.emit(.{ .kind = kind, .n = 1, .p = p.add(dir.mul(len * 0.5)), .dir = dir, .speed = .{ 6, 6 }, .spread = 0, .drag = 9, .life = .{ dur, dur }, .s0 = width, .col = .{ col[0] * col[0], col[1] * col[1], col[2] * col[2] }, .add = 0, .stretch = len / 12 });
    }
    /// Ring in the air that closes on the point.
    pub fn halo(v: *Vfx, p: Vec3, r: f32, col: [3]f32, dur: f32) void {
        v.emit(.{ .kind = .ring, .n = 1, .p = p, .life = .{ dur, dur }, .s0 = r, .s1 = r * 0.25, .col = col, .spin = 2, .tex = tex(sh, .moonring, .{ .erode = 0.5 }) });
    }
    /// Textured mark lying on the ground; draws in along its erosion order, then dissolves. `spin` = turns over its life.
    pub fn stamp(v: *Vfx, p: Vec2, r: f32, ry: f32, rot: f32, t: Tex, dur: f32, col: [3]f32, a: f32, spin: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = ry, .dur = dur, .col = col, .a = a, .kind = .scorch, .rot = rot, .param = spin, .height = 0.09, .tex = t.layer + 1, .tex2 = t.pack2(), .ramp = &ramp.mark });
    }
    /// `stamp` with its own life curve and cooled colour.
    pub fn stampR(v: *Vfx, p: Vec2, r: f32, ry: f32, rot: f32, t: Tex, dur: f32, col: [3]f32, col2: [3]f32, a: f32, spin: f32, rp: *const Ramp) void {
        v.mark(.{ .p = p, .r = r, .ry = ry, .dur = dur, .col = col, .col2 = col2, .a = a, .kind = .scorch, .rot = rot, .param = spin, .height = 0.09, .tex = t.layer + 1, .tex2 = t.pack2(), .ramp = rp });
    }
    /// Swept blade texture on the ground, bowing toward `dir`; sweeps in from its tail.
    pub fn sweep(v: *Vfx, p: Vec2, r: f32, dir: f32, t: Tex, dur: f32, col: [3]f32, a: f32) void {
        v.stamp(p, r, r, dir - pi * 0.5, t, dur, col, a, 0);
    }
    /// Textured camera-facing sprite; `stretch` > 0 lays it along `vel`.
    pub fn sprite(v: *Vfx, p: Vec3, t: Tex, s0: f32, s1: f32, dur: f32, col: [3]f32, alpha: f32, spin: f32) void {
        v.emit(.{ .kind = .glow, .n = 1, .p = p, .life = .{ dur, dur }, .s0 = s0, .s1 = s1, .col = col, .col2 = cool(col), .alpha = alpha, .spin = spin, .tex = t, .ramp = &ramp.bloom });
    }
    /// Textured streak flying along `dir` (texture x = travel, head first).
    pub fn bolt(v: *Vfx, p: Vec3, dir: Vec3, speed: f32, len: f32, width: f32, t: Tex, dur: f32, col: [3]f32) void {
        v.emit(.{ .kind = .spark, .n = 1, .p = p, .dir = dir, .speed = .{ speed, speed }, .spread = 0, .drag = 0.5, .life = .{ dur, dur }, .s0 = width, .s1 = width * 0.6, .col = col, .col2 = cool(col), .stretch = len / @max(speed, 0.01), .tex = t, .ramp = &ramp.strike });
    }
    /// Slow rising motes.
    pub fn motes(v: *Vfx, p: Vec3, n: usize, r: f32, col: [3]f32, up: f32) void {
        v.emit(.{ .kind = .glow, .n = n, .p = p, .jitter = r, .flat = true, .up = up, .drag = 0.6, .life = .{ 0.6, 1.3 }, .s0 = 0.13, .col = k3(col, 1.9) });
    }
    /// Cool ground mist; the only smoke in the game.
    pub fn mist(v: *Vfx, p: Vec2, r: f32, n: usize, speed: f32) void {
        for (0..n) |i| {
            const a = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n)) * std.math.tau;
            v.emit(.{ .kind = .smoke, .n = 1, .p = at(p.add(Vec2.fromAngle(a).mul(r)), 0.25), .jitter = 0.4, .dir = dir3(a), .speed = .{ speed * 0.6, speed }, .spread = 0.15, .up = 0.5, .drag = 3, .life = .{ 0.5, 1.1 }, .s0 = 0.5, .s1 = 1.35, .col = k3(style.mist, 0.75), .alpha = 0.4, .add = 0, .spin = 1, .tex = tex(sh, .mist, .{ .flow = 0.1 }) });
        }
    }
    /// Porcelain chips.
    pub fn shards(v: *Vfx, p: Vec2, r: f32, n: usize, col: [3]f32, speed: f32, size: f32) void {
        for (0..n) |_| {
            const a = v.rnd() * std.math.tau;
            const d = v.rnd() * r;
            const s = size * (0.5 + v.rnd());
            v.prop(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(d)), 0.3), .v = dir3(a).mul(speed * (0.3 + 0.7 * v.rnd())).add(.init(0, speed * (0.6 + v.rnd() * 0.8), 0)), .s = .init(s, s, s), .col = col, .yaw = a, .roll = v.rnd() * 6, .spin = (v.rnd() - 0.5) * 16, .dur = 1.0 + v.rnd() * 0.5, .spike = false });
        }
    }
    /// Chips that stand up out of the ground in a ring, then sink.
    pub fn teeth(v: *Vfx, p: Vec2, r: f32, n: usize, col: [3]f32, size: f32, dur: f32, lean: f32) void {
        for (0..n) |i| {
            const a = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n)) * std.math.tau + v.rnd() * 0.2;
            const s = size * (0.7 + 0.6 * v.rnd());
            v.prop(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(r * (0.9 + 0.2 * v.rnd()))), s * 0.4), .s = .init(s, s, s), .col = col, .yaw = a, .roll = 1.35 + lean, .dur = dur, .spike = true, .delay = v.rnd() * 0.06 });
        }
    }
    /// Swept crescent; `param` is the half angle.
    pub fn arc(v: *Vfx, p: Vec2, r: f32, dir: f32, half: f32, dur: f32, col: [3]f32, a: f32, h: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .a = a, .kind = .arc, .rot = dir, .param = half, .height = h });
    }
    /// Gold-hot cracks in the ground.
    pub fn seam(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .seam });
    }
    /// A split in the ground running from `p` along `dir`.
    pub fn fissure(v: *Vfx, p: Vec2, dir: f32, len: f32, width: f32, dur: f32, col: [3]f32) void {
        const c = p.add(Vec2.fromAngle(dir).mul(len * 0.5));
        const seed = v.rnd() * 10;
        v.mark(.{ .p = c, .r = len * 0.5, .ry = width, .dur = dur, .col = style.ink, .a = 0.85, .kind = .fissure, .rot = dir, .add = 0, .height = 0.05, .seed = seed });
        v.mark(.{ .p = c, .r = len * 0.5, .ry = width, .dur = dur * 0.6, .col = col, .a = 1.1, .kind = .fissure, .rot = dir, .param = 1, .seed = seed });
    }
    /// Kiln tiles that tip up along an arc, as if something passed beneath. `delay` staggers rings outward.
    pub fn tiles(v: *Vfx, p: Vec2, r: f32, dir: f32, half: f32, n: usize, col: [3]f32, size: f32, dur: f32, delay: f32) void {
        for (0..n) |i| {
            const f = (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(n)) * 2 - 1;
            const a = dir + f * half + (v.rnd() - 0.5) * 0.10;
            const s = size * (0.7 + 0.6 * v.rnd());
            v.prop(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(r * (0.94 + 0.12 * v.rnd()))), s * 0.35), .s = .init(s, s, s), .col = col, .yaw = a, .roll = 0.75 + 0.4 * v.rnd(), .dur = dur, .spike = true, .delay = delay + v.rnd() * 0.03 });
        }
    }
    /// Chips that fly from radius `r` back to the centre.
    pub fn recall(v: *Vfx, p: Vec2, r: f32, n: usize, col: [3]f32, size: f32) void {
        for (0..n) |_| {
            const a = v.rnd() * std.math.tau;
            const t = 0.30 + v.rnd() * 0.10;
            const d = r * (0.8 + 0.2 * v.rnd());
            const s = size * (0.5 + v.rnd());
            v.prop(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(d)), 0.2), .v = dir3(a).mul(-d / t).add(.init(0, 16 * t * 0.5 + 1.0 / t, 0)), .s = .init(s, s, s), .col = col, .yaw = a, .roll = v.rnd() * 6, .spin = 12, .dur = t, .spike = false });
        }
    }
    /// 3D trail through the last frames of a moving weapon. `inner` 0..1 = how far toward the grip it reaches.
    pub fn ribbon(v: *Vfx, b: Builder, pts: []const [2]Vec3, inner: f32, over: f32, col: [3]f32, a: f32) void {
        v.ribbonT(b, null, pts, inner, over, col, a);
    }
    /// `ribbon` painted with a swing texture (u = age, v = outer edge to grip), e.g. each hero's `.swing`.
    pub fn ribbonT(v: *Vfx, b: Builder, tx_: ?Tex, pts: []const [2]Vec3, inner: f32, over: f32, col: [3]f32, a: f32) void {
        if (pts.len < 3) return;
        const fx: [4]f32 = if (tx_) |t| t.pack() else .{ -1, 0, 0, 0 };
        const m: [4]f32 = if (tx_) |t| t.pack2() else .{ -1, 0, 0, 1 };
        const seed = @floor(v.time * 0.5) * 0.37;
        const sub = 4;
        var prev: [2]Vec3 = undefined;
        const total: f32 = @floatFromInt((pts.len - 1) * sub);
        for (0..(pts.len - 1) * sub + 1) |k| {
            const i = @min(k / sub, pts.len - 2);
            const t = (@as(f32, @floatFromInt(k)) - @as(f32, @floatFromInt(i * sub))) / sub;
            const head = crom(pts, i, t, 0);
            const grip = crom(pts, i, t, 1);
            const d = head.sub(grip);
            const e = [2]Vec3{ head.add(d.mul(over)), head.sub(d.mul(inner)) };
            if (k > 0) {
                const ag0 = @as(f32, @floatFromInt(k - 1)) / total;
                const ag = @as(f32, @floatFromInt(k)) / total;
                b.s.ribbons.append(b.gpa, .{ .a = .{ prev[0].x, prev[0].y, prev[0].z, ag0 }, .b = .{ prev[1].x, prev[1].y, prev[1].z, ag0 }, .c = .{ e[0].x, e[0].y, e[0].z, ag }, .d = .{ e[1].x, e[1].y, e[1].z, ag }, .color = .{ col[0], col[1], col[2], a }, .fx = fx, .sh = .{ 0, seed, 0, 1 }, .m = m }) catch {};
            }
            prev = e;
        }
    }
    fn crom(p: []const [2]Vec3, i: usize, t: f32, w: usize) Vec3 {
        const p1 = p[i][w];
        const p2 = p[i + 1][w];
        const p0 = if (i == 0) p1 else p[i - 1][w];
        const p3 = if (i + 2 >= p.len) p2 else p[i + 2][w];
        const t2 = t * t;
        const t3 = t2 * t;
        return p0.mul(-0.5 * t + t2 - 0.5 * t3).add(p1.mul(1 - 2.5 * t2 + 1.5 * t3)).add(p2.mul(0.5 * t + 2 * t2 - 1.5 * t3)).add(p3.mul(-0.5 * t2 + 0.5 * t3));
    }
    /// Textured 3D shell (dome, sphere, pillar, blade) that lives `dur` seconds; see vfx_mesh.zig.
    pub fn shell(v: *Vfx, s: Shell) void {
        if (v.ns == v.shells.len or !v.visible(.{ .x = s.c.x, .y = -s.c.z })) return;
        v.shells[v.ns] = s;
        v.ns += 1;
    }
    /// Plays an effect system (vfx_sys.zig): one-shot, or looping until its anchor's holder stops.
    pub fn play(v: *Vfx, s: *const sys.System, an: sys.Anchor) void {
        if (!v.visible(an.p)) return;
        sys.start(v.systems[0..], &v.nsys, s, an, false);
    }
    /// Call every frame a state lasts; the system stops the frame after the calls stop.
    pub fn hold(v: *Vfx, s: *const sys.System, an: sys.Anchor) void {
        sys.hold(v.systems[0..], &v.nsys, s, an);
    }
    /// A shell drawn this frame only, at life `t` (for states that last as long as a buff).
    pub fn shellNow(v: *Vfx, b: Builder, s: Shell, t: f32) void {
        mesh.draw(b, &s, t, v.time);
    }
    /// Moon-phase dial; `phase` 0 new .. 1 full.
    pub fn dial(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32, phase: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .dial, .param = phase });
    }
    /// Concentric tide lines; `sign` > 0 runs outward, < 0 inward.
    pub fn ripple(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32, sign: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .ripple, .param = sign });
    }
    pub fn shock(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .shock });
    }
    /// One-shot bloom.
    pub fn flash(v: *Vfx, p: Vec3, r: f32, col: [3]f32, dur: f32) void {
        v.emit(.{ .kind = .glow, .n = 1, .p = p, .life = .{ dur, dur }, .s0 = r, .s1 = r * 0.3, .col = k3(col, 1.6), .spin = 1.5, .tex = tex(sh, .wisp, .{}) });
    }
    /// Straight bright filament, drawn this frame only.
    pub fn line(v: *Vfx, b: Builder, p0: Vec3, p1: Vec3, w: f32, col: [3]f32, a: f32) void {
        _ = v;
        const c = p0.add(p1).mul(0.5);
        const h = p1.sub(p0).mul(0.5);
        b.s.particles.append(b.gpa, .{ .pos_size = .{ c.x, c.y, c.z, w }, .color = .{ col[0] * 2, col[1] * 2, col[2] * 2, a }, .axis = .{ h.x, h.y, h.z, 0 }, .param = .{ 1, 0, 0, 1 } }) catch {}; // lint:ok
    }

    pub fn corpse(v: *Vfx, c: Corpse) void {
        if (v.nc == v.corpses.len or !v.visible(c.p)) return;
        v.corpses[v.nc] = c;
        v.nc += 1;
    }
    pub fn consume(v: *Vfx, g: *Game) void {
        for (g.events.items) |ev| recipes.event(v, g, ev);
    }


    /// Emission from live entities plus integration of everything in flight.
    pub fn update(v: *Vfx, g: *Game, b: Builder, focus_units: Vec2, zoom: f32, alpha: f32, dt: f32) void {
        v.time += dt;
        v.focus = focus_units.mul(1.0 / map.unit_per_m);
        v.range = zoom * 1.35;
        v.shake = @max(0, v.shake - dt * 1.9);
        v.hurt = @max(0, v.hurt - dt * 1.4);
        recipes.frame(v, g, b, alpha, dt);
        v.integrate(b, dt);
        // Timed lights, brightest first come.
        var i: usize = 0;
        while (i < v.nl) {
            const l = &v.lights[i];
            l.t += dt;
            if (l.t >= l.dur) {
                v.nl -= 1;
                v.lights[i] = v.lights[v.nl];
                continue;
            }
            const f = 1 - l.t / l.dur;
            b.light(l.p, k3(l.col, f * f), l.r);
            i += 1;
        }
    }

    /// A single-frame glow sprite.
    pub fn part1(v: *Vfx, p: Vec3, s: f32, col: [3]f32) void {
        v.emit(.{ .kind = .glow, .n = 1, .p = p, .life = .{ 0.001, 0.001 }, .s0 = s, .s1 = s, .col = col });
    }

    fn integrate(v: *Vfx, b: Builder, dt: f32) void {
        v.nsys = sys.step(v, v.systems[0..], v.nsys, dt);
        v.ns = mesh.step(v.shells[0..], v.ns, b, dt, v.time);
        var i: usize = 0;
        while (i < v.np) {
            const p = &v.parts[i];
            const first = p.age == 0;
            p.age += dt;
            // Draw at least one frame, even for single-frame sprites.
            if (p.age >= p.life and !first) {
                v.np -= 1;
                v.parts[i] = v.parts[v.np];
                continue;
            }
            p.v = p.v.mul(@exp(-p.drag * dt));
            p.v.y -= p.grav * dt;
            p.p = p.p.add(p.v.mul(dt));
            const fl = if (p.grav > 0) state.gy(.{ .x = p.p.x, .y = -p.p.z }) + 0.03 else 0;
            if (p.grav > 0 and p.p.y < fl) {
                p.p.y = fl;
                p.v = .init(p.v.x * 0.6, -p.v.y * 0.4, p.v.z * 0.6);
            }
            const single = p.life <= 0.002;
            const t = if (single) 0 else std.math.clamp(p.age / p.life, 0, 1);
            p.rot += p.spin * dt;
            var size = p.s0 + (p.s1 - p.s0) * t;
            var col = m3(p.c0, p.c1, t);
            var fade: f32 = switch (p.kind) {
                .smoke => @min(t * 6, 1) * (1 - t),
                else => if (single) 1 else 1 - t * t,
            };
            if (p.ramp) |r| {
                const kk = r.at(t);
                size = p.s0 + (p.s1 - p.s0) * kk.s;
                col = k3(m3(p.c0, p.c1, kk.h), kk.k);
                fade = kk.a;
            }
            const ax = p.v.mul(p.stretch);
            const list = if (p.over) &b.s.particles_top else &b.s.particles;
            list.append(b.gpa, .{
                .pos_size = .{ p.p.x, p.p.y, p.p.z, @max(size, 0.004) },
                .color = .{ col[0], col[1], col[2], p.alpha * fade },
                .axis = .{ ax.x, ax.y, ax.z, p.rot },
                .param = .{ @floatFromInt(@intFromEnum(p.kind)), p.seed, t, p.add },
                .tex = p.tex,
                .tex2 = p.tex2,
            }) catch {};
            i += 1;
        }
        // Blended smoke first is not required: premultiplied additive sprites commute well enough.

        i = 0;
        while (i < v.nm) {
            const m = &v.marks[i];
            if (m.delay > 0) {
                m.delay -= dt;
                i += 1;
                continue;
            }
            m.t += dt;
            if (m.t >= m.dur) {
                v.nm -= 1;
                v.marks[i] = v.marks[v.nm];
                continue;
            }
            const t = m.t / m.dur;
            const a: f32 = switch (m.kind) {
                .dial, .swirl, .glow, .ring, .disc => @min(1, t * 6) * (1 - t) * 1.2,
                else => 1,
            };
            var gr = 1 + m.grow * t;
            var col = m.col;
            var ma = m.a * a;
            if (m.ramp) |r| {
                const kk = r.at(t);
                gr *= kk.s;
                col = k3(m3(col, m.col2 orelse cool(col), kk.h), kk.k);
                ma = m.a * kk.a;
            }
            b.decalT(m.p, m.r * gr, m.ry * gr, col, ma, m.kind, m.rot, m.param, m.height, m.add, t, m.seed, m.tex, m.tex2);
            i += 1;
        }

        i = 0;
        while (i < v.npr) {
            const p = &v.props[i];
            if (p.delay > 0) {
                p.delay -= dt;
                i += 1;
                continue;
            }
            p.t += dt;
            if (p.t >= p.dur) {
                v.npr -= 1;
                v.props[i] = v.props[v.npr];
                continue;
            }
            const t = p.t / p.dur;
            if (p.spike) {
                const up = anim.ease(@min(1, p.t / 0.10)) * (1 - anim.ease((t - 0.6) / 0.4));
                b.prop(p.kind, Mat4.trs(p.p.add(.init(0, (up - 1) * p.s.y * 1.6, 0)), p.yaw, p.roll, p.s), p.col);
            } else {
                p.v.y -= 16 * dt;
                p.p = p.p.add(p.v.mul(dt));
                const rest = state.gy(.{ .x = p.p.x, .y = -p.p.z }) + p.s.y * 0.4;
                if (p.p.y < rest) {
                    p.p.y = rest;
                    p.v = .init(p.v.x * 0.5, -p.v.y * 0.35, p.v.z * 0.5);
                    p.spin *= 0.5;
                }
                p.roll += p.spin * dt;
                const s = 1 - anim.ease((t - 0.75) / 0.25);
                b.prop(p.kind, Mat4.trs(p.p, p.yaw, p.roll, p.s.mul(s)), p.col);
            }
            i += 1;
        }

        i = 0;
        while (i < v.nc) {
            const c = &v.corpses[i];
            c.t += dt;
            const life: f32 = if (c.kind == .hero) 4.5 else 2.2;
            if (c.t >= life) {
                v.nc -= 1;
                v.corpses[i] = v.corpses[v.nc];
                continue;
            }
            // Pose.dead: 0..1 falling, then sinking once past 2.
            const sink = @max(0, c.t - (life - 1.2));
            const dead = @max(0.001, @min(1, c.t / 0.45)) + (if (sink > 0) 1 + sink else 0);
            const ps: anim.Pose = .{ .dead = dead, .time = c.t };
            if (c.kind == .hero) anim.corpse(b, c.hero, c.team, c.p, c.face, c.t) else if (c.kind.wild()) anim.wild(b, c.kind, c.p, c.face, ps) else anim.minion(b, c.kind, c.team, false, c.p, c.face, ps);
            i += 1;
        }
    }
};
