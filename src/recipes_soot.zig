//! 玄 (Soot): 烟萦三层黑烟光环、重杵矩形砸地、凝壳护盾、烟爪拖回、封窑单挑黑靛绝界。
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
const hue = style.hue[@intFromEnum(data.HeroKind.soot)];
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.soot).casts[c.slot]);
    const p = wm(c.p);
    const dir = Vec2.fromAngle(c.dir);
    switch (c.a.style) {
        .soot_q => {
            const len = c.a.range * toM * 0.5;
            v.mark(.{ .p = p.add(dir.mul(len)), .r = len, .ry = c.a.radius * toM * 0.5, .dur = 0.45, .col = hue, .a = 0.48, .kind = .strip, .rot = c.dir, .add = 0 });
        },
        .soot_w => v.halo(at(p, 1.0), 1.3, k3(hue, 1.5), 0.25),
        .soot_e => v.mark(.{ .p = p.add(dir.mul(c.a.range * toM * 0.5)), .r = c.a.range * toM * 0.5, .ry = 0.9, .dur = 0.35, .col = hue, .a = 0.45, .kind = .strip, .rot = c.dir, .add = 0 }),
        .soot_r => v.dial(p, 3.2, 0.6, hue, 1),
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    const dir = Vec2.fromAngle(c.dir);
    switch (c.a.style) {
        .soot_q => {
            const len = c.a.range * toM;
            v.fissure(p, c.dir, len, 0.55, 1.2, hue);
            v.splinter(at(p, 0.8), dir3(c.dir), len, 0.28, k3(hue, 1.6), 0.25, .cut);
            v.flash(at(p.add(dir.mul(len * 0.5)), 0.9), 1.8, hue, 0.24);
            v.light(at(p.add(dir.mul(len * 0.5)), 1.2), k3(hue, 2.4), 7.0, 0.38);
            v.bump(p, 0.26);
        },
        .soot_e => {
            const rr = c.a.range * toM;
            v.splinter(at(p, 1.0), dir3(c.dir), rr, 0.22, k3(hue, 1.7), 0.25, .cut);
            v.flash(at(p.add(dir.mul(rr * 0.8)), 1.0), 1.3, m3(hue, moon, 0.35), 0.20);
        },
        else => {},
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    switch (k.tag) {
        .soot_aura => {
            v.shock(p, data.soot.aura_r * toM, 0.45, hue);
            v.halo(at(p, 0.9), 1.4, k3(hue, 1.5), 0.25);
        },
        .soot_realm => {
            const rr = data.soot.r_r * toM;
            v.shock(p, rr, 0.65, hue);
            v.dial(p, rr, 1.0, hue, 1);
            v.flash(at(p, 1.5), 2.4, hue, 0.30);
            v.light(at(p, 1.8), k3(hue, 2.6), rr + 3.0, 0.55);
            v.bump(p, 0.32);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, h: *const game.comp.Hero, p: Vec2, dt: f32) void {
    const sk_h = &h.kit.soot;
    if (sk_h.aura_t > 0) {
        const ar = data.soot.aura_r * toM;
        b.ring(p, ar, 0.11, hue, 0.58);
        b.decalX(p, ar, ar, style.ink, 0.40, .swirl, v.time * 1.4, 0, 0.07, 1, 0, 1);
        v.motes(at(p, 0.5), v.rate(14, dt), ar * 0.8, hue, 1.8);
    }
    if (sk_h.realm_t > 0) {
        const cp = wm(sk_h.realm_center);
        const rr = data.soot.r_r * toM;
        b.ring(cp, rr, 0.18, hue, 0.78);
        b.decalX(cp, rr, rr, style.ink, 0.38, .dial, -v.time * 0.35, 1, 0.07, 1, 0, 2);
        v.motes(at(cp, 0.4), v.rate(20, dt), rr * 0.9, hue, 2.8);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, size: f32) void {
    const big: f32 = if (st == .soot_q) 1.35 else 1.0;
    v.halo(at_p, 1.05 * size * big, k3(hue, 1.5), 0.22);
    v.flash(at_p, 0.95 * size * big, hue, 0.18);
    v.emit(.{ .kind = .smoke, .n = 3, .p = at_p, .dir = fwd, .speed = .{ 1, 2.5 }, .spread = 0.5, .up = 0.5, .drag = 3, .life = .{ 0.3, 0.55 }, .s0 = 0.25 * size, .s1 = 0.7 * size, .col = k3(hue, 0.8), .alpha = 0.35, .add = 0 });
}
