//! 霆 (Storm): 奔雷电弧拖尾、重啮交叉雷爪、落霆延迟落雷柱、天倾震撼熄灭防御塔。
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
const hue = style.hue[@intFromEnum(data.HeroKind.storm)];
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.storm).casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .storm_q => v.flash(at(p, 1.0), 0.9, hue, 0.16),
        .storm_w => v.flecks(at(p, 1.0), dir3(c.dir), 8, hue, 6.5),
        .storm_e => v.flash(at(p, 1.6), 1.1, hue, 0.20),
        .storm_r => {
            v.shock(p, 3.0, 0.35, hue);
            v.flash(at(p, 1.5), 1.5, m3(hue, moon, 0.4), 0.24);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    if (c.a.style == .storm_w) {
        v.splinter(at(p, 1.0), dir3(c.dir + 0.3), 2.4, 0.18, k3(hue, 1.6), 0.18, .cut);
        v.splinter(at(p, 1.0), dir3(c.dir - 0.3), 2.4, 0.18, k3(moon, 1.4), 0.18, .cut);
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    switch (k.tag) {
        .storm_e => {
            const rr = data.hero(.storm).abilities[2].radius * toM;
            v.shock(p, rr, 0.42, hue);
            v.mark(.{ .p = p, .r = rr, .ry = 0, .dur = 0.50, .col = hue, .a = 0.78, .kind = .disc, .add = 1 });
            v.flash(at(p, 1.6), 2.2, moon, 0.26);
            v.light(at(p, 1.8), k3(hue, 2.8), rr + 3.0, 0.40);
            v.flecks(at(p, 0.8), .init(0, 1, 0), 18, hue, 9.0);
            v.bump(p, 0.26);
        },
        .storm_r => {
            const rr = data.storm.r_tower_r * toM;
            v.shock(p, rr, 0.60, hue);
            v.dial(p, rr, 0.9, hue, 1);
            v.fissure(p, 0, 3.6, 0.5, 1.2, hue);
            v.fissure(p, 1.8, 3.6, 0.5, 1.2, moon);
            v.flash(at(p, 1.6), 2.8, hue, 0.32);
            v.light(at(p, 2.0), k3(hue, 3.0), rr + 3.0, 0.50);
            v.bump(p, 0.38);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, p: Vec2, dt: f32) void {
    const sk_t = &h.kit.storm;
    if (sk_t.q_t > 0) v.motes(at(p, 0.8), v.rate(14, dt), 0.7, hue, 2.2);
    if (sk_t.e_t > 0) {
        const ep = wm(sk_t.e_p);
        const rr = data.hero(.storm).abilities[2].radius * toM;
        const frac = 1.0 - std.math.clamp(sk_t.e_t / data.storm.e_delay, 0, 1);
        b.ring(ep, rr, 0.12, hue, 0.82);
        b.decalX(ep, rr, rr, moon, 0.45 + 0.45 * frac, .dial, 0, frac, 0.07, 1, frac, 1);
    }
    if (sk_t.r_t > 0) {
        b.ring(p, 1.5, 0.11, hue, 0.75);
        v.motes(at(p, 1.2), v.rate(14, dt), 1.1, hue, 2.0);
    }
    // Disabled towers crackle with storm lightning sparks!
    var tq = g.w.query(&.{ .tower, .unit, .pos });
    while (tq.next()) |row| {
        if (row.get(.tower).disabled > 0) {
            const tp = wm(row.get(.pos).p);
            if (v.visible(tp)) {
                b.ring(tp, 1.6, 0.10, hue, 0.75);
                v.motes(at(tp, 3.2), v.rate(10, dt), 0.9, hue, 2.5);
            }
        }
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    const col = if (st == .storm_r) moon else hue;
    v.splinter(at_p, dir3(push + 0.3).add(.init(0, 0.5, 0)).norm(), 1.9 * size, 0.18 * size, k3(col, 1.7), 0.18, .cut);
    v.halo(at_p, 1.1 * size, k3(hue, 1.5), 0.20);
    v.flecks(at_p, fwd, 7, hue, 7.5);
}
