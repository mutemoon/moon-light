//! 缺 (Shard): 聚芒三层剑意、折舞三段突斩与击退、震鸣双环、釉步冲刺、续刃与斩月冲击波。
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
const hue = style.hue[@intFromEnum(data.HeroKind.shard)];
const gold = style.gold;
const moon = style.moon;
const toM: f32 = 1.0 / game.map.unit_per_m;

fn wm(p: Vec2) Vec2 {
    return p.mul(toM);
}

pub fn cast(v: *Vfx, c: anytype) void {
    v.anims.get(c.src).play(anim.clips(.shard).casts[c.slot]);
    const p = wm(c.p);
    switch (c.a.style) {
        .shard_q => v.flash(at(p, 1.0), 0.7, hue, 0.14),
        .shard_w => {
            v.mark(.{ .p = p, .r = c.a.radius * toM, .ry = 0, .dur = 0.25, .col = hue, .a = 0.45, .kind = .ring, .add = 0 });
            v.motes(at(p, 0.5), 10, 0.8, hue, 2.5);
        },
        .shard_r => v.halo(at(p, 1.3), 1.4, k3(hue, 1.8), 0.25),
        else => {},
    }
}

pub fn release(v: *Vfx, c: anytype) void {
    const p = wm(c.p);
    switch (c.a.style) {
        .shard_w => {
            const r = c.a.radius * toM;
            v.shock(p, r, 0.35, hue);
            v.mark(.{ .p = p, .r = r, .ry = 0, .dur = 0.42, .col = hue, .a = 0.72, .kind = .disc, .add = 1 });
            v.flash(at(p, 0.9), 1.6, m3(hue, moon, 0.4), 0.22);
            v.light(at(p, 1.2), k3(hue, 2.4), r + 2.5, 0.35);
            v.bump(p, 0.22);
        },
        .shard_e => {
            v.anims.get(c.src).play(anim.clips(.shard).casts[2]);
            v.mark(.{ .p = p.add(Vec2.fromAngle(c.dir).mul(1.2)), .r = 1.6, .ry = 0.55, .dur = 0.24, .col = hue, .a = 0.70, .kind = .trail, .rot = c.dir, .add = 1 });
            v.flecks(at(p, 0.9), dir3(c.dir + pi), 8, hue, 6.0);
        },
        else => {},
    }
}

pub fn kit(v: *Vfx, k: anytype) void {
    const p = wm(k.p);
    const to = wm(k.to);
    const dir = to.sub(p);
    const ang = if (dir.len() > 0.05) dir.angle() else 0;
    switch (k.tag) {
        .shard_q => {
            const seg: f32 = @floatFromInt(@min(k.seg, 2));
            const rr: f32 = 1.9 + seg * 0.55;
            v.arc(p, rr, ang, 1.25 + seg * 0.25, 0.24, k3(hue, 1.5), 0.75, 0.9);
            v.splinter(at(p, 1.0), dir3(ang), rr * 1.1, 0.16, k3(moon, 1.4), 0.20, .cut);
            if (k.seg >= 2) {
                v.shock(to, 2.6, 0.32, hue);
                v.fissure(p, ang, 2.8, 0.38, 0.7, hue);
                v.bump(to, 0.20);
            }
        },
        .shard_r => {
            v.shock(p, 4.2, 0.48, hue);
            v.dial(p, 3.6, 0.9, m3(hue, gold, 0.3), 1);
            v.flash(at(p, 1.3), 2.0, hue, 0.28);
            v.light(at(p, 1.5), k3(hue, 2.6), 7.5, 0.42);
            v.motes(at(p, 0.4), 22, 2.0, hue, 4.2);
            v.bump(p, 0.28);
        },
        else => {},
    }
}

pub fn live(v: *Vfx, b: Builder, h: *const game.comp.Hero, st: *anim.State, p: Vec2, dt: f32) void {
    if (h.kit.shard.ult_t > 0) {
        b.ring(p, 1.4, 0.09, hue, 0.75);
        v.motes(at(p, 1.0), v.rate(10, dt), 0.9, hue, 1.6);
    }
    if (h.kit.shard.passive_stacks > 0) {
        const stacks: f32 = @floatFromInt(h.kit.shard.passive_stacks);
        if (st.out) |o| v.part1(o.head, 0.14 + stacks * 0.06, k3(hue, 1.2 + stacks * 0.25));
    }
}

pub fn hit(v: *Vfx, st: data.Style, at_p: Vec3, p: Vec2, fwd: Vec3, push: f32, size: f32, crit: bool) void {
    const col = if (st == .shard_r) m3(hue, moon, 0.35) else hue;
    v.splinter(at_p, dir3(push + 0.5).add(.init(0, 0.3, 0)).norm(), (if (st == .shard_r) @as(f32, 2.5) else 1.8) * size, 0.22 * size, k3(col, 1.5), 0.20, .cut);
    v.halo(at_p, 1.0 * size, k3(col, 1.4), 0.20);
    v.flecks(at_p, fwd, if (crit) 9 else 6, col, 7.0);
    if (st == .shard_w) v.shards(p, 0.3, 3, style.slate, 3.8, 0.12);
}
