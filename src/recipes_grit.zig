//! 砺 (Grit): 旋斧内外双环甜区、沉劈裂地、拽斧锥形铁钩与断坯真实斩杀柱。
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
const hue = style.hue[@intFromEnum(data.HeroKind.grit)];
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.grit).casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .grit_q => {
            const outer = c.a.radius * toM;
            const inner = data.grit.q_inner_r * toM;
            v.mark(.{ .p = p, .r = outer, .ry = 0, .dur = 0.55, .col = hue, .a = 0.65, .kind = .ring, .add = 1 });
            v.mark(.{ .p = p, .r = inner, .ry = 0, .dur = 0.55, .col = style.slate, .a = 0.40, .kind = .ring, .add = 0 });
        },
        .grit_w => v.flash(at(p, 1.0), 0.9, hue, 0.16),
        .grit_e => v.mark(.{ .p = p, .r = c.a.range * toM, .ry = 0, .dur = 0.24, .col = hue, .a = 0.45, .kind = .cone, .rot = c.dir, .param = 0.50, .add = 0 }),
        .grit_r => {
            v.flash(at(p, 1.8), 1.6, hue, 0.28);
            v.motes(at(p, 0.6), 14, 1.0, hue, 3.8);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .grit_q => {
            const outer = c.a.radius * toM;
            v.shock(p, outer, 0.36, hue);
            v.arc(p, outer, c.dir, pi * 0.95, 0.28, k3(hue, 1.6), 0.85, 0.85);
            v.light(at(p, 1.0), k3(hue, 2.2), outer + 2.0, 0.35);
            v.bump(p, 0.20);
        },
        .grit_e => {
            const rr = c.a.range * toM;
            v.splinter(at(p, 0.9), dir3(c.dir), rr, 0.22, k3(hue, 1.6), 0.22, .cut);
            v.arc(p, rr * 0.9, c.dir, 0.50, 0.24, k3(style.slate, 1.2), 0.70, 0.65);
        },
        .grit_r => {
            v.shock(p, 3.2, 0.42, hue);
            v.fissure(p, c.dir, 4.2, 0.55, 1.4, hue);
            v.light(at(p, 1.4), k3(gold, 2.6), 6.5, 0.40);
            v.bump(p, 0.34);
        },
        else => {},
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    switch (k.tag) {
        .grit_q => v.flecks(at(p, 0.9), .init(0, 1, 0), 10, hue, 6.5),
        .grit_r => {
            v.flash(at(p, 1.4), 2.2, m3(hue, moon, 0.35), 0.26);
            v.shock(p, 3.8, 0.48, hue);
            v.flecks(at(p, 1.0), .init(0, 1, 0), 18, gold, 9.0);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, h: *const game.comp.Hero, p: Vec2, dt: f32) void {
    if (h.kit.grit.wrath_t > 0) {
        b.ring(p, 1.25, 0.10, hue, 0.80);
        v.motes(at(p, 0.9), v.rate(18, dt), 0.9, hue, 2.2);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    const is_r = st == .grit_r;
    v.splinter(at_p, dir3(push + 0.5).add(.init(0, if (is_r) @as(f32, 0.8) else 0.3, 0)).norm(), (if (is_r) @as(f32, 2.6) else 1.8) * size, 0.26 * size, k3(if (is_r) moon else hue, 1.7), 0.24, .sliver);
    v.flash(at_p, if (is_r) 1.5 * size else 0.9 * size, hue, 0.18);
    v.flecks(at_p, fwd, if (is_r) 12 else 6, hue, 7.5);
    v.shards(p, 0.3, if (is_r) 5 else 2, style.clay, 4.0, 0.13);
}
