//! 魁 (Brawl): 蓄劲满格战气蒸腾、连拳直轰、轰劲中轴真伤锥+两侧物理扇、夹撞合击、抱砸震裂。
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
const hue = style.hue[@intFromEnum(data.HeroKind.brawl)];
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.brawl).casts[c.slot]);
    const p = wm(c.p);
    const dir = Vec2.fromAngle(c.dir);
    switch (c.a.style) {
        .brawl_w => {
            const len = c.a.range * toM;
            v.mark(.{ .p = p.add(dir.mul(len * 0.5)), .r = len * 0.5, .ry = c.a.radius * toM, .dur = 0.25, .col = hue, .a = 0.42, .kind = .strip, .rot = c.dir, .add = 0 });
            v.mark(.{ .p = p.add(dir.mul(len * 0.5)), .r = len * 0.5, .ry = data.brawl.w_center_w * toM, .dur = 0.25, .col = moon, .a = 0.72, .kind = .strip, .rot = c.dir, .add = 1 });
        },
        .brawl_e => {
            const reach = c.a.range * toM;
            v.mark(.{ .p = p.add(dir.mul(reach * 0.5)), .r = reach * 0.5, .ry = c.a.radius * toM, .dur = 0.22, .col = hue, .a = 0.45, .kind = .strip, .rot = c.dir, .add = 0 });
            v.mark(.{ .p = p.sub(dir.mul(reach * 0.5)), .r = reach * 0.5, .ry = c.a.radius * toM, .dur = 0.22, .col = hue, .a = 0.45, .kind = .strip, .rot = c.dir + pi, .add = 0 });
        },
        .brawl_r => v.flash(at(p, 1.1), 1.4, hue, 0.22),
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    const dir = Vec2.fromAngle(c.dir);
    switch (c.a.style) {
        .brawl_w => {
            const len = c.a.range * toM;
            v.splinter(at(p, 1.0), dir3(c.dir), len, 0.30, k3(moon, 1.7), 0.25, .cut);
            v.mark(.{ .p = p.add(dir.mul(len * 0.5)), .r = len * 0.5, .ry = data.brawl.w_center_w * toM, .dur = 0.32, .col = gold, .a = 0.85, .kind = .trail, .rot = c.dir, .add = 1 });
            v.flash(at(p.add(dir.mul(1.2)), 1.0), 1.8, hue, 0.24);
            v.light(at(p.add(dir.mul(len * 0.5)), 1.2), k3(hue, 2.5), 7.5, 0.38);
            v.flecks(at(p, 1.0), dir3(c.dir), 16, gold, 9.0);
            v.bump(p, 0.28);
        },
        .brawl_e => {
            const reach = c.a.range * toM;
            v.splinter(at(p.add(dir.mul(reach)), 1.0), dir3(c.dir + pi), reach, 0.20, k3(hue, 1.6), 0.22, .cut);
            v.splinter(at(p.sub(dir.mul(reach)), 1.0), dir3(c.dir), reach, 0.20, k3(hue, 1.6), 0.22, .cut);
            v.flash(at(p, 1.0), 1.5, hue, 0.20);
        },
        else => {},
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    switch (k.tag) {
        .brawl_w => v.shock(p, 3.8, 0.42, m3(hue, moon, 0.3)),
        .brawl_e => {
            v.flash(at(p, 1.0), 1.6, gold, 0.22);
            v.flecks(at(p, 1.0), .init(0, 1, 0), 12, hue, 7.5);
        },
        .brawl_r => {
            const rr = data.hero(.brawl).abilities[3].radius * toM;
            v.shock(p, rr, 0.55, hue);
            v.fissure(p, 0.4, rr * 1.4, 0.55, 1.3, hue);
            v.fissure(p, 2.5, rr * 1.4, 0.55, 1.3, gold);
            v.shards(p, rr * 0.6, 12, style.slate, 5.5, 0.20);
            v.light(at(p, 1.4), k3(hue, 2.8), rr + 3.0, 0.45);
            v.bump(p, 0.36);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, g: *game.Game, h: *const game.comp.Hero, e: game.Entity, p: Vec2, dt: f32) void {
    const max_hp = if (g.w.get(e, .health)) |hp| hp.max else 1000.0;
    const cap = @max(max_hp * data.brawl.grit_cap_pct, 1.0);
    const frac = std.math.clamp(h.kit.brawl.grit / cap, 0, 1);
    if (frac > 0.20) {
        b.ring(p, 0.95 + frac * 0.35, 0.08, hue, 0.35 + frac * 0.45);
        v.motes(at(p, 0.9), v.rate(6 + frac * 14, dt), 0.7, m3(hue, gold, frac * 0.5), 1.8);
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32) void {
    const col = if (st == .brawl_w) m3(hue, moon, 0.45) else hue;
    v.splinter(at_p, dir3(push).add(.init(0, 0.25, 0)).norm(), 1.9 * size, 0.26 * size, k3(col, 1.6), 0.20, .sliver);
    v.flash(at_p, 1.0 * size, col, 0.16);
    v.flecks(at_p, fwd, 7, gold, 7.5);
    v.shards(p, 0.3, 2, style.clay, 4.0, 0.12);
}
