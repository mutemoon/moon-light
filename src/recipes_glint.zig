//! 甄 (Glint): 鉴瑕方位破绽标（实时绘出方向弧）、点刺细金线、卸势金屏、四鉴翠金回血阵。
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
const hue = style.hue[@intFromEnum(data.HeroKind.glint)];
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.glint).casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .glint_q => v.splinter(at(p, 1.0), dir3(c.dir), 3.6, 0.10, k3(gold, 1.6), 0.18, .cut),
        .glint_w => {
            v.halo(at(p, 1.0), 1.1, k3(gold, 1.5), 0.35);
            v.flash(at(p, 1.0), 0.9, gold, 0.16);
        },
        .glint_e => v.flecks(at(p, 1.0), dir3(c.dir), 6, gold, 5.5),
        .glint_r => {
            v.dial(p, 2.8, 0.7, gold, 1);
            v.flash(at(p, 1.2), 1.4, gold, 0.24);
        },
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    if (c.a.style == .glint_q) {
        v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.8)), .r = 2.0, .ry = 0.22, .dur = 0.22, .col = gold, .a = 0.85, .kind = .trail, .rot = c.dir, .add = 1 });
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    const to = wm(k.to);
    const ang = if (to.sub(p).len() > 0.05) to.sub(p).angle() else 0;
    switch (k.tag) {
        .glint_vital => {
            v.flash(at(p, 1.0), 1.25, gold, 0.20);
            v.emit(.{ .kind = .star, .n = 6, .p = at(p, 1.1), .jitter = 0.35, .up = 1.4, .drag = 2.5, .life = .{ 0.25, 0.5 }, .s0 = 0.16, .col = k3(gold, 1.6), .col2 = moon });
            v.flecks(at(p, 1.0), dir3(ang), 8, hue, 6.5);
        },
        .glint_parry => {
            v.shock(p, 2.8, 0.36, gold);
            v.splinter(at(p, 1.0), dir3(ang), 4.5, 0.18, k3(gold, 1.8), 0.22, .cut);
            v.light(at(p, 1.1), k3(gold, 2.4), 5.5, 0.28);
        },
        .glint_zone => {
            v.shock(p, 5.0, 0.65, style.ui.good);
            v.dial(p, 5.0, 0.9, gold, 1);
            v.motes(at(p, 0.3), 24, 3.2, style.ui.good, 3.0);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, p: Vec2, dt: f32) void {
    const gk = &h.kit.glint;
    if (gk.parry_t > 0) {
        b.ring(p, 1.2, 0.12, gold, 0.95);
        b.decalX(p, 1.2, 1.2, gold, 0.55, .dial, v.time * 3, 1, 0.07, 1, 0, 1);
    }
    if (gk.zone_t > 0) {
        const zp = wm(gk.zone_p);
        b.ring(zp, 5.0, 0.12, style.ui.good, 0.65);
        b.decalX(zp, 5.0, 5.0, hue, 0.35, .dial, v.time * 0.4, 1, 0.07, 1, 0, 2);
        v.motes(at(zp, 0.2), v.rate(14, dt), 3.6, style.ui.good, 2.0);
    }
    // Show active vital arc around locked target if alive & visible
    if (!gk.vital_dst.isNone() and gk.vital_t > 0) {
        if (g.w.get(gk.vital_dst, .pos)) |tp| {
            const target_p = wm(tp.p);
            if (v.visible(target_p)) {
                const va = @as(f32, @floatFromInt(gk.vital_dir)) * (std.math.pi * 0.5);
                b.decalX(target_p, 1.25, 1.25, gold, 0.85, .arc, va, 0.55, 0.07, 1, 0, 0.5);
            }
        }
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, fwd: Vec3, push: f32, size: f32, crit: bool) void {
    const col = if (crit or st == .glint_e or st == .glint_r) gold else hue;
    v.splinter(at_p, dir3(push), 2.1 * size, 0.12 * size, k3(col, 1.7), 0.18, .cut);
    v.flash(at_p, 0.9 * size, col, 0.16);
    v.flecks(at_p, fwd, 6, col, 7.5);
}
