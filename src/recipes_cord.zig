//! 弦 (Cord): 应釉微光盾、双切真伤光刃、弧扫外圈真伤弧、悬索直连墙体光束、月牢结界。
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
const hue = style.hue[@intFromEnum(data.HeroKind.cord)];
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.cord).casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .cord_w => v.mark(.{ .p = p, .r = c.a.range * toM, .ry = 0, .dur = 0.25, .col = hue, .a = 0.42, .kind = .cone, .rot = c.dir, .param = 0.55, .add = 0 }),
        .cord_e => v.splinter(at(p, 1.0), dir3(c.dir), 4.2, 0.08, k3(moon, 1.6), 0.16, .cut),
        .cord_r => {
            v.shock(p, 3.0, 0.35, hue);
            v.flash(at(p, 1.3), 1.4, hue, 0.24);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    if (c.a.style == .cord_w) {
        const rr = c.a.range * toM;
        v.arc(p, rr, c.dir, 0.60, 0.26, k3(hue, 1.6), 0.85, 0.9);
        v.arc(p, data.cord.w_inner_r * toM, c.dir, 0.60, 0.22, k3(style.slate, 1.0), 0.40, 0.4);
        v.light(at(p.add(Vec2.fromAngle(c.dir).mul(rr * 0.6)), 0.9), k3(hue, 2.0), 5.0, 0.28);
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    const to = wm(k.to);
    const d = to.sub(p);
    switch (k.tag) {
        .cord_hook => if (d.len() > 0.05) {
            v.splinter(at(p, 1.0), dir3(d.angle()), d.len(), 0.12, k3(hue, 1.8), 0.26, .cut);
            v.flash(at(to, 1.1), 1.2, moon, 0.20);
        },
        .cord_cage => {
            const r = data.cord.r_arena_r * toM;
            v.shock(p, r, 0.55, hue);
            v.dial(p, r, 1.0, hue, 1);
            v.teeth(p, r, 12, m3(hue, moon, 0.4), 0.26, 0.9, 0.1);
            v.light(at(p, 1.6), k3(hue, 2.5), r + 3.0, 0.45);
            v.bump(p, 0.30);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, h: *const game.comp.Hero, p: Vec2, dt: f32) void {
    const ck = &h.kit.cord;
    if (ck.e_wall_t > 0) {
        const wp = wm(ck.e_aim);
        const d = wp.sub(p);
        if (d.len() > 0.1) b.decalX(p.lerp(wp, 0.5), d.len() * 0.5, 0.10, moon, 0.85, .trail, d.angle(), 0, 0.8, 1, 0, 1);
        b.ring(wp, 0.55, 0.08, hue, 0.85);
    }
    if (ck.r_arena_t > 0) {
        const cp = wm(ck.r_center);
        const r = data.cord.r_arena_r * toM;
        b.ring(cp, r, 0.14, hue, 0.80);
        b.decalX(cp, r, r, m3(hue, moon, 0.35), 0.32, .dial, v.time * 0.7, 1, 0.07, 1, 0, 2);
        v.motes(at(cp, 0.3), v.rate(14, dt), r * 0.85, hue, 2.4);
    }
    if (ck.q_win > 0) {
        b.ring(p, 0.95, 0.08, moon, 0.75);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32) void {
    const col = if (st == .cord_q or st == .cord_r) m3(hue, moon, 0.5) else hue;
    v.splinter(at_p, dir3(push + 0.9).add(.init(0, 0.5, 0)).norm(), 2.0 * size, 0.16 * size, k3(col, 1.7), 0.20, .cut);
    v.flash(at_p, 0.9 * size, col, 0.15);
    v.flecks(at_p, fwd, 6, col, 7.0);
}
