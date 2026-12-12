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
pub const Beam = mesh.Beam;
pub const sys = @import("vfx_sys.zig");
pub const vt = @import("vfxtex/root.zig");
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Mat4 = math.Mat4;

pub const PK = enum(u8) { glow, spark, smoke, star, ring, flame, sliver, cut };
pub const DK = scene.DK;
const Particle = struct { p: Vec3, v: Vec3, age: f32 = 0, life: f32, s0: f32, s1: f32, c0: [3]f32, c1: [3]f32, alpha: f32, add: f32, grav: f32, drag: f32, kind: PK, rot: f32, spin: f32, stretch: f32, seed: f32, over: bool = false, tex: [4]f32 = .{ -1, 0, 0, 0 }, tex2: [4]f32 = .{ -1, 0, 0, 1 }, ramp: ?*const Ramp = null };

pub const Tex = struct {
    layer: u16,
    grid: u8 = 1,
    variants: bool = false,
    toon: bool = false,
    flow: f32 = 0,
    erode: f32 = 0,
    mask: f32 = -1,
    scroll: [2]f32 = .{ 0, 0 },
    mscale: f32 = 1,
    distort: bool = false,
    pub fn pack(t: Tex) [4]f32 {
        return .{ @floatFromInt(t.layer), @as(f32, @floatFromInt(t.grid)) + (if (t.variants) @as(f32, 16) else 0) + (if (t.toon) @as(f32, 32) else 0), t.flow, t.erode };
    }
    pub fn pack2(t: Tex) [4]f32 {
        return .{ t.mask, t.scroll[0], t.scroll[1], if (t.distort) -@abs(t.mscale) else t.mscale };
    }
    pub fn masked(t: Tex, m: Tex, o: struct { scroll: [2]f32 = .{ 0, 0 }, scale: f32 = 1, distort: bool = false }) Tex {
        return .{ .layer = t.layer, .grid = t.grid, .variants = t.variants, .toon = t.toon, .flow = t.flow, .erode = t.erode, .mask = @floatFromInt(m.layer), .scroll = o.scroll, .mscale = o.scale, .distort = o.distort };
    }
};
pub fn delayed(d: *f32, dt: f32) bool {
    if (d.* <= 0) return false;
    d.* -= dt;
    return true;
}
pub fn txPack(t: ?Tex) [4]f32 {
    return if (t) |tx| tx.pack() else .{ -1, 0, 0, 0 };
}
pub fn txPack2(t: ?Tex) [4]f32 {
    return if (t) |tx| tx.pack2() else .{ -1, 0, 0, 1 };
}
pub fn tex(comptime S: type, comptime t: S.T, o: struct { flow: f32 = 0, erode: f32 = 0 }) Tex {
    const e = comptime @field(S.list, @tagName(t));
    return .{ .layer = vt.id(S, t), .grid = e.grid, .variants = e.variants, .flow = o.flow, .erode = o.erode };
}

pub const Key = struct { t: f32, k: f32 = 1, h: f32 = 0, a: f32 = 1, s: f32 = 1 };
pub const Ramp = struct {
    keys: []const Key,
    pub fn at(r: *const Ramp, t: f32) Key {
        const ks = r.keys;
        if (t <= ks[0].t) return ks[0];
        for (ks[1..], 1..) |b, i| if (t <= b.t) {
            const a = ks[i - 1];
            const u = std.math.clamp((t - a.t) / @max(b.t - a.t, 1e-4), 0, 1);
            const e = u * u * (3 - 2 * u);
            return .{ .t = t, .k = a.k + (b.k - a.k) * e, .h = a.h + (b.h - a.h) * e, .a = a.a + (b.a - a.a) * e, .s = a.s + (b.s - a.s) * e };
        };
        return ks[ks.len - 1];
    }
};
pub const ramp = struct {
    pub const strike: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.35, .a = 0, .s = 0.55 }, .{ .t = 0.07, .k = 1.35, .s = 0.92 }, .{ .t = 0.3, .k = 1.0, .h = 0.15, .a = 0.9 }, .{ .t = 0.7, .k = 0.75, .h = 0.55, .a = 0.5, .s = 1.04 }, .{ .t = 1, .k = 0.45, .h = 1, .a = 0, .s = 1.08 } } };
    pub const bloom: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.3, .a = 0, .s = 0 }, .{ .t = 0.06, .k = 1.3, .s = 0.75 }, .{ .t = 0.22, .k = 1.05, .h = 0.1, .s = 0.98 }, .{ .t = 0.6, .k = 0.75, .h = 0.5, .a = 0.55, .s = 1.05 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0, .s = 1.12 } } };
    pub const mark: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.3, .s = 0.94 }, .{ .t = 0.1, .k = 1.25, .s = 1 }, .{ .t = 0.35, .k = 0.9, .h = 0.3 }, .{ .t = 0.75, .k = 0.6, .h = 0.75, .a = 0.85 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0.7, .s = 1.02 } } };
    pub const smoke: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.1, .a = 0, .s = 0.15 }, .{ .t = 0.15, .a = 0.9, .s = 0.45 }, .{ .t = 0.5, .k = 0.85, .h = 0.4, .a = 0.6, .s = 0.8 }, .{ .t = 1, .k = 0.6, .h = 1, .a = 0, .s = 1 } } };
    pub const ember: Ramp = .{ .keys = &.{ .{ .t = 0, .k = 1.2, .s = 0 }, .{ .t = 0.35, .k = 1.0, .h = 0.3, .s = 0.35 }, .{ .t = 0.8, .k = 0.6, .h = 0.85, .a = 0.7, .s = 0.8 }, .{ .t = 1, .k = 0.4, .h = 1, .a = 0 } } };
};
pub const Mark = struct { p: Vec2, r: f32, ry: f32, t: f32 = 0, dur: f32, delay: f32 = 0, col: [3]f32, a: f32 = 1, kind: DK, rot: f32 = 0, param: f32 = 0, height: f32 = 0.07, add: f32 = 1, seed: f32 = 0, grow: f32 = 0, tex: u16 = 0, tex2: [4]f32 = .{ -1, 0, 0, 1 }, ramp: ?*const Ramp = null, col2: ?[3]f32 = null };
const Prop = struct { kind: Asset, p: Vec3, v: Vec3 = .{}, s: Vec3, col: [3]f32, yaw: f32, roll: f32, spin: f32 = 0, t: f32 = 0, dur: f32, spike: bool, delay: f32 = 0 };
const Light = struct { p: Vec3, col: [3]f32, r: f32, t: f32 = 0, dur: f32 };
pub const Corpse = struct { p: Vec2, face: f32, kind: game.data.UnitKind, hero: game.data.HeroKind, team: u8, t: f32 = 0 };
pub const Emit = struct { kind: PK, n: usize, p: Vec3, jitter: f32 = 0, flat: bool = false, dir: Vec3 = .{}, speed: [2]f32 = .{ 0, 0 }, spread: f32 = 1, up: f32 = 0, grav: f32 = 0, drag: f32 = 1.5, life: [2]f32 = .{ 0.4, 0.8 }, s0: f32 = 0.2, s1: f32 = 0, col: [3]f32, col2: ?[3]f32 = null, alpha: f32 = 1, add: f32 = 1, stretch: f32 = 0, rot: ?f32 = null, spin: f32 = 0, over: ?bool = null, tex: ?Tex = null, ramp: ?*const Ramp = null };

const toM: f32 = 1.0 / game.map.unit_per_m;
pub fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}
pub fn mm(x: f32) f32 {
    return x * toM;
}
pub fn at(p: Vec2, h: f32) Vec3 {
    return .init(p.x, h + @max(state.gy(p), game.map.terrain.water_level), -p.y);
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
pub fn cool(c: [3]f32) [3]f32 {
    const pk = @max(c[0], @max(c[1], @max(c[2], 1e-4)));
    return .{ c[0] * c[0] / pk * 0.8, c[1] * c[1] / pk * 0.8, c[2] * c[2] / pk * 0.8 };
}
pub fn addRibbon(b: Builder, a: Vec3, b_: Vec3, c: Vec3, d: Vec3, tu0: f32, tu1: f32, col: [4]f32, fx: [4]f32, sh_v: [4]f32, ctr: [4]f32, m: [4]f32) bool {
    b.s.ribbons.append(b.gpa, .{ .a = .{ a.x, a.y, a.z, tu0 }, .b = .{ b_.x, b_.y, b_.z, tu0 }, .c = .{ c.x, c.y, c.z, tu1 }, .d = .{ d.x, d.y, d.z, tu1 }, .color = col, .fx = fx, .sh = sh_v, .ctr = ctr, .m = m }) catch return false;
    return true;
}
pub fn addQuadRibbon(b: Builder, a: Vec3, b_: Vec3, c: Vec3, d: Vec3, tu0: f32, tu1: f32, col: [4]f32) void {
    _ = addRibbon(b, a, b_, c, d, tu0, tu1, col, .{ -1, 0, 0, 0 }, [4]f32{ 0, 0, 0, 1 }, [4]f32{ 0, 0, 0, 1 }, .{ -1, 0, 0, 1 });
}
pub fn addQuadBand(b: Builder, p0: Vec2, n0: Vec2, w0: f32, y0: f32, p1: Vec2, n1: Vec2, w1: f32, y1: f32, tu0: f32, tu1: f32, col: [4]f32) void {
    addQuadRibbon(b, .init(p0.x + n0.x * w0, y0, -(p0.y + n0.y * w0)), .init(p0.x - n0.x * w0, y0, -(p0.y - n0.y * w0)), .init(p1.x + n1.x * w1, y1, -(p1.y + n1.y * w1)), .init(p1.x - n1.x * w1, y1, -(p1.y - n1.y * w1)), tu0, tu1, col);
}
pub fn addParticle(b: Builder, top: bool, pos_size: [4]f32, color: [4]f32, axis: [4]f32, param: [4]f32, tx: [4]f32, tx2: [4]f32) void {
    (if (top) &b.s.particles_top else &b.s.particles).append(b.gpa, .{ .pos_size = pos_size, .color = color, .axis = axis, .param = param, .tex = tx, .tex2 = tx2 }) catch {};
}
pub fn drawRectRails(b: Builder, p0: Vec2, p1: Vec2, mid: Vec2, r: f32, hw: f32, ang: f32, rw: f32, h: f32, col: [3]f32, a: f32, t: f32) void {
    const fw = Vec2.fromAngle(ang);
    const rp = Vec2.init(-fw.y, fw.x);
    for ([_]Vec2{ mid.add(rp.mul(hw)), mid.sub(rp.mul(hw)) }) |sp| b.decalX(sp, r, rw, col, a, .strip, ang, 0, h, 1, t, 0);
    for ([_]Vec2{ p0, p1 }) |ep| b.decalX(ep, hw, rw, col, a, .strip, ang + std.math.pi * 0.5, 0, h, 1, t, 0);
}
pub fn Pool(comptime T: type, comptime cap: usize) type {
    return struct {
        items: [cap]T = undefined,
        n: usize = 0,
        const Self = @This();
        pub fn push(self: *Self, x: T) void {
            if (self.n < cap) {
                self.items[self.n] = x;
                self.n += 1;
            }
        }
        pub fn full(self: *const Self) bool {
            return self.n >= cap;
        }
        pub fn live(self: *Self) []T {
            return self.items[0..self.n];
        }
        pub fn step(self: *Self, ctx: anytype, comptime stepOne: anytype) void {
            var i: usize = 0;
            while (i < self.n) {
                if (!stepOne(ctx, &self.items[i])) {
                    self.n -= 1;
                    self.items[i] = self.items[self.n];
                } else i += 1;
            }
        }
    };
}

pub const Vfx = struct {
    parts: Pool(Particle, 7000) = .{},
    marks: Pool(Mark, 256) = .{},
    props: Pool(Prop, 400) = .{},
    lights: Pool(Light, 32) = .{},
    corpses: Pool(Corpse, 96) = .{},
    shells: Pool(Shell, 48) = .{},
    beams: Pool(Beam, 32) = .{},
    systems: Pool(sys.Inst, 64) = .{},
    anims: anim.Anim = .{},
    rng: std.Random.DefaultPrng = .init(42),
    shake: f32 = 0,
    hurt: f32 = 0,
    time: f32 = 0,
    focus: Vec2 = .{},
    range: f32 = 40,
    overlay: bool = false,

    pub fn reset(v: *Vfx) void {
        inline for (.{ &v.parts, &v.marks, &v.props, &v.lights, &v.corpses, &v.shells, &v.beams, &v.systems }) |p| p.n = 0;
        v.shake = 0;
        v.hurt = 0;
        v.overlay = false;
        v.anims = .{};
    }
    pub fn rnd(v: *Vfx) f32 {
        return v.rng.random().float(f32);
    }
    fn sph(v: *Vfx) Vec3 {
        const z = v.rnd() * 2 - 1;
        const a = v.rnd() * std.math.tau;
        return .init(@sqrt(1 - z * z) * @cos(a), z, @sqrt(1 - z * z) * @sin(a));
    }
    pub fn visible(v: *const Vfx, p: Vec2) bool {
        return p.dist(v.focus) < v.range;
    }
    pub fn emit(v: *Vfx, e: Emit) void {
        if (!v.visible(.{ .x = e.p.x, .y = -e.p.z })) return;
        for (0..e.n) |_| {
            if (v.parts.full()) return;
            var j = v.sph().mul(e.jitter * v.rnd());
            if (e.flat) j.y = 0;
            v.parts.push(.{ .p = e.p.add(j), .v = e.dir.mul(1 - e.spread).add(v.sph().mul(e.spread)).mul(e.speed[0] + (e.speed[1] - e.speed[0]) * v.rnd()).add(.init(0, e.up * (0.6 + 0.8 * v.rnd()), 0)), .life = e.life[0] + (e.life[1] - e.life[0]) * v.rnd(), .s0 = e.s0 * (0.7 + 0.6 * v.rnd()), .s1 = e.s1, .c0 = e.col, .c1 = e.col2 orelse e.col, .alpha = e.alpha, .add = e.add, .grav = e.grav, .drag = e.drag, .kind = e.kind, .rot = e.rot orelse (v.rnd() * std.math.tau), .spin = if (e.rot != null) e.spin else (v.rnd() - 0.5) * 2 * e.spin, .stretch = e.stretch, .seed = v.rnd(), .over = e.over orelse v.overlay, .tex = txPack(e.tex), .tex2 = txPack2(e.tex), .ramp = e.ramp orelse if (e.tex == null) null else if (e.kind == .smoke) &ramp.smoke else &ramp.ember });
        }
    }
    pub fn rate(v: *Vfx, per_sec: f32, dt: f32) usize {
        const x = per_sec * dt;
        return @as(usize, @intFromFloat(x)) + @intFromBool(v.rnd() < @mod(x, 1));
    }
    pub fn mark(v: *Vfx, m: Mark) void {
        if (!v.visible(m.p) or v.marks.full()) return;
        var item = m;
        if (item.seed == 0) item.seed = v.rnd() * 10;
        if (item.ry == 0) item.ry = item.r;
        v.marks.push(item);
    }
    pub fn prop(v: *Vfx, p: Prop) void {
        v.props.push(p);
    }
    pub fn light(v: *Vfx, p: Vec3, col: [3]f32, r: f32, dur: f32) void {
        if (v.visible(.{ .x = p.x, .y = -p.z })) v.lights.push(.{ .p = p, .col = col, .r = r, .dur = dur });
    }
    pub fn bump(v: *Vfx, p: Vec2, amt: f32) void {
        v.shake = @min(1, v.shake + amt * std.math.clamp(1.4 - p.dist(v.focus) / 18, 0, 1));
    }
    pub fn flecks(v: *Vfx, p: Vec3, dir: Vec3, n: usize, col: [3]f32, speed: f32) void {
        v.emit(.{ .kind = .spark, .n = n, .p = p, .dir = dir, .speed = .{ speed * 0.3, speed }, .spread = 0.7, .up = 1.2, .grav = 9, .drag = 2.5, .life = .{ 0.18, 0.45 }, .s0 = 0.045, .col = k3(col, 2.4), .col2 = k3(col, 0.8), .stretch = 0.035 });
    }
    pub fn splinter(v: *Vfx, p: Vec3, dir: Vec3, len: f32, width: f32, col: [3]f32, dur: f32, kind: PK) void {
        v.emit(.{ .kind = kind, .n = 1, .p = p.add(dir.mul(len * 0.5)), .dir = dir, .speed = .{ 6, 6 }, .spread = 0, .drag = 9, .life = .{ dur, dur }, .s0 = width, .col = .{ col[0] * col[0], col[1] * col[1], col[2] * col[2] }, .add = 0, .stretch = len / 12 });
    }
    pub fn halo(v: *Vfx, p: Vec3, r: f32, col: [3]f32, dur: f32) void {
        v.emit(.{ .kind = .ring, .n = 1, .p = p, .life = .{ dur, dur }, .s0 = r, .s1 = r * 0.25, .col = col, .spin = 2, .tex = tex(vt.shared, .moonring, .{ .erode = 0.5 }) });
    }
    pub fn stamp(v: *Vfx, p: Vec2, r: f32, ry: f32, rot: f32, t: Tex, dur: f32, col: [3]f32, a: f32, spin: f32) void {
        v.stampR(p, r, ry, rot, t, dur, col, cool(col), a, spin, &ramp.mark);
    }
    pub fn stampR(v: *Vfx, p: Vec2, r: f32, ry: f32, rot: f32, t: Tex, dur: f32, col: [3]f32, col2: [3]f32, a: f32, spin: f32, rp: *const Ramp) void {
        v.mark(.{ .p = p, .r = r, .ry = ry, .dur = dur, .col = col, .col2 = col2, .a = a, .kind = .scorch, .rot = rot, .param = spin, .height = 0.09, .tex = t.layer + 1, .tex2 = t.pack2(), .ramp = rp });
    }
    pub fn sweep(v: *Vfx, p: Vec2, r: f32, dir: f32, t: Tex, dur: f32, col: [3]f32, a: f32) void {
        v.stamp(p, r, r, dir - std.math.pi * 0.5, t, dur, col, a, 0);
    }
    pub fn sprite(v: *Vfx, p: Vec3, t: Tex, s0: f32, s1: f32, dur: f32, col: [3]f32, alpha: f32, spin: f32) void {
        v.emit(.{ .kind = .glow, .n = 1, .p = p, .life = .{ dur, dur }, .s0 = s0, .s1 = s1, .col = col, .col2 = cool(col), .alpha = alpha, .spin = spin, .tex = t, .ramp = &ramp.bloom });
    }
    pub fn bolt(v: *Vfx, p: Vec3, dir: Vec3, speed: f32, len: f32, width: f32, t: Tex, dur: f32, col: [3]f32) void {
        v.emit(.{ .kind = .spark, .n = 1, .p = p, .dir = dir, .speed = .{ speed, speed }, .spread = 0, .drag = 0.5, .life = .{ dur, dur }, .s0 = width, .s1 = width * 0.6, .col = col, .col2 = cool(col), .stretch = len / @max(speed, 0.01), .tex = t, .ramp = &ramp.strike });
    }
    pub fn motes(v: *Vfx, p: Vec3, n: usize, r: f32, col: [3]f32, up: f32) void {
        v.emit(.{ .kind = .glow, .n = n, .p = p, .jitter = r, .flat = true, .up = up, .drag = 0.6, .life = .{ 0.6, 1.3 }, .s0 = 0.13, .col = k3(col, 1.9) });
    }
    pub fn mist(v: *Vfx, p: Vec2, r: f32, n: usize, speed: f32) void {
        for (0..n) |i| {
            const a = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n)) * std.math.tau;
            v.emit(.{ .kind = .smoke, .n = 1, .p = at(p.add(Vec2.fromAngle(a).mul(r)), 0.25), .jitter = 0.4, .dir = dir3(a), .speed = .{ speed * 0.6, speed }, .spread = 0.15, .up = 0.5, .drag = 3, .life = .{ 0.5, 1.1 }, .s0 = 0.5, .s1 = 1.35, .col = k3(style.mist, 0.75), .alpha = 0.4, .add = 0, .spin = 1, .tex = tex(vt.shared, .mist, .{ .flow = 0.1 }) });
        }
    }
    fn sherdSpike(v: *Vfx, p: Vec2, a: f32, r: f32, y_k: f32, size: f32, roll: f32, dur: f32, delay: f32, col: [3]f32) void {
        const s = size * (0.7 + 0.6 * v.rnd());
        v.props.push(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(r)), s * y_k), .s = .init(s, s, s), .col = col, .yaw = a, .roll = roll, .dur = dur, .spike = true, .delay = delay });
    }
    pub fn shards(v: *Vfx, p: Vec2, r: f32, n: usize, col: [3]f32, speed: f32, size: f32) void {
        for (0..n) |_| {
            const a = v.rnd() * std.math.tau;
            const s = size * (0.5 + v.rnd());
            v.props.push(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(v.rnd() * r)), 0.3), .v = dir3(a).mul(speed * (0.3 + 0.7 * v.rnd())).add(.init(0, speed * (0.6 + v.rnd() * 0.8), 0)), .s = .init(s, s, s), .col = col, .yaw = a, .roll = v.rnd() * 6, .spin = (v.rnd() - 0.5) * 16, .dur = 1.0 + v.rnd() * 0.5, .spike = false });
        }
    }
    pub fn teeth(v: *Vfx, p: Vec2, r: f32, n: usize, col: [3]f32, size: f32, dur: f32, lean: f32) void {
        for (0..n) |i| v.sherdSpike(p, @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n)) * std.math.tau + v.rnd() * 0.2, r * (0.9 + 0.2 * v.rnd()), 0.4, size, 1.35 + lean, dur, v.rnd() * 0.06, col);
    }
    pub fn arc(v: *Vfx, p: Vec2, r: f32, dir: f32, half: f32, dur: f32, col: [3]f32, a: f32, h: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .a = a, .kind = .arc, .rot = dir, .param = half, .height = h });
    }
    pub fn seam(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .seam });
    }
    pub fn fissure(v: *Vfx, p: Vec2, dir: f32, len: f32, width: f32, dur: f32, col: [3]f32) void {
        const c = p.add(Vec2.fromAngle(dir).mul(len * 0.5));
        v.mark(.{ .p = c, .r = len * 0.5, .ry = width, .dur = dur, .col = style.ink, .a = 0.85, .kind = .fissure, .rot = dir, .add = 0, .height = 0.05 });
        v.mark(.{ .p = c, .r = len * 0.5, .ry = width, .dur = dur * 0.6, .col = col, .a = 1.1, .kind = .fissure, .rot = dir, .param = 1, .seed = if (v.marks.n > 0) v.marks.items[v.marks.n - 1].seed else 0 });
    }
    pub fn tiles(v: *Vfx, p: Vec2, r: f32, dir: f32, half: f32, n: usize, col: [3]f32, size: f32, dur: f32, delay: f32) void {
        for (0..n) |i| v.sherdSpike(p, dir + ((@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(n)) * 2 - 1) * half + (v.rnd() - 0.5) * 0.10, r * (0.94 + 0.12 * v.rnd()), 0.35, size, 0.75 + 0.4 * v.rnd(), dur, delay + v.rnd() * 0.03, col);
    }
    pub fn recall(v: *Vfx, p: Vec2, r: f32, n: usize, col: [3]f32, size: f32) void {
        for (0..n) |_| {
            const a = v.rnd() * std.math.tau;
            const t = 0.30 + v.rnd() * 0.10;
            const d = r * (0.8 + 0.2 * v.rnd());
            const s = size * (0.5 + v.rnd());
            v.props.push(.{ .kind = .sherd, .p = at(p.add(Vec2.fromAngle(a).mul(d)), 0.2), .v = dir3(a).mul(-d / t).add(.init(0, 16 * t * 0.5 + 1.0 / t, 0)), .s = .init(s, s, s), .col = col, .yaw = a, .roll = v.rnd() * 6, .spin = 12, .dur = t, .spike = false });
        }
    }
    pub fn ribbonT(v: *Vfx, b: Builder, tx_: ?Tex, pts: []const [2]Vec3, inner: f32, over: f32, col: [3]f32, a: f32) void {
        if (pts.len < 3) return;
        const seed = @floor(v.time * 0.5) * 0.37;
        var prev: [2]Vec3 = undefined;
        const total: f32 = @floatFromInt((pts.len - 1) * 4);
        for (0..(pts.len - 1) * 4 + 1) |k| {
            const i = @min(k / 4, pts.len - 2);
            const t = (@as(f32, @floatFromInt(k)) - @as(f32, @floatFromInt(i * 4))) / 4;
            const head = crom(pts, i, t, 0);
            const d = head.sub(crom(pts, i, t, 1));
            const e = [2]Vec3{ head.add(d.mul(over)), head.sub(d.mul(inner)) };
            if (k > 0) _ = addRibbon(b, prev[0], prev[1], e[0], e[1], @as(f32, @floatFromInt(k - 1)) / total, @as(f32, @floatFromInt(k)) / total, .{ col[0], col[1], col[2], a }, txPack(tx_), .{ 0, seed, 0, 1 }, [4]f32{ 0, 0, 0, 1 }, txPack2(tx_));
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
    pub fn shell(v: *Vfx, s: Shell) void {
        if (v.visible(.{ .x = s.c.x, .y = -s.c.z })) v.shells.push(s);
    }
    pub fn beam(v: *Vfx, bm: Beam) void {
        if (v.visible(.{ .x = bm.p1.x, .y = -bm.p1.z })) v.beams.push(bm);
    }
    pub fn play(v: *Vfx, s: *const sys.System, an: sys.Anchor) void {
        if (v.visible(an.p)) v.systems.push(.{ .sys = s, .an = an, .held = false });
    }
    pub fn hold(v: *Vfx, s: *const sys.System, an: sys.Anchor) void {
        sys.hold(&v.systems, s, an);
    }
    pub fn shellNow(v: *Vfx, b: Builder, s: Shell, t: f32) void {
        mesh.draw(b, &s, t, v.time);
    }
    pub fn dial(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32, phase: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .dial, .param = phase });
    }
    pub fn ripple(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32, sign: f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .ripple, .param = sign });
    }
    pub fn shock(v: *Vfx, p: Vec2, r: f32, dur: f32, col: [3]f32) void {
        v.mark(.{ .p = p, .r = r, .ry = 0, .dur = dur, .col = col, .kind = .shock });
    }
    pub fn flash(v: *Vfx, p: Vec3, r: f32, col: [3]f32, dur: f32) void {
        v.emit(.{ .kind = .glow, .n = 1, .p = p, .life = .{ dur, dur }, .s0 = r, .s1 = r * 0.3, .col = k3(col, 1.6), .spin = 1.5, .tex = tex(vt.shared, .wisp, .{}) });
    }
    pub fn line(v: *Vfx, b: Builder, p0: Vec3, p1: Vec3, w: f32, col: [3]f32, a: f32) void {
        _ = v;
        const c = p0.add(p1).mul(0.5);
        const h = p1.sub(p0).mul(0.5);
        addParticle(b, false, .{ c.x, c.y, c.z, w }, .{ col[0] * 2, col[1] * 2, col[2] * 2, a }, .{ h.x, h.y, h.z, 0 }, [4]f32{ 1, 0, 0, 1 }, .{ -1, 0, 0, 0 }, .{ -1, 0, 0, 1 });
    }
    pub fn corpse(v: *Vfx, c: Corpse) void {
        if (v.visible(c.p)) v.corpses.push(c);
    }
    pub fn consume(v: *Vfx, g: *game.Game) void {
        for (g.events.items) |ev| recipes.event(v, g, ev);
    }
    pub fn update(v: *Vfx, g: *game.Game, b: Builder, focus_units: Vec2, zoom: f32, alpha: f32, dt: f32) void {
        v.time += dt;
        v.focus = focus_units.mul(toM);
        v.range = zoom * 1.35;
        v.shake = @max(0, v.shake - dt * 1.9);
        v.hurt = @max(0, v.hurt - dt * 1.4);
        recipes.frame(v, g, b, alpha, dt);
        sys.step(v, &v.systems, dt);
        mesh.step(&v.shells, b, dt, v.time);
        mesh.stepBeams(&v.beams, b, dt, &v.anims);
        const cx = .{ .b = b, .dt = dt };
        v.parts.step(cx, stepPart);
        v.marks.step(cx, stepMark);
        v.props.step(cx, stepProp);
        v.corpses.step(cx, stepCorpse);
        v.lights.step(cx, stepLight);
    }
    pub fn part1(v: *Vfx, p: Vec3, s: f32, col: [3]f32) void {
        v.emit(.{ .kind = .glow, .n = 1, .p = p, .life = .{ 0.001, 0.001 }, .s0 = s, .s1 = s, .col = col });
    }
    fn stepLight(cx: anytype, l: *Light) bool {
        l.t += cx.dt;
        if (l.t >= l.dur) return false;
        const s = 1 - l.t / l.dur;
        cx.b.light(l.p, k3(l.col, s * s), l.r);
        return true;
    }
    fn bounceFloor(p: *Vec3, v: *Vec3, off: f32, xz_k: f32, y_k: f32) bool {
        const fl = state.gy(.{ .x = p.x, .y = -p.z }) + off;
        if (p.y >= fl) return false;
        p.y = fl;
        v.* = .init(v.x * xz_k, -v.y * y_k, v.z * xz_k);
        return true;
    }
    fn stepPart(cx: anytype, p: *Particle) bool {
        if (p.age >= p.life and p.age > 0) return false;
        p.age += cx.dt;
        p.v = p.v.mul(@exp(-p.drag * cx.dt));
        p.v.y -= p.grav * cx.dt;
        p.p = p.p.add(p.v.mul(cx.dt));
        if (p.grav > 0) _ = bounceFloor(&p.p, &p.v, 0.03, 0.6, 0.4);
        const t = if (p.life <= 0.002) 0 else std.math.clamp(p.age / p.life, 0, 1);
        p.rot += p.spin * cx.dt;
        const rk: ?Key = if (p.ramp) |r| r.at(t) else null;
        const col = if (rk) |kv| k3(m3(p.c0, p.c1, kv.h), kv.k) else m3(p.c0, p.c1, t);
        const ax = p.v.mul(p.stretch);
        addParticle(cx.b, p.over, .{ p.p.x, p.p.y, p.p.z, @max(p.s0 + (p.s1 - p.s0) * (if (rk) |kv| kv.s else t), 0.004) }, .{ col[0], col[1], col[2], p.alpha * (if (rk) |kv| kv.a else if (p.kind == .smoke) @min(t * 6, 1) * (1 - t) else if (p.life <= 0.002) 1 else 1 - t * t) }, .{ ax.x, ax.y, ax.z, p.rot }, .{ @floatFromInt(@backingInt(p.kind)), p.seed, t, p.add }, p.tex, p.tex2);
        return true;
    }
    fn stepMark(cx: anytype, m: *Mark) bool {
        if (delayed(&m.delay, cx.dt)) return true;
        m.t += cx.dt;
        if (m.t >= m.dur) return false;
        const t = m.t / m.dur;
        const rk: ?Key = if (m.ramp) |r| r.at(t) else null;
        const gr = (1 + m.grow * t) * (if (rk) |kv| kv.s else 1);
        cx.b.decalT(m.p, m.r * gr, m.ry * gr, if (rk) |kv| k3(m3(m.col, m.col2 orelse cool(m.col), kv.h), kv.k) else m.col, m.a * (if (rk) |kv| kv.a else if (m.kind == .dial or m.kind == .swirl or m.kind == .glow or m.kind == .ring or m.kind == .disc) @min(1, t * 6) * (1 - t) * 1.2 else 1), m.kind, m.rot, m.param, m.height, m.add, t, m.seed, m.tex, m.tex2);
        return true;
    }
    fn stepProp(cx: anytype, p: *Prop) bool {
        if (delayed(&p.delay, cx.dt)) return true;
        p.t += cx.dt;
        if (p.t >= p.dur) return false;
        const t = p.t / p.dur;
        if (p.spike) {
            cx.b.prop(p.kind, Mat4.trs(p.p.add(.init(0, (anim.ease(@min(1, p.t / 0.10)) * (1 - anim.ease((t - 0.6) / 0.4)) - 1) * p.s.y * 1.6, 0)), p.yaw, p.roll, p.s), p.col);
            return true;
        }
        p.v.y -= 16 * cx.dt;
        p.p = p.p.add(p.v.mul(cx.dt));
        if (bounceFloor(&p.p, &p.v, p.s.y * 0.4, 0.5, 0.35)) p.spin *= 0.5;
        p.roll += p.spin * cx.dt;
        cx.b.prop(p.kind, Mat4.trs(p.p, p.yaw, p.roll, p.s.mul(1 - anim.ease((t - 0.75) / 0.25))), p.col);
        return true;
    }
    fn stepCorpse(cx: anytype, c: *Corpse) bool {
        c.t += cx.dt;
        const life: f32 = if (c.kind == .hero) 4.5 else 2.2;
        if (c.t >= life) return false;
        const ps: anim.Pose = .{ .dead = @max(0.001, @min(1, c.t / 0.45)) + (if (c.t > life - 1.2) 1 + (c.t - (life - 1.2)) else 0), .time = c.t };
        if (c.kind == .hero) anim.corpse(cx.b, c.hero, c.team, c.p, c.face, c.t) else if (c.kind.wild()) anim.wild(cx.b, c.kind, c.p, c.face, ps) else anim.minion(cx.b, c.kind, c.team, false, c.p, c.face, ps);
        return true;
    }
};
