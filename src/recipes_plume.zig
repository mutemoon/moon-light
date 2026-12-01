//! 翎 (Plume): 瓷鸣叠层瓷光、掠瓷突进、敛屏瓷盾扇扫、双引丝线连击、千片瓷阵（地面符阵+浮空瓷片）。
const std = @import("std");
const math = @import("math");
const game = @import("sim/game.zig");
const Builder = @import("gfx/builder.zig").Builder;
const vfx = @import("vfx.zig");
const anim = @import("anim.zig");
const style = @import("style.zig");
const data = game.data;
const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const Vfx = vfx.Vfx;
const at = vfx.at;
const dir3 = vfx.dir3;
const k3 = vfx.k3;
const m3 = vfx.m3;
const pi = std.math.pi;
const hue = style.hue[@intFromEnum(data.HeroKind.plume)];
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.plume).casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .plume_q => v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.45, .dur = 0.22, .col = hue, .a = 0.72, .kind = .trail, .rot = c.dir, .add = 1 }),
        .plume_w => v.halo(at(p, 1.0), 1.35, k3(m3(hue, moon, 0.4), 1.4), 0.35),
        .plume_e => v.flecks(at(p, 1.0), dir3(c.dir), 6, hue, 6.0),
        .plume_r => {
            v.shock(p, 3.2, 0.38, hue);
            v.dial(p, 2.8, 0.7, moon, 1);
            v.light(at(p, 1.4), k3(hue, 2.4), 6.5, 0.35);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    if (c.a.style == .plume_w) {
        v.arc(p, 2.4, c.dir, 1.5, 0.26, k3(hue, 1.5), 0.65, 0.85);
        v.flash(at(p, 1.0), 1.2, moon, 0.18);
    } else if (c.a.style == .plume_r) {
        v.splinter(at(p, 1.0), dir3(c.dir), 6.5, 0.20, k3(hue, 1.6), 0.24, .cut);
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    const to = wm(k.to);
    const d = to.sub(p);
    switch (k.tag) {
        .plume_e => if (d.len() > 0.05) {
            v.splinter(at(p, 1.0), dir3(d.angle()), d.len(), 0.14, k3(hue, 1.6), 0.28, .cut);
            v.flash(at(p.lerp(to, 0.5), 1.0), 1.4, moon, 0.22);
            v.emit(.{ .kind = .star, .n = 6, .p = at(to, 1.0), .jitter = 0.3, .up = 1.2, .drag = 2, .life = .{ 0.25, 0.45 }, .s0 = 0.15, .col = k3(hue, 1.6), .col2 = moon });
        },
        .plume_cage => {
            const cr = data.plume.cage_r * toM;
            v.shock(p, cr, 0.55, hue);
            v.dial(p, cr, 0.9, hue, 1);
            v.teeth(p, cr, 9, style.porcelain, 0.22, 0.9, 0.2);
            v.light(at(p, 1.4), k3(hue, 2.4), cr + 2.0, 0.42);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, h: *const game.comp.Hero, p: Vec2, dt: f32) void {
    const pk = &h.kit.plume;
    if (pk.w_t > 0) {
        b.ring(p, 1.45, 0.10, moon, 0.80);
        b.decalX(p, 1.45, 1.45, hue, 0.45, .dial, v.time * 2.5, 1, 0.07, 1, 0, 1);
    }
    if (pk.cage_t > 0) {
        const cp = wm(pk.cage_p);
        const cr = data.plume.cage_r * toM;
        b.ring(cp, cr, 0.12, hue, 0.72);
        b.decalX(cp, cr, cr, moon, 0.32, .dial, -v.time * 0.6, 1, 0.07, 1, 0, 2);
        v.motes(at(cp, 0.2), v.rate(10, dt), cr * 0.8, hue, 2.2);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    v.splinter(at_p, dir3(push + 0.4).add(.init(0, 0.4, 0)).norm(), 1.8 * size, 0.16 * size, k3(hue, 1.5), 0.18, .cut);
    v.halo(at_p, if (st == .plume_r) 1.3 * size else 0.95 * size, k3(moon, 1.4), 0.20);
    v.emit(.{ .kind = .star, .n = 4, .p = at_p, .jitter = 0.25, .up = 1.0, .drag = 2.5, .life = .{ 0.20, 0.42 }, .s0 = 0.14 * size, .col = k3(hue, 1.5), .col2 = moon });
    _ = fwd;
}
